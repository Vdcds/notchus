import SwiftUI

struct SpacesTabView: View {
    @Bindable var state: NotchState

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                Text("Mission Control").font(.system(size: 14, weight: .semibold))
                if let current = state.spaces.currentSpace {
                    Text("Space \(current.index) of \(state.spaces.spaces.count)")
                        .font(.system(size: 12))
                        .foregroundStyle(NotchTheme.subtleText)
                }
                Spacer()
                HoverIconButton(symbol: "arrow.clockwise", helpText: "Refresh desktops") {
                    state.spaces.refresh(triggerPeekIfFullScreen: false)
                }
            }
            if state.spaces.spaces.isEmpty {
                Text("No desktops available")
                    .foregroundStyle(NotchTheme.subtleText)
                    .frame(maxHeight: .infinity)
            } else {
                ScrollViewReader { scroll in
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(state.spaces.spaces) { space in
                                SpacePreviewCard(space: space, onSelectSpace: {
                                    state.spaces.switchTo(space: space)
                                }, onSelectApp: { app in state.spaces.switchTo(app: app) })
                            }
                        }
                    }
                    .onChange(of: state.spaces.currentSpace?.id, initial: true) { _, id in
                        if let id { scroll.scrollTo(id, anchor: .center) }
                    }
                }
            }
        }
    }
}

private struct SpacePreviewCard: View {
    let space: DesktopSpace
    let onSelectSpace: () -> Void
    let onSelectApp: (SpaceAppInfo) -> Void
    @State private var hovered = false

    private var tint: Color {
        if space.isCurrent { return NotchTheme.accent }
        let palette = [Color(red: 0.63, green: 0.71, blue: 0.9),
                       Color(red: 0.93, green: 0.67, blue: 0.49),
                       Color(red: 0.77, green: 0.66, blue: 0.87)]
        return palette[space.id % palette.count]
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        Button(action: onSelectSpace) {
            VStack(alignment: .leading, spacing: 0) {
                RidgeLandscape(phase: Double(space.id) * 1.7, tint: tint)
                    .overlay(alignment: .topLeading) {
                        HStack(spacing: 6) {
                            Text("\(space.index)").font(.system(size: 12, weight: .semibold))
                                .frame(width: 24, height: 24)
                                .foregroundStyle(space.isCurrent ? .black : .white)
                                .background(space.isCurrent ? NotchTheme.accent : .black.opacity(0.45), in: Circle())
                            if space.isCurrent { Text("Current").font(.system(size: 11, weight: .semibold)) }
                        }
                        .padding(11)
                    }
                VStack(alignment: .leading, spacing: 3) {
                    Text(space.apps.isEmpty ? "Empty desktop" : space.shortLabel)
                        .font(.system(size: 14, weight: .semibold))
                        .lineLimit(1)
                    Text(space.isFullScreen ? "Full screen" : "Desktop \(space.index)")
                        .font(.system(size: 11))
                        .foregroundStyle(NotchTheme.subtleText)
                }
                .padding(.horizontal, 13)
                .padding(.vertical, 12)
            }
            .frame(width: 186, height: 168)
            .foregroundStyle(.white)
            .background(NotchTheme.graphite)
            .clipShape(shape)
            .overlay(shape.strokeBorder(space.isCurrent ? NotchTheme.accent : .white.opacity(hovered ? 0.36 : 0.08),
                                        lineWidth: space.isCurrent ? 1.5 : 1))
            .contentShape(shape)
        }
        .buttonStyle(NotchPressStyle())
        .accessibilityAddTraits(space.isCurrent ? .isSelected : [])
        .help(space.summaryList)
        .overlay(alignment: .leading) {
            HStack(spacing: 3) {
                ForEach(space.apps.prefix(4)) { app in
                    Button { onSelectApp(app) } label: {
                        AppIconView(image: app.icon, size: 36, cornerRadius: 8)
                            .shadow(color: .black.opacity(0.25), radius: 3, y: 2)
                    }
                    .buttonStyle(NotchPressStyle())
                    .help(app.name)
                    .accessibilityLabel(app.name)
                }
            }
            .padding(.leading, 11)
        }
        .onHover { hovered = $0 }
    }
}
