import SwiftUI

struct CleanModeView: View {
    @Bindable var service: CleanModeService

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if service.isActive {
                activeCleaningView
            } else {
                setupView
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onAppear {
            service.refreshAccessibilityStatus()
        }
    }

    private var setupView: some View {
        VStack(alignment: .leading, spacing: 9) {
            // 3 Mode Cards
            HStack(spacing: 7) {
                ForEach(CleanModeTarget.allCases) { target in
                    modeCard(target)
                }
            }

            // Timer Presets + Stepper
            HStack(spacing: 5) {
                Image(systemName: "timer")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(NotchTheme.subtleText)

                ForEach(CleanModeService.presets, id: \.seconds) { preset in
                    let selected = service.durationSeconds == preset.seconds
                    Button {
                        withAnimation(NotchMotion.micro) {
                            service.durationSeconds = preset.seconds
                        }
                    } label: {
                        Text(preset.label)
                            .font(.system(size: 11, weight: selected ? .semibold : .medium).monospacedDigit())
                            .foregroundStyle(selected ? .black : NotchTheme.secondaryText)
                            .padding(.horizontal, 8)
                            .frame(height: 24)
                            .background(selected ? NotchTheme.accent : Color.white.opacity(0.07), in: Capsule())
                    }
                    .buttonStyle(NotchPressStyle())
                }

                Spacer(minLength: 2)

                HStack(spacing: 4) {
                    Button {
                        service.adjustDuration(by: -15)
                    } label: {
                        Image(systemName: "minus")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 22, height: 22)
                            .background(Color.white.opacity(0.08), in: Circle())
                    }
                    .buttonStyle(NotchPressStyle())

                    Text(service.formattedSelectedDuration)
                        .font(.system(size: 11.5, weight: .semibold, design: .rounded).monospacedDigit())
                        .foregroundStyle(.white)
                        .frame(minWidth: 34)

                    Button {
                        service.adjustDuration(by: 15)
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 22, height: 22)
                            .background(Color.white.opacity(0.08), in: Circle())
                    }
                    .buttonStyle(NotchPressStyle())
                }
            }

            Spacer(minLength: 0)

            // Action CTA + Accessibility prompt if needed
            HStack(spacing: 8) {
                Button {
                    service.start()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: service.selectedTarget.symbol)
                            .font(.system(size: 12, weight: .semibold))
                        Text(startButtonTitle)
                            .font(.system(size: 12.5, weight: .semibold))
                    }
                    .foregroundStyle(.black)
                    .padding(.horizontal, 14)
                    .frame(height: 32)
                    .background(NotchTheme.accent, in: Capsule())
                }
                .buttonStyle(NotchPressStyle())

                if service.selectedTarget.blocksKeyboard && !service.accessibilityGranted {
                    Button {
                        service.requestAccessibilityPermission()
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "hand.raised.fill")
                                .font(.system(size: 10.5, weight: .semibold))
                            Text("Enable Key Lock")
                                .font(.system(size: 11, weight: .semibold))
                        }
                        .foregroundStyle(NotchTheme.amber)
                        .padding(.horizontal, 10)
                        .frame(height: 30)
                        .background(NotchTheme.amber.opacity(0.14), in: Capsule())
                    }
                    .buttonStyle(NotchPressStyle())
                    .help("Grant Accessibility permission so macOS lets Notchus block all keys globally")
                } else {
                    Text("Hold Esc 1.5s anytime to wake early")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(NotchTheme.subtleText)
                        .lineLimit(1)
                }

                Spacer(minLength: 0)
            }
        }
    }

    private var activeCleaningView: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                ZStack {
                    Circle()
                        .fill(NotchTheme.accent.opacity(0.18))
                        .frame(width: 40, height: 40)
                    Image(systemName: service.activeTarget?.symbol ?? "sparkles")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(NotchTheme.accent)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text("\(service.activeTarget?.title ?? "Mac") Clean Active")
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(.white)
                    Text(service.blockedEventsCount > 0
                         ? "\(service.blockedEventsCount) stray \(service.blockedEventsCount == 1 ? "input" : "inputs") blocked"
                         : (service.isEventTapActive ? "Global keyboard shield active" : "Press & hold Esc 1.5s to stop"))
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(NotchTheme.accent)
                }

                Spacer()

                Text(service.formattedRemaining)
                    .font(.system(size: 24, weight: .semibold, design: .rounded).monospacedDigit())
                    .foregroundStyle(.white)
                    .contentTransition(.numericText(countsDown: true))
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.10))
                    Capsule().fill(NotchTheme.accent)
                        .frame(width: geo.size.width * service.progress)
                        .animation(.linear(duration: 0.9), value: service.progress)
                }
            }
            .frame(height: 5)

            Spacer(minLength: 0)

            HStack(spacing: 8) {
                HoldToUnlockButton(
                    progress: service.unlockHoldProgress,
                    compact: true,
                    onPressChanged: { pressing in
                        if pressing { service.beginButtonUnlockHold() }
                        else { service.cancelButtonUnlockHold() }
                    }
                )

                Button {
                    service.extendActiveTimer(by: 30)
                } label: {
                    Text("+30s")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .frame(height: 26)
                        .background(Color.white.opacity(0.09), in: Capsule())
                }
                .buttonStyle(NotchPressStyle())

                Spacer()

                Text("or hold Esc 1.5s")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(NotchTheme.subtleText)
            }
        }
        .padding(.vertical, 2)
    }

    private func modeCard(_ target: CleanModeTarget) -> some View {
        let selected = service.selectedTarget == target
        let tint = tintColor(for: target)
        return Button {
            withAnimation(NotchMotion.micro) {
                service.selectedTarget = target
            }
        } label: {
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Image(systemName: target.symbol)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(selected ? tint : NotchTheme.secondaryText)
                    Spacer()
                    if selected {
                        Circle()
                            .fill(tint)
                            .frame(width: 6, height: 6)
                    }
                }
                Text(target.title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white)
                Text(target.shortCaption)
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(NotchTheme.subtleText)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(9)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(selected ? tint.opacity(0.14) : Color.white.opacity(0.055))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(selected ? tint.opacity(0.45) : Color.white.opacity(0.08), lineWidth: 0.8)
            )
        }
        .buttonStyle(NotchPressStyle(scale: 0.97))
    }

    private var startButtonTitle: String {
        switch service.selectedTarget {
        case .display: return "Blackout Display · \(service.formattedSelectedDuration)"
        case .keyboard: return "Lock Keyboard · \(service.formattedSelectedDuration)"
        case .wholeMac: return "Clean Whole Mac · \(service.formattedSelectedDuration)"
        }
    }

    private func tintColor(for target: CleanModeTarget) -> Color {
        switch target {
        case .display: return Color(red: 0.45, green: 0.78, blue: 1.0)
        case .keyboard: return NotchTheme.amber
        case .wholeMac: return NotchTheme.accent
        }
    }
}
