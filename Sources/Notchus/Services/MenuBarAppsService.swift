import AppKit
import ApplicationServices
import Foundation

struct MenuBarAppItem: Identifiable, Hashable {
    let id: String // bundleIdentifier or path
    let name: String
    let bundleIdentifier: String?
    let bundleURL: URL
    let pid: pid_t?
    let isRunning: Bool
    let isPinned: Bool
    let isTuck: Bool

    var icon: NSImage {
        if let pid, let app = NSRunningApplication(processIdentifier: pid), let img = app.icon {
            return img
        }
        return NSWorkspace.shared.icon(forFile: bundleURL.path)
    }
}

@MainActor
@Observable
final class MenuBarAppsService {
    var runningApps: [MenuBarAppItem] = []
    var installedUtilityApps: [MenuBarAppItem] = []
    var tuckApp: MenuBarAppItem?
    var accessibilityGranted: Bool = false

    private let pinnedKey = "Notchus.PinnedMenuBarBundleIDs"
    private var pinnedIDs: Set<String> = []
    private var observers: [NSObjectProtocol] = []
    private var pollTimer: Timer?

    private let excludedBundleIDs: Set<String> = [
        "dev.betterdev.notchus",
        "com.apple.Spotlight",
        "com.apple.controlcenter",
        "com.apple.notificationcenterui",
        "com.apple.systemuiserver",
        "com.apple.Dock"
    ]

    init() {
        if let saved = UserDefaults.standard.array(forKey: pinnedKey) as? [String] {
            pinnedIDs = Set(saved)
        } else {
            // Auto-pin TUCK and popular user menu-bar tools on first run
            pinnedIDs = [
                "dev.betterdev.menu-recorder",
                "net.blip.macos",
                "com.raycast.macos",
                "dev.betterdev.codex-meter"
            ]
            savePinned()
        }

        checkAccessibility()
        scanInstalledUtilityApps()
        refreshRunningApps()
        setupObservers()

        pollTimer = Timer.scheduledTimer(withTimeInterval: 5.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.checkAccessibility()
                self?.refreshRunningApps()
            }
        }
    }

    private func setupObservers() {
        let nc = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            let obs = nc.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.refreshRunningApps()
                }
            }
            observers.append(obs)
        }
    }

    func checkAccessibility() {
        accessibilityGranted = AXIsProcessTrusted()
    }

    func requestAccessibilityPermission() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
            self?.checkAccessibility()
        }
    }

    func refreshRunningApps() {
        var items: [MenuBarAppItem] = []
        var foundTuck: MenuBarAppItem?

        for app in NSWorkspace.shared.runningApplications {
            guard app.activationPolicy == .accessory else { continue }
            guard let url = app.bundleURL else { continue }
            let path = url.path

            // Keep top-level apps in /Applications or ~/Applications, excluding nested .app/Contents/ helpers
            let isUserDir = path.hasPrefix("/Applications/") || path.hasPrefix(NSHomeDirectory() + "/Applications/")
            guard isUserDir else { continue }
            guard !path.contains(".app/Contents/") else { continue }

            let bid = app.bundleIdentifier
            if let bid, excludedBundleIDs.contains(bid) { continue }

            let name = app.localizedName ?? url.deletingPathExtension().lastPathComponent
            let id = bid ?? path
            let isTuck = (bid == "dev.betterdev.menu-recorder") || (name.uppercased() == "TUCK")

            let item = MenuBarAppItem(
                id: id,
                name: name,
                bundleIdentifier: bid,
                bundleURL: url,
                pid: app.processIdentifier,
                isRunning: true,
                isPinned: pinnedIDs.contains(id) || isTuck,
                isTuck: isTuck
            )
            items.append(item)
            if isTuck { foundTuck = item }
        }

        // If TUCK is installed but not currently running, keep it accessible
        if foundTuck == nil {
            let tuckURL = URL(fileURLWithPath: "/Applications/TUCK.app")
            if FileManager.default.fileExists(atPath: tuckURL.path) {
                foundTuck = MenuBarAppItem(
                    id: "dev.betterdev.menu-recorder",
                    name: "TUCK",
                    bundleIdentifier: "dev.betterdev.menu-recorder",
                    bundleURL: tuckURL,
                    pid: nil,
                    isRunning: false,
                    isPinned: true,
                    isTuck: true
                )
            }
        }

        tuckApp = foundTuck
        runningApps = items.sorted { a, b in
            if a.isTuck != b.isTuck { return a.isTuck }
            if a.isPinned != b.isPinned { return a.isPinned }
            return a.name.localizedCaseInsensitiveCompare(b.name) == .orderedAscending
        }
    }

    func scanInstalledUtilityApps() {
        let dirs = [
            URL(fileURLWithPath: "/Applications"),
            FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications")
        ]

        var found: [MenuBarAppItem] = []
        for dir in dirs {
            guard let contents = try? FileManager.default.contentsOfDirectory(
                at: dir,
                includingPropertiesForKeys: nil,
                options: [.skipsHiddenFiles]
            ) else { continue }

            for url in contents where url.pathExtension == "app" {
                let plistURL = url.appendingPathComponent("Contents/Info.plist")
                guard let dict = NSDictionary(contentsOf: plistURL) else { continue }
                let isUIElement = (dict["LSUIElement"] as? Bool) ?? ((dict["LSUIElement"] as? String) == "1")
                guard isUIElement else { continue }

                let bid = dict["CFBundleIdentifier"] as? String
                if let bid, excludedBundleIDs.contains(bid) { continue }
                let name = (dict["CFBundleDisplayName"] as? String)
                    ?? (dict["CFBundleName"] as? String)
                    ?? url.deletingPathExtension().lastPathComponent
                let id = bid ?? url.path
                let isTuck = (bid == "dev.betterdev.menu-recorder") || (name.uppercased() == "TUCK")

                found.append(
                    MenuBarAppItem(
                        id: id,
                        name: name,
                        bundleIdentifier: bid,
                        bundleURL: url,
                        pid: nil,
                        isRunning: false,
                        isPinned: pinnedIDs.contains(id) || isTuck,
                        isTuck: isTuck
                    )
                )
            }
        }

        installedUtilityApps = found.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    var allKnownMenuBarApps: [MenuBarAppItem] {
        var byID: [String: MenuBarAppItem] = [:]
        for item in installedUtilityApps {
            byID[item.id] = item
        }
        for item in runningApps {
            byID[item.id] = item
        }
        return byID.values.sorted { a, b in
            if a.isTuck != b.isTuck { return a.isTuck }
            if a.isRunning != b.isRunning { return a.isRunning }
            if a.isPinned != b.isPinned { return a.isPinned }
            return a.name.localizedCaseInsensitiveCompare(b.name) == .orderedAscending
        }
    }

    func togglePin(_ item: MenuBarAppItem) {
        if pinnedIDs.contains(item.id) {
            pinnedIDs.remove(item.id)
        } else {
            pinnedIDs.insert(item.id)
        }
        savePinned()
        refreshRunningApps()
        scanInstalledUtilityApps()
    }

    private func savePinned() {
        UserDefaults.standard.set(Array(pinnedIDs), forKey: pinnedKey)
    }

    /// Triggers the app's native menu bar status item via Accessibility when trusted,
    /// otherwise activates or launches the application cleanly.
    func trigger(_ item: MenuBarAppItem) {
        if let pid = item.pid, item.isRunning {
            if AXIsProcessTrusted(), pressMenuBarExtra(for: pid) {
                return
            }
            if let running = NSRunningApplication(processIdentifier: pid) {
                running.activate(options: [.activateAllWindows])
                // Re-open the bundle so accessory apps that listen to reopen events show their popover
                NSWorkspace.shared.openApplication(at: item.bundleURL, configuration: NSWorkspace.OpenConfiguration())
                return
            }
        }

        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        NSWorkspace.shared.openApplication(at: item.bundleURL, configuration: config)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
            self?.refreshRunningApps()
        }
    }

    func quit(_ item: MenuBarAppItem) {
        guard let pid = item.pid, let app = NSRunningApplication(processIdentifier: pid) else { return }
        app.terminate()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
            self?.refreshRunningApps()
        }
    }

    private func pressMenuBarExtra(for pid: pid_t) -> Bool {
        let axApp = AXUIElementCreateApplication(pid)
        var extrasRef: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(axApp, "AXExtrasMenuBar" as CFString, &extrasRef)
        guard status == .success, let extrasRef else { return false }

        let extrasBar = extrasRef as! AXUIElement
        var childrenRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(extrasBar, kAXChildrenAttribute as CFString, &childrenRef) == .success,
              let children = childrenRef as? [AXUIElement],
              let firstItem = children.first else {
            return false
        }

        return AXUIElementPerformAction(firstItem, kAXPressAction as CFString) == .success
    }
}
