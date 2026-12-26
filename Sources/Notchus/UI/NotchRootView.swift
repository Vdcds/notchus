import SwiftUI

struct NotchRootView: View {
    @Bindable var state: NotchState
    @Namespace private var tabNamespace

    private var surfaceSize: CGSize {
        state.currentSurfaceSize
    }

    private var topEarRadius: CGFloat {
        switch state.mode {
        case .collapsed: return state.hasLiveAmbientActivity ? 9 : 6
        case .peekingSpaces, .dictating: return 11
        case .expanded: return 13
        }
    }

    private var bottomCornerRadius: CGFloat {
        switch state.mode {
        case .collapsed: return state.hasLiveAmbientActivity ? 11 : 10
        case .peekingSpaces, .dictating: return 20
        case .expanded: return 22
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .top) {
                NotchShape(topEarRadius: topEarRadius, bottomCornerRadius: bottomCornerRadius)
                    .fill(Color.black)
                    .overlay(
                        NotchShape(topEarRadius: topEarRadius, bottomCornerRadius: bottomCornerRadius)
                            .stroke(
                                LinearGradient(
                                    colors: [
                                        Color.white.opacity(0.01),
                                        state.mode == .dictating
                                            ? NotchTheme.coral.opacity(0.38)
                                            : Color.white.opacity(state.mode == .expanded ? 0.10 : 0.05)
                                    ],
                                    startPoint: .top,
                                    endPoint: .bottom
                                ),
                                lineWidth: state.mode == .dictating ? 0.8 : 0.5
                            )
                    )
                    .shadow(
                        color: Color.black.opacity(state.mode == .collapsed ? 0.22 : 0.52),
                        radius: state.mode == .expanded ? 20 : 12,
                        x: 0,
                        y: state.mode == .expanded ? 8 : 4
                    )

                contentForMode
                    .frame(width: surfaceSize.width, height: surfaceSize.height, alignment: .top)
                    .clipShape(NotchShape(topEarRadius: topEarRadius, bottomCornerRadius: bottomCornerRadius))
            }
            .frame(width: surfaceSize.width, height: surfaceSize.height)
            .animation(.spring(response: 0.32, dampingFraction: 0.82), value: state.mode)
            .animation(.spring(response: 0.28, dampingFraction: 0.84), value: state.showSettings)
            .animation(.spring(response: 0.28, dampingFraction: 0.84), value: state.isSearching)
            .animation(.spring(response: 0.28, dampingFraction: 0.84), value: state.activeTab)
            .animation(.spring(response: 0.28, dampingFraction: 0.84), value: state.teleprompter.isCompactEyeLine)
            .animation(.spring(response: 0.28, dampingFraction: 0.84), value: state.teleprompter.isEditing)
            .animation(.spring(response: 0.30, dampingFraction: 0.85), value: state.hasLiveAmbientActivity)

            Spacer(minLength: 0)
        }
        .frame(
            width: NotchGeometry.panelMaxWidth,
            height: NotchGeometry.panelMaxHeight,
            alignment: .top
        )
        .preferredColorScheme(.dark)
    }

    @ViewBuilder
    private var contentForMode: some View {
        switch state.mode {
        case .collapsed:
            collapsedContent
        case .peekingSpaces:
            fullScreenSpacePeekContent
        case .dictating:
            liveDictationPillContent
        case .expanded:
            expandedCommandCenter
        }
    }

    // MARK: - Collapsed Live Wings

    private var collapsedContent: some View {
        HStack(spacing: 0) {
            if state.hasLiveAmbientActivity {
                HStack(spacing: 5) {
                    if state.dictation.isRecording {
                        PulsingDot(color: NotchTheme.coral, size: 5.5)
                        Image(systemName: "mic.fill")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(NotchTheme.coral)
                    } else if state.media.track.isPlaying || state.media.isAudioActiveOnSystem {
                        if state.media.track.hasContent {
                            MediaArtworkThumb(track: state.media.track, size: 15, cornerRadius: 3.5)
                        }
                        AudioEqualizerBars(isPlaying: true, color: NotchTheme.emerald, height: 9.5)
                    } else if state.spaces.isCurrentSpaceFullScreen, let current = state.spaces.currentSpace {
                        Text("\(current.index)")
                            .font(.system(size: 9.5, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                            .frame(width: 15, height: 15)
                            .background(Circle().fill(NotchTheme.appleBlue.opacity(0.85)))
                        if let app = current.primaryApp {
                            AppIconView(image: app.icon, size: 13.5, cornerRadius: 3)
                        }
                    }
                }
                .frame(width: 50, alignment: .trailing)
                .padding(.trailing, 4)

                Color.clear
                    .frame(width: state.geometry.physicalNotchWidth + 8)

                HStack(spacing: 5) {
                    if state.t3Code.pendingApprovalsCount > 0 {
                        PulsingDot(color: NotchTheme.amber, size: 5)
                        Text("\(state.t3Code.pendingApprovalsCount)")
                            .font(.system(size: 9.5, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundStyle(NotchTheme.amber)
                    } else if !state.t3Code.activeRuns.isEmpty {
                        PulsingDot(color: NotchTheme.emerald, size: 5)
                        Text("\(state.t3Code.activeRuns.count)")
                            .font(.system(size: 9.5, weight: .semibold, design: .rounded).monospacedDigit())
                            .foregroundStyle(Color.white.opacity(0.85))
                    } else if state.spaces.isCurrentSpaceFullScreen && state.spaces.spaces.count > 1 {
                        HStack(spacing: 3) {
                            ForEach(state.spaces.spaces.prefix(5)) { sp in
                                Circle()
                                    .fill(sp.isCurrent ? NotchTheme.appleBlue : Color.white.opacity(0.28))
                                    .frame(width: sp.isCurrent ? 5.5 : 4, height: sp.isCurrent ? 5.5 : 4)
                            }
                        }
                    }
                }
                .frame(width: 50, alignment: .leading)
                .padding(.leading, 4)
            }
        }
        .frame(height: max(state.geometry.physicalNotchHeight, 32))
    }

    // MARK: - Live Global Dictation Pill (Non-Activating so Cursor Stays Focused!)

    private var liveDictationPillContent: some View {
        VStack(spacing: 0) {
            // Top bar flanking physical camera notch
            HStack {
                HStack(spacing: 6) {
                    if state.dictation.isRecording {
                        PulsingDot(color: NotchTheme.coral, size: 5.5)
                        Text("Listening")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(NotchTheme.coral)
                    } else {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(NotchTheme.emerald)
                        Text("Done")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(NotchTheme.emerald)
                    }
                }
                .padding(.leading, 20)

                Spacer()

                // Right of camera: Cancel + Done/Insert
                HStack(spacing: 6) {
                    if state.dictation.isRecording {
                        Button {
                            state.cancelDictation()
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 9.5, weight: .bold))
                                .foregroundStyle(NotchTheme.subtleText)
                                .frame(width: 22, height: 20)
                                .background(Circle().fill(Color.white.opacity(0.09)))
                        }
                        .buttonStyle(.plain)
                        .help("Cancel (Esc)")

                        Button {
                            state.toggleDictation()
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "arrow.down.doc.fill")
                                    .font(.system(size: 9, weight: .bold))
                                Text("Insert")
                                    .font(.system(size: 10, weight: .semibold))
                            }
                            .foregroundStyle(.white)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3.5)
                            .background(Capsule().fill(NotchTheme.coral))
                        }
                        .buttonStyle(.plain)
                        .help("Stop & insert at cursor (⌃⌥D)")
                    } else if state.dictation.needsAccessibilityForAutoPaste {
                        Button("Enable Auto-Type") {
                            state.menuBarApps.requestAccessibilityPermission()
                        }
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(NotchTheme.amber)
                        .buttonStyle(.plain)
                    }
                }
                .padding(.trailing, 18)
            }
            .frame(height: max(32, state.geometry.physicalNotchHeight))

            // Live Waveform + Real-Time Spoken Transcript
            HStack(spacing: 12) {
                // Reactive 9-bar microphone visualizer
                HStack(alignment: .center, spacing: 2.5) {
                    ForEach(Array(state.dictation.waveformLevels.enumerated()), id: \.offset) { _, lvl in
                        Capsule()
                            .fill(state.dictation.isRecording ? NotchTheme.coral : NotchTheme.emerald)
                            .frame(width: 2.5, height: max(4, 26 * lvl))
                            .animation(.easeOut(duration: 0.08), value: lvl)
                    }
                }
                .frame(width: 44, height: 28)

                // Streaming transcript right inside the notch
                VStack(alignment: .leading, spacing: 2) {
                    if let status = state.dictation.statusMessage, !state.dictation.isRecording {
                        Text(status)
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(Color.white.opacity(0.9))
                            .lineLimit(2)
                    } else if state.dictation.liveTranscript.isEmpty {
                        Text("Speak now — text appears here and inserts at your cursor…")
                            .font(.system(size: 11.5, weight: .regular))
                            .foregroundStyle(NotchTheme.subtleText)
                            .lineLimit(2)
                    } else {
                        Text(state.dictation.liveTranscript)
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(.white)
                            .lineLimit(2)
                            .truncationMode(.head)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 14)
        }
    }

    // MARK: - Full-Screen Space Context Peek

    private var fullScreenSpacePeekContent: some View {
        VStack(spacing: 0) {
            HStack {
                if let current = state.spaces.currentSpace {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(NotchTheme.appleBlue)
                            .frame(width: 5.5, height: 5.5)
                        Text("Space \(current.index)")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(Color.white.opacity(0.88))
                    }
                    .padding(.leading, 18)
                }
                Spacer()
                Text("Desktops")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(NotchTheme.subtleText)
                    .padding(.trailing, 18)
            }
            .frame(height: state.geometry.physicalNotchHeight)

            HStack(spacing: 6) {
                ForEach(state.spaces.spaces.prefix(6)) { space in
                    Button {
                        state.spaces.switchTo(space: space)
                    } label: {
                        HStack(spacing: 5) {
                            Text("\(space.index)")
                                .font(.system(size: 10, weight: .bold, design: .rounded).monospacedDigit())
                                .foregroundStyle(space.isCurrent ? .white : NotchTheme.subtleText)
                            if let app = space.primaryApp {
                                AppIconView(image: app.icon, size: 14, cornerRadius: 3.5)
                            }
                            Text(space.shortLabel)
                                .font(.system(size: 11, weight: space.isCurrent ? .semibold : .medium))
                                .foregroundStyle(space.isCurrent ? .white : Color.white.opacity(0.76))
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(
                            Capsule()
                                .fill(space.isCurrent ? NotchTheme.appleBlue.opacity(0.28) : Color.white.opacity(0.06))
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 4)
            .padding(.bottom, 10)
        }
    }

    // MARK: - Expanded Command Center

    private var expandedCommandCenter: some View {
        VStack(spacing: 0) {
            expandedHeaderBar
                .frame(height: max(32, state.geometry.physicalNotchHeight))
                .padding(.horizontal, 18)

            Group {
                if state.showSettings {
                    SettingsInlineView(state: state)
                } else if state.isSearching {
                    QuickSearchView(state: state)
                } else {
                    switch state.activeTab {
                    case .overview:
                        OverviewView(state: state)
                    case .media:
                        MediaTabView(state: state)
                    case .agents:
                        AgentsTabView(state: state)
                    case .spaces:
                        SpacesTabView(state: state)
                    case .teleprompter:
                        TeleprompterView(state: state)
                    case .tray:
                        TrayMonitorsTabView(state: state)
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 6)
            .padding(.bottom, 12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .transition(.opacity)
        }
    }

    private var expandedHeaderBar: some View {
        HStack(spacing: 0) {
            // LEFT WING: Minimal borderless icon tabs (never behind camera)
            HStack(spacing: 2) {
                ForEach(NotchTab.allCases) { tab in
                    let selected = !state.isSearching && !state.showSettings && state.activeTab == tab
                    Button {
                        withAnimation(.spring(response: 0.26, dampingFraction: 0.84)) {
                            state.isSearching = false
                            state.showSettings = false
                            state.activeTab = tab
                        }
                    } label: {
                        ZStack(alignment: .topTrailing) {
                            Image(systemName: tab.symbol)
                                .font(.system(size: 10.5, weight: selected ? .semibold : .medium))
                                .foregroundStyle(selected ? .white : Color.white.opacity(0.46))
                                .frame(width: 24, height: 22)
                                .background {
                                    if selected {
                                        Capsule()
                                            .fill(Color.white.opacity(0.14))
                                            .matchedGeometryEffect(id: "activeTabPill", in: tabNamespace)
                                    }
                                }

                            if tab == .agents && (!state.t3Code.activeRuns.isEmpty || state.t3Code.pendingApprovalsCount > 0) {
                                Circle()
                                    .fill(state.t3Code.pendingApprovalsCount > 0 ? NotchTheme.amber : NotchTheme.emerald)
                                    .frame(width: 4.5, height: 4.5)
                                    .offset(x: -2.5, y: 3)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    .help(tab.title)
                }
            }

            Spacer(minLength: 4)

            // CENTER HARDWARE NOTCH SAFE ZONE
            Color.clear
                .frame(width: max(state.geometry.physicalNotchWidth + 4, 178))

            Spacer(minLength: 4)

            // RIGHT WING: Global Dictation Mic + Search + Pin + Settings
            HStack(spacing: 4) {
                HoverIconButton(
                    symbol: state.dictation.isRecording ? "mic.fill" : "mic",
                    size: 11,
                    active: state.dictation.isRecording,
                    activeColor: NotchTheme.coral,
                    helpText: "Global Dictation (⌃⌥D)"
                ) {
                    state.toggleDictation()
                }

                HoverIconButton(
                    symbol: "magnifyingglass",
                    active: state.isSearching,
                    helpText: "Quick Lookup"
                ) {
                    withAnimation(.spring(response: 0.26, dampingFraction: 0.84)) {
                        if state.isSearching {
                            state.closeSearch()
                        } else {
                            state.openSearch()
                        }
                    }
                }

                HoverIconButton(
                    symbol: state.isPinned ? "pin.fill" : "pin",
                    active: state.isPinned,
                    activeColor: NotchTheme.amber,
                    helpText: state.isPinned ? "Unpin" : "Pin Open"
                ) {
                    state.isPinned.toggle()
                }

                HoverIconButton(
                    symbol: "gearshape.fill",
                    active: state.showSettings,
                    helpText: "Preferences"
                ) {
                    withAnimation(.spring(response: 0.26, dampingFraction: 0.84)) {
                        state.isSearching = false
                        state.showSettings.toggle()
                    }
                }
            }
        }
    }
}
