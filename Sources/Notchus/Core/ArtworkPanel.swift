import AppKit
import Carbon.HIToolbox
import SwiftUI

@MainActor
final class ArtworkPanel: NSPanel {
    private let media: MediaService
    private var onDismiss: (() -> Void)?

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    init(frame: NSRect, media: MediaService, onDismiss: @escaping () -> Void) {
        self.media = media
        self.onDismiss = onDismiss
        super.init(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        isMovable = false
        hasShadow = false
        backgroundColor = .black
        hidesOnDeactivate = false
        acceptsMouseMovedEvents = true
        level = .init(rawValue: NSWindow.Level.statusBar.rawValue + 4)
        collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .ignoresCycle]
        let host = NSHostingView(rootView: ArtworkWallpaper(media: media) { [weak self] in
            self?.dismiss()
        })
        host.sizingOptions = []
        contentView = host
        setFrame(frame, display: false)
    }

    func present() {
        alphaValue = 0
        makeKeyAndOrderFront(nil)
        NSAnimationContext.runAnimationGroup { context in
            context.duration = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0 : 0.28
            animator().alphaValue = 1
        }
    }

    func dismiss() {
        guard let onDismiss else { return }
        self.onDismiss = nil
        media.showsLyrics = false
        ignoresMouseEvents = true
        orderOutAfterFade()
        onDismiss()
    }

    private func orderOutAfterFade() {
        NSAnimationContext.runAnimationGroup { context in
            context.duration = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0 : 0.16
            animator().alphaValue = 0
        } completionHandler: { [self] in
            orderOut(nil)
            contentView = nil
        }
    }

    override func resignKey() {
        super.resignKey()
        dismiss()
    }

    func handleKey(_ event: NSEvent) -> Bool {
        switch Int(event.keyCode) {
        case kVK_Escape:
            dismiss()
        case kVK_ANSI_L where event.modifierFlags.intersection([.command, .control, .option]).isEmpty:
            if !event.isARepeat { media.showsLyrics.toggle() }
        case kVK_Space where event.modifierFlags.intersection([.command, .control, .option]).isEmpty:
            if !event.isARepeat { media.togglePlayPause() }
        default:
            return false
        }
        return true
    }
}
