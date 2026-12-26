import SwiftUI

struct AgentsTabView: View {
    @Bindable var state: NotchState

    var body: some View {
        HStack(spacing: 14) {
            // LEFT: Apple-Watch Ring Style Provider Usage Limits
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Text("Usage Limits")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.92))
                    Spacer()
                    Button {
                        state.t3Code.refresh()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(NotchTheme.subtleText)
                            .frame(width: 20, height: 18)
                    }
                    .buttonStyle(.plain)
                    .help("Refresh T3 Code cache")
                }

                if state.t3Code.providerLimits.isEmpty {
                    Spacer()
                    VStack(spacing: 4) {
                        Image(systemName: "gauge.with.dots.needle.33percent")
                            .font(.system(size: 18))
                            .foregroundStyle(NotchTheme.subtleText)
                        Text("No cached T3 limits")
                            .font(.system(size: 10.5))
                            .foregroundStyle(NotchTheme.subtleText)
                    }
                    .frame(maxWidth: .infinity)
                    Spacer()
                } else {
                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(spacing: 8) {
                            ForEach(state.t3Code.providerLimits) { provider in
                                ProviderQuotaGaugeCard(provider: provider)
                            }
                        }
                    }
                }
            }
            .frame(width: 242)

            Rectangle()
                .fill(NotchTheme.hairline)
                .frame(width: 0.5)
                .padding(.vertical, 2)

            // RIGHT: Live Agent Activity & Recent Progress
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    if !state.t3Code.activeRuns.isEmpty {
                        PulsingDot(color: NotchTheme.emerald, size: 5.5)
                        Text("\(state.t3Code.activeRuns.count) Active")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(.white)
                    } else {
                        Text("Agent Activity")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.92))
                    }

                    Spacer()

                    Button {
                        state.t3Code.openT3Code()
                    } label: {
                        HStack(spacing: 3) {
                            Text("Open T3")
                                .font(.system(size: 9.5, weight: .semibold))
                            Image(systemName: "arrow.up.right")
                                .font(.system(size: 8, weight: .bold))
                        }
                        .foregroundStyle(NotchTheme.appleBlue)
                        .padding(.horizontal, 7.5)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(NotchTheme.appleBlue.opacity(0.15)))
                    }
                    .buttonStyle(.plain)
                }

                if state.t3Code.pendingApprovalsCount > 0 {
                    Button {
                        state.t3Code.openT3Code()
                    } label: {
                        HStack(spacing: 6) {
                            PulsingDot(color: NotchTheme.amber, size: 5)
                            Text("\(state.t3Code.pendingApprovalsCount) awaiting your input")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(NotchTheme.amber)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(NotchTheme.amber.opacity(0.8))
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(NotchTheme.amber.opacity(0.14))
                        )
                    }
                    .buttonStyle(.plain)
                }

                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 5) {
                        ForEach(state.t3Code.activeRuns) { run in
                            AgentActivityRow(run: run) {
                                state.t3Code.openT3Code()
                            }
                        }
                        ForEach(state.t3Code.recentRuns.prefix(state.t3Code.activeRuns.isEmpty ? 4 : 2)) { run in
                            AgentActivityRow(run: run) {
                                state.t3Code.openT3Code()
                            }
                        }
                        if state.t3Code.activeRuns.isEmpty && state.t3Code.recentRuns.isEmpty {
                            Text("No recent T3 Code runs.")
                                .font(.system(size: 11))
                                .foregroundStyle(NotchTheme.subtleText)
                                .frame(maxWidth: .infinity, alignment: .center)
                                .padding(.top, 36)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity)
        }
    }
}

private struct ProviderQuotaGaugeCard: View {
    let provider: T3ProviderLimit

    private var highlightWindow: T3UsageWindow? {
        // Highlight whichever window has higher pressure (or primary session if tied)
        provider.windows.max(by: { $0.usedPercent < $1.usedPercent }) ?? provider.primaryWindow
    }

    private var displayWindows: [T3UsageWindow] {
        // Prefer Session & Weekly primary windows cleanly
        let session = provider.windows.first(where: { $0.kind == "session" })
        let weekly = provider.windows.first(where: { $0.kind == "weekly" })
        var list: [T3UsageWindow] = []
        if let s = session { list.append(s) }
        if let w = weekly { list.append(w) }
        if list.isEmpty { list = Array(provider.windows.prefix(2)) }
        return list
    }

    var body: some View {
        HStack(spacing: 11) {
            // Circular Apple-style Usage Ring
            let pct = highlightWindow?.usedPercent ?? 0
            let ringColor = NotchTheme.usageColor(for: pct)

            ZStack {
                Circle()
                    .stroke(Color.white.opacity(0.10), lineWidth: 3.8)

                Circle()
                    .trim(from: 0, to: max(0.02, CGFloat(pct / 100.0)))
                    .stroke(
                        ringColor,
                        style: StrokeStyle(lineWidth: 3.8, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))

                Text("\(Int(pct.rounded()))%")
                    .font(.system(size: 10, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(.white)
            }
            .frame(width: 40, height: 40)

            // Provider details & Session / Weekly breakdown
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline) {
                    Text(provider.displayName)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Spacer()
                    if let highlight = highlightWindow, let reset = highlight.resetCountdown {
                        Text("↻ \(reset)")
                            .font(.system(size: 9, weight: .medium, design: .rounded).monospacedDigit())
                            .foregroundStyle(NotchTheme.subtleText)
                    }
                }

                if displayWindows.isEmpty {
                    Text(provider.needsUsageAccess ? "Enable in T3 settings" : "No windows")
                        .font(.system(size: 9.5))
                        .foregroundStyle(NotchTheme.subtleText)
                } else {
                    VStack(spacing: 3.5) {
                        ForEach(displayWindows) { win in
                            HStack(spacing: 6) {
                                Text(shortWindowLabel(win))
                                    .font(.system(size: 9.5, weight: .medium))
                                    .foregroundStyle(NotchTheme.subtleText)
                                    .frame(width: 40, alignment: .leading)

                                GeometryReader { geo in
                                    ZStack(alignment: .leading) {
                                        Capsule().fill(Color.white.opacity(0.10))
                                        Capsule()
                                            .fill(NotchTheme.usageColor(for: win.usedPercent))
                                            .frame(width: max(3, geo.size.width * (win.usedPercent / 100.0)))
                                    }
                                }
                                .frame(height: 3.5)

                                Text("\(Int(win.usedPercent.rounded()))%")
                                    .font(.system(size: 9.5, weight: .semibold, design: .rounded).monospacedDigit())
                                    .foregroundStyle(Color.white.opacity(0.84))
                                    .frame(width: 26, alignment: .trailing)
                            }
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8.5)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(NotchTheme.softSurface)
        )
    }

    private func shortWindowLabel(_ win: T3UsageWindow) -> String {
        if win.kind == "session" { return "5h" }
        if win.kind == "weekly" { return "Week" }
        return win.label
    }
}

private struct AgentActivityRow: View {
    let run: T3AgentRun
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Group {
                    if run.hasPendingApproval {
                        PulsingDot(color: NotchTheme.amber, size: 5.5)
                    } else if run.isRunning {
                        PulsingDot(color: NotchTheme.emerald, size: 5.5)
                    } else if run.status == "completed" {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(Color.white.opacity(0.38))
                    } else if run.status == "failed" {
                        Image(systemName: "exclamationmark.circle.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(NotchTheme.coral)
                    } else {
                        Image(systemName: "minus.circle.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(Color.white.opacity(0.26))
                    }
                }
                .frame(width: 14)

                VStack(alignment: .leading, spacing: 2) {
                    Text(run.threadTitle)
                        .font(.system(size: 11, weight: run.isRunning ? .semibold : .medium))
                        .foregroundStyle(run.isRunning ? .white : Color.white.opacity(0.86))
                        .lineLimit(1)

                    HStack(spacing: 5) {
                        Text(run.projectTitle)
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundStyle(NotchTheme.subtleText)
                            .lineLimit(1)
                        Text("·")
                            .foregroundStyle(Color.white.opacity(0.25))
                        Text(run.cleanProviderName)
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundStyle(Color.white.opacity(0.62))
                    }
                }

                Spacer(minLength: 4)

                if run.isRunning {
                    Text(run.elapsedText.isEmpty ? "Live" : run.elapsedText)
                        .font(.system(size: 9.5, weight: .semibold, design: .rounded).monospacedDigit())
                        .foregroundStyle(NotchTheme.emerald)
                        .padding(.horizontal, 6.5)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(NotchTheme.emerald.opacity(0.15)))
                } else {
                    Text(run.elapsedText.isEmpty ? run.status.capitalized : run.elapsedText)
                        .font(.system(size: 9.5, weight: .medium, design: .rounded).monospacedDigit())
                        .foregroundStyle(NotchTheme.subtleText)
                }
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 6.5)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(
                        run.isRunning
                            ? NotchTheme.emerald.opacity(isHovering ? 0.16 : 0.10)
                            : (isHovering ? Color.white.opacity(0.08) : Color.white.opacity(0.035))
                    )
            )
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
    }
}
