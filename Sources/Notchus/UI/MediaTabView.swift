import SwiftUI

struct MediaTabView: View {
    @Bindable var state: NotchState
    @State private var hoverPrev = false
    @State private var hoverPlay = false
    @State private var hoverNext = false

    private var isPlayingNow: Bool {
        state.media.track.isPlaying || state.media.isAudioActiveOnSystem
    }

    var body: some View {
        ZStack {
            // Subtle ambient artwork glow washing the left side of the notch
            if let art = state.media.track.artwork {
                HStack {
                    Image(nsImage: art)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: 190, height: 160)
                        .blur(radius: 42)
                        .opacity(0.28)
                    Spacer()
                }
                .allowsHitTesting(false)
            }

            HStack(spacing: 18) {
                // LEFT: Tactile Album / Video Artwork with Apple Music play/pause scale breath
                ZStack {
                    if let art = state.media.track.artwork {
                        Image(nsImage: art)
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                            .frame(width: 112, height: 112)
                            .blur(radius: 20)
                            .opacity(isPlayingNow ? 0.50 : 0.20)
                    }

                    MediaArtworkThumb(track: state.media.track, size: 112, cornerRadius: 16)
                        .shadow(color: .black.opacity(0.45), radius: 12, x: 0, y: 6)
                        .scaleEffect(isPlayingNow ? 1.0 : 0.92)
                        .animation(.spring(response: 0.38, dampingFraction: 0.72), value: isPlayingNow)
                }
                .frame(width: 118, height: 118)

                // RIGHT: Typography, Scrubber, Transport Deck, Volume Rail
                VStack(alignment: .leading, spacing: 0) {
                    // Top metadata row
                    HStack(alignment: .top, spacing: 8) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(displayTitle)
                                .font(.system(size: 14.5, weight: .semibold))
                                .foregroundStyle(.white)
                                .lineLimit(1)

                            HStack(spacing: 6) {
                                if !sourceBadgeLabel.isEmpty {
                                    HStack(spacing: 4) {
                                        Circle()
                                            .fill(sourceBadgeColor)
                                            .frame(width: 5, height: 5)
                                        Text(sourceBadgeLabel)
                                            .font(.system(size: 9.5, weight: .semibold))
                                            .foregroundStyle(Color.white.opacity(0.82))
                                    }
                                    .padding(.horizontal, 6.5)
                                    .padding(.vertical, 2)
                                    .background(Capsule().fill(Color.white.opacity(0.08)))
                                }

                                Text(displaySubtitle)
                                    .font(.system(size: 11.5, weight: .regular))
                                    .foregroundStyle(NotchTheme.subtleText)
                                    .lineLimit(1)
                            }
                        }

                        Spacer(minLength: 4)

                        if isPlayingNow {
                            AudioEqualizerBars(isPlaying: true, color: sourceBadgeColor, height: 13)
                                .padding(.top, 3)
                        } else if state.media.needsMediaAutomationPrompt {
                            Button("Sync") {
                                state.media.requestRichMediaSync()
                            }
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(NotchTheme.appleBlue)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(NotchTheme.appleBlue.opacity(0.16)))
                            .buttonStyle(.plain)
                        }
                    }

                    Spacer(minLength: 8)

                    // Timeline scrubber (or subtle sync prompt / live rail when YouTube duration isn't exposed)
                    if state.media.track.duration > 0 {
                        VStack(spacing: 4) {
                            scrubBar
                            HStack {
                                Text(NotchTheme.formatDuration(state.media.liveElapsedTime))
                                    .font(.system(size: 9.5, weight: .medium, design: .rounded).monospacedDigit())
                                    .foregroundStyle(NotchTheme.subtleText)
                                Spacer()
                                Text("-\(NotchTheme.formatDuration(max(0, state.media.track.duration - state.media.liveElapsedTime)))")
                                    .font(.system(size: 9.5, weight: .medium, design: .rounded).monospacedDigit())
                                    .foregroundStyle(NotchTheme.subtleText)
                            }
                        }
                    } else if state.media.needsMediaAutomationPrompt {
                        HStack(spacing: 6) {
                            Image(systemName: "sparkles")
                                .font(.system(size: 9.5))
                                .foregroundStyle(NotchTheme.appleBlue)
                            Text("Enable browser sync for live YouTube titles & HD artwork")
                                .font(.system(size: 10))
                                .foregroundStyle(NotchTheme.subtleText)
                                .lineLimit(1)
                            Spacer()
                            Button("Enable") {
                                state.media.requestRichMediaSync()
                            }
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(NotchTheme.appleBlue)
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.white.opacity(0.05)))
                    } else {
                        // Clean subtle ambient live rail so proportions stay balanced
                        HStack(spacing: 8) {
                            Capsule()
                                .fill(
                                    LinearGradient(
                                        colors: [
                                            sourceBadgeColor.opacity(isPlayingNow ? 0.65 : 0.18),
                                            Color.white.opacity(0.10)
                                        ],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                                .frame(height: 3)
                            Text(isPlayingNow ? "LIVE" : "PAUSED")
                                .font(.system(size: 8.5, weight: .bold, design: .rounded))
                                .foregroundStyle(isPlayingNow ? sourceBadgeColor : NotchTheme.subtleText)
                        }
                    }

                    Spacer(minLength: 10)

                    // Bottom Unified Deck: Transport Controls + Slim Volume Slider
                    HStack(spacing: 14) {
                        HStack(spacing: 12) {
                            Button { state.media.previousTrack() } label: {
                                Image(systemName: "backward.fill")
                                    .font(.system(size: 13.5, weight: .semibold))
                                    .foregroundStyle(Color.white.opacity(hoverPrev ? 1.0 : 0.78))
                                    .frame(width: 28, height: 28)
                                    .background(Circle().fill(hoverPrev ? Color.white.opacity(0.10) : Color.clear))
                            }
                            .buttonStyle(.plain)
                            .onHover { hoverPrev = $0 }

                            Button { state.media.togglePlayPause() } label: {
                                Image(systemName: isPlayingNow ? "pause.fill" : "play.fill")
                                    .font(.system(size: 15, weight: .bold))
                                    .foregroundStyle(.black)
                                    .frame(width: 36, height: 36)
                                    .background(Circle().fill(Color.white.opacity(hoverPlay ? 1.0 : 0.94)))
                                    .scaleEffect(hoverPlay ? 1.05 : 1.0)
                            }
                            .buttonStyle(.plain)
                            .onHover { h in withAnimation(.easeOut(duration: 0.12)) { hoverPlay = h } }

                            Button { state.media.nextTrack() } label: {
                                Image(systemName: "forward.fill")
                                    .font(.system(size: 13.5, weight: .semibold))
                                    .foregroundStyle(Color.white.opacity(hoverNext ? 1.0 : 0.78))
                                    .frame(width: 28, height: 28)
                                    .background(Circle().fill(hoverNext ? Color.white.opacity(0.10) : Color.clear))
                            }
                            .buttonStyle(.plain)
                            .onHover { hoverNext = $0 }
                        }

                        Rectangle()
                            .fill(NotchTheme.hairline)
                            .frame(width: 0.5, height: 18)

                        // Volume Slider + Percentage
                        HStack(spacing: 6) {
                            NotchSlimSlider(
                                value: Binding(
                                    get: { Double(state.media.isMuted ? 0 : state.media.volume) },
                                    set: { state.media.setVolume(Float($0)) }
                                ),
                                icon: state.media.isMuted || state.media.volume < 0.02 ? "speaker.slash.fill" : "speaker.wave.2.fill",
                                onIconTap: { state.media.setMuted(!state.media.isMuted) },
                                onEditingChanged: { state.isInteractingWithControl = $0 },
                                onChange: { state.media.setVolume(Float($0)) }
                            )

                            Text("\(Int((state.media.isMuted ? 0 : state.media.volume) * 100))%")
                                .font(.system(size: 9.5, weight: .medium, design: .rounded).monospacedDigit())
                                .foregroundStyle(NotchTheme.subtleText)
                                .frame(width: 28, alignment: .trailing)
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: 122)
            }
            .padding(.horizontal, 4)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var displayTitle: String {
        if state.media.track.hasContent { return state.media.track.title }
        if state.media.isAudioActiveOnSystem { return "Audio Playing" }
        return "Nothing Playing"
    }

    private var displaySubtitle: String {
        let t = state.media.track
        if !t.hasContent {
            return state.media.isAudioActiveOnSystem ? "Active system playback" : "Spotify, YouTube, or Apple Music"
        }
        if !t.artist.isEmpty && !t.album.isEmpty && t.album != t.artist {
            return "\(t.artist) · \(t.album)"
        }
        if !t.artist.isEmpty && t.artist != t.sourceApp {
            return t.artist
        }
        return t.album.isEmpty ? "Now Playing" : t.album
    }

    private var sourceBadgeLabel: String {
        let src = state.media.track.sourceApp
        if !src.isEmpty && src != "Now Playing" { return src }
        return ""
    }

    private var sourceBadgeColor: Color {
        let src = state.media.track.sourceApp.lowercased()
        if src.contains("youtube") { return NotchTheme.youtubeRed }
        if src.contains("spotify") { return NotchTheme.emerald }
        if src.contains("music") { return NotchTheme.coral }
        return NotchTheme.emerald
    }

    private var scrubBar: some View {
        GeometryReader { geo in
            let dur = max(1, state.media.track.duration)
            let pct = max(0, min(1, state.media.liveElapsedTime / dur))
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.white.opacity(0.14))
                    .frame(height: 4.5)
                Capsule()
                    .fill(Color.white.opacity(0.92))
                    .frame(width: max(4, geo.size.width * pct), height: 4.5)
            }
            .frame(height: 12)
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
        .frame(height: 12)
    }
}
