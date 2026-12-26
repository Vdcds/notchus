import AppKit
import CoreGraphics
import Foundation

struct SpaceAppInfo: Identifiable, Hashable {
    let id: String
    let name: String
    let pid: pid_t
    let bundleIdentifier: String?
    let windowTitle: String?

    var icon: NSImage {
        if let app = NSRunningApplication(processIdentifier: pid), let img = app.icon {
            return img
        }
        return NSWorkspace.shared.icon(for: .applicationBundle)
    }
}

struct DesktopSpace: Identifiable, Equatable {
    let id: Int // ManagedSpaceID
    let index: Int // 1-based visual Mission Control order
    let displayIndex: Int
    let isCurrent: Bool
    let isFullScreen: Bool
    let apps: [SpaceAppInfo]

    var primaryApp: SpaceAppInfo? {
        apps.first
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
            return "Empty Desktop"
        }
        return apps.map(\.name).joined(separator: ", ")
    }
}

@MainActor
@Observable
final class SpacesService {
    var spaces: [DesktopSpace] = []
    var currentSpace: DesktopSpace?
    var isCurrentSpaceFullScreen: Bool = false
    var onSpaceChangedToFullScreen: ((DesktopSpace, [DesktopSpace]) -> Void)?

    private typealias CGSConnectionID = UInt32
    private var cgHandle: UnsafeMutableRawPointer?
    private var mainConnectionFn: (@convention(c) () -> CGSConnectionID)?
    private var copyManagedDisplaySpacesFn: (@convention(c) (CGSConnectionID) -> CFArray)?
    private var copySpacesForWindowsFn: (@convention(c) (CGSConnectionID, UInt32, CFArray) -> CFArray)?

    private var lastCurrentSpaceID: Int = -1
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

    func refresh(triggerPeekIfFullScreen: Bool = false) {
        guard let mainConnFn = mainConnectionFn,
              let copySpacesFn = copyManagedDisplaySpacesFn,
              let spacesForWinFn = copySpacesForWindowsFn else {
            return
        }

        let conn = mainConnFn()
        let rawDisplays = (copySpacesFn(conn) as? [NSDictionary]) ?? []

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

            // Ignore tiny invisible helper windows (e.g., 1x1 tracking windows)
            if let boundsDict = win[kCGWindowBounds as String] as? NSDictionary {
                var rect = CGRect.zero
                if CGRectMakeWithDictionaryRepresentation(boundsDict, &rect) {
                    if rect.width < 40 || rect.height < 40 {
                        continue
                    }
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
                    windowTitle: (title?.isEmpty == false) ? title : nil
                )
                appsBySpace[sid, default: []].append(info)
            }
        }

        // Build ordered spaces list across displays
        var result: [DesktopSpace] = []
        var activeSpace: DesktopSpace?

        for (displayIdx, displayDict) in rawDisplays.enumerated() {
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
                            windowTitle: nil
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
                    isCurrent: isCurr,
                    isFullScreen: isFS,
                    apps: spaceApps
                )
                result.append(space)
                if isCurr && displayIdx == 0 {
                    activeSpace = space
                } else if isCurr && activeSpace == nil {
                    activeSpace = space
                }
            }
        }

        let newSignature = result.map(\.id)
        let spaceChanged = activeSpace?.id != lastCurrentSpaceID
        let orderChanged = !lastOrderSignature.isEmpty && newSignature != lastOrderSignature

        self.spaces = result
        self.currentSpace = activeSpace
        self.isCurrentSpaceFullScreen = activeSpace?.isFullScreen ?? false
        self.lastCurrentSpaceID = activeSpace?.id ?? -1
        self.lastOrderSignature = newSignature

        if let active = activeSpace, active.isFullScreen, (triggerPeekIfFullScreen && spaceChanged) || orderChanged {
            onSpaceChangedToFullScreen?(active, result)
        }
    }

    func switchTo(space: DesktopSpace) {
        if let app = space.primaryApp, let running = NSRunningApplication(processIdentifier: app.pid) {
            running.activate(options: [.activateAllWindows])
            return
        }
        // Fallback for empty desktop space: activate Finder
        if let finder = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder").first {
            finder.activate(options: [])
        }
    }

    func switchTo(app: SpaceAppInfo) {
        if let running = NSRunningApplication(processIdentifier: app.pid) {
            running.activate(options: [.activateAllWindows])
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
