import AppKit
import SwiftUI


enum NotchMotion {
    static let morph = Animation.spring(response: 0.38, dampingFraction: 0.91, blendDuration: 0.12)
    static let collapse = Animation.spring(response: 0.38, dampingFraction: 0.88, blendDuration: 0.10)
    static let tabSwitch = Animation.spring(response: 0.29, dampingFraction: 0.93, blendDuration: 0.08)
    static let micro = Animation.spring(response: 0.24, dampingFraction: 0.82)
    static let gentleFade = Animation.easeInOut(duration: 0.22)
}

enum NotchTheme {
    static let accent = Color(red: 0.61, green: 0.91, blue: 0.79)
    static let graphite = Color(red: 0.088, green: 0.095, blue: 0.10)
    static let raised = Color(red: 0.14, green: 0.15, blue: 0.16)
    static let softSurface = Color.white.opacity(0.075)
    static let softSurfaceHover = Color.white.opacity(0.095)
    static let hairline = Color.white.opacity(0.08)
    static let subtleText = Color.white.opacity(0.61)
    static let secondaryText = Color.white.opacity(0.78)

    static let emerald = Color(red: 0.42, green: 0.88, blue: 0.66)
    static let amber = Color(red: 1, green: 0.75, blue: 0.43)
    static let coral = Color(red: 1, green: 0.48, blue: 0.43)
    static let youtubeRed = Color(red: 1.0, green: 0.22, blue: 0.22)
    static let purple = Color(red: 0.75, green: 0.35, blue: 0.95)

    static func usageColor(for usedPercent: Double) -> Color {
        if usedPercent >= 85 { return coral }
        if usedPercent >= 60 { return amber }
        return emerald
    }

    static func formatDuration(_ seconds: Double) -> String {
        guard seconds.isFinite && seconds >= 0 else { return "0:00" }
        let total = Int(seconds)
        let hrs = total / 3600
        let mins = (total % 3600) / 60
        let secs = total % 60
        if hrs > 0 {
            return String(format: "%d:%02d:%02d", hrs, mins, secs)
        }
        return String(format: "%d:%02d", mins, secs)
    }
}

/// Subtle tactile spring press feedback for Apple-native controls
struct NotchPressStyle: ButtonStyle {
    var scale: CGFloat = 0.95

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1.0)
            .opacity(configuration.isPressed ? 0.86 : 1.0)
            .animation(NotchMotion.micro, value: configuration.isPressed)
    }
}

/// Sleek, whisper-thin Apple-style inline slider (icon + refined track that gently thickens on hover)
struct NotchSlimSlider: View {
    @Binding var value: Double
    var range: ClosedRange<Double> = 0...1
    var icon: String
    var accent: Color = .white
    var onIconTap: (() -> Void)? = nil
    var onEditingChanged: (Bool) -> Void = { _ in }

    @State private var isHovering = false
    @State private var isDragging = false

    private var fraction: Double {
        let span = range.upperBound - range.lowerBound
        guard span > 0 else { return 0 }
        return max(0, min(1, (value - range.lowerBound) / span))
    }

    var body: some View {
        HStack(spacing: 8) {
            Group {
                if let onIconTap {
                    Button(action: onIconTap) {
                        Image(systemName: icon)
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(Color.white.opacity(isHovering ? 1 : 0.76))
                            .frame(width: 15, alignment: .center)
                    }
                    .buttonStyle(NotchPressStyle())
                    .accessibilityLabel(icon == "speaker.slash.fill" ? "Unmute" : "Mute")
                } else {
                    Image(systemName: icon)
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(Color.white.opacity(isHovering ? 1 : 0.76))
                        .frame(width: 15, alignment: .center)
                }
            }

            GeometryReader { geo in
                let width = max(1, geo.size.width)
                let trackHeight: CGFloat = (isHovering || isDragging) ? 7 : 5

                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.white.opacity(0.13))
                        .frame(height: trackHeight)

                    Capsule()
                        .fill(accent.opacity(isHovering || isDragging ? 0.95 : 0.76))
                        .frame(width: width * fraction, height: trackHeight)
                }
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { drag in
                            isDragging = true
                            onEditingChanged(true)
                            let pct = max(0, min(1, drag.location.x / width))
                            let newVal = range.lowerBound + pct * (range.upperBound - range.lowerBound)
                            value = newVal
                        }
                        .onEnded { _ in
                            isDragging = false
                            onEditingChanged(false)
                        }
                )
            }
            .frame(height: 22)
            .accessibilityElement()
            .accessibilityLabel(icon == "sun.max.fill" ? "Brightness" : "Volume")
            .accessibilityValue("\(Int(fraction * 100)) percent")
            .accessibilityAdjustableAction { direction in
                let delta = (range.upperBound - range.lowerBound) * 0.05
                switch direction {
                case .increment: value = min(range.upperBound, value + delta)
                case .decrement: value = max(range.lowerBound, value - delta)
                @unknown default: break
                }
            }
        }
        .onHover { hovering in
            withAnimation(NotchMotion.micro) {
                isHovering = hovering
            }
        }
    }
}

/// Crisp artwork thumbnail with graceful source-aware gradient fallback
struct MediaArtworkThumb: View {
    let track: NowPlayingTrack
    var size: CGFloat = 48
    var cornerRadius: CGFloat = 11

    var body: some View {
        ZStack {
            if let art = track.artwork {
                Image(nsImage: art)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: size, height: size)
                    .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                    .transition(.opacity)
            } else {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(fallbackGradient)
                    .frame(width: size, height: size)
                    .overlay(
                        Image(systemName: fallbackSymbol)
                            .font(.system(size: size * 0.35, weight: .semibold))
                            .foregroundStyle(.white.opacity(track.hasContent ? 0.92 : 0.34))
                    )
            }
        }
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(Color.white.opacity(0.12), lineWidth: 0.5)
        )
        .animation(NotchMotion.gentleFade, value: track.artworkIdentifier)
    }

    private var fallbackSymbol: String {
        let src = track.sourceApp.lowercased()
        if src.contains("youtube") { return "play.fill" }
        if src.contains("spotify") { return "waveform" }
        return "music.note"
    }

    private var fallbackGradient: LinearGradient {
        let src = track.sourceApp.lowercased()
        if src.contains("youtube") {
            return LinearGradient(
                colors: [Color(red: 0.95, green: 0.18, blue: 0.20), Color(red: 0.52, green: 0.08, blue: 0.12)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
        if src.contains("spotify") {
            return LinearGradient(
                colors: [Color(red: 0.12, green: 0.78, blue: 0.38), Color(red: 0.06, green: 0.38, blue: 0.20)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
        return LinearGradient(
            colors: [Color.white.opacity(0.10), Color.white.opacity(0.045)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
}

/// Calm, organic 3-bar audio equalizer
struct AudioEqualizerBars: View {
    var isPlaying: Bool
    var color: Color = .white
    var height: CGFloat = 11

    var body: some View {
        TimelineView(.animation(minimumInterval: 0.09, paused: !isPlaying)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            HStack(alignment: .center, spacing: 2.0) {
                ForEach(0..<3, id: \.self) { idx in
                    let phase = t * (3.2 + Double(idx) * 0.85) + Double(idx) * 1.4
                    let factor = isPlaying ? (0.30 + 0.70 * (0.5 + 0.5 * sin(phase))) : 0.24
                    Capsule()
                        .fill(color)
                        .frame(width: 2.0, height: max(3, height * factor))
                }
            }
            .frame(height: height)
        }
    }
}

/// Calm, tasteful breathing dot for running T3 agents & live alerts
struct PulsingDot: View {
    var color: Color
    var size: CGFloat = 6

    @State private var pulse = false

    var body: some View {
        ZStack {
            Circle()
                .fill(color.opacity(0.32))
                .frame(width: size * 2.2, height: size * 2.2)
                .scaleEffect(pulse ? 1.3 : 0.72)
                .opacity(pulse ? 0.04 : 0.6)
            Circle()
                .fill(color)
                .frame(width: size, height: size)
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 1.75).repeatForever(autoreverses: false)) {
                pulse = true
            }
        }
    }
}

struct AppIconView: View {
    let image: NSImage
    var size: CGFloat = 18
    var cornerRadius: CGFloat = 4.5

    var body: some View {
        Image(nsImage: image)
            .resizable()
            .interpolation(.high)
            .aspectRatio(contentMode: .fit)
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }
}

struct HoverIconButton: View {
    let symbol: String
    var size: CGFloat = 13
    var active: Bool = false
    var activeColor: Color = NotchTheme.accent
    var helpText: String = ""
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .medium))
                .foregroundStyle(active ? activeColor : Color.white.opacity(isHovering ? 1 : 0.70))
                .frame(width: 28, height: 28)
                .contentShape(Rectangle())
                .background(
                    Circle()
                        .fill(active ? activeColor.opacity(0.16) : (isHovering ? Color.white.opacity(0.10) : Color.clear))
                )
        }
        .buttonStyle(NotchPressStyle(scale: 0.90))
        .help(helpText)
        .accessibilityLabel(helpText)
        .onHover { h in
            withAnimation(NotchMotion.micro) {
                isHovering = h
            }
        }
    }
}

struct VolumeControl: View {
    let state: NotchState

    var body: some View {
        let media = state.media
        NotchSlimSlider(
            value: Binding(get: { Double(media.isMuted ? 0 : media.volume) },
                           set: { media.setVolume(Float($0)) }),
            icon: media.isMuted || media.volume < 0.02 ? "speaker.slash.fill" : "speaker.wave.2.fill",
            onIconTap: { media.setMuted(!media.isMuted) },
            onEditingChanged: { state.isInteractingWithControl = $0 }
        )
    }
}

struct UsageMeter: View {
    let percent: Double

    var body: some View {
        GeometryReader { geo in
            let count = max(1, Int(geo.size.width / 4))
            let fill = min(1, max(0, percent / 100))
            Color.white.opacity(0.16)
                .overlay(alignment: .leading) {
                    NotchTheme.usageColor(for: percent)
                        .frame(width: geo.size.width * fill)
                        .animation(NotchMotion.tabSwitch, value: fill)
                }
                .mask {
                    HStack(spacing: 1.5) {
                        ForEach(0..<count, id: \.self) { _ in RoundedRectangle(cornerRadius: 1) }
                    }
                }
        }
        .frame(height: 8)
        .accessibilityHidden(true)
    }
}

/// The notch is a nonactivating panel. Track hover even when another app is key.
struct NotchTrackingArea: NSViewRepresentable {
    var moved: (CGPoint?) -> Void

    final class Tracker: NSView {
        var moved: ((CGPoint?) -> Void)?

        override init(frame: NSRect) {
            super.init(frame: frame)
            addTrackingArea(NSTrackingArea(rect: .zero, options: [.activeAlways, .inVisibleRect,
                .mouseEnteredAndExited, .mouseMoved], owner: self, userInfo: nil))
        }

        required init?(coder: NSCoder) { nil }

        override func hitTest(_ point: NSPoint) -> NSView? { nil }
        override func mouseEntered(with event: NSEvent) { mouseMoved(with: event) }
        override func mouseMoved(with event: NSEvent) { moved?(convert(event.locationInWindow, from: nil)) }
        override func mouseExited(with event: NSEvent) { moved?(nil) }
    }

    func makeNSView(context: Context) -> Tracker { Tracker(frame: .zero) }
    func updateNSView(_ tracker: Tracker, context: Context) { tracker.moved = moved }
}
