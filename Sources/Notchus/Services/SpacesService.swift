import AppKit
import ApplicationServices
import Carbon.HIToolbox
import CoreGraphics
import Foundation

struct SpaceAppInfo: Identifiable, Hashable {
    let id: String
    let name: String
    let pid: pid_t
    let bundleIdentifier: String?
    let windowTitle: String?
    let windowNumber: Int?
    let windowBounds: CGRect?

    init(
        id: String,
        name: String,
        pid: pid_t,
        bundleIdentifier: String?,
        windowTitle: String?,
        windowNumber: Int? = nil,
        windowBounds: CGRect? = nil
    ) {
        self.id = id
        self.name = name
        self.pid = pid
        self.bundleIdentifier = bundleIdentifier
        self.windowTitle = windowTitle
        self.windowNumber = windowNumber
        self.windowBounds = windowBounds
    }

    var icon: NSImage {
        if let app = NSRunningApplication(processIdentifier: pid), let img = app.icon {
            return img
        }
        return NSWorkspace.shared.icon(for: .applicationBundle)
    }

    static func == (lhs: SpaceAppInfo, rhs: SpaceAppInfo) -> Bool {
        lhs.id == rhs.id
            && lhs.name == rhs.name
            && lhs.pid == rhs.pid
            && lhs.bundleIdentifier == rhs.bundleIdentifier
            && lhs.windowTitle == rhs.windowTitle
            && lhs.windowNumber == rhs.windowNumber
            && lhs.windowBounds == rhs.windowBounds
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
        hasher.combine(pid)
        hasher.combine(windowNumber)
    }
}

struct DesktopSpace: Identifiable, Equatable {
    let id: Int // ManagedSpaceID
    let index: Int // 1-based visual Mission Control order on its display
    let displayIndex: Int
    let displayID: CGDirectDisplayID
    let displayUUID: String
    let displayName: String
    let isBuiltIn: Bool
    let cgDisplayBounds: CGRect
    let isCurrent: Bool
    let isFullScreen: Bool
    let apps: [SpaceAppInfo]

    var primaryApp: SpaceAppInfo? {
        apps.first
    }

    var shortDisplayName: String {
        if isBuiltIn || displayName.localizedCaseInsensitiveContains("Built-in") {
            return "Built-in"
        }
        let trimmed = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Display \(displayIndex + 1)" : trimmed
    }

    var shortLabel: String {
        if apps.isEmpty {
            return isFullScreen ? "Full Screen" : "Desktop \(index)"
        }
        let clean = Self.abbreviatedName(apps[0].name)
        if apps.count == 1 {
            return clean
        }
        return "\(clean) +\(apps.count - 1)"
    }

    private static func abbreviatedName(_ name: String) -> String {
        switch name {
        case "Google Chrome": return "Chrome"
        case "Brave Browser": return "Brave"
        case "Visual Studio Code": return "VS Code"
        case "T3 Code (Beta)", "T3 Code (Alpha)": return "T3 Code"
        case "Android Studio": return "Android"
        case "Microsoft Word": return "Word"
        case "Microsoft Excel": return "Excel"
        default: return name
        }
    }

    var summaryList: String {
        if apps.isEmpty {
            return "Empty Desktop · \(shortDisplayName)"
        }
        return "\(shortDisplayName): " + apps.map(\.name).joined(separator: ", ")
    }
}

struct SpaceDisplayGroup: Identifiable, Equatable {
    let id: CGDirectDisplayID
    let displayIndex: Int
    let name: String
    let shortName: String
    let isBuiltIn: Bool
    let positionLabel: String?
    let resolutionLabel: String
    let spaces: [DesktopSpace]

    var activeSpace: DesktopSpace? {
        spaces.first(where: \.isCurrent)
    }
}

/// Pure coordinate helper for warping the macOS cursor onto a Space's display/window in Quartz global coordinates.
enum SpaceCursorPlanner {
    /// Returns a safe Quartz-coordinate cursor target inside `displayBounds`, preferring the center
    /// of `windowBounds` when that window actually sits on the target display.
    static func targetPoint(
        displayBounds: CGRect,
        windowBounds: CGRect? = nil,
        topSafeInset: CGFloat = 64,
        edgeInset: CGFloat = 48
    ) -> CGPoint {
        guard displayBounds.width > 0, displayBounds.height > 0 else {
            return .zero
        }

        let insetX = min(edgeInset, displayBounds.width * 0.25)
        let insetTop = min(topSafeInset, displayBounds.height * 0.25)
        let insetBottom = min(edgeInset, displayBounds.height * 0.25)

        let minX = displayBounds.minX + insetX
        let maxX = displayBounds.maxX - insetX
        let minY = displayBounds.minY + insetTop
        let maxY = displayBounds.maxY - insetBottom

        let fallback = CGPoint(x: displayBounds.midX, y: displayBounds.midY)

        if let win = windowBounds, win.width >= 40, win.height >= 40 {
            let intersection = displayBounds.intersection(win)
            if !intersection.isNull, intersection.width >= 40, intersection.height >= 40 {
                let cx = min(max(intersection.midX, minX), maxX)
                let cy = min(max(intersection.midY, minY), maxY)
                return CGPoint(x: round(cx), y: round(cy))
            }
        }

        return CGPoint(x: round(fallback.x), y: round(fallback.y))
    }

    static func stepDelta(from currentIndex: Int, to targetIndex: Int) -> Int {
        targetIndex - currentIndex
    }

    /// Computes intuitive spatial labels ("Top", "Bottom", "Left", "Right") from Quartz display bounds.
    static func relativePositionLabel(for bounds: CGRect, among allBounds: [CGRect]) -> String? {
        guard allBounds.count > 1 else { return nil }
        let avgX = allBounds.map(\.midX).reduce(0, +) / CGFloat(allBounds.count)
        let avgY = allBounds.map(\.midY).reduce(0, +) / CGFloat(allBounds.count)
        let dx = bounds.midX - avgX
        let dy = bounds.midY - avgY
        if abs(dy) >= abs(dx) {
            return dy < 0 ? "Top" : "Bottom"
        }
        return dx < 0 ? "Left" : "Right"
    }
}

@MainActor
@Observable
final class SpacesService {
    var spaces: [DesktopSpace] = []
    var displayGroups: [SpaceDisplayGroup] = []
    var currentSpace: DesktopSpace?
    var isCurrentSpaceFullScreen: Bool = false
    var onSpaceChangedToFullScreen: ((DesktopSpace, [DesktopSpace]) -> Void)?
    var onWillSwitchSpace: ((DesktopSpace) -> Void)?

    var isMultiDisplay: Bool {
        displayGroups.count > 1
    }

    private typealias CGSConnectionID = UInt32
    private var cgHandle: UnsafeMutableRawPointer?
    private var mainConnectionFn: (@convention(c) () -> CGSConnectionID)?
    private var copyManagedDisplaySpacesFn: (@convention(c) (CGSConnectionID) -> CFArray)?
    private var copySpacesForWindowsFn: (@convention(c) (CGSConnectionID, UInt32, CFArray) -> CFArray)?

    private var lastCurrentSpaceByDisplay: [CGDirectDisplayID: Int] = [:]
    private var lastOrderSignature: [Int] = []
    private var pollTimer: Timer?
    private var workspaceObservers: [NSObjectProtocol] = []

    private let ignoredOwners: Set<String> = [
        "Window Server",
        "Dock",
        "Control Center",
        "Notification Center",
        "SystemUIServer",
        "MenuBarAgent",
        "Notchus",
        "Spotlight",
        "AutoFill",
        "TextInputMenuAgent",
        "CursorUIViewService",
        "Wallpaper"
    ]

    init() {
        loadCGS()
        setupObservers()
        refresh(triggerPeekIfFullScreen: false)

        pollTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refresh(triggerPeekIfFullScreen: false)
            }
        }
    }

    var displayCount: Int {
        Set(spaces.map(\.displayID)).count
    }

    func currentSpace(for displayID: CGDirectDisplayID) -> DesktopSpace? {
        spaces.first(where: { $0.displayID == displayID && $0.isCurrent })
            ?? spaces.first(where: { $0.displayID == displayID })
            ?? currentSpace
    }

    func spaces(for displayID: CGDirectDisplayID) -> [DesktopSpace] {
        spaces.filter { $0.displayID == displayID }
    }

    private func loadCGS() {
        guard let handle = dlopen("/System/Library/Frameworks/CoreGraphics.framework/CoreGraphics", RTLD_LAZY) else {
            return
        }
        cgHandle = handle
        if let sym = dlsym(handle, "CGSMainConnectionID") {
            mainConnectionFn = unsafeBitCast(sym, to: (@convention(c) () -> CGSConnectionID).self)
        }
        if let sym = dlsym(handle, "CGSCopyManagedDisplaySpaces") {
            copyManagedDisplaySpacesFn = unsafeBitCast(sym, to: (@convention(c) (CGSConnectionID) -> CFArray).self)
        }
        if let sym = dlsym(handle, "CGSCopySpacesForWindows") {
            copySpacesForWindowsFn = unsafeBitCast(sym, to: (@convention(c) (CGSConnectionID, UInt32, CFArray) -> CFArray).self)
        }
    }

    private func setupObservers() {
        let nc = NSWorkspace.shared.notificationCenter

        let spaceObs = nc.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                // Small delay so macOS finishes space transition metadata update
                try? await Task.sleep(nanoseconds: 120_000_000)
                self?.refresh(triggerPeekIfFullScreen: true)
            }
        }
        workspaceObservers.append(spaceObs)

        for name in [
            NSWorkspace.didActivateApplicationNotification,
            NSWorkspace.didLaunchApplicationNotification,
            NSWorkspace.didTerminateApplicationNotification
        ] {
            let obs = nc.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.refresh(triggerPeekIfFullScreen: false)
                }
            }
            workspaceObservers.append(obs)
        }
    }

    private struct ScreenDescriptor {
        let displayID: CGDirectDisplayID
        let uuid: String
        let name: String
        let isBuiltIn: Bool
        let cgBounds: CGRect
    }

    private func currentScreenDescriptors() -> [ScreenDescriptor] {
        NSScreen.screens.map { screen in
            let did = (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
                ?? CGMainDisplayID()
            let uuid: String
            if let cf = CGDisplayCreateUUIDFromDisplayID(did) {
                uuid = (CFUUIDCreateString(nil, cf.takeRetainedValue()) as String?) ?? String(did)
            } else {
                uuid = String(did)
            }
            return ScreenDescriptor(
                displayID: did,
                uuid: uuid,
                name: screen.localizedName,
                isBuiltIn: CGDisplayIsBuiltin(did) != 0,
                cgBounds: CGDisplayBounds(did)
            )
        }
    }

    private func resolveScreen(for identifier: String, index: Int, from screens: [ScreenDescriptor]) -> ScreenDescriptor {
        if let exact = screens.first(where: { $0.uuid.caseInsensitiveCompare(identifier) == .orderedSame }) {
            return exact
        }
        if identifier.caseInsensitiveCompare("Main") == .orderedSame, let primary = screens.first {
            return primary
        }
        if index < screens.count {
            return screens[index]
        }
        if let primary = screens.first {
            return primary
        }
        let mainID = CGMainDisplayID()
        return ScreenDescriptor(
            displayID: mainID,
            uuid: identifier,
            name: "Display \(index + 1)",
            isBuiltIn: CGDisplayIsBuiltin(mainID) != 0,
            cgBounds: CGDisplayBounds(mainID)
        )
    }

    func refresh(triggerPeekIfFullScreen: Bool = false) {
        guard let mainConnFn = mainConnectionFn,
              let copySpacesFn = copyManagedDisplaySpacesFn,
              let spacesForWinFn = copySpacesForWindowsFn else {
            return
        }

        let conn = mainConnFn()
        let rawDisplays = (copySpacesFn(conn) as? [NSDictionary]) ?? []
        let screenDescriptors = currentScreenDescriptors()

        // Build lookup of running regular apps by PID
        var runningByPID: [pid_t: NSRunningApplication] = [:]
        for app in NSWorkspace.shared.runningApplications {
            runningByPID[app.processIdentifier] = app
        }

        // Map spaceID -> ordered unique SpaceAppInfo from CGWindowList
        let windowOpts: CGWindowListOption = [.excludeDesktopElements]
        let rawWindows = (CGWindowListCopyWindowInfo(windowOpts, kCGNullWindowID) as? [[String: Any]]) ?? []
        var appsBySpace: [Int: [SpaceAppInfo]] = [:]
        var seenPerSpace: [Int: Set<pid_t>] = [:]

        for win in rawWindows {
            let layer = (win[kCGWindowLayer as String] as? Int) ?? 0
            guard layer == 0 else { continue }

            let ownerRaw = (win[kCGWindowOwnerName as String] as? String) ?? ""
            let owner = cleanAppName(ownerRaw)
            let pid = (win[kCGWindowOwnerPID as String] as? pid_t) ?? 0
            let winNum = (win[kCGWindowNumber as String] as? Int) ?? 0
            let title = (win[kCGWindowName as String] as? String)
            guard pid > 0, !owner.isEmpty, !ignoredOwners.contains(owner) else { continue }

            var windowRect: CGRect? = nil
            if let boundsDict = win[kCGWindowBounds as String] as? NSDictionary {
                var rect = CGRect.zero
                if CGRectMakeWithDictionaryRepresentation(boundsDict, &rect) {
                    if rect.width < 40 || rect.height < 40 {
                        continue
                    }
                    windowRect = rect
                }
            }

            // Skip accessory/background processes unless they are regular UI apps
            if let app = runningByPID[pid], app.activationPolicy != .regular {
                continue
            }

            let arr = [NSNumber(value: winNum)] as CFArray
            let spaceIDs = (spacesForWinFn(conn, 0x7, arr) as? [Int]) ?? []
            let app = runningByPID[pid]
            let displayName = cleanAppName(app?.localizedName ?? owner)

            for sid in spaceIDs {
                if seenPerSpace[sid, default: []].contains(pid) { continue }
                seenPerSpace[sid, default: []].insert(pid)
                let info = SpaceAppInfo(
                    id: "\(sid)-\(pid)",
                    name: displayName,
                    pid: pid,
                    bundleIdentifier: app?.bundleIdentifier,
                    windowTitle: (title?.isEmpty == false) ? title : nil,
                    windowNumber: winNum > 0 ? winNum : nil,
                    windowBounds: windowRect
                )
                appsBySpace[sid, default: []].append(info)
            }
        }

        // Build ordered spaces list across displays
        var result: [DesktopSpace] = []
        var activeByDisplay: [CGDirectDisplayID: DesktopSpace] = [:]
        var changedFullScreenSpace: DesktopSpace?

        for (displayIdx, displayDict) in rawDisplays.enumerated() {
            let ident = (displayDict["Display Identifier"] as? String) ?? "Display-\(displayIdx)"
            let screenDesc = resolveScreen(for: ident, index: displayIdx, from: screenDescriptors)
            let currentID = ((displayDict["Current Space"] as? NSDictionary)?["ManagedSpaceID"] as? Int) ?? -1
            let rawSpaces = (displayDict["Spaces"] as? [NSDictionary]) ?? []

            for (idx, spaceDict) in rawSpaces.enumerated() {
                let sid = (spaceDict["ManagedSpaceID"] as? Int) ?? -(idx + 1)
                let spaceType = (spaceDict["type"] as? Int) ?? 0
                let isFS = (spaceType == 4)
                let isCurr = (sid == currentID)
                var spaceApps = appsBySpace[sid] ?? []

                // For full-screen spaces, macOS also provides the owning PID directly on the space dictionary
                if spaceApps.isEmpty, let fsPID = spaceDict["pid"] as? pid_t, let app = runningByPID[fsPID] {
                    let name = cleanAppName(app.localizedName ?? "App")
                    spaceApps = [
                        SpaceAppInfo(
                            id: "\(sid)-\(fsPID)",
                            name: name,
                            pid: fsPID,
                            bundleIdentifier: app.bundleIdentifier,
                            windowTitle: nil,
                            windowNumber: nil,
                            windowBounds: screenDesc.cgBounds
                        )
                    ]
                }

                // Prefer non-Finder apps first on regular desktops so Finder doesn't crowd out real work apps
                if !isFS && spaceApps.count > 1 {
                    spaceApps.sort { a, b in
                        if a.name == "Finder" && b.name != "Finder" { return false }
                        if b.name == "Finder" && a.name != "Finder" { return true }
                        return false
                    }
                }

                let space = DesktopSpace(
                    id: sid,
                    index: idx + 1,
                    displayIndex: displayIdx,
                    displayID: screenDesc.displayID,
                    displayUUID: screenDesc.uuid,
                    displayName: screenDesc.name,
                    isBuiltIn: screenDesc.isBuiltIn,
                    cgDisplayBounds: screenDesc.cgBounds,
                    isCurrent: isCurr,
                    isFullScreen: isFS,
                    apps: spaceApps
                )
                result.append(space)
                if isCurr {
                    activeByDisplay[screenDesc.displayID] = space
                    let prevID = lastCurrentSpaceByDisplay[screenDesc.displayID]
                    if isFS && prevID != nil && prevID != sid {
                        changedFullScreenSpace = space
                    }
                }
            }
        }

        let primaryDisplayID = screenDescriptors.first?.displayID ?? CGMainDisplayID()
        let primaryActive = activeByDisplay[primaryDisplayID] ?? activeByDisplay.values.first

        let newSignature = result.map(\.id)
        let orderChanged = !lastOrderSignature.isEmpty && newSignature != lastOrderSignature

        // Build grouped per-display sections with spatial position labels
        var orderedDisplayIDs: [CGDirectDisplayID] = []
        var spacesByDisplay: [CGDirectDisplayID: [DesktopSpace]] = [:]
        for sp in result {
            if spacesByDisplay[sp.displayID] == nil {
                orderedDisplayIDs.append(sp.displayID)
            }
            spacesByDisplay[sp.displayID, default: []].append(sp)
        }
        let allBounds = orderedDisplayIDs.compactMap { spacesByDisplay[$0]?.first?.cgDisplayBounds }
        let groups: [SpaceDisplayGroup] = orderedDisplayIDs.enumerated().compactMap { idx, did in
            guard let list = spacesByDisplay[did], let first = list.first else { return nil }
            let posLabel = SpaceCursorPlanner.relativePositionLabel(for: first.cgDisplayBounds, among: allBounds)
            let res = "\(Int(first.cgDisplayBounds.width))×\(Int(first.cgDisplayBounds.height))"
            return SpaceDisplayGroup(
                id: did,
                displayIndex: idx,
                name: first.displayName,
                shortName: first.shortDisplayName,
                isBuiltIn: first.isBuiltIn,
                positionLabel: posLabel,
                resolutionLabel: res,
                spaces: list
            )
        }

        self.spaces = result
        self.displayGroups = groups
        self.currentSpace = primaryActive
        self.isCurrentSpaceFullScreen = primaryActive?.isFullScreen ?? false
        self.lastCurrentSpaceByDisplay = activeByDisplay.mapValues(\.id)
        self.lastOrderSignature = newSignature

        if let fsSpace = changedFullScreenSpace ?? (orderChanged && primaryActive?.isFullScreen == true ? primaryActive : nil),
           triggerPeekIfFullScreen || orderChanged {
            onSpaceChangedToFullScreen?(fsSpace, result)
        }
    }

    func switchTo(space: DesktopSpace) {
        onWillSwitchSpace?(space)

        let targetPoint = SpaceCursorPlanner.targetPoint(
            displayBounds: space.cgDisplayBounds,
            windowBounds: space.primaryApp?.windowBounds
        )
        warpCursor(to: targetPoint)

        let alreadyCurrentOnDisplay = space.isCurrent
        let currentOnSameDisplay = currentSpace(for: space.displayID)

        if let app = space.primaryApp, let running = NSRunningApplication(processIdentifier: app.pid) {
            raiseWindowIfPossible(for: app, on: space.cgDisplayBounds)
            running.activate(options: [.activateAllWindows])
        } else if !alreadyCurrentOnDisplay, let currentOnSameDisplay {
            let delta = SpaceCursorPlanner.stepDelta(from: currentOnSameDisplay.index, to: space.index)
            if delta != 0 && AXIsProcessTrusted() {
                synthesizeSpaceSteps(delta: delta)
            } else if let finder = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder").first {
                finder.activate(options: [])
            }
        } else if let finder = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder").first {
            finder.activate(options: [])
        }

        confirmCursorOnDisplay(targetPoint: targetPoint, displayBounds: space.cgDisplayBounds)
    }

    func switchTo(app: SpaceAppInfo, in space: DesktopSpace? = nil) {
        let resolvedSpace = space ?? spaces.first(where: { $0.apps.contains(where: { $0.id == app.id }) })
        if let resolvedSpace {
            onWillSwitchSpace?(resolvedSpace)
            let targetPoint = SpaceCursorPlanner.targetPoint(
                displayBounds: resolvedSpace.cgDisplayBounds,
                windowBounds: app.windowBounds
            )
            warpCursor(to: targetPoint)
            raiseWindowIfPossible(for: app, on: resolvedSpace.cgDisplayBounds)
            if let running = NSRunningApplication(processIdentifier: app.pid) {
                running.activate(options: [.activateAllWindows])
            }
            confirmCursorOnDisplay(targetPoint: targetPoint, displayBounds: resolvedSpace.cgDisplayBounds)
            return
        }

        if let running = NSRunningApplication(processIdentifier: app.pid) {
            running.activate(options: [.activateAllWindows])
        }
    }

    private func warpCursor(to point: CGPoint) {
        CGWarpMouseCursorPosition(point)
        CGAssociateMouseAndMouseCursorPosition(1)
        if let move = CGEvent(
            mouseEventSource: nil,
            mouseType: .mouseMoved,
            mouseCursorPosition: point,
            mouseButton: .left
        ) {
            move.post(tap: .cghidEventTap)
        }
    }

    private func confirmCursorOnDisplay(targetPoint: CGPoint, displayBounds: CGRect) {
        guard displayBounds.width > 0, displayBounds.height > 0 else { return }
        let warpedLocation = currentQuartzCursorLocation()
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 140_000_000)
            guard let self else { return }
            let now = self.currentQuartzCursorLocation()
            // Only re-warp if the cursor wasn't already moved by the user AND isn't on the destination display
            let userMovedManually = hypot(now.x - warpedLocation.x, now.y - warpedLocation.y) > 40
            if !displayBounds.contains(now) && !userMovedManually {
                self.warpCursor(to: targetPoint)
            }
            self.refresh(triggerPeekIfFullScreen: false)
        }
    }

    private func currentQuartzCursorLocation() -> CGPoint {
        CGEvent(source: nil)?.location ?? .zero
    }

    private func raiseWindowIfPossible(for app: SpaceAppInfo, on displayBounds: CGRect) {
        guard AXIsProcessTrusted() else { return }
        let appElement = AXUIElementCreateApplication(app.pid)
        var windowsRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(appElement, kAXWindowsAttribute as CFString, &windowsRef) == .success,
              let windows = windowsRef as? [AXUIElement], !windows.isEmpty else {
            return
        }

        var bestMatch: AXUIElement?
        for win in windows {
            if let expectedTitle = app.windowTitle, !expectedTitle.isEmpty {
                var titleRef: CFTypeRef?
                if AXUIElementCopyAttributeValue(win, kAXTitleAttribute as CFString, &titleRef) == .success,
                   let title = titleRef as? String,
                   title == expectedTitle {
                    bestMatch = win
                    break
                }
            }
            var posRef: CFTypeRef?
            var sizeRef: CFTypeRef?
            if AXUIElementCopyAttributeValue(win, kAXPositionAttribute as CFString, &posRef) == .success,
               AXUIElementCopyAttributeValue(win, kAXSizeAttribute as CFString, &sizeRef) == .success,
               let posVal = posRef, let sizeVal = sizeRef {
                var pos = CGPoint.zero
                var size = CGSize.zero
                if AXValueGetValue(posVal as! AXValue, .cgPoint, &pos),
                   AXValueGetValue(sizeVal as! AXValue, .cgSize, &size) {
                    let rect = CGRect(origin: pos, size: size)
                    if !displayBounds.intersection(rect).isNull {
                        bestMatch = win
                    }
                }
            }
        }

        if let target = bestMatch {
            AXUIElementSetAttributeValue(target, kAXMainAttribute as CFString, kCFBooleanTrue)
            AXUIElementPerformAction(target, kAXRaiseAction as CFString)
        }
    }

    private func synthesizeSpaceSteps(delta: Int) {
        let keyCode: CGKeyCode = delta > 0 ? CGKeyCode(kVK_RightArrow) : CGKeyCode(kVK_LeftArrow)
        let steps = min(abs(delta), 8)
        guard let src = CGEventSource(stateID: .hidSystemState) else { return }

        Task { @MainActor in
            for step in 0..<steps {
                if step > 0 {
                    try? await Task.sleep(nanoseconds: 240_000_000)
                }
                if let down = CGEvent(keyboardEventSource: src, virtualKey: keyCode, keyDown: true),
                   let up = CGEvent(keyboardEventSource: src, virtualKey: keyCode, keyDown: false) {
                    down.flags = .maskControl
                    up.flags = .maskControl
                    down.post(tap: .cghidEventTap)
                    up.post(tap: .cghidEventTap)
                }
            }
        }
    }

    private func cleanAppName(_ raw: String) -> String {
        // Strip Unicode directional marks (e.g. WhatsApp includes U+200E LRM)
        let filtered = raw.unicodeScalars.filter { scalar in
            scalar.value != 0x200E && scalar.value != 0x200F && scalar.value != 0x202A && scalar.value != 0x202C
        }
        return String(String.UnicodeScalarView(filtered)).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
