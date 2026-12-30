import SwiftUI

struct QuickSearchView: View {
    @Bindable var state: NotchState
    @FocusState private var fieldFocused: Bool

    struct SearchHit: Identifiable {
        let id: String
        let title: String
        let subtitle: String
        let badge: String
        let icon: NSImage?
        let symbol: String?
        let action: () -> Void
    }

    private var hits: [SearchHit] {
        let q = state.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        var results: [SearchHit] = []

        // 1. Virtual Desktops & Open Apps
        for space in state.spaces.spaces {
            for app in space.apps {
                if q.isEmpty
                    || app.name.lowercased().contains(q)
                    || "space \(space.index)".contains(q)
                    || space.shortDisplayName.lowercased().contains(q) {
                    let kind = space.isFullScreen ? "Full Screen · Space \(space.index)" : "Desktop \(space.index)"
                    results.append(
                        SearchHit(
                            id: "space-\(space.id)-\(app.pid)",
                            title: app.name,
                            subtitle: state.spaces.isMultiDisplay ? "\(space.shortDisplayName) · \(kind)" : kind,
                            badge: "S\(space.index)",
                            icon: app.icon,
                            symbol: nil
                        ) {
                            state.spaces.switchTo(app: app, in: space)
                            state.closeSearch()
                        }
                    )
                }
            }
        }

        // 2. Menu Bar Apps & TUCK
        for item in state.menuBarApps.allKnownMenuBarApps {
            if q.isEmpty || item.name.lowercased().contains(q) || (item.isTuck && "recorder screen".contains(q)) {
                results.append(
                    SearchHit(
                        id: "tray-\(item.id)",
                        title: item.name,
                        subtitle: item.isRunning ? "Running Menu Bar App" : "Installed Menu Bar Utility",
                        badge: item.isRunning ? "Tray" : "Launch",
                        icon: item.icon,
                        symbol: nil
                    ) {
                        state.menuBarApps.trigger(item)
                        state.closeSearch()
                    }
                )
            }
        }

        // 3. T3 Code Agent Runs
        for run in (state.t3Code.activeRuns + state.t3Code.recentRuns) {
            if q.isEmpty || run.threadTitle.lowercased().contains(q) || run.projectTitle.lowercased().contains(q) || "t3 agent".contains(q) {
                results.append(
                    SearchHit(
                        id: "t3-\(run.id)",
                        title: run.threadTitle,
                        subtitle: "\(run.projectTitle) · \(run.cleanProviderName) (\(run.status))",
                        badge: run.isRunning ? "Live" : "T3",
                        icon: nil,
                        symbol: "cpu"
                    ) {
                        state.t3Code.openT3Code()
                        state.closeSearch()
                    }
                )
            }
        }

        // 3b. Active Todos & Reminders
        for item in state.todos.activeItems {
            if q.isEmpty || item.title.lowercased().contains(q) || "todo reminder task".contains(q) {
                results.append(
                    SearchHit(
                        id: "todo-\(item.id.uuidString)",
                        title: item.title,
                        subtitle: item.reminderBadgeText.map { "Reminder · \($0)" } ?? "Todo item",
                        badge: "Todo",
                        icon: nil,
                        symbol: "checklist"
                    ) {
                        state.activeTab = .todos
                        state.closeSearch()
                    }
                )
            }
        }

        // 4. Built-in Quick Commands
        let actions: [(String, String, String, () -> Void)] = [
            ("Drop · File Workbench & Screenshots", "Drop Excel, PDF, Photo, Video or grab recent screenshots", "tray.and.arrow.down.fill", {
                state.selectTab(.drop)
            }),
            ("Drop · Paste from Clipboard", "Inspect copied file, screenshot, or JSON in Drop workbench", "doc.on.clipboard", {
                state.selectTab(.drop)
                state.fileDrop.pasteFromClipboard()
            }),
            ("Clean Mac · Display (Black Screen)", "Black out every display to spot dust & smudges", "display", {
                state.cleanMode.selectedTarget = .display
                state.systemMetric = .clean
                state.selectTab(.system)
            }),
            ("Clean Mac · Keyboard Lock", "Block all keypresses while wiping your keyboard", "keyboard.fill", {
                state.cleanMode.selectedTarget = .keyboard
                state.systemMetric = .clean
                state.selectTab(.system)
            }),
            ("Clean Mac · Whole Mac Lock", "Black screen + full keyboard & trackpad lock", "laptopcomputer", {
                state.cleanMode.selectedTarget = .wholeMac
                state.systemMetric = .clean
                state.selectTab(.system)
            }),
            ("System · Battery", "Charge history, drain and uptime", "battery.75percent", {
                state.systemMetric = .battery
                state.selectTab(.system)
            }),
            ("System · RAM", "Live memory by app", "memorychip", {
                state.systemMetric = .memory
                state.selectTab(.system)
            }),
            ("System · Storage", "Startup disk, downloads, folders and screenshots", "internaldrive", {
                state.systemMetric = .storage
                state.selectTab(.system)
            }),
            ("Start 5m Timer", "Launch countdown timer in chronograph view", "timer", {
                state.clock.subMode = .timer
                state.clock.setTimerPreset(minutes: 5, label: "5m Timer")
                state.clock.toggleTimer()
                state.activeTab = .clock
            }),
            ("Open Stopwatch", "Start precision lap chronograph", "stopwatch", {
                state.clock.subMode = .stopwatch
                state.activeTab = .clock
            }),
            ("New Todo / Reminder", "Add a task or scheduled reminder", "plus.circle.fill", {
                state.activeTab = .todos
                state.todos.isAddingNew = true
            }),
            ("Start Global Dictation", "Transcribe voice live in the notch & insert at cursor (⌃⌥D)", "mic.fill", { state.toggleDictation() }),
            ("Open Teleprompter", "Scroll a script right beneath your webcam", "text.quote", { state.activeTab = .teleprompter }),
            ("Play / Pause Media", "Control current Music or YouTube playback", "playpause.fill", { state.media.togglePlayPause() }),
            ("Next Track", "Skip to next song or video", "forward.fill", { state.media.nextTrack() }),
            ("Open Display Settings", "Configure monitors and arrangement", "display", { state.displays.openDisplaySettings() }),
            ("Open T3 Code", "Focus T3 Code workspace", "cpu", { state.t3Code.openT3Code() })
        ]
        for (title, sub, sym, act) in actions {
            if q.isEmpty || title.lowercased().contains(q) || sub.lowercased().contains(q) {
                results.append(
                    SearchHit(
                        id: "cmd-\(title)",
                        title: title,
                        subtitle: sub,
                        badge: "Action",
                        icon: nil,
                        symbol: sym,
                        action: {
                            act()
                            state.closeSearch()
                        }
                    )
                )
            }
        }

        return Array(results.prefix(12))
    }

    var body: some View {
        VStack(spacing: 8) {
            // Spotlight-style search bar
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(NotchTheme.subtleText)

                TextField("Search apps, spaces, agents, tasks and actions…", text: $state.searchQuery)
                    .textFieldStyle(.plain)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(.white)
                    .focused($fieldFocused)
                    .onSubmit {
                        if let first = hits.first {
                            first.action()
                        }
                    }

                if !state.searchQuery.isEmpty {
                    Button {
                        state.searchQuery = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(NotchTheme.subtleText)
                    }
                    .buttonStyle(.plain)
                }

                Button("Esc") {
                    state.closeSearch()
                }
                .font(.system(size: 10, weight: .semibold, design: .rounded))
                .foregroundStyle(NotchTheme.subtleText)
                .padding(.horizontal, 6)
                .padding(.vertical, 2.5)
                .background(RoundedRectangle(cornerRadius: 5).fill(Color.white.opacity(0.08)))
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(Color.white.opacity(0.09))
                    .overlay(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .strokeBorder(NotchTheme.accent.opacity(fieldFocused ? 0.60 : 0.14), lineWidth: 0.8)
                    )
            )

            // Live Results List
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 4) {
                    let results = hits
                    if results.isEmpty {
                        Text("No matches for \"\(state.searchQuery)\"")
                            .font(.system(size: 11.5))
                            .foregroundStyle(NotchTheme.subtleText)
                            .padding(.top, 36)
                    } else {
                        ForEach(results) { hit in
                            Button(action: hit.action) {
                                HStack(spacing: 9) {
                                    if let img = hit.icon {
                                        AppIconView(image: img, size: 20, cornerRadius: 5)
                                    } else if let sym = hit.symbol {
                                        Image(systemName: sym)
                                            .font(.system(size: 12, weight: .semibold))
                                            .foregroundStyle(NotchTheme.accent)
                                            .frame(width: 20, height: 20)
                                            .background(RoundedRectangle(cornerRadius: 5).fill(NotchTheme.accent.opacity(0.16)))
                                    }

                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(hit.title)
                                            .font(.system(size: 12.5, weight: .semibold))
                                            .foregroundStyle(.white)
                                            .lineLimit(1)
                                        Text(hit.subtitle)
                                            .font(.system(size: 11))
                                            .foregroundStyle(NotchTheme.subtleText)
                                            .lineLimit(1)
                                    }

                                    Spacer()

                                    if hit.id == results.first?.id {
                                        Image(systemName: "return")
                                            .font(.system(size: 11, weight: .medium))
                                            .foregroundStyle(NotchTheme.accent)
                                    }
                                    Text(hit.badge)
                                        .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                                        .foregroundStyle(Color.white.opacity(0.72))
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 2.5)
                                        .background(Capsule().fill(Color.white.opacity(0.08)))
                                }
                                .padding(.horizontal, 9)
                                .padding(.vertical, 6)
                                .background(
                                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                                        .fill(hit.id == results.first?.id ? NotchTheme.accent.opacity(0.13) : NotchTheme.softSurface)
                                )
                            }
                            .buttonStyle(NotchPressStyle(scale: 0.985))
                        }
                    }
                }
            }
        }
        .onAppear {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                fieldFocused = true
            }
        }
    }
}
