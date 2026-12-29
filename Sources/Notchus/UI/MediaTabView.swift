import SwiftUI

struct MediaTabView: View {
    let state: NotchState

    private var track: NowPlayingTrack { state.media.track }
    private var isPlaying: Bool { track.hasClock ? track.isPlaying : (track.isPlaying || state.media.isAudioActiveOnSystem) }
    private var title: String {
        if track.hasContent { return track.title }
        return isPlaying ? "Audio playing" : "Nothing playing"
    }

    private var subtitle: String {
        guard track.hasContent else { return isPlaying ? "System audio" : "Music & YouTube" }
        if !track.artist.isEmpty && !track.album.isEmpty && track.album != track.artist {
            return "\(track.artist) · \(track.album)"
        }
        if !track.artist.isEmpty { return track.artist }
        if !track.sourceApp.isEmpty { return track.sourceApp }
        return track.album.isEmpty ? "Now playing" : track.album
    }

    var body: some View {
        HStack(spacing: 22) {
            artwork

            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(title)
                            .font(.system(size: 20, weight: .semibold))
                            .tracking(-0.4)
                            .lineLimit(2)
                            .help(title)
                            .contentTransition(.opacity)
                        HStack(spacing: 6) {
                            if isPlaying {
                                AudioEqualizerBars(isPlaying: true, color: NotchTheme.accent, height: 11)
                            }
                            Text(subtitle)
                                .font(.system(size: 12.5, weight: .medium))
                                .foregroundStyle(NotchTheme.secondaryText)
                                .lineLimit(1)
                            if state.media.needsMediaAutomationPrompt {
                                Button("Sync title") { state.media.requestRichMediaSync() }
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(NotchTheme.accent)
                                    .buttonStyle(NotchPressStyle())
                                    .fixedSize()
                            }
                        }
                    }
                    Spacer(minLength: 0)
                    if track.hasContent {
                        Button { state.onShowArtwork?(true) } label: {
                            Image(systemName: "quote.bubble")
                                .font(.system(size: 15, weight: .semibold))
                                .frame(width: 34, height: 34)
                                .background(.white.opacity(0.12), in: Circle())
                        }
                        .buttonStyle(NotchPressStyle())
                        .accessibilityLabel("Show lyrics")
                        .help("Show lyrics from LRCLIB")
                    }
                }
                .foregroundStyle(.white)
                Spacer(minLength: 0)
                if track.hasClock {
                    VStack(spacing: 0) {
                        scrubBar
                        HStack {
                            Text(NotchTheme.formatDuration(state.media.liveElapsedTime))
                            Spacer()
                            Text("−" + NotchTheme.formatDuration(track.duration - state.media.liveElapsedTime))
                        }
                        .font(.system(size: 11).monospacedDigit())
                        .foregroundStyle(NotchTheme.secondaryText)
                    }
                }
                HStack(spacing: 8) {
                    transport("backward.fill", "Previous", action: state.media.previousTrack)
                    transport(isPlaying ? "pause.fill" : "play.fill", isPlaying ? "Pause" : "Play",
                              primary: true, action: state.media.togglePlayPause)
                    transport("forward.fill", "Next", action: state.media.nextTrack)
                    Spacer(minLength: 0)
                    VolumeControl(state: state)
                        .frame(maxWidth: 148)
                        .help("Volume \(Int((state.media.isMuted ? 0 : state.media.volume) * 100))%")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(22)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            ZStack {
                NotchTheme.graphite
                if let art = track.artwork {
                    CoverAmbience(cover: art).id(ObjectIdentifier(art))
                        .opacity(0.75)
                }
                LinearGradient(colors: [.clear, .black.opacity(0.68)], startPoint: .leading, endPoint: .trailing)
            }
            .allowsHitTesting(false)
        }
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(.white.opacity(0.10), lineWidth: 0.6)
                .allowsHitTesting(false)
        }
    }

    @ViewBuilder private var artwork: some View {
        if track.artwork != nil {
            Button { state.onShowArtwork?(false) } label: {
                cover.overlay(alignment: .bottomTrailing) {
                    Image(systemName: "arrow.up.left.and.arrow.down.right")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 26, height: 26)
                        .background(.black.opacity(0.5), in: Circle())
                        .padding(10)
                }
                .contentShape(Rectangle())
                .shadow(color: .black.opacity(0.28), radius: 12, y: 7)
            }
            .buttonStyle(NotchPressStyle(scale: 0.98))
            .accessibilityLabel("Show full-screen artwork")
            .help("Show full-screen artwork")
        } else {
            cover
        }
    }

    @ViewBuilder private var cover: some View {
        if let art = track.artwork, track.sourceApp == "YouTube" {
            Image(nsImage: art).resizable().scaledToFill()
                .frame(width: 218, height: 124)
                .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
        } else {
            MediaArtworkThumb(track: track, size: 164, cornerRadius: 15)
                .scaleEffect(isPlaying ? 1 : 0.94)
                .animation(NotchMotion.morph, value: isPlaying)
        }
    }

    private func transport(_ symbol: String, _ label: String, primary: Bool = false,
                           action: @escaping () -> Void) -> some View {
        let diameter: CGFloat = 39
        return Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(primary ? .black : .white)
                .frame(width: diameter, height: diameter)
                .background(primary ? Color.white : .clear, in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(NotchPressStyle(scale: 0.89))
        .help(label)
        .accessibilityLabel(label)
    }

    private var scrubBar: some View {
        GeometryReader { geo in
            let dur = max(1, state.media.track.duration)
            let pct = max(0, min(1, state.media.liveElapsedTime / dur))
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.14)).frame(height: 4)
                Capsule().fill(Color.white.opacity(0.92)).frame(width: max(5, geo.size.width * pct), height: 4)
            }
            .frame(height: 14)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { drag in
                        state.isInteractingWithControl = true
                        state.media.isScrubbing = true
                        let frac = max(0, min(1, drag.location.x / max(1, geo.size.width)))
                        state.media.liveElapsedTime = frac * state.media.track.duration
                    }
                    .onEnded { drag in
                        defer {
                            state.media.isScrubbing = false
                            state.isInteractingWithControl = false
                        }
                        let frac = max(0, min(1, drag.location.x / max(1, geo.size.width)))
                        state.media.seek(to: frac * state.media.track.duration)
                    }
            )
        }
        .frame(height: 14)
    }
}
