import SwiftUI

struct AgentsTabView: View {
    @Bindable var state: NotchState

    var body: some View {
        HStack(spacing: 18) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 6) {
                    Text("Usage limits")
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.92))
                    Spacer()
                    Button {
                        state.t3Code.refresh()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(NotchTheme.subtleText)
                            .frame(width: 22, height: 20)
                    }
                    .buttonStyle(NotchPressStyle())
                    .help("Refresh T3 Code cache")
                }

                if state.t3Code.providerLimits.isEmpty {
                    Spacer()
                    VStack(spacing: 5) {
                        Image(systemName: "gauge.with.dots.needle.33percent")
                            .font(.system(size: 20))
                            .foregroundStyle(NotchTheme.subtleText)
                        Text("No cached T3 limits")
                            .font(.system(size: 11))
                            .foregroundStyle(NotchTheme.subtleText)
                    }
                    .frame(maxWidth: .infinity)
                    Spacer()
                } else {
                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(spacing: 10) {
                            ForEach(state.t3Code.providerLimits) { provider in
                                ProviderUsage(provider: provider, lowLimits: state.t3Code.lowLimits)
                            }
                        }
                    }
                }
            }
            .frame(width: 266)

            Rectangle()
                .fill(NotchTheme.hairline)
                .frame(width: 0.5)
                .padding(.vertical, 4)

            // RIGHT: Live Agent Activity & Recent Progress
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 6) {
                    if !state.t3Code.activeRuns.isEmpty {
                        PulsingDot(color: NotchTheme.emerald, size: 5.5)
                        Text("\(state.t3Code.activeThreads.count) active")
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(.white)
                    } else {
                        Text("Agent activity")
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.92))
                    }

                    Spacer()

                    Button {
                        state.t3Code.openT3Code()
                    } label: {
                        HStack(spacing: 3.5) {
                            Text("Open T3")
                                .font(.system(size: 10, weight: .semibold))
                            Image(systemName: "arrow.up.right")
                                .font(.system(size: 8.5, weight: .bold))
                        }
                        .foregroundStyle(NotchTheme.accent)
                        .padding(.horizontal, 8.5)
                        .padding(.vertical, 3.5)
                        .background(Capsule().fill(NotchTheme.accent.opacity(0.15)))
                    }
                    .buttonStyle(NotchPressStyle())
                }

                if state.t3Code.pendingApprovalsCount > 0 {
                    Button {
                        state.t3Code.openT3Code()
                    } label: {
                        HStack(spacing: 6) {
                            PulsingDot(color: NotchTheme.amber, size: 5)
                            Text("\(state.t3Code.pendingApprovalsCount) awaiting your input")
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(NotchTheme.amber)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(NotchTheme.amber.opacity(0.8))
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .fill(NotchTheme.amber.opacity(0.14))
                        )
                    }
                    .buttonStyle(NotchPressStyle())
                }

                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 6.5) {
                        ForEach(state.t3Code.activeThreads) { run in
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
                                .font(.system(size: 11.5))
                                .foregroundStyle(NotchTheme.subtleText)
                                .frame(maxWidth: .infinity, alignment: .center)
                                .padding(.top, 40)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity)
        }
    }
}

private struct ProviderUsage: View {
    let provider: T3ProviderLimit
    let lowLimits: [T3LowLimit]
    @State private var expanded = false

    private var summary: [T3UsageWindow] {
        var result = Array(provider.windows.prefix(2))
        if let session = provider.primaryWindow, let weekly = provider.weeklyWindow, session.id != weekly.id {
            result = [session, weekly]
        }
        for window in provider.windows where !result.contains(window) && isLow(window) {
            result.append(window)
        }
        return result
    }

    private func isLow(_ window: T3UsageWindow) -> Bool {
        lowLimits.contains { $0.id == window.id }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(provider.displayName)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
                if let low = lowLimits.first(where: { provider.windows.contains($0.window) }) {
                    Text("\(low.remainingText) left")
                        .foregroundStyle(NotchTheme.amber)
                        .help(low.summary)
                }
                Spacer()
                if provider.windows.count > summary.count {
                    Button {
                        withAnimation(NotchMotion.tabSwitch) { expanded.toggle() }
                    } label: {
                        HStack(spacing: 4) {
                            Text(expanded ? "Less" : "+\(provider.windows.count - summary.count) more")
                            Image(systemName: expanded ? "chevron.up" : "chevron.down")
                                .font(.system(size: 9))
                        }
                        .foregroundStyle(NotchTheme.accent)
                    }
                    .buttonStyle(NotchPressStyle())
                }
            }
            if provider.windows.isEmpty {
                Text(provider.needsUsageAccess ? "Enable usage in T3 Code" : "Usage unavailable")
                    .foregroundStyle(NotchTheme.subtleText)
            }
            ForEach(expanded ? provider.windows : summary) { window in
                HStack(spacing: 6) {
                    let wide = expanded || summary.count > 2 || window.label.count > 8
                    Text(wide ? window.label : (window.kind == "weekly" ? "Week" : window.label))
                        .frame(width: wide ? 83 : 48, alignment: .leading)
                        .lineLimit(wide ? 2 : 1)
                        .help(window.label)
                    UsageMeter(percent: window.usedPercent)
                    Text("\(Int(window.usedPercent.rounded()))%")
                        .frame(width: 34, alignment: .trailing)
                        .foregroundStyle(isLow(window) ? NotchTheme.amber : .white)
                        .help("Usage · \(Int(window.remainingPercent))% left")
                    HStack(spacing: 3) {
                        if let reset = window.resetCountdown {
                            Image(systemName: "arrow.clockwise").font(.system(size: 9))
                            Text(reset)
                        }
                    }
                    .frame(width: 62, alignment: .trailing)
                    .lineLimit(1)
                    .minimumScaleFactor(0.82)
                    .help("Time until reset")
                }
                .accessibilityElement(children: .combine)
            }
        }
        .font(.system(size: 11, weight: .medium).monospacedDigit())
        .foregroundStyle(NotchTheme.secondaryText)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 12)
        .padding(.vertical, 11)
        .background(NotchTheme.graphite, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
    }
}

private struct AgentActivityRow: View {
    let run: T3AgentRun
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                Group {
                    if run.hasPendingApproval {
                        PulsingDot(color: NotchTheme.amber, size: 5.5)
                    } else if run.isRunning {
                        PulsingDot(color: NotchTheme.emerald, size: 5.5)
                    } else if run.status == "completed" {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 11.5))
                            .foregroundStyle(Color.white.opacity(0.38))
                    } else if run.status == "failed" {
                        Image(systemName: "exclamationmark.circle.fill")
                            .font(.system(size: 11.5))
                            .foregroundStyle(NotchTheme.coral)
                    } else {
                        Image(systemName: "minus.circle.fill")
                            .font(.system(size: 11.5))
                            .foregroundStyle(Color.white.opacity(0.26))
                    }
                }
                .frame(width: 15)

                VStack(alignment: .leading, spacing: 2.5) {
                    Text(run.threadTitle)
                        .font(.system(size: 12.5, weight: run.isRunning ? .semibold : .medium))
                        .foregroundStyle(run.isRunning ? .white : Color.white.opacity(0.88))
                        .lineLimit(1)

                    HStack(spacing: 5) {
                        Text(run.projectTitle)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(NotchTheme.subtleText)
                            .lineLimit(1)
                        Text("·")
                            .foregroundStyle(Color.white.opacity(0.25))
                        Text(run.cleanProviderName)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(Color.white.opacity(0.62))
                    }
                }

                Spacer(minLength: 4)

                if run.isRunning {
                    Text(run.elapsedText.isEmpty ? "Live" : run.elapsedText)
                        .font(.system(size: 10.5, weight: .semibold, design: .rounded).monospacedDigit())
                        .foregroundStyle(NotchTheme.emerald)
                        .contentTransition(.numericText())
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2.5)
                        .background(Capsule().fill(NotchTheme.emerald.opacity(0.15)))
                } else {
                    Text(run.elapsedText.isEmpty ? run.status.capitalized : run.elapsedText)
                        .font(.system(size: 10.5, weight: .medium, design: .rounded).monospacedDigit())
                        .foregroundStyle(NotchTheme.subtleText)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7.5)
            .background(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(
                        run.isRunning
                            ? NotchTheme.emerald.opacity(isHovering ? 0.16 : 0.10)
                            : (isHovering ? Color.white.opacity(0.08) : NotchTheme.softSurface)
                    )
            )
        }
        .buttonStyle(NotchPressStyle(scale: 0.97))
        .onHover { h in
            withAnimation(NotchMotion.micro) {
                isHovering = h
            }
        }
    }
}
