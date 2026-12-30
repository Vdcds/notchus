import AppKit
import Carbon.HIToolbox
import SwiftUI

@MainActor
final class CleanBlackoutPanel: NSPanel {
    private weak var service: CleanModeService?

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    init(screen: NSScreen, service: CleanModeService, showsHUD: Bool) {
        self.service = service
        super.init(
            contentRect: screen.frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        isReleasedWhenClosed = false
        isMovable = false
        hasShadow = false
        isOpaque = true
        backgroundColor = .black
        hidesOnDeactivate = false
        acceptsMouseMovedEvents = true
        level = NSWindow.Level(rawValue: NSWindow.Level.screenSaver.rawValue)
        collectionBehavior = [
            .canJoinAllSpaces,
            .fullScreenAuxiliary,
            .stationary,
            .ignoresCycle
        ]

        if showsHUD {
            let host = NSHostingView(rootView: CleanBlackoutOverlayView(service: service))
            host.sizingOptions = []
            contentView = host
        } else {
            let plain = NSView(frame: NSRect(origin: .zero, size: screen.frame.size))
            plain.wantsLayer = true
            plain.layer?.backgroundColor = NSColor.black.cgColor
            contentView = plain
        }
        setFrame(screen.frame, display: false)
    }

    override func mouseMoved(with event: NSEvent) {
        service?.wakeHUD()
    }

    override func mouseDown(with event: NSEvent) {
        service?.wakeHUD()
        if service?.activeTarget?.blocksTrackpadClicks == true {
            service?.noteBlockedInput()
        }
    }

    override func keyDown(with event: NSEvent) {
        guard let service else { return }
        if Int(event.keyCode) == kVK_Escape {
            service.handleEscKeyDown(isRepeat: event.isARepeat)
        } else if !event.isARepeat {
            service.noteBlockedInput()
            service.wakeHUD()
        }
    }

    override func keyUp(with event: NSEvent) {
        if Int(event.keyCode) == kVK_Escape {
            service?.handleEscKeyUp()
        }
    }

    override func flagsChanged(with event: NSEvent) {
        // Swallow modifier keys while cleaning
    }
}

@MainActor
final class CleanBlackoutController {
    private var panels: [CleanBlackoutPanel] = []

    var isPresented: Bool { !panels.isEmpty }

    func present(service: CleanModeService) {
        dismiss()
        let screens = NSScreen.screens
        guard !screens.isEmpty else { return }
        let primary = screens.first(where: { $0.safeAreaInsets.top > 0 }) ?? NSScreen.main ?? screens[0]

        for screen in screens {
            let isPrimary = screen == primary
            let panel = CleanBlackoutPanel(screen: screen, service: service, showsHUD: isPrimary)
            panel.alphaValue = 0
            if isPrimary {
                NSApp.activate(ignoringOtherApps: true)
                panel.makeKeyAndOrderFront(nil)
            } else {
                panel.orderFrontRegardless()
            }
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0 : 0.25
                panel.animator().alphaValue = 1
            }
            panels.append(panel)
        }
    }

    func dismiss() {
        guard !panels.isEmpty else { return }
        let toClose = panels
        panels = []
        for panel in toClose {
            panel.ignoresMouseEvents = true
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0 : 0.16
                panel.animator().alphaValue = 0
            } completionHandler: {
                Task { @MainActor in
                    panel.orderOut(nil)
                    panel.contentView = nil
                }
            }
        }
    }
}

private struct CleanBlackoutOverlayView: View {
    @Bindable var service: CleanModeService

    var body: some View {
        ZStack {
            // Pure pitch black so dust, fingerprints, and streaks jump out clearly
            Color.black
                .ignoresSafeArea()

            VStack {
                Spacer()

                VStack(spacing: 12) {
                    if service.isHoldingEsc {
                        HStack(spacing: 8) {
                            ProgressView(value: service.unlockHoldProgress)
                                .progressViewStyle(.linear)
                                .tint(NotchTheme.accent)
                                .frame(width: 96)
                            Text("Keep holding Esc to unlock…")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(NotchTheme.accent)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(Color.white.opacity(0.08), in: Capsule())
                        .transition(.opacity)
                    }

                    HStack(spacing: 14) {
                        HStack(spacing: 8) {
                            Image(systemName: service.activeTarget?.symbol ?? "sparkles")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(NotchTheme.accent)

                            VStack(alignment: .leading, spacing: 1) {
                                Text("\(service.activeTarget?.title ?? "Display") Clean")
                                    .font(.system(size: 12.5, weight: .semibold))
                                    .foregroundStyle(.white.opacity(0.92))
                                Text(subtitleText)
                                    .font(.system(size: 10.5, weight: .medium))
                                    .foregroundStyle(.white.opacity(0.5))
                            }
                        }

                        Rectangle()
                            .fill(Color.white.opacity(0.12))
                            .frame(width: 1, height: 26)

                        Text(service.formattedRemaining)
                            .font(.system(size: 22, weight: .semibold, design: .rounded).monospacedDigit())
                            .foregroundStyle(.white)
                            .contentTransition(.numericText(countsDown: true))
                            .frame(minWidth: 58)

                        if service.activeTarget == .display {
                            Button {
                                service.extendActiveTimer(by: 30)
                            } label: {
                                Text("+30s")
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .foregroundStyle(.white.opacity(0.85))
                                    .padding(.horizontal, 10)
                                    .frame(height: 30)
                                    .background(Color.white.opacity(0.10), in: Capsule())
                            }
                            .buttonStyle(NotchPressStyle())
                        }

                        HoldToUnlockButton(
                            progress: service.unlockHoldProgress,
                            onPressChanged: { pressing in
                                if pressing {
                                    service.beginButtonUnlockHold()
                                } else {
                                    service.cancelButtonUnlockHold()
                                }
                            }
                        )
                        .background(
                            ScreenRectReporter { rect in
                                service.unlockButtonScreenRect = rect
                            }
                        )
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 12)
                    .background(
                        Capsule()
                            .fill(Color(red: 0.08, green: 0.085, blue: 0.09).opacity(0.94))
                    )
                    .overlay(
                        Capsule()
                            .strokeBorder(Color.white.opacity(0.14), lineWidth: 0.8)
                    )

                    Text("Screen fades to pure black automatically · Hold Esc (1.5s) or Hold Unlock to exit early")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white.opacity(0.36))
                }
                .padding(.bottom, 42)
                .opacity(service.hudVisible || service.unlockHoldProgress > 0 ? 1 : 0)
                .animation(.easeInOut(duration: 0.35), value: service.hudVisible)
            }
        }
    }

    private var subtitleText: String {
        if service.activeTarget == .wholeMac {
            if service.blockedEventsCount > 0 {
                return "\(service.blockedEventsCount) inputs blocked"
            }
            return service.isEventTapActive ? "Keys & trackpad locked" : "Screen locked"
        }
        return "Pure black · smudges visible"
    }
}

struct HoldToUnlockButton: View {
    let progress: Double
    var compact: Bool = false
    let onPressChanged: (Bool) -> Void

    @State private var isPressing = false

    var body: some View {
        ZStack(alignment: .leading) {
            Capsule()
                .fill(Color.white.opacity(0.12))

            GeometryReader { geo in
                Capsule()
                    .fill(NotchTheme.accent)
                    .frame(width: geo.size.width * max(0, min(1, progress)))
            }

            HStack(spacing: 5) {
                Image(systemName: progress > 0.05 ? "lock.open.fill" : "lock.fill")
                    .font(.system(size: compact ? 10 : 11, weight: .semibold))
                Text(progress > 0.05 ? "Unlocking…" : "Hold to Unlock")
                    .font(.system(size: compact ? 11 : 12, weight: .semibold))
            }
            .foregroundStyle(progress > 0.5 ? .black : .white)
            .padding(.horizontal, compact ? 10 : 13)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: compact ? 112 : 128, height: compact ? 26 : 32)
        .clipShape(Capsule())
        .overlay(
            Capsule()
                .strokeBorder(progress > 0.05 ? NotchTheme.accent : Color.white.opacity(0.18), lineWidth: 0.8)
        )
        .contentShape(Capsule())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    if !isPressing {
                        isPressing = true
                        onPressChanged(true)
                    }
                }
                .onEnded { _ in
                    isPressing = false
                    onPressChanged(false)
                }
        )
    }
}

/// Reports a SwiftUI view's live AppKit screen-space rect so Whole Mac mode can allow
/// deliberate clicks inside the Unlock button while swallowing clicks everywhere else.
private struct ScreenRectReporter: NSViewRepresentable {
    let onChange: (CGRect) -> Void

    final class ProbeView: NSView {
        var onChange: ((CGRect) -> Void)?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            report()
        }

        override func layout() {
            super.layout()
            report()
        }

        func report() {
            guard let window else { return }
            let rectInWindow = convert(bounds, to: nil)
            let screenRect = window.convertToScreen(rectInWindow)
            DispatchQueue.main.async { [weak self] in
                self?.onChange?(screenRect)
            }
        }
    }

    func makeNSView(context: Context) -> ProbeView {
        let v = ProbeView()
        v.onChange = onChange
        return v
    }

    func updateNSView(_ nsView: ProbeView, context: Context) {
        nsView.onChange = onChange
        nsView.report()
    }
}
