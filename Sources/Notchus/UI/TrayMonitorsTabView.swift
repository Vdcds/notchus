import SwiftUI

struct TrayMonitorsTabView: View {
    @Bindable var state: NotchState

    var body: some View {
        VStack(spacing: 10) {
            // TOP: Clean Apple Control Center Monitor Strip
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 6) {
                    Image(systemName: "display")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(NotchTheme.appleBlue)
                    Text("Monitors")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.92))

                    Spacer()

                    HStack(spacing: 4) {
                        presetChip("Dim", value: 0.25)
                        presetChip("Mid", value: 0.60)
                        presetChip("Max", value: 1.0)
                    }

                    if state.displays.nightShiftSupported {
                        HoverIconButton(
                            symbol: "moon.stars.fill",
                            size: 10.5,
                            active: state.displays.nightShiftEnabled,
                            activeColor: NotchTheme.amber,
                            helpText: "Night Shift"
                        ) {
                            state.displays.toggleNightShift()
                        }
                    }

                    HoverIconButton(symbol: "slider.horizontal.3", size: 10.5, helpText: "Displays Settings") {
                        state.displays.openDisplaySettings()
                    }
                }

                ForEach(state.displays.displays.prefix(2)) { disp in
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 0.5) {
                            Text(disp.name)
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundStyle(.white.opacity(0.88))
                                .lineLimit(1)
                            Text(disp.resolutionText)
                                .font(.system(size: 8.5, weight: .medium, design: .rounded))
                                .foregroundStyle(NotchTheme.subtleText)
                        }
                        .frame(width: 136, alignment: .leading)

                        if disp.supportsHardwareBrightness {
                            NotchSlimSlider(
                                value: Binding(
                                    get: { Double(disp.brightness) },
                                    set: { state.displays.setBrightness(Float($0), for: disp.id) }
                                ),
                                icon: "sun.max.fill",
                                onEditingChanged: { state.isInteractingWithControl = $0 },
                                onChange: { state.displays.setBrightness(Float($0), for: disp.id) }
                            )

                            Text("\(Int((disp.brightness * 100).rounded()))%")
                                .font(.system(size: 9.5, weight: .semibold, design: .rounded).monospacedDigit())
                                .foregroundStyle(NotchTheme.secondaryText)
                                .frame(width: 30, alignment: .trailing)
                        } else {
                            Spacer()
                            Button("Adjust in Settings") {
                                state.displays.openDisplaySettings()
                            }
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundStyle(NotchTheme.appleBlue)
                            .buttonStyle(.plain)
                        }
                    }
                }
            }

            Rectangle()
                .fill(NotchTheme.hairline)
                .frame(height: 0.5)

            // BOTTOM: Menu Bar Apps & TUCK Hub
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 6) {
                    Text("Menu Bar Apps")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.92))
                    Text("\(state.menuBarApps.runningApps.count) active")
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(NotchTheme.subtleText)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1.5)
                        .background(Capsule().fill(Color.white.opacity(0.07)))

                    Spacer()

                    if !state.menuBarApps.accessibilityGranted {
                        Button("Enable Direct Click") {
                            state.menuBarApps.requestAccessibilityPermission()
                        }
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(NotchTheme.amber)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2.5)
                        .background(Capsule().fill(NotchTheme.amber.opacity(0.14)))
                        .buttonStyle(.plain)
                    }
                }

                ScrollView(.vertical, showsIndicators: false) {
                    LazyVGrid(
                        columns: [
                            GridItem(.flexible(), spacing: 6),
                            GridItem(.flexible(), spacing: 6),
                            GridItem(.flexible(), spacing: 6)
                        ],
                        spacing: 6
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
                }
            }
            .frame(maxHeight: .infinity)
        }
    }

    private func presetChip(_ label: String, value: Float) -> some View {
        Button {
            state.displays.setPrimaryBrightness(value)
        } label: {
            Text(label)
                .font(.system(size: 9.5, weight: .medium))
                .foregroundStyle(NotchTheme.secondaryText)
                .padding(.horizontal, 7)
                .padding(.vertical, 2.5)
                .background(Capsule().fill(Color.white.opacity(0.08)))
        }
        .buttonStyle(.plain)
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
            HStack(spacing: 7) {
                ZStack(alignment: .bottomTrailing) {
                    AppIconView(image: item.icon, size: 20, cornerRadius: 5)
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
                    .font(.system(size: 10.5, weight: item.isTuck ? .semibold : .medium))
                    .foregroundStyle(item.isRunning ? .white.opacity(0.92) : NotchTheme.subtleText)
                    .lineLimit(1)

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(
                        item.isTuck
                            ? NotchTheme.appleBlue.opacity(isHovering ? 0.24 : 0.16)
                            : Color.white.opacity(isHovering ? 0.10 : (item.isRunning ? 0.05 : 0.025))
                    )
            )
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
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
