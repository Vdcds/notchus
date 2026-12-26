import AppKit
import Foundation

@MainActor
@Observable
final class TeleprompterService {
    var scriptText: String {
        didSet { UserDefaults.standard.set(scriptText, forKey: "Notchus.teleprompter.script") }
    }
    var isPlaying: Bool = false
    var isEditing: Bool = false
    var isCompactEyeLine: Bool = false
    var scrollOffset: CGFloat = 0
    var speedPointsPerSecond: Double {
        didSet { UserDefaults.standard.set(speedPointsPerSecond, forKey: "Notchus.teleprompter.speed") }
    }
    var fontSize: Double {
        didSet { UserDefaults.standard.set(fontSize, forKey: "Notchus.teleprompter.fontSize") }
    }

    @ObservationIgnored private var lastTickDate: Date?

    private static let defaultScript = """
    Hey everyone! Welcome back. Today I'm walking you through Notchus — a native macOS command center that lives right inside the MacBook notch.

    Because the teleprompter scrolls directly underneath the camera lens, your eyes stay locked on the viewer the entire time while you record.

    Paste your own script or click Edit to customize this text, adjust the pace with the speed controls, and hit Play whenever you're ready!
    """

    init() {
        let d = UserDefaults.standard
        self.scriptText = d.string(forKey: "Notchus.teleprompter.script") ?? Self.defaultScript
        let savedSpeed = d.double(forKey: "Notchus.teleprompter.speed")
        self.speedPointsPerSecond = savedSpeed > 0 ? savedSpeed : 28.0
        let savedFont = d.double(forKey: "Notchus.teleprompter.fontSize")
        self.fontSize = savedFont > 0 ? savedFont : 16.5
    }

    func togglePlay() {
        if isEditing { isEditing = false }
        isPlaying.toggle()
        lastTickDate = isPlaying ? Date() : nil
    }

    func pause() {
        isPlaying = false
        lastTickDate = nil
    }

    func restart() {
        scrollOffset = 0
        lastTickDate = isPlaying ? Date() : nil
    }

    func nudge(by delta: CGFloat, maxOffset: CGFloat) {
        scrollOffset = max(0, min(maxOffset, scrollOffset + delta))
    }

    func tick(now: Date, maxOffset: CGFloat) {
        guard isPlaying else {
            lastTickDate = nil
            return
        }
        if let prev = lastTickDate {
            let dt = min(0.1, max(0, now.timeIntervalSince(prev)))
            let next = scrollOffset + CGFloat(dt * speedPointsPerSecond)
            if next >= maxOffset && maxOffset > 0 {
                scrollOffset = maxOffset
                isPlaying = false
                lastTickDate = nil
                return
            }
            scrollOffset = next
        }
        lastTickDate = now
    }

    func pasteFromClipboard() {
        if let str = NSPasteboard.general.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines),
           !str.isEmpty {
            scriptText = str
            restart()
            isEditing = false
        }
    }

    var speedLabel: String {
        let mult = speedPointsPerSecond / 28.0
        return String(format: "%.1f×", mult)
    }
}
