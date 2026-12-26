import AppKit
import SwiftUI

enum NotchTheme {
    static let softSurface = Color.white.opacity(0.055)
    static let softSurfaceHover = Color.white.opacity(0.10)
    static let hairline = Color.white.opacity(0.085)
    static let subtleText = Color.white.opacity(0.48)
    static let secondaryText = Color.white.opacity(0.72)

    static let emerald = Color(red: 0.19, green: 0.82, blue: 0.35)
    static let amber = Color(red: 1.0, green: 0.62, blue: 0.04)
    static let coral = Color(red: 1.0, green: 0.27, blue: 0.23)
    static let appleBlue = Color(red: 0.04, green: 0.52, blue: 1.0)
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

/// Whisper-quiet borderless surface for secondary tabs
struct NotchSoftSurface<Content: View>: View {
    var padding: CGFloat = 10
    var cornerRadius: CGFloat = 12
    @ViewBuilder var content: () -> Content

    var body: some View {
        content()
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(NotchTheme.softSurface)
            )
    }
}

/// Sleek, whisper-thin Apple-style inline slider (icon + refined 5pt track that gently thickens on hover)
struct NotchSlimSlider: View {
    @Binding var value: Double
    var range: ClosedRange<Double> = 0...1
    var icon: String
    var accent: Color = .white
    var onIconTap: (() -> Void)? = nil
    var onEditingChanged: (Bool) -> Void = { _ in }
    var onChange: (Double) -> Void

    @State private var isHovering = false
    @State private var isDragging = false

    private var fraction: Double {
        let span = range.upperBound - range.lowerBound
        guard span > 0 else { return 0 }
        return max(0, min(1, (value - range.lowerBound) / span))
    }

    var body: some View {
        HStack(spacing: 7) {
            Group {
                if let onIconTap {
                    Button(action: onIconTap) {
                        Image(systemName: icon)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(Color.white.opacity(isHovering ? 0.92 : 0.62))
                            .frame(width: 15, alignment: .center)
                    }
                    .buttonStyle(.plain)
                } else {
                    Image(systemName: icon)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Color.white.opacity(isHovering ? 0.92 : 0.62))
                        .frame(width: 15, alignment: .center)
                }
            }

            GeometryReader { geo in
                let width = max(1, geo.size.width)
                let trackHeight: CGFloat = (isHovering || isDragging) ? 6.5 : 4.5

                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.white.opacity(0.14))
                        .frame(height: trackHeight)

                    Capsule()
                        .fill(accent.opacity(isHovering || isDragging ? 0.96 : 0.78))
                        .frame(width: max(trackHeight, width * fraction), height: trackHeight)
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
                            onChange(newVal)
                        }
                        .onEnded { _ in
                            isDragging = false
                            onEditingChanged(false)
                        }
                )
            }
            .frame(height: 18)
        }
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.14)) {
                isHovering = hovering
            }
        }
    }
}

/// Crisp artwork thumbnail with graceful source-aware gradient fallback
struct MediaArtworkThumb: View {
    let track: NowPlayingTrack
    var size: CGFloat = 44
    var cornerRadius: CGFloat = 10

    var body: some View {
        ZStack {
            if let art = track.artwork {
                Image(nsImage: art)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: size, height: size)
                    .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            } else {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(fallbackGradient)
                    .frame(width: size, height: size)
                    .overlay(
                        Image(systemName: fallbackSymbol)
                            .font(.system(size: size * 0.36, weight: .semibold))
                            .foregroundStyle(.white.opacity(track.hasContent ? 0.92 : 0.36))
                    )
            }
        }
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(Color.white.opacity(0.12), lineWidth: 0.5)
        )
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
                colors: [Color(red: 0.95, green: 0.18, blue: 0.20), Color(red: 0.55, green: 0.08, blue: 0.12)],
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
            colors: [Color.white.opacity(0.11), Color.white.opacity(0.05)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
}

/// Subtle animated 3-bar audio equalizer for live playing state
struct AudioEqualizerBars: View {
    var isPlaying: Bool
    var color: Color = .white
    var height: CGFloat = 11

    var body: some View {
        TimelineView(.animation(minimumInterval: 0.12, paused: !isPlaying)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            HStack(alignment: .center, spacing: 1.8) {
                ForEach(0..<3, id: \.self) { idx in
                    let phase = t * (4.2 + Double(idx) * 1.1) + Double(idx) * 1.3
                    let factor = isPlaying ? (0.32 + 0.68 * abs(sin(phase))) : 0.25
                    Capsule()
                        .fill(color)
                        .frame(width: 2.0, height: max(3, height * factor))
                }
            }
            .frame(height: height)
        }
    }
}

/// Pulsing live activity dot for running T3 agents
struct PulsingDot: View {
    var color: Color
    var size: CGFloat = 6

    @State private var pulse = false

    var body: some View {
        ZStack {
            Circle()
                .fill(color.opacity(0.35))
                .frame(width: size * 2.1, height: size * 2.1)
                .scaleEffect(pulse ? 1.25 : 0.7)
                .opacity(pulse ? 0.05 : 0.65)
            Circle()
                .fill(color)
                .frame(width: size, height: size)
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 1.25).repeatForever(autoreverses: false)) {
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
    var size: CGFloat = 11
    var active: Bool = false
    var activeColor: Color = NotchTheme.appleBlue
    var helpText: String = ""
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .semibold))
                .foregroundStyle(active ? activeColor : Color.white.opacity(isHovering ? 0.95 : 0.56))
                .frame(width: 24, height: 22)
                .background(
                    Circle()
                        .fill(active ? activeColor.opacity(0.16) : (isHovering ? Color.white.opacity(0.10) : Color.clear))
                )
        }
        .buttonStyle(.plain)
        .help(helpText)
        .onHover { isHovering = $0 }
    }
}

/// Clean floating icon dock button with subtle scale-on-hover (no heavy box!)
struct FloatingAppDockButton: View {
    let item: MenuBarAppItem
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            AppIconView(image: item.icon, size: 19, cornerRadius: 5)
                .padding(3)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(isHovering ? Color.white.opacity(0.13) : Color.clear)
                )
                .scaleEffect(isHovering ? 1.08 : 1.0)
        }
        .buttonStyle(.plain)
        .help(item.name)
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.14)) {
                isHovering = hovering
            }
        }
    }
}
