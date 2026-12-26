import AppKit
import SwiftUI

struct SettingsInlineView: View {
    @Bindable var state: NotchState

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Text("Preferences")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white)
                Spacer()
                Button("Done") {
                    withAnimation(.spring(response: 0.26, dampingFraction: 0.84)) {
                        state.showSettings = false
                    }
                }
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(NotchTheme.appleBlue)
                .buttonStyle(.plain)
            }

            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 8) {
                    Toggle(isOn: $state.showFullScreenSpaceReminder) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Full-Screen Space Peek")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(.white)
                            Text("Briefly show other desktops in full screen")
                                .font(.system(size: 9.5))
                                .foregroundStyle(NotchTheme.subtleText)
                        }
                    }
                    .toggleStyle(.switch)
                    .controlSize(.mini)

                    Toggle(isOn: $state.showAmbientWings) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Ambient Notch Wings")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(.white)
                            Text("Equalizer & T3 status beside the notch")
                                .font(.system(size: 9.5))
                                .foregroundStyle(NotchTheme.subtleText)
                        }
                    }
                    .toggleStyle(.switch)
                    .controlSize(.mini)

                    HStack {
                        Text("Hover Speed")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.white)
                        Spacer()
                        HStack(spacing: 4) {
                            dwellButton("Instant", ms: 30)
                            dwellButton("Normal", ms: 85)
                            dwellButton("Calm", ms: 160)
                        }
                    }
                }
                .frame(maxWidth: .infinity)

                Rectangle()
                    .fill(NotchTheme.hairline)
                    .frame(width: 0.5)

                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Media Artwork Sync")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(.white)
                        Spacer()
                        if state.media.browserAutomationAuthorized {
                            Text("On")
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundStyle(NotchTheme.emerald)
                        } else {
                            Button("Enable") {
                                state.media.requestRichMediaSync()
                            }
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(NotchTheme.appleBlue)
                            .buttonStyle(.plain)
                        }
                    }

                    HStack {
                        Text("Direct Tray Click")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(.white)
                        Spacer()
                        if state.menuBarApps.accessibilityGranted {
                            Text("On")
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundStyle(NotchTheme.emerald)
                        } else {
                            Button("Enable") {
                                state.menuBarApps.requestAccessibilityPermission()
                            }
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(NotchTheme.amber)
                            .buttonStyle(.plain)
                        }
                    }

                    Spacer(minLength: 0)

                    HStack {
                        Text("⌃⌥N Notch · ⌃⌥D Mic")
                            .font(.system(size: 9, design: .rounded))
                            .foregroundStyle(NotchTheme.subtleText)
                        Spacer()
                        Button("Quit") {
                            NSApp.terminate(nil)
                        }
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(NotchTheme.coral)
                        .buttonStyle(.plain)
                    }
                }
                .frame(width: 196)
            }
        }
    }

    private func dwellButton(_ label: String, ms: Int) -> some View {
        let selected = state.hoverDelayMs == ms
        return Button {
            state.hoverDelayMs = ms
        } label: {
            Text(label)
                .font(.system(size: 9.5, weight: .medium))
                .foregroundStyle(selected ? .white : NotchTheme.subtleText)
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(
                    Capsule()
                        .fill(selected ? Color.white.opacity(0.16) : Color.clear)
                )
        }
        .buttonStyle(.plain)
    }
}
