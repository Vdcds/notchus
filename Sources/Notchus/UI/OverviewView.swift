import SwiftUI

struct OverviewView: View {
    @Bindable var state: NotchState

    var body: some View {
        VStack(spacing: 0) {
            // ZONE 1: Borderless 2-Column Split — Now Playing | T3 Code
            HStack(spacing: 16) {
                mediaSection
                    .frame(maxWidth: .infinity)

                Rectangle()
                    .fill(NotchTheme.hairline)
                    .frame(width: 0.5, height: 76)

                t3CodeSection
                    .frame(maxWidth: .infinity)
            }
            .frame(height: 88)

            Rectangle()
                .fill(NotchTheme.hairline)
                .frame(height: 0.5)
                .padding(.vertical, 7)

            // ZONE 2: Airy Virtual Desktops Ribbon
            spacesRibbon
                .frame(height: 26)

            Rectangle()
                .fill(NotchTheme.hairline)
                .frame(height: 0.5)
                .padding(.vertical, 7)

            // ZONE 3: Unified Bottom Dock (Slim Sliders + TUCK & Floating Menu Bar Icons)
            bottomDock
                .frame(height: 28)
        }
    }

    // MARK: - Now Playing (Left Column)

    private var mediaSection: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 10) {
                ZStack {
                    if let art = state.media.track.artwork {
                        Image(nsImage: art)
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                            .frame(width: 44, height: 44)
                            .blur(radius: 14)
                            .opacity(0.45)
                    }
                    MediaArtworkThumb(track: state.media.track, size: 42, cornerRadius: 9)
                }
                .onTapGesture {
                    withAnimation(.spring(response: 0.26, dampingFraction: 0.84)) {
                        state.activeTab = .media
                    }
                }

                VStack(alignment: .leading, spacing: 2.5) {
                    HStack(spacing: 5) {
                        Text(mediaTitle)
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        Spacer(minLength: 2)
                        if state.media.track.isPlaying || state.media.isAudioActiveOnSystem {
                            AudioEqualizerBars(isPlaying: true, color: NotchTheme.emerald, height: 9.5)
                        }
                    }

                    HStack(spacing: 6) {
                        Text(mediaSubtitle)
                            .font(.system(size: 10.5, weight: .regular))
                            .foregroundStyle(NotchTheme.subtleText)
                            .lineLimit(1)

                        if !state.media.track.hasContent && state.media.needsMediaAutomationPrompt {
                            Button("Sync Title") {
                                state.media.requestRichMediaSync()
                            }
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(NotchTheme.appleBlue)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1.5)
                            .background(Capsule().fill(NotchTheme.appleBlue.opacity(0.16)))
                            .buttonStyle(.plain)
                        }
                    }
                }
            }

            HStack(spacing: 0) {
                if state.media.track.duration > 0 {
                    Text(NotchTheme.formatDuration(state.media.liveElapsedTime))
                        .font(.system(size: 9.5, weight: .medium, design: .rounded).monospacedDigit())
                        .foregroundStyle(NotchTheme.subtleText)
                        .frame(width: 34, alignment: .leading)
                }

                Spacer()

                HStack(spacing: 18) {
                    Button { state.media.previousTrack() } label: {
                        Image(systemName: "backward.fill")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(Color.white.opacity(0.75))
                    }
                    .buttonStyle(.plain)

                    Button { state.media.togglePlayPause() } label: {
                        Image(systemName: (state.media.track.isPlaying || state.media.isAudioActiveOnSystem) ? "pause.fill" : "play.fill")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 26, height: 26)
                            .background(Circle().fill(Color.white.opacity(0.14)))
                    }
                    .buttonStyle(.plain)

                    Button { state.media.nextTrack() } label: {
                        Image(systemName: "forward.fill")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(Color.white.opacity(0.75))
                    }
                    .buttonStyle(.plain)
                }

                Spacer()

                if state.media.track.duration > 0 {
                    Text(NotchTheme.formatDuration(state.media.track.duration))
                        .font(.system(size: 9.5, weight: .medium, design: .rounded).monospacedDigit())
                        .foregroundStyle(NotchTheme.subtleText)
                        .frame(width: 34, alignment: .trailing)
                }
            }
        }
    }

    private var mediaTitle: String {
        if state.media.track.hasContent { return state.media.track.title }
        if state.media.isAudioActiveOnSystem { return "Audio Playing" }
        return "Nothing Playing"
    }

    private var mediaSubtitle: String {
        let t = state.media.track
        if !t.hasContent {
            return state.media.isAudioActiveOnSystem ? "Browser / App" : "Music & YouTube"
        }
        if !t.artist.isEmpty { return t.artist }
        return t.sourceApp.isEmpty ? "Now Playing" : t.sourceApp
    }

    // MARK: - T3 Code (Right Column)

    private var t3CodeSection: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 5) {
                Text("T3 Code")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.92))

                if !state.t3Code.activeRuns.isEmpty {
                    HStack(spacing: 4) {
                        PulsingDot(color: NotchTheme.emerald, size: 4.5)
                        Text("\(state.t3Code.activeRuns.count)")
                            .font(.system(size: 9.5, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundStyle(NotchTheme.emerald)
                    }
                    .padding(.horizontal, 5.5)
                    .padding(.vertical, 1.5)
                    .background(Capsule().fill(NotchTheme.emerald.opacity(0.16)))
                }

                Spacer()

                Button {
                    state.t3Code.openT3Code()
                } label: {
                    Image(systemName: "arrow.up.right")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(NotchTheme.subtleText)
                        .frame(width: 18, height: 18)
                }
                .buttonStyle(.plain)
                .help("Open T3 Code")
            }

            if state.t3Code.providerLimits.isEmpty {
                Text("No cached limits")
                    .font(.system(size: 10.5))
                    .foregroundStyle(NotchTheme.subtleText)
            } else {
                VStack(spacing: 5.5) {
                    ForEach(state.t3Code.providerLimits.prefix(2)) { provider in
                        if let win = displayWindow(for: provider) {
                            HStack(spacing: 8) {
                                Text(provider.displayName)
                                    .font(.system(size: 10.5, weight: .medium))
                                    .foregroundStyle(NotchTheme.secondaryText)
                                    .frame(width: 66, alignment: .leading)
                                    .lineLimit(1)

                                GeometryReader { geo in
                                    ZStack(alignment: .leading) {
                                        Capsule().fill(Color.white.opacity(0.10))
                                        Capsule()
                                            .fill(NotchTheme.usageColor(for: win.usedPercent))
                                            .frame(width: max(3.5, geo.size.width * (win.usedPercent / 100.0)))
                                    }
                                }
                                .frame(height: 3.5)

                                Text("\(Int(win.usedPercent.rounded()))%")
                                    .font(.system(size: 10, weight: .semibold, design: .rounded).monospacedDigit())
                                    .foregroundStyle(Color.white.opacity(0.86))
                                    .frame(width: 28, alignment: .trailing)
                            }
                        }
                    }
                }
            }

            Spacer(minLength: 0)

            if let run = state.t3Code.activeRuns.first ?? state.t3Code.recentRuns.first {
                HStack(spacing: 5) {
                    Circle()
                        .fill(run.isRunning ? NotchTheme.emerald : Color.white.opacity(0.28))
                        .frame(width: 4.5, height: 4.5)
                    Text(run.threadTitle)
                        .font(.system(size: 10, weight: .regular))
                        .foregroundStyle(NotchTheme.subtleText)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    Text(run.isRunning ? run.elapsedText : run.status.capitalized)
                        .font(.system(size: 9.5, weight: .medium, design: .rounded).monospacedDigit())
                        .foregroundStyle(run.isRunning ? NotchTheme.emerald : Color.white.opacity(0.38))
                }
                .contentShape(Rectangle())
                .onTapGesture {
                    withAnimation(.spring(response: 0.26, dampingFraction: 0.84)) {
                        state.activeTab = .agents
                    }
                }
            }
        }
    }

    private func displayWindow(for provider: T3ProviderLimit) -> T3UsageWindow? {
        if let session = provider.primaryWindow, session.usedPercent > 0 {
            return session
        }
        return provider.weeklyWindow ?? provider.primaryWindow
    }

    // MARK: - Airy Spaces Ribbon

    private var spacesRibbon: some View {
        HStack(spacing: 6) {
            Image(systemName: "macwindow.on.rectangle")
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(NotchTheme.subtleText)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    ForEach(state.spaces.spaces) { space in
                        SpaceRibbonChip(space: space) {
                            state.spaces.switchTo(space: space)
                        }
                    }
                }
            }
        }
    }

    // MARK: - Unified Bottom Dock

    private var bottomDock: some View {
        HStack(spacing: 12) {
            // Slim inline Brightness & Volume sliders
            HStack(spacing: 12) {
                if let primary = state.displays.primaryDisplay, primary.supportsHardwareBrightness {
                    NotchSlimSlider(
                        value: Binding(
                            get: { Double(state.displays.primaryDisplay?.brightness ?? 0.5) },
                            set: { state.displays.setPrimaryBrightness(Float($0)) }
                        ),
                        icon: "sun.max.fill",
                        onEditingChanged: { state.isInteractingWithControl = $0 },
                        onChange: { state.displays.setPrimaryBrightness(Float($0)) }
                    )
                }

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
            }
            .frame(width: 210)

            Rectangle()
                .fill(NotchTheme.hairline)
                .frame(width: 0.5, height: 16)

            // TUCK + Clean Floating Menu Bar Apps
            HStack(spacing: 5) {
                if let tuck = state.menuBarApps.tuckApp {
                    Button {
                        state.menuBarApps.trigger(tuck)
                    } label: {
                        HStack(spacing: 5) {
                            AppIconView(image: tuck.icon, size: 15, cornerRadius: 3.5)
                            Text("TUCK")
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.92))
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(
                            Capsule()
                                .fill(Color.white.opacity(0.11))
                        )
                    }
                    .buttonStyle(.plain)
                    .help("Open TUCK")
                }

                ForEach(Array(state.menuBarApps.runningApps.filter { !$0.isTuck }.prefix(5))) { item in
                    FloatingAppDockButton(item: item) {
                        state.menuBarApps.trigger(item)
                    }
                }

                Spacer(minLength: 0)

                HoverIconButton(symbol: "ellipsis", size: 11, helpText: "All Menu Bar Apps & Monitors") {
                    withAnimation(.spring(response: 0.26, dampingFraction: 0.84)) {
                        state.activeTab = .tray
                    }
                }
            }
        }
    }
}

private struct SpaceRibbonChip: View {
    let space: DesktopSpace
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Text("\(space.index)")
                    .font(.system(size: 9.5, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(space.isCurrent ? NotchTheme.appleBlue : NotchTheme.subtleText)

                if let app = space.primaryApp {
                    AppIconView(image: app.icon, size: 13.5, cornerRadius: 3)
                }

                Text(space.shortLabel)
                    .font(.system(size: 11, weight: space.isCurrent ? .semibold : .regular))
                    .foregroundStyle(space.isCurrent ? .white : Color.white.opacity(isHovering ? 0.92 : 0.68))
                    .lineLimit(1)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                Capsule()
                    .fill(
                        space.isCurrent
                            ? Color.white.opacity(0.14)
                            : (isHovering ? Color.white.opacity(0.08) : Color.clear)
                    )
            )
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
    }
}
