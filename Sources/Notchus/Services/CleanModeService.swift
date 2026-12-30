import AppKit
import ApplicationServices
import Carbon.HIToolbox
import Foundation
import SwiftUI

enum CleanModeTarget: String, CaseIterable, Identifiable, Sendable {
    case display
    case keyboard
    case wholeMac

    var id: String { rawValue }

    var title: String {
        switch self {
        case .display: return "Display"
        case .keyboard: return "Keyboard"
        case .wholeMac: return "Whole Mac"
        }
    }

    var shortCaption: String {
        switch self {
        case .display: return "Black screen · spot stains"
        case .keyboard: return "Lock keys · keep viewing"
        case .wholeMac: return "Black screen + full lock"
        }
    }

    var symbol: String {
        switch self {
        case .display: return "display"
        case .keyboard: return "keyboard.fill"
        case .wholeMac: return "laptopcomputer"
        }
    }

    var blacksOutDisplay: Bool {
        self == .display || self == .wholeMac
    }

    var blocksKeyboard: Bool {
        self == .keyboard || self == .wholeMac
    }

    var blocksTrackpadClicks: Bool {
        self == .wholeMac
    }
}

@MainActor
@Observable
final class CleanModeService {
    var selectedTarget: CleanModeTarget = .wholeMac
    var durationSeconds: Int = 60

    private(set) var isActive: Bool = false
    private(set) var activeTarget: CleanModeTarget? = nil
    private(set) var remainingSeconds: Int = 0
    private(set) var totalSeconds: Int = 60
    private(set) var blockedEventsCount: Int = 0
    private(set) var isEventTapActive: Bool = false
    private(set) var accessibilityGranted: Bool = AXIsProcessTrusted()
    var unlockHoldProgress: Double = 0
    var hudVisible: Bool = true
    var isHoldingEsc: Bool = false

    @ObservationIgnored var onStateChanged: ((_ isActive: Bool, _ target: CleanModeTarget?) -> Void)?
    @ObservationIgnored var onCompleted: ((_ target: CleanModeTarget) -> Void)?

    /// Screen-space rect of the Unlock button while blackout is active, so Whole Mac mode
    /// allows deliberate click-and-hold on Unlock while swallowing clicks everywhere else.
    @ObservationIgnored var unlockButtonScreenRect: CGRect = .zero

    @ObservationIgnored private var countdownTask: Task<Void, Never>?
    @ObservationIgnored private var hudFadeTask: Task<Void, Never>?
    @ObservationIgnored private var escHoldTask: Task<Void, Never>?
    @ObservationIgnored private var unlockHoldTask: Task<Void, Never>?
    @ObservationIgnored private var eventTap: CFMachPort?
    @ObservationIgnored private var eventTapSource: CFRunLoopSource?
    @ObservationIgnored private var terminationObserver: NSObjectProtocol?
    @ObservationIgnored private var escHoldStartedAt: Date?

    static let presets: [(label: String, seconds: Int)] = [
        ("30s", 30),
        ("1m", 60),
        ("2m", 120),
        ("3m", 180),
        ("5m", 300)
    ]

    static let escHoldUnlockDuration: TimeInterval = 1.5
    static let buttonHoldUnlockDuration: TimeInterval = 1.0

    init() {
        terminationObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.stop(playSound: false)
            }
        }
    }

    deinit {
        if let obs = terminationObserver {
            NotificationCenter.default.removeObserver(obs)
        }
        if let src = eventTapSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), src, .commonModes)
        }
        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: false)
            CFMachPortInvalidate(tap)
        }
    }

    var progress: Double {
        guard totalSeconds > 0 else { return 0 }
        return max(0, min(1, Double(remainingSeconds) / Double(totalSeconds)))
    }

    var formattedRemaining: String {
        Self.formatClock(remainingSeconds)
    }

    var formattedSelectedDuration: String {
        Self.formatClock(durationSeconds)
    }

    static func formatClock(_ seconds: Int) -> String {
        let clamped = max(0, seconds)
        let mins = clamped / 60
        let secs = clamped % 60
        return String(format: "%d:%02d", mins, secs)
    }

    func refreshAccessibilityStatus() {
        accessibilityGranted = AXIsProcessTrusted()
    }

    func requestAccessibilityPermission() {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        let options = [key: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
        // Re-check after a short delay as the user toggles the switch
        Task { @MainActor [weak self] in
            for _ in 0..<12 {
                try? await Task.sleep(for: .seconds(1))
                guard let self else { return }
                self.refreshAccessibilityStatus()
                if self.accessibilityGranted { break }
            }
        }
    }

    func adjustDuration(by delta: Int) {
        durationSeconds = max(15, min(15 * 60, durationSeconds + delta))
    }

    func extendActiveTimer(by seconds: Int = 30) {
        guard isActive else { return }
        remainingSeconds += seconds
        totalSeconds += seconds
        wakeHUD()
    }

    // MARK: - Start / Stop

    func start(target: CleanModeTarget? = nil, seconds: Int? = nil) {
        let chosenTarget = target ?? selectedTarget
        let chosenSeconds = max(10, seconds ?? durationSeconds)
        selectedTarget = chosenTarget
        durationSeconds = chosenSeconds

        stop(playSound: false, notify: false)

        refreshAccessibilityStatus()
        activeTarget = chosenTarget
        totalSeconds = chosenSeconds
        remainingSeconds = chosenSeconds
        blockedEventsCount = 0
        unlockHoldProgress = 0
        isHoldingEsc = false
        escHoldStartedAt = nil
        isActive = true
        hudVisible = true

        if chosenTarget.blocksKeyboard || chosenTarget.blocksTrackpadClicks {
            installEventTap(for: chosenTarget)
        }

        if let sound = NSSound(named: "Tink") {
            sound.volume = 0.35
            sound.play()
        }

        startCountdown()
        if chosenTarget.blacksOutDisplay {
            scheduleHUDFade()
        }
        onStateChanged?(true, chosenTarget)
    }

    func stop(playSound: Bool = true, notify: Bool = true) {
        let finishedTarget = activeTarget
        let wasActive = isActive

        countdownTask?.cancel()
        countdownTask = nil
        hudFadeTask?.cancel()
        hudFadeTask = nil
        escHoldTask?.cancel()
        escHoldTask = nil
        unlockHoldTask?.cancel()
        unlockHoldTask = nil

        removeEventTap()

        isActive = false
        activeTarget = nil
        remainingSeconds = 0
        unlockHoldProgress = 0
        isHoldingEsc = false
        escHoldStartedAt = nil
        unlockButtonScreenRect = .zero

        if wasActive && playSound, let sound = NSSound(named: "Glass") {
            sound.volume = 0.42
            sound.play()
        }

        if notify && wasActive {
            onStateChanged?(false, finishedTarget)
        }
    }

    // MARK: - HUD Wake & Button Hold-to-Unlock

    func wakeHUD() {
        guard isActive else { return }
        if !hudVisible {
            withAnimation(.easeInOut(duration: 0.22)) {
                hudVisible = true
            }
        }
        if activeTarget?.blacksOutDisplay == true {
            scheduleHUDFade()
        }
    }

    private func scheduleHUDFade() {
        hudFadeTask?.cancel()
        hudFadeTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(2.6))
            guard !Task.isCancelled, let self, self.isActive else { return }
            if self.unlockHoldProgress > 0 || self.isHoldingEsc {
                self.scheduleHUDFade()
                return
            }
            withAnimation(.easeInOut(duration: 0.45)) {
                self.hudVisible = false
            }
        }
    }

    func beginButtonUnlockHold() {
        guard isActive else { return }
        wakeHUD()
        unlockHoldTask?.cancel()
        let start = Date()
        unlockHoldTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                guard let self, self.isActive else { return }
                let elapsed = Date().timeIntervalSince(start)
                let p = min(1.0, elapsed / Self.buttonHoldUnlockDuration)
                self.unlockHoldProgress = p
                if p >= 1.0 {
                    self.stop(playSound: true)
                    return
                }
                try? await Task.sleep(for: .milliseconds(25))
            }
        }
    }

    func cancelButtonUnlockHold() {
        unlockHoldTask?.cancel()
        unlockHoldTask = nil
        if !isHoldingEsc {
            withAnimation(.spring(response: 0.24, dampingFraction: 0.82)) {
                unlockHoldProgress = 0
            }
        }
    }

    // MARK: - Escape Hold Tracking (works from CGEventTap AND local blackout NSEvent)

    func handleEscKeyDown(isRepeat: Bool) {
        guard isActive else { return }
        wakeHUD()
        if escHoldStartedAt == nil {
            escHoldStartedAt = Date()
            isHoldingEsc = true
            escHoldTask?.cancel()
            escHoldTask = Task { @MainActor [weak self] in
                while !Task.isCancelled {
                    guard let self, self.isActive, let start = self.escHoldStartedAt else { return }
                    let elapsed = Date().timeIntervalSince(start)
                    let p = min(1.0, elapsed / Self.escHoldUnlockDuration)
                    self.unlockHoldProgress = p
                    if p >= 1.0 {
                        self.stop(playSound: true)
                        return
                    }
                    try? await Task.sleep(for: .milliseconds(25))
                }
            }
        } else if !isRepeat {
            // Reset if somehow missed keyUp
            escHoldStartedAt = Date()
        }
    }

    func handleEscKeyUp() {
        escHoldStartedAt = nil
        isHoldingEsc = false
        escHoldTask?.cancel()
        escHoldTask = nil
        withAnimation(.spring(response: 0.24, dampingFraction: 0.82)) {
            unlockHoldProgress = 0
        }
    }

    func noteBlockedInput() {
        blockedEventsCount += 1
    }

    // MARK: - Countdown

    private func startCountdown() {
        countdownTask?.cancel()
        countdownTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled, let self, self.isActive else { return }
                if self.remainingSeconds <= 1 {
                    let target = self.activeTarget
                    self.stop(playSound: true)
                    if let target {
                        self.onCompleted?(target)
                    }
                    return
                }
                self.remainingSeconds -= 1
            }
        }
    }

    // MARK: - Global CGEventTap (Blocks Keyboard, Media Keys, & Stray Trackpad Clicks)

    private func installEventTap(for target: CleanModeTarget) {
        removeEventTap()

        var mask: CGEventMask = 0
        if target.blocksKeyboard {
            mask |= (1 << CGEventType.keyDown.rawValue)
            mask |= (1 << CGEventType.keyUp.rawValue)
            mask |= (1 << CGEventType.flagsChanged.rawValue)
            // System-defined media/brightness/volume keys (NX_SYSDEFINED = 14)
            mask |= (1 << 14)
        }
        if target.blocksTrackpadClicks {
            mask |= (1 << CGEventType.leftMouseDown.rawValue)
            mask |= (1 << CGEventType.leftMouseUp.rawValue)
            mask |= (1 << CGEventType.rightMouseDown.rawValue)
            mask |= (1 << CGEventType.rightMouseUp.rawValue)
            mask |= (1 << CGEventType.otherMouseDown.rawValue)
            mask |= (1 << CGEventType.otherMouseUp.rawValue)
            mask |= (1 << CGEventType.scrollWheel.rawValue)
        }

        let userInfo = Unmanaged.passUnretained(self).toOpaque()
        let callback: CGEventTapCallBack = { _, type, event, refcon in
            guard let refcon else { return Unmanaged.passUnretained(event) }
            let service = Unmanaged<CleanModeService>.fromOpaque(refcon).takeUnretainedValue()
            return service.processTappedEvent(type: type, event: event)
        }

        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: callback,
            userInfo: userInfo
        ) else {
            isEventTapActive = false
            return
        }

        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        eventTap = tap
        eventTapSource = source
        isEventTapActive = true
    }

    private func removeEventTap() {
        if let src = eventTapSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), src, .commonModes)
            eventTapSource = nil
        }
        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: false)
            CFMachPortInvalidate(tap)
            eventTap = nil
        }
        isEventTapActive = false
    }

    /// Runs on the main run loop where the tap source is scheduled.
    private nonisolated func processTappedEvent(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        return MainActor.assumeIsolated {
            if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                if let tap = self.eventTap, self.isActive {
                    CGEvent.tapEnable(tap: tap, enable: true)
                }
                return Unmanaged.passUnretained(event)
            }

            guard self.isActive, let target = self.activeTarget else {
                return Unmanaged.passUnretained(event)
            }

            switch type {
            case .keyDown:
                let keyCode = Int(event.getIntegerValueField(.keyboardEventKeycode))
                let isRepeat = event.getIntegerValueField(.keyboardEventAutorepeat) != 0
                if keyCode == kVK_Escape {
                    self.handleEscKeyDown(isRepeat: isRepeat)
                    return nil
                }
                if !isRepeat {
                    self.noteBlockedInput()
                }
                return nil

            case .keyUp:
                let keyCode = Int(event.getIntegerValueField(.keyboardEventKeycode))
                if keyCode == kVK_Escape {
                    self.handleEscKeyUp()
                }
                return nil

            case .flagsChanged:
                return nil

            case .leftMouseDown, .leftMouseUp:
                guard target.blocksTrackpadClicks else {
                    return Unmanaged.passUnretained(event)
                }
                // Allow clicking/holding ONLY inside the Unlock button rect (AppKit coordinates).
                let loc = NSEvent.mouseLocation
                if !self.unlockButtonScreenRect.isEmpty && self.unlockButtonScreenRect.insetBy(dx: -8, dy: -8).contains(loc) {
                    return Unmanaged.passUnretained(event)
                }
                if type == .leftMouseDown {
                    self.noteBlockedInput()
                    self.wakeHUD()
                }
                return nil

            case .rightMouseDown, .rightMouseUp, .otherMouseDown, .otherMouseUp, .scrollWheel:
                guard target.blocksTrackpadClicks else {
                    return Unmanaged.passUnretained(event)
                }
                if type != .scrollWheel {
                    self.noteBlockedInput()
                }
                return nil

            default:
                // System-defined media/brightness keys (rawValue 14)
                if type.rawValue == 14 && target.blocksKeyboard {
                    self.noteBlockedInput()
                    return nil
                }
                return Unmanaged.passUnretained(event)
            }
        }
    }
}
