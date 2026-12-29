import CoreGraphics
import SwiftUI

struct SpacesTabView: View {
    @Bindable var state: NotchState
    @State private var selectedDisplayID: CGDirectDisplayID? = nil

    private var groups: [SpaceDisplayGroup] {
        state.spaces.displayGroups
    }

    private var visibleGroups: [SpaceDisplayGroup] {
        guard let selectedDisplayID else { return groups }
        let filtered = groups.filter { $0.id == selectedDisplayID }
        return filtered.isEmpty ? groups : filtered
    }

    private func accent(for group: SpaceDisplayGroup) -> Color {
        if group.isBuiltIn { return NotchTheme.accent }
        let externalPalette: [Color] = [
            Color(red: 0.38, green: 0.68, blue: 1.0),  // Crisp sky blue
            Color(red: 1.0, green: 0.70, blue: 0.28),  // Warm amber
            Color(red: 0.76, green: 0.60, blue: 1.0)   // Soft violet
        ]
        return externalPalette[group.displayIndex % externalPalette.count]
    }

    var body: some View {
        VStack(spacing: 9) {
            headerBar

            if state.spaces.spaces.isEmpty {
                Text("No desktops available")
                    .foregroundStyle(NotchTheme.subtleText)
                    .frame(maxHeight: .infinity)
            } else if state.spaces.isMultiDisplay {
                multiDisplayContent
            } else {
                singleDisplayContent
            }
        }
        .onChange(of: groups.map(\.id)) { _, ids in
            if let selected = selectedDisplayID, !ids.contains(selected) {
                selectedDisplayID = nil
            }
        }
    }

    // MARK: - Header Bar with Display Filter Pills

    private var headerBar: some View {
        HStack(spacing: 7) {
            Text("Spaces")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.white)

            if state.spaces.isMultiDisplay {
                HStack(spacing: 4) {
                    filterPill(
                        label: "All",
                        count: state.spaces.spaces.count,
                        symbol: nil,
                        color: .white,
                        selected: selectedDisplayID == nil
                    ) {
                        withAnimation(NotchMotion.micro) { selectedDisplayID = nil }
                    }

                    ForEach(groups) { group in
                        let color = accent(for: group)
                        filterPill(
                            label: group.shortName,
                            count: group.spaces.count,
                            symbol: group.isBuiltIn ? "laptopcomputer" : "display",
                            color: color,
                            selected: selectedDisplayID == group.id
                        ) {
                            withAnimation(NotchMotion.micro) {
                                selectedDisplayID = (selectedDisplayID == group.id) ? nil : group.id
                            }
                        }
                    }
                }
            } else if let current = state.spaces.currentSpace {
                Text("Space \(current.index) of \(state.spaces.spaces.count)")
                    .font(.system(size: 12))
                    .foregroundStyle(NotchTheme.subtleText)
            }

            Spacer(minLength: 4)

            HoverIconButton(symbol: "arrow.clockwise", helpText: "Refresh desktops") {
                state.spaces.refresh(triggerPeekIfFullScreen: false)
            }
        }
    }

    private func filterPill(
        label: String,
        count: Int,
        symbol: String?,
        color: Color,
        selected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 4.5) {
                if let symbol {
                    Circle()
                        .fill(color)
                        .frame(width: 6, height: 6)
                    Image(systemName: symbol)
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(selected ? .black : color)
                }
                Text(label)
                    .font(.system(size: 11, weight: .semibold))
                    .lineLimit(1)
                Text("\(count)")
                    .font(.system(size: 10, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(selected ? .black.opacity(0.68) : NotchTheme.subtleText)
            }
            .foregroundStyle(selected ? .black : .white.opacity(0.88))
            .padding(.horizontal, 8.5)
            .frame(height: 24)
            .background(
                Capsule().fill(selected ? (symbol == nil ? .white : color) : Color.white.opacity(0.08))
            )
            .overlay(
                Capsule().strokeBorder(selected ? .clear : color.opacity(symbol == nil ? 0.14 : 0.30), lineWidth: 0.8)
            )
        }
        .buttonStyle(NotchPressStyle())
    }

    // MARK: - Multi-Display Grouped View (Visible AF Display Containers)

    private var multiDisplayContent: some View {
        ScrollViewReader { scroll in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(visibleGroups) { group in
                        let displayColor = accent(for: group)
                        DisplaySpaceGroupView(
                            group: group,
                            accent: displayColor,
                            onSelectSpace: { space in
                                state.spaces.switchTo(space: space)
                            },
                            onSelectApp: { app, space in
                                state.spaces.switchTo(app: app, in: space)
                            }
                        )
                        .id("group-\(group.id)")
                    }
                }
                .padding(.vertical, 1)
            }
            .onChange(of: selectedDisplayID) { _, id in
                if let id {
                    withAnimation(NotchMotion.tabSwitch) {
                        scroll.scrollTo("group-\(id)", anchor: .leading)
                    }
                }
            }
        }
    }

    // MARK: - Single-Display View

    private var singleDisplayContent: some View {
        ScrollViewReader { scroll in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(state.spaces.spaces) { space in
                        SpacePreviewCard(
                            space: space,
                            displayAccent: NotchTheme.accent,
                            compact: false,
                            onSelectSpace: {
                                state.spaces.switchTo(space: space)
                            },
                            onSelectApp: { app in
                                state.spaces.switchTo(app: app, in: space)
                            }
                        )
                    }
                }
            }
            .onChange(of: state.spaces.currentSpace?.id, initial: true) { _, id in
                if let id { scroll.scrollTo(id, anchor: .center) }
            }
        }
    }
}

private struct DisplaySpaceGroupView: View {
    let group: SpaceDisplayGroup
    let accent: Color
    let onSelectSpace: (DesktopSpace) -> Void
    let onSelectApp: (SpaceAppInfo, DesktopSpace) -> Void

    var body: some View {
        let containerShape = RoundedRectangle(cornerRadius: 15, style: .continuous)
        VStack(alignment: .leading, spacing: 7) {
            // Bold, unmistakable display header banner
            HStack(spacing: 6) {
                Image(systemName: group.isBuiltIn ? "laptopcomputer" : "display")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(accent)

                Text(group.shortName.uppercased())
                    .font(.system(size: 10.5, weight: .bold, design: .rounded))
                    .tracking(0.6)
                    .foregroundStyle(.white)
                    .lineLimit(1)

                if let pos = group.positionLabel {
                    Text(pos.uppercased())
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(accent))
                }

                Spacer(minLength: 6)

                Text("\(group.spaces.count) \(group.spaces.count == 1 ? "space" : "spaces")")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(NotchTheme.subtleText)
            }
            .padding(.horizontal, 4)

            HStack(spacing: 8) {
                ForEach(group.spaces) { space in
                    SpacePreviewCard(
                        space: space,
                        displayAccent: accent,
                        compact: true,
                        onSelectSpace: { onSelectSpace(space) },
                        onSelectApp: { app in onSelectApp(app, space) }
                    )
                }
            }
        }
        .padding(8)
        .background(
            containerShape
                .fill(accent.opacity(0.06))
                .overlay(containerShape.strokeBorder(accent.opacity(0.30), lineWidth: 1))
        )
    }
}

private struct SpacePreviewCard: View {
    let space: DesktopSpace
    let displayAccent: Color
    let compact: Bool
    let onSelectSpace: () -> Void
    let onSelectApp: (SpaceAppInfo) -> Void
    @State private var hovered = false

    private var tint: Color {
        if space.isCurrent { return displayAccent }
        return displayAccent.opacity(0.55)
    }

    private var secondaryDetail: String {
        if space.apps.isEmpty {
            return space.isFullScreen ? "Full screen" : "Empty space"
        }
        if space.apps.count > 1 {
            return space.apps.dropFirst().map(\.name).joined(separator: ", ")
        }
        if let title = space.primaryApp?.windowTitle, !title.isEmpty {
            return title
        }
        return space.isFullScreen ? "Full screen" : "Desktop \(space.index)"
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: compact ? 13 : 16, style: .continuous)
        let cardWidth: CGFloat = compact ? 168 : 186
        let cardHeight: CGFloat = compact ? 128 : 164
        let iconSize: CGFloat = compact ? 28 : 34

        Button(action: onSelectSpace) {
            VStack(alignment: .leading, spacing: 0) {
                RidgeLandscape(phase: Double(space.id) * 1.7, tint: tint)
                    .frame(height: compact ? 58 : 88)
                    .overlay(alignment: .topLeading) {
                        HStack(spacing: 5) {
                            Text("\(space.index)")
                                .font(.system(size: compact ? 11 : 12, weight: .bold, design: .rounded))
                                .frame(width: compact ? 21 : 24, height: compact ? 21 : 24)
                                .foregroundStyle(space.isCurrent ? .black : .white)
                                .background(space.isCurrent ? displayAccent : .black.opacity(0.52), in: Circle())

                            if space.isCurrent {
                                Text("LIVE")
                                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                                    .foregroundStyle(.black)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2.5)
                                    .background(Capsule().fill(displayAccent))
                            }

                            Spacer(minLength: 2)

                            Text(space.isFullScreen ? "FULL" : "DESK")
                                .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                                .foregroundStyle(.white.opacity(0.84))
                                .padding(.horizontal, 5.5)
                                .padding(.vertical, 2.5)
                                .background(.black.opacity(0.50), in: Capsule())
                        }
                        .padding(compact ? 8 : 10)
                    }

                VStack(alignment: .leading, spacing: 2.5) {
                    Text(space.apps.isEmpty ? "Desktop \(space.index)" : space.shortLabel)
                        .font(.system(size: compact ? 13 : 14, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)

                    Text(secondaryDetail)
                        .font(.system(size: 10.5))
                        .foregroundStyle(NotchTheme.subtleText)
                        .lineLimit(1)

                    Spacer(minLength: 0)

                    HStack(spacing: 4) {
                        Text(compact ? "Space \(space.index)" : (space.isFullScreen ? "Full screen" : "Desktop \(space.index)"))
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundStyle(NotchTheme.subtleText.opacity(0.85))
                        Spacer(minLength: 2)
                        HStack(spacing: 2.5) {
                            Image(systemName: "cursorarrow.click.2")
                                .font(.system(size: 9, weight: .semibold))
                            Text("Jump")
                                .font(.system(size: 9.5, weight: .semibold))
                        }
                        .foregroundStyle(hovered ? displayAccent : NotchTheme.subtleText.opacity(0.65))
                    }
                }
                .padding(.horizontal, compact ? 10 : 12)
                .padding(.top, compact ? 12 : 14)
                .padding(.bottom, compact ? 8 : 10)
            }
            .frame(width: cardWidth, height: cardHeight)
            .foregroundStyle(.white)
            .background(NotchTheme.graphite)
            .clipShape(shape)
            .overlay(
                shape.strokeBorder(
                    space.isCurrent ? displayAccent : (hovered ? displayAccent.opacity(0.70) : .white.opacity(0.10)),
                    lineWidth: space.isCurrent ? 1.6 : (hovered ? 1.2 : 0.9)
                )
            )
            .contentShape(shape)
        }
        .buttonStyle(NotchPressStyle())
        .accessibilityAddTraits(space.isCurrent ? .isSelected : [])
        .help("\(space.summaryList) — Click to switch & move cursor here")
        .overlay(alignment: .topLeading) {
            if !space.apps.isEmpty {
                HStack(spacing: 3) {
                    ForEach(space.apps.prefix(4)) { app in
                        Button { onSelectApp(app) } label: {
                            AppIconView(image: app.icon, size: iconSize, cornerRadius: 7)
                                .shadow(color: .black.opacity(0.35), radius: 3, y: 2)
                        }
                        .buttonStyle(NotchPressStyle())
                        .help("\(app.name) — Click to focus & move cursor here")
                        .accessibilityLabel(app.name)
                    }
                }
                .padding(.leading, compact ? 9 : 11)
                .padding(.top, compact ? 38 : 66)
            }
        }
        .onHover { hovered = $0 }
    }
}
