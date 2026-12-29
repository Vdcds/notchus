import SwiftUI

struct ArtworkWallpaper: View {
    let media: MediaService
    let dismiss: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var tilt = CGSize.zero
    @State private var hoveringLyrics = false

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            let track = media.track
            let movement = reduceMotion || media.showsLyrics ? CGSize.zero : tilt
            ZStack {
                ZStack {
                    if let cover = track.artwork {
                        let isVideo = track.sourceApp.hasPrefix("YouTube")
                        ArtworkScene(cover: cover, videoID: isVideo ? track.artworkIdentifier : nil,
                                     size: size, tilt: movement, showingLyrics: media.showsLyrics)
                            .id(ObjectIdentifier(cover))
                            .transition(.opacity)
                    } else {
                        LinearGradient(colors: [Color(red: 0.22, green: 0.27, blue: 0.4), .black],
                                       startPoint: .topLeading, endPoint: .bottomTrailing)
                        if !media.showsLyrics { WallpaperClock(size: size) }
                    }
                }
                .animation(.easeInOut(duration: 0.42), value: track.artwork.map(ObjectIdentifier.init))
                .contentShape(Rectangle())
                .onTapGesture { if !media.showsLyrics { dismiss() } }
                .accessibilityHidden(true)

                if media.showsLyrics {
                    lyricsLayout(track, size: size)
                        .transition(.opacity.combined(with: .scale(scale: reduceMotion ? 1 : 0.97)))
                } else {
                    VStack {
                        Spacer()
                        playback(track, expanded: false)
                            .frame(width: min(470, size.width * 0.72))
                            .padding(.bottom, size.height * 0.056)
                    }
                    .transition(.opacity)
                }
                header
            }
            .frame(width: size.width, height: size.height)
            .animation(reduceMotion ? nil : .smooth(duration: 0.42), value: media.showsLyrics)
            .background(.black)
            .clipped()
            .overlay {
                if !reduceMotion && !media.showsLyrics {
                    NotchTrackingArea { point in
                        guard let point, size.width > 0, size.height > 0 else {
                            tilt = .zero
                            return
                        }
                        tilt = CGSize(width: point.x / size.width - 0.5, height: 0.5 - point.y / size.height)
                    }
                }
            }
        }
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
        .ignoresSafeArea()
    }

    private var header: some View {
        VStack {
            HStack {
                Button(action: dismiss) {
                    Image(systemName: "xmark")
                        .font(.system(size: 14, weight: .semibold))
                        .frame(width: 40, height: 40)
                        .background(.black.opacity(0.25), in: Circle())
                        .overlay(Circle().strokeBorder(.white.opacity(0.2), lineWidth: 0.7))
                }
                .help("Close player (Esc)")
                .accessibilityLabel("Close player")
                Spacer()
                Button { media.showsLyrics.toggle() } label: {
                    Label("Lyrics", systemImage: media.showsLyrics ? "quote.bubble.fill" : "quote.bubble")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(media.showsLyrics ? .black : .white)
                        .padding(.horizontal, 18)
                        .frame(height: 40)
                        .background(media.showsLyrics ? .white : .black.opacity(0.32), in: Capsule())
                        .overlay(Capsule().strokeBorder(.white.opacity(hoveringLyrics ? 0.7 : 0.22), lineWidth: 0.8))
                }
                .onHover { hoveringLyrics = $0 }
                .accessibilityAddTraits(media.showsLyrics ? .isSelected : [])
                .help(media.showsLyrics ? "Return to artwork (L)" : "Show lyrics from LRCLIB (L)")
            }
            .buttonStyle(NotchPressStyle())
            Spacer()
        }
        .padding(30)
    }

    private func lyricsLayout(_ track: NowPlayingTrack, size: CGSize) -> some View {
        let wide = size.width >= size.height
        let width = min(520, size.width * 0.325, size.height * 0.50)
        let landscape = track.sourceApp == "YouTube" && track.artwork != nil
        let query = track.lyricsQuery
        let layout = wide ? AnyLayout(HStackLayout(spacing: size.width * 0.086))
                          : AnyLayout(VStackLayout(spacing: 16))
        return layout {
            VStack(spacing: 26) {
                if wide {
                    Group {
                        if let cover = track.artwork {
                            Image(nsImage: cover).resizable().scaledToFill()
                        } else {
                            MediaArtworkThumb(track: track, size: width, cornerRadius: 18)
                        }
                    }
                    .frame(width: width, height: landscape ? width * 9 / 16 : width)
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(.white.opacity(0.16), lineWidth: 0.8))
                    .shadow(color: .black.opacity(0.32), radius: 28, y: 16)
                    .id(track.artworkIdentifier)
                    .transition(.opacity)
                }
                playback(track, expanded: true)
            }
            .frame(width: wide ? width : size.width * 0.75)
            LyricsView(media: media, size: size, query: query)
                .id(query)
                .frame(maxWidth: 820)
        }
        .padding(.horizontal, size.width * 0.097)
        .padding(.vertical, max(78, size.height * 0.09))
    }

    private func playback(_ track: NowPlayingTrack, expanded: Bool) -> some View {
        let playing = track.hasClock ? track.isPlaying : (track.isPlaying || media.isAudioActiveOnSystem)
        return VStack(spacing: 0) {
            VStack(alignment: expanded ? .leading : .center, spacing: 5) {
                Text(track.hasContent ? track.title : "Now Playing")
                    .font(.system(size: expanded ? 26 : 27, weight: .bold))
                    .tracking(-0.55)
                    .lineLimit(2)
                    .multilineTextAlignment(expanded ? .leading : .center)
                Text(track.artist.isEmpty ? track.sourceApp : track.artist)
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(.white.opacity(0.72))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: expanded ? .leading : .center)
            .contentTransition(.opacity)
            if track.hasClock {
                ArtworkProgress(media: media)
                    .padding(.top, 12)
            }
            HStack(spacing: 32) {
                control("backward.fill", "Previous", action: media.previousTrack)
                control(playing ? "pause.fill" : "play.fill", playing ? "Pause" : "Play",
                        primary: true, action: media.togglePlayPause)
                control("forward.fill", "Next", action: media.nextTrack)
            }
            .padding(.top, track.hasClock ? 6 : 19)
        }
        .shadow(color: .black.opacity(expanded ? 0.12 : 0.45), radius: 10, y: 2)
    }

    private func control(_ symbol: String, _ label: String, primary: Bool = false,
                         action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: primary ? 25 : 22, weight: .semibold))
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 56, height: 56)
                .foregroundStyle(primary ? .black : .white)
                .background(primary ? Color.white : .clear, in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(NotchPressStyle(scale: 0.9))
        .accessibilityLabel(label)
        .help(label)
    }
}

private struct ArtworkProgress: View {
    let media: MediaService
    @State private var hovered = false
    @State private var preview: Double?

    var body: some View {
        let duration = max(1, media.track.duration)
        let time = preview ?? media.liveElapsedTime
        VStack(spacing: 0) {
            GeometryReader { geo in
                let width = max(1, geo.size.width)
                Capsule().fill(.white.opacity(0.24))
                    .overlay(alignment: .leading) {
                        Capsule().fill(.white.opacity(0.94))
                            .frame(width: width * min(1, max(0, time / duration)))
                    }
                    .frame(height: hovered || preview != nil ? 7 : 4)
                    .frame(height: 20)
                    .contentShape(Rectangle())
                    .onHover { hovered = $0 }
                    .animation(.smooth(duration: 0.18), value: hovered)
                    .gesture(DragGesture(minimumDistance: 0)
                        .onChanged { preview = min(1, max(0, $0.location.x / width)) * duration }
                        .onEnded { _ in
                            if let preview { media.seek(to: preview) }
                            preview = nil
                        })
            }
            .frame(height: 20)
            HStack {
                Text(NotchTheme.formatDuration(time))
                Spacer()
                Text("−" + NotchTheme.formatDuration(max(0, duration - time)))
            }
            .font(.system(size: 12, weight: .medium).monospacedDigit())
            .foregroundStyle(.white.opacity(0.65))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Playback position")
        .accessibilityValue(NotchTheme.formatDuration(time))
        .accessibilityAdjustableAction { media.seek(to: time + ($0 == .increment ? 5 : -5)) }
    }
}

struct CoverAmbience: View {
    let cover: NSImage
    @State private var rendered: CGImage?

    var body: some View {
        GeometryReader { geo in
            if let rendered {
                Image(decorative: rendered, scale: 1)
                    .resizable().interpolation(.high).scaledToFill()
                    .frame(width: geo.size.width, height: geo.size.height)
                    .clipped()
                    .transition(.opacity)
            }
        }
        .task {
            guard let image = cover.cgImage(forProposedRect: nil, context: nil, hints: nil),
                  let result = await ArtworkDepth.shared.ambience(for: image), !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.25)) { rendered = result }
        }
    }
}

private struct ArtworkScene: View {
    let cover: NSImage
    let videoID: String?
    let size: CGSize
    let tilt: CGSize
    let showingLyrics: Bool

    @State private var highResolution: CGImage?
    @State private var foreground: CGImage?
    @State private var composition = ArtworkComposition.centered
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            layer(highResolution.map { Image(decorative: $0, scale: 1) } ?? Image(nsImage: cover),
                  isBackground: true)
            if showingLyrics {
                CoverAmbience(cover: cover)
                    .background(Color(white: 0.12))
                    .overlay(LinearGradient(colors: [.black.opacity(0.23), .black.opacity(0.6)],
                                            startPoint: .topLeading, endPoint: .bottomTrailing))
                    .overlay(RadialGradient(colors: [.clear, .black.opacity(0.18)], center: .center,
                                            startRadius: 0, endRadius: size.width * 0.62))
                    .transition(.opacity)
            } else {
                LinearGradient(colors: [.black.opacity(0.44), .clear], startPoint: .top, endPoint: .center)
                    .zIndex(composition.overlap ? 0 : 0.5)
                WallpaperClock(size: size)
                    .offset(x: size.width * composition.offset - tilt.width * 10, y: -tilt.height * 6)
                    .zIndex(composition.overlap ? 0 : 1)
                if let foreground {
                    layer(Image(decorative: foreground, scale: 1))
                        .transition(.opacity)
                }
                LinearGradient(colors: [.clear, .black.opacity(0.9)], startPoint: .center, endPoint: .bottom)
            }
        }
        .animation(.smooth(duration: 0.45), value: tilt)
        .task(id: showingLyrics ? .zero : size) {
            guard !showingLyrics else { return }
            if let foreground {
                composition = ArtworkComposition.fit(foreground, to: size)
                return
            }
            guard let original = cover.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return }
            if let videoID, highResolution == nil, original.width < 1000,
               let hd = await ArtworkDepth.shared.highResolutionCover(videoID: videoID), !Task.isCancelled {
                withAnimation(.easeInOut(duration: 0.35)) { highResolution = hd }
            }
            guard !Task.isCancelled,
                  let cutout = await ArtworkDepth.shared.foreground(for: highResolution ?? original),
                  !Task.isCancelled else { return }
            let layout = ArtworkComposition.fit(cutout, to: size)
            withAnimation(reduceMotion ? nil : .smooth(duration: 0.48)) {
                composition = layout
                foreground = cutout
            }
        }
    }

    private func layer(_ image: Image, isBackground: Bool = false) -> some View {
        let landscape = cover.size.width > cover.size.height
        let distance: CGFloat = isBackground ? 10 : 16
        return image.resizable().interpolation(.high).scaledToFill()
            .frame(width: size.width + 20, height: size.height + 20, alignment: landscape ? .center : .top)
            .clipped()
            .blur(radius: isBackground && foreground != nil ? 3 : 0)
            .offset(x: tilt.width * distance, y: tilt.height * distance)
            .frame(width: size.width, height: size.height)
    }
}

private struct WallpaperClock: View {
    let size: CGSize

    var body: some View {
        let unit = min(size.height, size.width * 0.92)
        TimelineView(.everyMinute) { context in
            VStack(spacing: 0) {
                Text(context.date, format: .dateTime.weekday(.wide).month(.wide).day())
                    .font(.system(size: unit * 0.031, weight: .medium, design: .rounded))
                Text(context.date, format: .dateTime.hour(.defaultDigits(amPM: .omitted)).minute())
                    .font(.system(size: unit * 0.19, weight: .bold, design: .rounded))
                    .tracking(-unit * 0.007)
                    .frame(height: unit * 0.19)
            }
            .foregroundStyle(.white.opacity(0.94))
            .shadow(color: .black.opacity(0.24), radius: 16, y: 4)
            .padding(.top, size.height * 0.072)
            .frame(maxHeight: .infinity, alignment: .top)
        }
    }
}
