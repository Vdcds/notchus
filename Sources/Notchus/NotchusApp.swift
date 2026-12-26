import AppKit
import SwiftUI

@main
@MainActor
final class NotchusAppDelegate: NSObject, NSApplicationDelegate {
    private var state: NotchState!
    private var windowController: NotchWindowController!

    static func main() {
        let app = NSApplication.shared
        let delegate = NotchusAppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Prevent duplicate instances
        if let bundleId = Bundle.main.bundleIdentifier {
            let existing = NSRunningApplication.runningApplications(withBundleIdentifier: bundleId)
            if existing.count > 1 {
                NSApp.terminate(nil)
                return
            }
        }

        state = NotchState()
        windowController = NotchWindowController(state: state)
        windowController.show()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        state.expand()
        return true
    }
}
