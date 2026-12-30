import SwiftUI

struct NotchRootView: View {
    @Bindable var state: NotchState
    @Namespace private var tabNamespace
    @State private var hoveredTab: NotchTab?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var surfaceSize: CGSize {
        state.currentSurfaceSize
    }

    private var topEarRadius: CGFloat {
        switch state.mode {
        case .collapsed: return state.hasLiveAmbientActivity ? 9 : 6
        case .peekingSpaces, .notifyingAlert, .dictating, .cleaning: return 12
        case .expanded: return 15
        }
    }

    private var bottomCornerRadius: CGFloat {
        switch state.mode {
        case .collapsed: return state.hasLiveAmbientActivity ? 11 : 10
        case .peekingSpaces, .notifyingAlert, .dictating, .cleaning: return 21
        case .expanded: return 31
        }
    }

    private var borderAccentColor: Color {
        if state.fileDrop.isDragTargeted {
            return NotchTheme.accent.opacity(0.75)
        }
        switch state.mode {
        case .dictating:
            return NotchTheme.coral.opacity(0.42)
        case .cleaning:
            return NotchTheme.accent.opacity(0.55)
        case .notifyingAlert:
            return alertAccentColor.opacity(0.45)
        case .expanded:
            return Color.white.opacity(0.11)
        default:
            return Color.white.opacity(0.05)
        }
    }

    private var alertAccentColor: Color {
        switch state.activeAlert?.kind {
        case .t3Failed: return NotchTheme.coral
        case .t3ApprovalNeeded, .timerFinished: return NotchTheme.amber
        case .upcomingMeeting: return Color(red: 0.95, green: 0.65, blue: 0.35)
        case .reminderDue: return Color(red: 0.72, green: 0.67, blue: 0.86)
        default: return NotchTheme.emerald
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
                                        borderAccentColor
                                    ],
                                    startPoint: .top,
                                    endPoint: .bottom
                                ),
                                lineWidth: (state.mode == .dictating || state.mode == .notifyingAlert) ? 0.85 : 0.55
                            )
                    )
                    .shadow(
                        color: Color.black.opacity(state.mode == .collapsed ? 0.20 : 0.54),
                        radius: state.mode == .expanded ? 24 : 14,
                        x: 0,
                        y: state.mode == .expanded ? 10 : 5
                    )

                VStack(spacing: 0) {
                    contentForMode
                        .frame(width: state.baseSurfaceSize.width, height: state.baseSurfaceSize.height, alignment: .top)
                    if let notice = state.limitNotices.first {
                        limitStrip(notice)
                            .transition(.opacity)
                    }
                }
                .frame(width: surfaceSize.width, height: surfaceSize.height, alignment: .top)
                .clipShape(NotchShape(topEarRadius: topEarRadius, bottomCornerRadius: bottomCornerRadius))
            }
            .frame(width: surfaceSize.width, height: surfaceSize.height)
            .animation(NotchMotion.morph, value: state.mode)
            .animation(NotchMotion.tabSwitch, value: state.limitNotices.isEmpty)
            .animation(NotchMotion.tabSwitch, value: state.showSettings)
            .animation(NotchMotion.tabSwitch, value: state.isSearching)
            .animation(NotchMotion.tabSwitch, value: state.activeTab)
            .animation(NotchMotion.tabSwitch, value: state.teleprompter.isCompactEyeLine)
            .animation(NotchMotion.tabSwitch, value: state.teleprompter.isEditing)
            .animation(NotchMotion.tabSwitch, value: state.todos.isAddingNew)
            .animation(NotchMotion.morph, value: state.hasLiveAmbientActivity)
            .animation(NotchMotion.morph, value: state.clock.hasActiveClockForWings)

            Spacer(minLength: 0)
        }
        .frame(
            width: NotchGeometry.panelMaxWidth,
            height: NotchGeometry.panelMaxHeight,
            alignment: .top
        )
        .preferredColorScheme(.dark)
        .transaction { if reduceMotion { $0.disablesAnimations = true; $0.animation = nil } }
    }

    @ViewBuilder
    private var contentForMode: some View {
        switch state.mode {
        case .collapsed:
            collapsedContent
                .transition(.opacity)
        case .peekingSpaces:
            fullScreenSpacePeekContent
                .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .top)))
        case .notifyingAlert:
            unifiedAlertBannerContent
                .transition(.opacity.combined(with: .scale(scale: 0.95, anchor: .top)))
        case .dictating:
            liveDictationPillContent
                .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .top)))
        case .cleaning:
            liveKeyboardCleanPillContent
                .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .top)))
        case .expanded:
            expandedCommandCenter
                .transition(.opacity.combined(with: .scale(scale: 0.97, anchor: .top)))
        }
    }

    private func limitStrip(_ notice: T3LowLimit) -> some View {
        let canOpen = state.mode != .dictating && state.mode != .notifyingAlert && !state.teleprompter.isPlaying
        return Button { state.openUsageLimits() } label: {
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                Text("\(notice.provider) · \(notice.window.label)")
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Spacer(minLength: 2)
                Text("\(notice.remainingText) left").bold().fixedSize()
                if state.limitNotices.count > 1 {
                    Text("+\(state.limitNotices.count - 1) more").fixedSize()
                }
                if canOpen { Image(systemName: "chevron.right").font(.system(size: 10)) }
            }
            .padding(.horizontal, 12)
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(NotchTheme.amber)
            .frame(height: 32)
            .background(NotchTheme.amber.opacity(0.14), in: RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(NotchPressStyle(scale: 0.99))
        .disabled(!canOpen)
        .help(state.limitNotices.map(\.summary).joined(separator: "\n"))
        .padding(.horizontal, 24)
        .frame(height: NotchState.limitNoticeHeight, alignment: .top)
    }

    // MARK: - Collapsed Live Wings (Media / Live Timer / T3 / Spaces)

    private var collapsedContent: some View {
        HStack(spacing: 0) {
            if state.hasLiveAmbientActivity {
                let wingWidth: CGFloat = state.clock.hasActiveClockForWings ? 66 : 52

                // LEFT WING
                HStack(spacing: 5) {
                    if state.dictation.isRecording {
                        PulsingDot(color: NotchTheme.coral, size: 5.5)
                        Image(systemName: "mic.fill")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(NotchTheme.coral)
                    } else if state.fileDrop.isProcessing {
                        PulsingDot(color: NotchTheme.accent, size: 5.5)
                        Image(systemName: "tray.and.arrow.down.fill")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(NotchTheme.accent)
                    } else if state.clock.hasActiveClockForWings {
                        Image(systemName: state.clock.isTimerRunning ? "timer" : "stopwatch")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundStyle(state.clock.isTimerRunning ? NotchTheme.amber : NotchTheme.emerald)
                        Text(state.clock.compactWingText)
                            .font(.system(size: 10, weight: .semibold, design: .rounded).monospacedDigit())
                            .foregroundStyle(state.clock.isTimerRunning ? NotchTheme.amber : NotchTheme.emerald)
                            .contentTransition(.numericText())
                    } else if state.media.track.isPlaying || state.media.isAudioActiveOnSystem {
                        if state.media.track.hasContent {
                            MediaArtworkThumb(track: state.media.track, size: 15, cornerRadius: 3.5)
                        }
                        AudioEqualizerBars(isPlaying: true, color: NotchTheme.emerald, height: 9.5)
                    } else if !state.t3Code.activeRuns.isEmpty {
                        MiniCDSSpriteView(mood: .sipping, height: 22, interactive: false)
                    } else if state.spaces.isCurrentSpaceFullScreen, let current = state.spaces.currentSpace {
                        Text("\(current.index)")
                            .font(.system(size: 9.5, weight: .bold, design: .rounded))
                            .foregroundStyle(.black)
                            .frame(width: 15, height: 15)
                            .background(Circle().fill(NotchTheme.accent.opacity(0.85)))
                        if let app = current.primaryApp {
                            AppIconView(image: app.icon, size: 13.5, cornerRadius: 3)
                        }
                    }
                }
                .frame(width: wingWidth, alignment: .trailing)
                .padding(.trailing, 4)

                Color.clear
                    .frame(width: state.geometry.physicalNotchWidth + 8)

                // RIGHT WING
                HStack(spacing: 5) {
                    if state.t3Code.pendingApprovalsCount > 0 {
                        PulsingDot(color: NotchTheme.amber, size: 5)
                        Text("\(state.t3Code.pendingApprovalsCount)")
                            .font(.system(size: 9.5, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundStyle(NotchTheme.amber)
                            .contentTransition(.numericText())
                    } else if !state.t3Code.activeRuns.isEmpty {
                        PulsingDot(color: NotchTheme.emerald, size: 5)
                        Text("\(state.t3Code.activeThreads.count)")
                            .font(.system(size: 9.5, weight: .semibold, design: .rounded).monospacedDigit())
                            .foregroundStyle(Color.white.opacity(0.85))
                            .contentTransition(.numericText())
                    } else if state.todos.dueCount > 0 {
                        PulsingDot(color: NotchTheme.coral, size: 4.5)
                        Image(systemName: "bell.fill")
                            .font(.system(size: 9.5))
                            .foregroundStyle(NotchTheme.coral)
                    } else if state.spaces.isCurrentSpaceFullScreen && state.spaces.spaces.count > 1 {
                        HStack(spacing: 3) {
                            ForEach(state.spaces.spaces.prefix(5)) { sp in
                                Circle()
                                    .fill(sp.isCurrent ? NotchTheme.accent : Color.white.opacity(0.28))
                                    .frame(width: sp.isCurrent ? 5.5 : 4, height: sp.isCurrent ? 5.5 : 4)
                            }
                        }
                    }
                }
                .frame(width: wingWidth, alignment: .leading)
                .padding(.leading, 4)
            }
        }
        .frame(height: max(state.geometry.physicalNotchHeight, 32))
    }

    // MARK: - Expressive MiniCDS Illustrated Alert Card (Meetings / T3 / Timer / Reminders)

    private var unifiedAlertBannerContent: some View {
        let alert = state.activeAlert
        let warmTangerine = Color(red: 0.94, green: 0.64, blue: 0.34)
        let mood: MiniCDSMood = {
            switch alert?.kind {
            case .t3Completed: return .celebrate
            case .upcomingMeeting, .t3ApprovalNeeded, .reminderDue: return .waveTalk
            case .timerFinished: return .celebrate
            case .t3Failed: return .waveTalk
            default: return .idleChill
            }
        }()
        let tileColor: Color = {
            switch alert?.kind {
            case .upcomingMeeting: return Color(red: 0.96, green: 0.80, blue: 0.71) // Warm peach blush
            case .t3Completed: return Color(red: 0.74, green: 0.86, blue: 0.78)     // Sage mint
            case .t3ApprovalNeeded: return Color(red: 0.96, green: 0.86, blue: 0.68)
            case .t3Failed: return Color(red: 0.95, green: 0.74, blue: 0.72)
            case .timerFinished: return Color(red: 0.97, green: 0.82, blue: 0.68)
            case .reminderDue: return Color(red: 0.77, green: 0.73, blue: 0.87)     // Dusty lavender
            default: return Color(red: 0.96, green: 0.80, blue: 0.71)
            }
        }()
        let badgeSymbol: String = {
            switch alert?.kind {
            case .upcomingMeeting: return "calendar"
            case .timerFinished: return "timer"
            case .reminderDue: return "bell.fill"
            default: return "cpu"
            }
        }()

        return VStack(spacing: 0) {
            // Subtle top clearance for physical MacBook camera notch + dismiss button
            HStack {
                Spacer()
                Button {
                    state.dismissAlert()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 8.5, weight: .bold))
                        .foregroundStyle(Color.white.opacity(0.42))
                        .frame(width: 18, height: 18)
                        .background(Circle().fill(Color.white.opacity(0.08)))
                }
                .buttonStyle(NotchPressStyle())
                .padding(.trailing, 16)
            }
            .frame(height: max(28, state.geometry.physicalNotchHeight - 2))

            // Main Illustrated Card Layout (matching the warm companion card aesthetic!)
            HStack(spacing: 15) {
                MiniCDSBadgeTile(
                    mood: mood,
                    tileColor: tileColor,
                    badgeSymbol: badgeSymbol,
                    size: 64
                )

                VStack(alignment: .leading, spacing: 4) {
                    Text(alert?.headline ?? "Notification")
                        .font(.system(size: 15.5, weight: .bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)

                    Text(alert?.subtitle ?? "")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.55))
                        .lineLimit(1)

                    Spacer(minLength: 3)

                    // Warm tactile pill CTA right below subtitle
                    switch alert?.kind {
                    case .upcomingMeeting(let meeting):
                        Button {
                            state.calendar.openMeeting(meeting)
                            state.dismissAlert()
                        } label: {
                            HStack(spacing: 5.5) {
                                Image(systemName: "video.fill")
                                    .font(.system(size: 10.5, weight: .semibold))
                                Text(meeting.joinLabel)
                                    .font(.system(size: 12, weight: .semibold))
                            }
                            .foregroundStyle(Color(red: 0.10, green: 0.08, blue: 0.06))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 6)
                            .background(Capsule().fill(warmTangerine))
                        }
                        .buttonStyle(NotchPressStyle())

                    case .timerFinished:
                        HStack(spacing: 7) {
                            Button {
                                state.clock.snoozeTimerOneMinute()
                                state.dismissAlert()
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: "plus")
                                        .font(.system(size: 10, weight: .bold))
                                    Text("1 min")
                                        .font(.system(size: 11.5, weight: .semibold))
                                }
                                .foregroundStyle(.black)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 5.5)
                                .background(Capsule().fill(warmTangerine))
                            }
                            .buttonStyle(NotchPressStyle())

                            Button {
                                state.dismissAlert()
                            } label: {
                                Text("Done")
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .foregroundStyle(.white.opacity(0.85))
                                    .padding(.horizontal, 11)
                                    .padding(.vertical, 5.5)
                                    .background(Capsule().fill(Color.white.opacity(0.12)))
                            }
                            .buttonStyle(NotchPressStyle())
                        }

                    case .reminderDue(let todoID):
                        HStack(spacing: 7) {
                            Button {
                                state.todos.completeByID(todoID)
                                state.dismissAlert()
                            } label: {
                                HStack(spacing: 4.5) {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 10, weight: .bold))
                                    Text("Mark Done")
                                        .font(.system(size: 11.5, weight: .semibold))
                                }
                                .foregroundStyle(.black)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 5.5)
                                .background(Capsule().fill(Color(red: 0.67, green: 0.85, blue: 0.74)))
                            }
                            .buttonStyle(NotchPressStyle())

                            Button {
                                state.todos.snooze(todoID, minutes: 10)
                                state.dismissAlert()
                            } label: {
                                Text("10m")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(.white.opacity(0.85))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5.5)
                                    .background(Capsule().fill(Color.white.opacity(0.12)))
                            }
                            .buttonStyle(NotchPressStyle())
                        }

                    default:
                        Button {
                            state.t3Code.openT3Code()
                            state.dismissAlert()
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "cpu")
                                    .font(.system(size: 10.5, weight: .semibold))
                                Text(alert?.kind == .t3ApprovalNeeded ? "Respond in T3" : "Open T3 Code")
                                    .font(.system(size: 11.5, weight: .semibold))
                            }
                            .foregroundStyle(.black)
                            .padding(.horizontal, 13)
                            .padding(.vertical, 6)
                            .background(
                                Capsule()
                                    .fill(alert?.kind == .t3ApprovalNeeded ? warmTangerine : Color(red: 0.67, green: 0.86, blue: 0.74))
                            )
                        }
                        .buttonStyle(NotchPressStyle())
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 20)
            .padding(.top, 2)
            .padding(.bottom, 16)
        }
    }

    // MARK: - Live Keyboard Clean Shield Pill

    private var liveKeyboardCleanPillContent: some View {
        let clean = state.cleanMode
        return VStack(spacing: 0) {
            HStack {
                HStack(spacing: 6) {
                    PulsingDot(color: NotchTheme.accent, size: 5.5)
                    Text("Keyboard Locked")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(NotchTheme.accent)
                }
                .padding(.leading, 22)

                Spacer()

                Text(clean.isHoldingEsc ? "Keep holding Esc…" : "Hold Esc 1.5s to wake")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(clean.isHoldingEsc ? NotchTheme.accent : NotchTheme.subtleText)
                    .padding(.trailing, 20)
            }
            .frame(height: max(30, state.geometry.physicalNotchHeight))

            HStack(spacing: 12) {
                HStack(spacing: 8) {
                    Image(systemName: "keyboard.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(NotchTheme.accent)
                    Text(clean.formattedRemaining)
                        .font(.system(size: 18, weight: .semibold, design: .rounded).monospacedDigit())
                        .foregroundStyle(.white)
                        .contentTransition(.numericText(countsDown: true))
                }

                if clean.blockedEventsCount > 0 {
                    Text("\(clean.blockedEventsCount) blocked")
                        .font(.system(size: 10.5, weight: .semibold, design: .rounded).monospacedDigit())
                        .foregroundStyle(NotchTheme.amber)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(NotchTheme.amber.opacity(0.14), in: Capsule())
                }

                Spacer(minLength: 4)

                Button {
                    clean.extendActiveTimer(by: 30)
                } label: {
                    Text("+30s")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.88))
                        .padding(.horizontal, 9)
                        .frame(height: 26)
                        .background(Color.white.opacity(0.10), in: Capsule())
                }
                .buttonStyle(NotchPressStyle())

                HoldToUnlockButton(
                    progress: clean.unlockHoldProgress,
                    compact: true,
                    onPressChanged: { pressing in
                        if pressing { clean.beginButtonUnlockHold() }
                        else { clean.cancelButtonUnlockHold() }
                    }
                )
            }
            .padding(.horizontal, 20)
            .padding(.top, 6)
            .padding(.bottom, 13)
        }
    }

    // MARK: - Live Global Dictation Pill

    private var liveDictationPillContent: some View {
        VStack(spacing: 0) {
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
                .padding(.leading, 22)

                Spacer()

                HStack(spacing: 7) {
                    if state.dictation.isRecording {
                        Button {
                            state.cancelDictation()
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 9.5, weight: .bold))
                                .foregroundStyle(NotchTheme.subtleText)
                                .frame(width: 22, height: 22)
                                .background(Circle().fill(Color.white.opacity(0.09)))
                        }
                        .buttonStyle(NotchPressStyle())

                        Button {
                            state.toggleDictation()
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "arrow.down.doc.fill")
                                    .font(.system(size: 9, weight: .bold))
                                Text("Insert")
                                    .font(.system(size: 10, weight: .semibold))
                            }
                            .foregroundStyle(.black)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(NotchTheme.coral))
                        }
                        .buttonStyle(NotchPressStyle())
                    } else if state.dictation.needsAccessibilityForAutoPaste {
                        Button("Enable Auto-Type") {
                            state.menuBarApps.requestAccessibilityPermission()
                        }
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(NotchTheme.amber)
                        .buttonStyle(NotchPressStyle())
                    }
                }
                .padding(.trailing, 20)
            }
            .frame(height: max(32, state.geometry.physicalNotchHeight))

            HStack(spacing: 14) {
                HStack(alignment: .center, spacing: 2.5) {
                    ForEach(Array(state.dictation.waveformLevels.enumerated()), id: \.offset) { _, lvl in
                        Capsule()
                            .fill(state.dictation.isRecording ? NotchTheme.coral : NotchTheme.emerald)
                            .frame(width: 2.5, height: max(4, 26 * lvl))
                            .animation(.easeOut(duration: 0.09), value: lvl)
                    }
                }
                .frame(width: 44, height: 28)

                VStack(alignment: .leading, spacing: 2) {
                    if let status = state.dictation.statusMessage, !state.dictation.isRecording {
                        Text(status)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(Color.white.opacity(0.92))
                            .lineLimit(2)
                    } else if state.dictation.liveTranscript.isEmpty {
                        Text("Speak to dictate…")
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
            .padding(.horizontal, 22)
            .padding(.top, 9)
            .padding(.bottom, 15)
        }
    }

    // MARK: - Full-Screen Space Context Peek

    private var fullScreenSpacePeekContent: some View {
        VStack(spacing: 0) {
            HStack {
                if let current = state.spaces.currentSpace {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(NotchTheme.accent)
                            .frame(width: 5.5, height: 5.5)
                        Text("Space \(current.index)")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(Color.white.opacity(0.88))
                    }
                    .padding(.leading, 20)
                }
                Spacer()
                Text("Desktops")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(NotchTheme.subtleText)
                    .padding(.trailing, 20)
            }
            .frame(height: state.geometry.physicalNotchHeight)

            HStack(spacing: 7) {
                ForEach(state.spaces.spaces.prefix(6)) { space in
                    Button {
                        state.spaces.switchTo(space: space)
                    } label: {
                        HStack(spacing: 5.5) {
                            Text("\(space.index)")
                                .font(.system(size: 10, weight: .bold, design: .rounded).monospacedDigit())
                                .foregroundStyle(space.isCurrent ? .white : NotchTheme.subtleText)
                            if let app = space.primaryApp {
                                AppIconView(image: app.icon, size: 14.5, cornerRadius: 3.5)
                            }
                            Text(space.shortLabel)
                                .font(.system(size: 11, weight: space.isCurrent ? .semibold : .medium))
                                .foregroundStyle(space.isCurrent ? .white : Color.white.opacity(0.76))
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5.5)
                        .background(
                            Capsule()
                                .fill(space.isCurrent ? NotchTheme.accent.opacity(0.28) : Color.white.opacity(0.06))
                        )
                    }
                    .buttonStyle(NotchPressStyle())
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 5)
            .padding(.bottom, 12)
        }
    }

    // MARK: - Expanded Command Center

    private var expandedCommandCenter: some View {
        VStack(spacing: 0) {
            expandedHeaderBar
                .frame(height: max(NotchGeometry.toolbarHeight, state.geometry.physicalNotchHeight + 4))

            if !state.showsHome && !state.usesCompactPrompt && !state.isSearching && !state.showSettings {
                navigationBar
                    .padding(.top, 2)
            }

            ZStack {
                if state.showSettings {
                    SettingsInlineView(state: state)
                        .id("settings")
                        .transition(.opacity.combined(with: .offset(y: 4)))
                } else if state.isSearching {
                    QuickSearchView(state: state)
                        .id("search")
                        .transition(.opacity.combined(with: .offset(y: 4)))
                } else {
                    tabContentView
                        .id(state.activeTab)
                        .transition(.opacity.combined(with: .scale(scale: 0.985)))
                }
            }
            .animation(NotchMotion.tabSwitch, value: state.activeTab)
            .animation(NotchMotion.tabSwitch, value: state.showSettings)
            .animation(NotchMotion.tabSwitch, value: state.isSearching)
            .padding(.top, state.usesCompactPrompt ? 0 : (state.showsHome ? 6 : 12))
            .padding(.bottom, state.showsHome ? 10 : 16)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .padding(.horizontal, 32)
    }

    @ViewBuilder
    private var tabContentView: some View {
        switch state.activeTab {
        case .overview:
            OverviewView(state: state)
        case .drop:
            DropTabView(state: state)
        case .media:
            MediaTabView(state: state)
        case .agents:
            AgentsTabView(state: state)
        case .clock:
            ClockTabView(state: state)
        case .todos:
            TodosTabView(state: state)
        case .spaces:
            SpacesTabView(state: state)
        case .teleprompter:
            TeleprompterView(state: state)
        case .tray:
            TrayMonitorsTabView(state: state)
        case .system:
            SystemTabView(service: state.battery, usage: state.systemUsage, cleanMode: state.cleanMode, selected: $state.systemMetric)
        }
    }

    private var expandedHeaderBar: some View {
        HStack(spacing: 0) {
            HStack(spacing: 8) {
                if state.usesCompactPrompt {
                    Button { state.selectTab(.overview) } label: {
                        Label("Home", systemImage: "chevron.left")
                    }
                    .buttonStyle(NotchPressStyle())
                } else {
                    if state.activeTab != .system || state.showSettings || state.isSearching {
                        MiniCDSSpriteView(mood: state.t3Code.activeRuns.isEmpty ? .idleChill : .sipping,
                                          height: 29, interactive: true)
                    }
                    TimelineView(.everyMinute) { context in
                        HStack(spacing: 8) {
                            Button { state.selectTab(.clock) } label: {
                                Text(context.date, style: .time).monospacedDigit()
                            }
                            .buttonStyle(NotchPressStyle())
                            .help("Open clock")
                            if state.showsHome {
                                let reading = state.battery.reading
                                Button {
                                    state.systemMetric = .battery
                                    state.selectTab(.system)
                                } label: {
                                    Image(systemName: reading?.symbol ?? NotchTab.system.symbol)
                                        .symbolRenderingMode(.hierarchical)
                                        .font(.system(size: 14))
                                        .foregroundStyle(state.battery.hasWarning ? NotchTheme.amber : NotchTheme.secondaryText)
                                        .frame(width: 26, height: 26)
                                }
                                .buttonStyle(NotchPressStyle())
                                .help(reading.map { "Battery · \($0.level)% · \($0.status)" } ?? "Open System")
                                .accessibilityLabel(reading.map { "Battery, \($0.level) percent" } ?? "System")
                            }
                            if !state.clock.hasActiveClockForWings && !state.showsHome {
                                Text(context.date, format: .dateTime.weekday(.abbreviated).day().month(.abbreviated))
                                    .foregroundStyle(NotchTheme.subtleText)
                            }
                        }
                    }
                }
                if state.clock.hasActiveClockForWings && !state.showsHome {
                    Button { state.selectTab(.clock) } label: {
                        Label(state.clock.compactWingText, systemImage: state.clock.isTimerRunning ? "timer" : "stopwatch")
                            .foregroundStyle(NotchTheme.accent)
                            .monospacedDigit()
                            .contentTransition(.numericText())
                    }
                    .buttonStyle(NotchPressStyle())
                }
            }
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(.white)
            .lineLimit(1)
            .minimumScaleFactor(0.85)
            .frame(maxWidth: .infinity, alignment: .leading)

            Color.clear.frame(width: state.geometry.physicalNotchWidth + 8)

            HStack(spacing: state.usesCompactPrompt || state.showsHome ? 2 : 6) {
                HoverIconButton(symbol: "mic", helpText: "Dictate (⌃⌥D)") { state.toggleDictation() }
                HoverIconButton(symbol: "magnifyingglass", active: state.isSearching, helpText: "Search") {
                    if state.isSearching { state.closeSearch() } else { state.openSearch() }
                }
                HoverIconButton(symbol: state.isPinned ? "pin.fill" : "pin", active: state.isPinned,
                                helpText: state.isPinned ? "Unpin" : "Keep open") {
                    withAnimation(NotchMotion.micro) { state.isPinned.toggle() }
                }
                if !state.showsHome {
                    HoverIconButton(symbol: "gearshape", active: state.showSettings, helpText: "Preferences") {
                        if state.isSearching { state.closeSearch() }
                        if state.needsKeyboardFocus { state.releaseKeyboardFocus() }
                        state.teleprompter.isEditing = false
                        state.todos.isAddingNew = false
                        state.showSettings.toggle()
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
    }

    private var navigationBar: some View {
        HStack(spacing: 1.5) {
            ForEach(NotchTab.allCases) { tab in
                let selected = state.activeTab == tab
                Button { state.selectTab(tab) } label: {
                    HStack(spacing: 4) {
                        if selected {
                            Image(systemName: tab.symbol)
                                .font(.system(size: 10.5, weight: .medium))
                        }
                        Text(tab.title)
                            .font(.system(size: 11, weight: selected ? .semibold : .medium))
                            .lineLimit(1)
                    }
                    .foregroundStyle(selected ? .black : (hoveredTab == tab ? .white : NotchTheme.secondaryText))
                    .frame(width: selected ? 76 : nil)
                    .frame(maxWidth: selected ? 76 : .infinity)
                    .frame(height: 30)
                    .background {
                        if selected {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(NotchTheme.accent)
                                .matchedGeometryEffect(id: "selection", in: tabNamespace)
                        } else if hoveredTab == tab {
                            RoundedRectangle(cornerRadius: 10, style: .continuous).fill(NotchTheme.softSurfaceHover)
                        }
                    }
                    .overlay(alignment: .topTrailing) {
                        if !selected, let color = indicator(for: tab) {
                            Circle().fill(color).frame(width: 5, height: 5).padding(3)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(NotchPressStyle())
                .accessibilityLabel(tab.title)
                .accessibilityAddTraits(selected ? .isSelected : [])
                .onHover { inside in
                    if inside { hoveredTab = tab } else if hoveredTab == tab { hoveredTab = nil }
                }
            }
        }
        .padding(3)
        .background(NotchTheme.graphite, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
    }

    private func indicator(for tab: NotchTab) -> Color? {
        switch tab {
        case .drop where state.fileDrop.isProcessing: NotchTheme.amber
        case .drop where !state.fileDrop.items.isEmpty: NotchTheme.accent
        case .system where state.battery.hasWarning: NotchTheme.amber
        case .agents where state.t3Code.pendingApprovalsCount > 0 || !state.t3Code.lowLimits.isEmpty: NotchTheme.amber
        case .agents where !state.t3Code.activeRuns.isEmpty: NotchTheme.emerald
        case .clock where state.clock.hasActiveClockForWings: NotchTheme.amber
        case .todos where state.todos.dueCount > 0: NotchTheme.coral
        default: nil
        }
    }
}
