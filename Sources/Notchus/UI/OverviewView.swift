import SwiftUI

struct OverviewView: View {
    let state: NotchState
    @State private var showingTools = false

    var body: some View {
        VStack(spacing: 8) {
            ZStack {
                if showingTools {
                    tools
                } else {
                    instruments
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(NotchTheme.graphite)
            .clipShape(RoundedRectangle(cornerRadius: 17, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 17, style: .continuous)
                    .strokeBorder(.white.opacity(0.10), lineWidth: 0.6)
                    .allowsHitTesting(false)
            }

            HStack(spacing: 16) {
                HStack(spacing: 5) {
                    playPause
                    mediaLink
                }
                Spacer(minLength: 0)
                HStack(spacing: 6) {
                    Button {
                        state.selectTab(.drop)
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "tray.and.arrow.down.fill")
                                .font(.system(size: 11, weight: .semibold))
                            Text("Drop")
                                .font(.system(size: 12, weight: .medium))
                        }
                        .foregroundStyle(state.fileDrop.items.isEmpty ? .white : NotchTheme.accent)
                        .padding(.horizontal, 11)
                        .frame(height: 30)
                        .background(NotchTheme.softSurfaceHover, in: Capsule())
                    }
                    .buttonStyle(NotchPressStyle())
                    .help("Drop any file & browse recent screenshots")

                    Button {
                        withAnimation(NotchMotion.tabSwitch) { showingTools.toggle() }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: showingTools ? "chevron.left" : "square.grid.2x2")
                            Text(showingTools ? "Back" : "All tools")
                        }
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(showingTools ? NotchTheme.accent : .white)
                        .frame(width: 92, height: 30)
                        .background(NotchTheme.softSurfaceHover, in: Capsule())
                    }
                    .buttonStyle(NotchPressStyle())
                }
            }
            .padding(.horizontal, 4)
        }
    }

    private var instruments: some View {
        HStack(spacing: 0) {
            HomeInstrument(state: state)

            Rectangle().fill(.white.opacity(0.1)).frame(width: 1).padding(.vertical, 17)
            VStack(spacing: 0) {
                let approvals = state.t3Code.pendingApprovalsCount
                let threads = state.t3Code.activeThreads
                let current = threads.first(where: \.hasPendingApproval) ?? threads.first
                let warning = state.limitNotices.isEmpty ? state.t3Code.lowLimits.first : nil
                let due = state.todos.dueCount
                let remaining = state.todos.remainingCount
                status(.agents,
                       value: approvals > 0 ? "\(approvals) waiting" : (threads.isEmpty ? "Idle" : "\(threads.count) active"),
                       color: approvals > 0 ? NotchTheme.amber : (threads.isEmpty ? NotchTheme.subtleText : NotchTheme.accent),
                       detail: current?.threadTitle, warning: warning)
                    .help((state.t3Code.lowLimits.map(\.summary) + threads.map(\.threadTitle)).joined(separator: "\n"))
                Rectangle().fill(NotchTheme.hairline).frame(height: 1).padding(.horizontal, 10)
                status(.todos,
                       value: due > 0 ? "\(due) due" : (remaining > 0 ? "\(remaining) open" : "Clear"),
                       color: due > 0 ? NotchTheme.amber : NotchTheme.secondaryText)
            }
            .frame(width: 193)
            .padding(10)
        }
        .background {
            ContourField()
                .mask(LinearGradient(colors: [.white, .white, .clear, .clear],
                                     startPoint: .leading, endPoint: .trailing))
        }
    }

    private func status(_ tab: NotchTab, value: String, color: Color,
                        detail: String? = nil, warning: T3LowLimit? = nil) -> some View {
        Button { state.selectTab(tab) } label: {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 7) {
                    Image(systemName: warning == nil ? tab.symbol : "exclamationmark.triangle.fill")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(warning == nil ? NotchTheme.secondaryText : NotchTheme.amber)
                        .frame(width: 17)
                    Text(tab == .agents ? "Threads" : tab.title)
                        .font(.system(size: 13, weight: .medium))
                    Spacer(minLength: 3)
                    Text(value)
                        .font(.system(size: 12, weight: .medium).monospacedDigit())
                        .foregroundStyle(color)
                        .minimumScaleFactor(0.83)
                        .contentTransition(.numericText())
                }
                if let detail {
                    Text(detail)
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(NotchTheme.secondaryText)
                }
                if let warning {
                    Text("\(warning.provider) · \(warning.remainingText) left")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(NotchTheme.amber)
                }
            }
            .lineLimit(1)
            .padding(.horizontal, 9)
            .frame(maxHeight: .infinity)
        }
        .buttonStyle(InstrumentButtonStyle())
    }

    private var playPause: some View {
        let playing = state.media.track.isPlaying || state.media.isAudioActiveOnSystem
        let label = playing ? "Pause" : "Play"
        return Button { state.media.togglePlayPause() } label: {
            Image(systemName: playing ? "pause.fill" : "play.fill")
                .font(.system(size: 12, weight: .semibold))
                .offset(x: playing ? 0 : 1)
                .foregroundStyle(.black)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 30, height: 30)
                .background(.white, in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(NotchPressStyle(scale: 0.9))
        .accessibilityLabel(label)
        .help(label)
    }

    private var mediaLink: some View {
        let track = state.media.track
        let playing = track.isPlaying || state.media.isAudioActiveOnSystem
        return Button { state.selectTab(.media) } label: {
            HStack(spacing: 9) {
                if playing {
                    AudioEqualizerBars(isPlaying: true, color: NotchTheme.accent, height: 13)
                } else {
                    Image(systemName: "music.note")
                }
                Text(track.hasContent ? track.title : (playing ? "Audio playing" : "Media"))
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(NotchTheme.secondaryText)
            .padding(.horizontal, 6)
            .frame(height: 30)
            .contentShape(Rectangle())
        }
        .buttonStyle(NotchPressStyle(scale: 0.98))
        .help("Open media player")
        .accessibilityHint("Opens the media player")
    }

    private var tools: some View {
        Grid(horizontalSpacing: 4, verticalSpacing: 2) {
            GridRow {
                ForEach([NotchTab.drop, .media, .agents, .clock, .todos, .system]) { tab in
                    tool(tab.symbol, tab.title) { state.selectTab(tab) }
                }
            }
            GridRow {
                ForEach([NotchTab.spaces, .teleprompter, .tray]) { tab in
                    tool(tab.symbol, tab.title) { state.selectTab(tab) }
                }
                tool("mic", "Dictate") { state.toggleDictation() }
                tool("gearshape", "Settings") { state.showSettings = true }
                tool("doc.on.clipboard", "Paste") {
                    state.selectTab(.drop)
                    state.fileDrop.pasteFromClipboard()
                }
            }
        }
        .padding(6)
    }

    private func tool(_ symbol: String, _ name: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: symbol).font(.system(size: 14, weight: .medium)).frame(height: 17)
                Text(name).font(.system(size: 11, weight: .medium))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .accessibilityLabel(name)
        .buttonStyle(InstrumentButtonStyle())
    }
}

private struct InstrumentButtonStyle: ButtonStyle {
    @State private var hovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(hovered ? NotchTheme.accent : .white)
            .background(hovered ? NotchTheme.softSurface : .clear, in: RoundedRectangle(cornerRadius: 11))
            .contentShape(Rectangle())
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .onHover { hovered = $0 }
            .animation(NotchMotion.micro, value: hovered)
            .animation(NotchMotion.micro, value: configuration.isPressed)
    }
}

private struct HomeInstrument: View {
    let state: NotchState
    private var clock: TimerStopwatchService { state.clock }
    private var space: DesktopSpace? { state.spaces.currentSpace }

    var body: some View {
        Button {
            if clock.hasActiveClockForWings {
                clock.subMode = clock.isTimerRunning ? .timer : .stopwatch
                state.selectTab(.clock)
            } else {
                state.selectTab(.spaces)
            }
        } label: {
            HStack(spacing: 13) {
                if clock.hasActiveClockForWings {
                    let timer = clock.isTimerRunning
                    let progress = timer ? clock.timerProgress : clock.stopwatchElapsed.truncatingRemainder(dividingBy: 60) / 60
                    InstrumentDial(progress: progress, accent: timer ? NotchTheme.amber : NotchTheme.accent) {
                        Image(systemName: timer ? "timer" : "stopwatch")
                            .font(.system(size: 25, weight: .medium))
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(timer ? clock.timerLabel : "Stopwatch")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(NotchTheme.secondaryText)
                        Text(clock.compactWingText)
                            .font(.system(size: 28, weight: .medium, design: .rounded).monospacedDigit())
                            .minimumScaleFactor(0.68)
                            .contentTransition(.numericText(countsDown: timer))
                    }
                } else {
                    let index = space?.index ?? 0
                    let total = state.spaces.spaces.filter { $0.displayIndex == space?.displayIndex }.count
                    InstrumentDial(progress: Double(index) / Double(max(total, 1)), accent: NotchTheme.accent) {
                        VStack(spacing: 0) {
                            Text(index == 0 ? "–" : String(format: "%02d", index))
                                .font(.system(size: 29, weight: .medium, design: .rounded).monospacedDigit())
                                .contentTransition(.numericText())
                            Text("SPACE").font(.system(size: 9, weight: .semibold, design: .monospaced))
                                .tracking(1.2).foregroundStyle(NotchTheme.accent)
                        }
                    }
                    VStack(alignment: .leading, spacing: 5) {
                        Text(space == nil ? "Mission Control" : (space?.isFullScreen == true ? "Full screen" : "Desktop"))
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(NotchTheme.secondaryText)
                        Text(space?.shortLabel ?? "Spaces")
                            .font(.system(size: 19, weight: .semibold))
                            .minimumScaleFactor(0.8)
                    }
                }
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .padding(.horizontal, 10)
        }
        .buttonStyle(InstrumentButtonStyle())
        .padding(5)
        .help(clock.hasActiveClockForWings ? "Open clock" : "Show all spaces")
    }
}

/// The illuminated portion indicates the current desktop index or clock progress.
private struct InstrumentDial<Content: View>: View {
    let progress: Double
    let accent: Color
    @ViewBuilder let content: () -> Content

    var body: some View {
        ZStack {
            Canvas { context, size in
                let center = CGPoint(x: size.width / 2, y: size.height / 2)
                let radius = size.width / 2 - 2
                let fraction = min(1, max(0, progress))
                for i in 0...48 {
                    let position = CGFloat(i) / 48
                    let angle = (135 + position * 270) * .pi / 180
                    let major = i.isMultiple(of: 6)
                    let lit = position <= fraction && fraction > 0
                    let inner = radius - (major ? 9 : 5)
                    var tick = Path()
                    tick.move(to: CGPoint(x: center.x + inner * cos(angle), y: center.y + inner * sin(angle)))
                    tick.addLine(to: CGPoint(x: center.x + radius * cos(angle), y: center.y + radius * sin(angle)))
                    context.stroke(tick, with: .color(lit ? accent : .white.opacity(0.22)),
                                   style: StrokeStyle(lineWidth: major ? 2 : 1.25, lineCap: .round))
                }
                let angle = (135 + fraction * 270) * Double.pi / 180
                let position = CGPoint(x: center.x + radius * cos(angle), y: center.y + radius * sin(angle))
                context.fill(Path(ellipseIn: CGRect(x: position.x - 3, y: position.y - 3, width: 6, height: 6)),
                             with: .color(accent))
            }
            .accessibilityHidden(true)
            content()
        }
        .frame(width: 86, height: 86)
        .offset(y: 4)
    }
}

private struct ContourField: View {
    var body: some View {
        Canvas { context, size in
            let center = CGPoint(x: 54, y: size.height / 2)
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .radialGradient(
                Gradient(colors: [NotchTheme.accent.opacity(0.18), .clear]),
                center: center, startRadius: 0, endRadius: 210))
            for i in 0..<26 {
                var contour = Path()
                let layer = CGFloat(i)
                for x in stride(from: 0.0, through: size.width * 0.7, by: 3) {
                    let rise: CGFloat = sin(x / 48 + layer / 9) * 14
                    let wave: CGFloat = rise + cos(x / 29 - layer / 6) * 8
                    let point = CGPoint(x: x, y: size.height - 45 + layer * 3.6 + wave)
                    if x == 0 { contour.move(to: point) } else { contour.addLine(to: point) }
                }
                context.stroke(contour, with: .color(NotchTheme.accent.opacity(0.14)), lineWidth: 0.6)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
