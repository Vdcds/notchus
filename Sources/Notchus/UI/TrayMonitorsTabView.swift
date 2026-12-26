import SwiftUI

struct TrayMonitorsTabView: View {
    @Bindable var state: NotchState

    var body: some View {
        VStack(spacing: 9) {
            // TOP: Clean Apple Control Center Monitor Strip
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 7) {
                    Image(systemName: "display")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(NotchTheme.accent)
                    Text("Displays")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.92))

                    Spacer()

                    HStack(spacing: 5) {
                        presetChip("Dim", value: 0.25)
                        presetChip("Mid", value: 0.60)
                        presetChip("Max", value: 1.0)
                    }

                    if state.displays.nightShiftSupported {
                        HoverIconButton(
                            symbol: "moon.stars.fill",
                            size: 11,
                            active: state.displays.nightShiftEnabled,
                            activeColor: NotchTheme.amber,
                            helpText: "Night Shift"
                        ) {
                            state.displays.toggleNightShift()
                        }
                    }

                    HoverIconButton(symbol: "slider.horizontal.3", size: 11, helpText: "Displays Settings") {
                        state.displays.openDisplaySettings()
                    }
                }

                ForEach(state.displays.displays.prefix(2)) { disp in
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(disp.name)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(.white.opacity(0.88))
                                .lineLimit(1)
                            Text(disp.resolutionText)
                                .font(.system(size: 10, weight: .medium, design: .rounded))
                                .foregroundStyle(NotchTheme.subtleText)
                        }
                        .frame(width: 146, alignment: .leading)

                        if disp.supportsHardwareBrightness {
                            NotchSlimSlider(
                                value: Binding(
                                    get: { Double(disp.brightness) },
                                    set: { state.displays.setBrightness(Float($0), for: disp.id) }
                                ),
                                icon: "sun.max.fill",
                                onEditingChanged: { state.isInteractingWithControl = $0 }
                            )

                            Text("\(Int((disp.brightness * 100).rounded()))%")
                                .font(.system(size: 10, weight: .semibold, design: .rounded).monospacedDigit())
                                .foregroundStyle(NotchTheme.secondaryText)
                                .contentTransition(.numericText())
                                .frame(width: 32, alignment: .trailing)
                        } else {
                            Spacer()
                            Button("Adjust in Settings") {
                                state.displays.openDisplaySettings()
                            }
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(NotchTheme.accent)
                            .buttonStyle(NotchPressStyle())
                        }
                    }
                }
            }

            Rectangle()
                .fill(NotchTheme.hairline)
                .frame(height: 0.5)

            // BOTTOM: Menu Bar Apps & TUCK Hub
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 7) {
                    Text("Menu bar apps")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.92))
                    Text("\(state.menuBarApps.runningApps.count) active")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(NotchTheme.subtleText)
                        .padding(.horizontal, 6.5)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Color.white.opacity(0.07)))

                    Spacer()

                    if !state.menuBarApps.accessibilityGranted {
                        Button("Enable direct click") {
                            state.menuBarApps.requestAccessibilityPermission()
                        }
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(NotchTheme.amber)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(NotchTheme.amber.opacity(0.14)))
                        .buttonStyle(NotchPressStyle())
                    }
                }

                ScrollView(.vertical) {
                    LazyVGrid(
                        columns: [
                            GridItem(.flexible(), spacing: 8),
                            GridItem(.flexible(), spacing: 8),
                            GridItem(.flexible(), spacing: 8)
                        ],
                        spacing: 7
                    ) {
                        ForEach(state.menuBarApps.allKnownMenuBarApps) { item in
                            TrayAppTile(item: item) {
                                state.menuBarApps.trigger(item)
                            } onTogglePin: {
                                state.menuBarApps.togglePin(item)
                            } onQuit: {
                                state.menuBarApps.quit(item)
                            }
                        }
                    }
                    .padding(.trailing, 6)
                    .padding(.bottom, 10)
                }
                .mask(LinearGradient(colors: [.white, .white, .clear], startPoint: UnitPoint(x: 0.5, y: 0.84), endPoint: .bottom))
            }
            .frame(maxHeight: .infinity)
        }
    }

    private func presetChip(_ label: String, value: Float) -> some View {
        Button {
            state.displays.setPrimaryBrightness(value)
        } label: {
            Text(label)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(NotchTheme.secondaryText)
                .padding(.horizontal, 7.5)
                .padding(.vertical, 3)
                .background(Capsule().fill(Color.white.opacity(0.08)))
        }
        .buttonStyle(NotchPressStyle())
    }
}

private struct TrayAppTile: View {
    let item: MenuBarAppItem
    let onTrigger: () -> Void
    let onTogglePin: () -> Void
    let onQuit: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: onTrigger) {
            HStack(spacing: 8) {
                ZStack(alignment: .bottomTrailing) {
                    AppIconView(image: item.icon, size: 22, cornerRadius: 5.5)
                        .opacity(item.isRunning ? 1.0 : 0.5)
                    if item.isRunning {
                        Circle()
                            .fill(NotchTheme.emerald)
                            .frame(width: 5.5, height: 5.5)
                            .overlay(Circle().stroke(Color.black, lineWidth: 1))
                            .offset(x: 1.5, y: 1.5)
                    }
                }

                Text(item.name)
                    .font(.system(size: 12, weight: item.isTuck ? .semibold : .medium))
                    .foregroundStyle(item.isRunning ? .white.opacity(0.92) : NotchTheme.subtleText)
                    .lineLimit(1)

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(
                        item.isTuck
                            ? NotchTheme.accent.opacity(isHovering ? 0.24 : 0.16)
                            : Color.white.opacity(isHovering ? 0.13 : (item.isRunning ? 0.08 : 0.045))
                    )
            )
        }
        .buttonStyle(NotchPressStyle(scale: 0.96))
        .onHover { h in
            withAnimation(NotchMotion.micro) {
                isHovering = h
            }
        }
        .contextMenu {
            Button(item.isRunning ? "Open / Trigger" : "Launch") { onTrigger() }
            Button(item.isPinned ? "Unpin" : "Pin to Top") { onTogglePin() }
            if item.isRunning {
                Divider()
                Button("Quit \(item.name)") { onQuit() }
            }
        }
    }
}
