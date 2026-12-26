import SwiftUI

struct SpacesTabView: View {
    @Bindable var state: NotchState

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // Header
            HStack(spacing: 6) {
                Text("Spaces")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white)

                if let curr = state.spaces.currentSpace {
                    Text("Space \(curr.index) of \(state.spaces.spaces.count)")
                        .font(.system(size: 10, weight: .medium, design: .rounded))
                        .foregroundStyle(NotchTheme.appleBlue)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(NotchTheme.appleBlue.opacity(0.16)))
                }

                Spacer()

                Text("Auto-syncs Mission Control order")
                    .font(.system(size: 9.5))
                    .foregroundStyle(NotchTheme.subtleText)

                Button {
                    state.spaces.refresh(triggerPeekIfFullScreen: false)
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(NotchTheme.subtleText)
                }
                .buttonStyle(.plain)
            }

            if state.spaces.spaces.isEmpty {
                Spacer()
                Text("No macOS Spaces detected.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(NotchTheme.subtleText)
                    .frame(maxWidth: .infinity)
                Spacer()
            } else {
                // Mini Mission-Control horizontal visual desktop cards
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(state.spaces.spaces) { space in
                            SpacePreviewCard(
                                space: space,
                                onSelectSpace: { state.spaces.switchTo(space: space) },
                                onSelectApp: { app in state.spaces.switchTo(app: app) }
                            )
                        }
                    }
                    .padding(.vertical, 2)
                }
                .frame(maxHeight: .infinity)
            }
        }
    }
}

private struct SpacePreviewCard: View {
    let space: DesktopSpace
    let onSelectSpace: () -> Void
    let onSelectApp: (SpaceAppInfo) -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: onSelectSpace) {
            VStack(alignment: .leading, spacing: 8) {
                // Top miniature screen bezel header
                HStack(spacing: 6) {
                    Text("\(space.index)")
                        .font(.system(size: 10.5, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(space.isCurrent ? .white : Color.white.opacity(0.75))
                        .frame(width: 20, height: 20)
                        .background(
                            Circle()
                                .fill(space.isCurrent ? NotchTheme.appleBlue : Color.white.opacity(0.12))
                        )

                    VStack(alignment: .leading, spacing: 0.5) {
                        Text(space.isFullScreen ? "Full Screen" : "Desktop \(space.index)")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.92))
                        if space.isCurrent {
                            Text("You are here")
                                .font(.system(size: 8.5, weight: .semibold))
                                .foregroundStyle(NotchTheme.appleBlue)
                        }
                    }

                    Spacer(minLength: 0)
                }

                Spacer(minLength: 0)

                // App icons & names inside this space
                if space.apps.isEmpty {
                    HStack(spacing: 5) {
                        Image(systemName: "macwindow")
                            .font(.system(size: 11))
                            .foregroundStyle(NotchTheme.subtleText)
                        Text("Empty Desktop")
                            .font(.system(size: 10))
                            .foregroundStyle(NotchTheme.subtleText)
                    }
                } else if space.apps.count == 1, let only = space.apps.first {
                    HStack(spacing: 8) {
                        AppIconView(image: only.icon, size: 28, cornerRadius: 7)
                        Text(space.shortLabel)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                    }
                } else {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: -4) {
                            ForEach(space.apps.prefix(4)) { app in
                                AppIconView(image: app.icon, size: 22, cornerRadius: 5.5)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 5.5, style: .continuous)
                                            .stroke(Color.black.opacity(0.7), lineWidth: 1)
                                    )
                                    .onTapGesture { onSelectApp(app) }
                            }
                        }
                        Text(space.apps.prefix(2).map(\.name).joined(separator: ", "))
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(NotchTheme.secondaryText)
                            .lineLimit(1)
                    }
                }
            }
            .padding(11)
            .frame(width: 142, height: 112, alignment: .topLeading)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: space.isCurrent
                                ? [NotchTheme.appleBlue.opacity(0.24), NotchTheme.appleBlue.opacity(0.08)]
                                : [Color.white.opacity(isHovering ? 0.11 : 0.065), Color.white.opacity(0.03)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(
                                space.isCurrent
                                    ? NotchTheme.appleBlue.opacity(0.55)
                                    : Color.white.opacity(isHovering ? 0.18 : 0.07),
                                lineWidth: space.isCurrent ? 1.0 : 0.5
                            )
                    )
            )
            .scaleEffect(isHovering ? 1.02 : 1.0)
        }
        .buttonStyle(.plain)
        .onHover { h in
            withAnimation(.easeOut(duration: 0.14)) {
                isHovering = h
            }
        }
    }
}
