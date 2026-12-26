import AppKit
import SwiftUI

struct SettingsInlineView: View {
    @Bindable var state: NotchState

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Text("Preferences").font(.system(size: 16, weight: .semibold))
                Spacer()
                Button("Done") { state.showSettings = false }
                    .foregroundStyle(NotchTheme.accent)
                    .buttonStyle(NotchPressStyle())
            }
            HStack(alignment: .top, spacing: 12) {
                VStack(spacing: 9) {
                    setting("Agent alerts", "When a T3 task finishes or needs input", $state.notifyOnT3Completion)
                    setting("Alert sounds", "Play a chime with notifications", $state.notifySoundEnabled)
                    setting("Full-screen peek", "Show other desktops in full screen", $state.showFullScreenSpaceReminder)
                    Rectangle().fill(NotchTheme.hairline).frame(height: 1)
                    HStack(spacing: 3) {
                        Text("Hover delay")
                        Spacer()
                        dwellButton("Instant", ms: 30)
                        dwellButton("Normal", ms: 85)
                        dwellButton("Calm", ms: 160)
                    }
                }
                .padding(14)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(NotchTheme.graphite, in: RoundedRectangle(cornerRadius: 15, style: .continuous))

                VStack(alignment: .leading, spacing: 9) {
                    access("music.note", "Media sync", state.media.browserAutomationAuthorized) {
                        state.media.requestRichMediaSync()
                    }
                    access("accessibility", "Tray & dictation", state.menuBarApps.accessibilityGranted) {
                        state.menuBarApps.requestAccessibilityPermission()
                    }
                    access("calendar", "Calendar", state.calendar.authorizationGranted) {
                        state.calendar.requestAccess()
                    }
                    Spacer(minLength: 0)
                    Text("Preview alerts").font(.system(size: 11)).foregroundStyle(NotchTheme.subtleText)
                    HStack(spacing: 8) {
                        preview("T3 Code", symbol: "cpu") { state.triggerTestT3Notification() }
                        preview("Meeting", symbol: "video") { state.triggerTestMeetingNotification() }
                    }
                }
                .padding(14)
                .frame(width: 252)
                .background(NotchTheme.graphite, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
            }
            HStack(spacing: 16) {
                Text("⌃⌥N   Toggle notch")
                Text("⌃⌥D   Dictate")
                Spacer()
                Button("Quit Notchus") { NSApp.terminate(nil) }
                    .buttonStyle(NotchPressStyle())
                    .foregroundStyle(NotchTheme.coral)
            }
            .foregroundStyle(NotchTheme.secondaryText)
            .font(.system(size: 11, weight: .medium))
        }
        .font(.system(size: 12, weight: .medium))
        .foregroundStyle(.white)
    }

    private func setting(_ title: String, _ detail: String, _ binding: Binding<Bool>) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(detail).font(.system(size: 11)).foregroundStyle(NotchTheme.subtleText)
            }
            Spacer()
            Toggle(title, isOn: binding).labelsHidden().toggleStyle(.switch).controlSize(.small)
                .tint(NotchTheme.accent)
        }
    }

    private func access(_ symbol: String, _ name: String, _ enabled: Bool,
                        action: @escaping () -> Void) -> some View {
        HStack(spacing: 8) {
            Image(systemName: symbol).frame(width: 17).foregroundStyle(NotchTheme.secondaryText)
            Text(name)
            Spacer()
            if enabled {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(NotchTheme.accent).accessibilityLabel("On")
            } else {
                Button("Enable", action: action).buttonStyle(NotchPressStyle()).foregroundStyle(NotchTheme.accent)
            }
        }
        .frame(height: 24)
    }

    private func preview(_ label: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(label, systemImage: symbol)
                .font(.system(size: 11, weight: .medium))
                .frame(maxWidth: .infinity, minHeight: 29)
                .background(NotchTheme.softSurfaceHover, in: RoundedRectangle(cornerRadius: 9))
        }
        .buttonStyle(NotchPressStyle())
    }

    private func dwellButton(_ label: String, ms: Int) -> some View {
        let selected = state.hoverDelayMs == ms
        return Button {
            withAnimation(NotchMotion.micro) { state.hoverDelayMs = ms }
        } label: {
            Text(label)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(selected ? NotchTheme.accent : NotchTheme.secondaryText)
                .padding(.horizontal, 7)
                .frame(height: 23)
                .background(selected ? NotchTheme.accent.opacity(0.14) : Color.clear, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(NotchPressStyle())
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
