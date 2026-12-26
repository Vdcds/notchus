import SwiftUI

struct TodosTabView: View {
    @Bindable var state: NotchState
    @FocusState private var addFieldFocused: Bool
    @Namespace private var filterNS

    private var todos: TodosService { state.todos }
    private var clock: TimerStopwatchService { state.clock }

    private let ink = Color.white

    var body: some View {
        HStack(spacing: 10) {
            tasksCard
                .frame(maxWidth: .infinity)

            focusCard
                .frame(width: 204)
        }
        .frame(maxHeight: .infinity)
    }

    private var tasksCard: some View {
        ZStack {
            TactileTexturedBackground(
                baseColor: NotchTheme.graphite,
                highlightColor: NotchTheme.raised,
                grainOpacity: 0.08,
                cornerRadius: 16
            )

            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 4) {
                    filterPill(title: "To do", count: todos.remainingCount, selected: !todos.showCompletedTab) {
                        withAnimation(NotchMotion.tabSwitch) { todos.showCompletedTab = false }
                    }
                    filterPill(title: "Completed", count: todos.completedCount, selected: todos.showCompletedTab) {
                        withAnimation(NotchMotion.tabSwitch) { todos.showCompletedTab = true }
                    }
                    Spacer()
                    Button { withAnimation(NotchMotion.micro) { todos.toggleSort() } } label: {
                        Label(todos.sortOrder == .priority ? "Priority" : "Newest", systemImage: "arrow.up.arrow.down")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(NotchTheme.secondaryText)
                            .frame(height: 26)
                    }
                    .buttonStyle(NotchPressStyle())
                    .help("Change sort order")
                }

                if todos.visibleItems.isEmpty {
                    Spacer(minLength: 4)
                    HStack(spacing: 6) {
                        Image(systemName: todos.showCompletedTab ? "tray" : "checkmark.circle")
                            .font(.system(size: 12))
                        Text(todos.showCompletedTab ? "No completed tasks yet" : "All caught up for today")
                            .font(.system(size: 12, weight: .medium))
                    }
                    .foregroundStyle(NotchTheme.secondaryText)
                    .frame(maxWidth: .infinity)
                    Spacer(minLength: 4)
                } else {
                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(spacing: 0) {
                            ForEach(Array(todos.visibleItems.enumerated()), id: \.element.id) { idx, item in
                                TaskRow(
                                    item: item,
                                    ink: ink,
                                    isSelectedForFocus: todos.focusedItem?.id == item.id,
                                    onToggle: {
                                        withAnimation(NotchMotion.tabSwitch) {
                                            todos.toggleComplete(item)
                                        }
                                    },
                                    onFocusPlay: {
                                        withAnimation(NotchMotion.tabSwitch) {
                                            todos.selectForFocus(item)
                                            clock.subMode = .timer
                                            clock.setTimerPreset(minutes: item.focusMinutes, label: item.title)
                                            clock.toggleTimer()
                                        }
                                    },
                                    onCycleReminder: {
                                        withAnimation(NotchMotion.micro) {
                                            todos.cycleReminder(item)
                                        }
                                    },
                                    onDelete: {
                                        withAnimation(NotchMotion.tabSwitch) {
                                            todos.delete(item)
                                        }
                                    }
                                )

                                if idx < todos.visibleItems.count - 1 {
                                    EditorialDottedRule(color: ink.opacity(0.22))
                                        .padding(.vertical, 3)
                                }
                            }
                        }
                    }
                    .frame(maxHeight: .infinity)
                }

                HStack(spacing: 6) {
                    if todos.isAddingNew {
                        HStack(spacing: 6) {
                            TextField("Task title", text: Binding(
                                get: { todos.draftTitle },
                                set: { todos.draftTitle = $0 }
                            ))
                            .textFieldStyle(.plain)
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(ink)
                            .focused($addFieldFocused)
                            .onSubmit {
                                withAnimation(NotchMotion.tabSwitch) {
                                    todos.commitDraft()
                                    state.releaseKeyboardFocus()
                                }
                            }

                            // Quick reminder cycle pill right inside input
                            Button {
                                if todos.draftReminderMinutes == nil {
                                    todos.draftReminderMinutes = 15
                                } else if todos.draftReminderMinutes == 15 {
                                    todos.draftReminderMinutes = 60
                                } else {
                                    todos.draftReminderMinutes = nil
                                }
                            } label: {
                                HStack(spacing: 2.5) {
                                    Image(systemName: todos.draftReminderMinutes != nil ? "bell.fill" : "bell")
                                        .font(.system(size: 9))
                                    if let m = todos.draftReminderMinutes {
                                        Text("\(m)m")
                                            .font(.system(size: 8.5, weight: .bold, design: .rounded))
                                    }
                                }
                                .foregroundStyle(ink.opacity(0.85))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2.5)
                                .background(Capsule().fill(NotchTheme.softSurfaceHover))
                            }
                            .buttonStyle(NotchPressStyle())
                            .help("Cycle reminder (15m / 1h / Off)")

                            Button {
                                withAnimation(NotchMotion.tabSwitch) {
                                    todos.commitDraft()
                                    state.releaseKeyboardFocus()
                                }
                            } label: {
                                Text("Add")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(.black)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 3)
                                    .background(Capsule().fill(NotchTheme.accent))
                            }
                            .buttonStyle(NotchPressStyle())
                            .disabled(todos.draftTitle.trimmingCharacters(in: .whitespaces).isEmpty)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5.5)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Color.black.opacity(0.23))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .strokeBorder(NotchTheme.accent.opacity(0.8), lineWidth: 0.8)
                                )
                        )
                        .tint(NotchTheme.accent)
                        .onAppear {
                            state.requestKeyboardFocus()
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.06) {
                                addFieldFocused = true
                            }
                        }
                    } else {
                        Button {
                            withAnimation(NotchMotion.micro) {
                                todos.isAddingNew = true
                            }
                            state.requestKeyboardFocus()
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
                                addFieldFocused = true
                            }
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "plus")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(NotchTheme.accent)
                                Text("Add a task")
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(NotchTheme.secondaryText)
                                Spacer()
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(NotchTheme.softSurface)
                            )
                        }
                        .buttonStyle(NotchPressStyle(scale: 0.98))
                    }

                }
            }
            .padding(12)
        }
    }

    private func filterPill(title: String, count: Int, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Text(title)
                    .font(.system(size: 12, weight: selected ? .semibold : .medium))
                Text("\(count)")
                    .font(.system(size: 9.5, weight: .semibold, design: .rounded).monospacedDigit())
                    .opacity(0.75)
                    .contentTransition(.numericText())
            }
            .foregroundStyle(selected ? NotchTheme.accent : NotchTheme.secondaryText)
            .padding(.horizontal, 8.5)
            .padding(.vertical, 3.5)
            .background {
                if selected {
                    Capsule()
                        .fill(NotchTheme.accent.opacity(0.12))
                        .matchedGeometryEffect(id: "todoFilterPill", in: filterNS)
                }
            }
        }
        .buttonStyle(NotchPressStyle())
    }

    private var focusCard: some View {
        let focused = todos.focusedItem
        let sameTask = focused?.title == clock.timerLabel
        let isFocusingThis = sameTask && clock.isTimerRunning
        let paused = sameTask && !clock.isTimerRunning && clock.timerRemaining > 0
            && clock.timerRemaining < clock.timerTotalDuration

        return VStack(spacing: 0) {
            ZStack(alignment: .bottomLeading) {
                RidgeLandscape()
                MiniCDSSpriteView(mood: isFocusingThis ? .sipping : .idleChill, height: 60, interactive: true)
                    .padding(.leading, 14)
                    .padding(.bottom, 4)
                VStack(alignment: .leading, spacing: 4) {
                    Text(isFocusingThis ? "Focusing" : (paused ? "Paused" : "Focus"))
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(NotchTheme.accent)
                    if let focused {
                        let duration = isFocusingThis || paused ? clock.timerRemaining : Double(focused.focusMinutes * 60)
                        Text(TimerStopwatchService.formatCompact(duration))
                            .font(.system(size: 26, weight: .medium, design: .rounded).monospacedDigit())
                            .contentTransition(.numericText())
                    }
                }
                .shadow(color: .black.opacity(0.9), radius: 4)
                .padding(.leading, 72)
                .padding(.bottom, 12)
            }
            .frame(maxHeight: .infinity)
            Text(focused?.title ?? "Add a task to start focusing")
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(.white)
                .lineLimit(1)
                .padding(.horizontal, 12)
                .frame(height: 36)
                .help(focused?.title ?? "")

            HStack(spacing: 7) {
                Button {
                    guard let f = focused else { return }
                    withAnimation(NotchMotion.micro) {
                        if isFocusingThis || paused {
                            clock.toggleTimer()
                        } else {
                            clock.subMode = .timer
                            clock.setTimerPreset(minutes: f.focusMinutes, label: f.title)
                            clock.toggleTimer()
                        }
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: isFocusingThis ? "pause.fill" : "play.fill")
                            .font(.system(size: 10, weight: .bold))
                        Text(isFocusingThis ? "Pause" : (paused ? "Resume" : "Start"))
                            .font(.system(size: 11.5, weight: .semibold))
                    }
                    .foregroundStyle(.black)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(
                        Capsule()
                            .fill(NotchTheme.accent)
                    )
                }
                .buttonStyle(NotchPressStyle(scale: 0.96))
                .disabled(focused == nil)
                .opacity(focused == nil ? 0.45 : 1)

                Button {
                    guard let f = focused else { return }
                    withAnimation(NotchMotion.tabSwitch) {
                        if isFocusingThis || paused { clock.resetTimer() }
                        todos.toggleComplete(f)
                    }
                } label: {
                    Image(systemName: "checkmark")
                        .font(.system(size: 11.5, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 32, height: 32)
                        .background(Circle().fill(NotchTheme.softSurfaceHover))
                }
                .buttonStyle(NotchPressStyle(scale: 0.90))
                .disabled(focused == nil)
                .opacity(focused == nil ? 0.45 : 1)
                .help("Mark task done")
            }
            .padding(.horizontal, 12)

            // Micro bottom row: Set time + Chime toggle
            HStack(spacing: 12) {
                Button {
                    guard let f = focused else { return }
                    withAnimation(NotchMotion.micro) {
                        todos.cycleFocusDuration(for: f)
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "slider.horizontal.3")
                            .font(.system(size: 9.5))
                        Text("Set time")
                            .font(.system(size: 10, weight: .medium))
                    }
                    .foregroundStyle(Color.white.opacity(0.74))
                }
                .buttonStyle(NotchPressStyle())
                .disabled(focused == nil || isFocusingThis || paused)
                .opacity(focused == nil || isFocusingThis || paused ? 0.5 : 1)

                Button {
                    withAnimation(NotchMotion.micro) {
                        state.notifySoundEnabled.toggle()
                    }
                } label: {
                    Image(systemName: state.notifySoundEnabled ? "speaker.wave.2" : "speaker.slash")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.68))
                }
                .buttonStyle(NotchPressStyle())
                .help(state.notifySoundEnabled ? "Mute timer chime" : "Enable timer chime")
            }
            .padding(.top, 7)
            .padding(.bottom, 10)
        }
        .background(NotchTheme.graphite)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

private struct TaskRow: View {
    let item: NotchTodoItem
    let ink: Color
    let isSelectedForFocus: Bool
    let onToggle: () -> Void
    let onFocusPlay: () -> Void
    let onCycleReminder: () -> Void
    let onDelete: () -> Void

    @State private var isHovering = false

    var body: some View {
        HStack(alignment: .center, spacing: 9) {
            // Tactile Ink Circle Checkbox
            Button(action: onToggle) {
                ZStack {
                    Circle()
                        .stroke(item.isCompleted ? NotchTheme.accent : NotchTheme.subtleText, lineWidth: 1.4)
                        .frame(width: 15, height: 15)
                    if item.isCompleted {
                        Circle()
                            .fill(ink)
                            .frame(width: 15, height: 15)
                        Image(systemName: "checkmark")
                            .font(.system(size: 8.5, weight: .bold))
                            .foregroundStyle(Color.black)
                    }
                }
            }
            .buttonStyle(NotchPressStyle(scale: 0.86))
            .accessibilityLabel(item.isCompleted ? "Reopen task" : "Complete task")

            // Title & Rich Metadata Sub-Row
            VStack(alignment: .leading, spacing: 2) {
                Text(item.title)
                    .font(.system(size: 12.5, weight: .medium))
                    .strikethrough(item.isCompleted, color: ink.opacity(0.45))
                    .foregroundStyle(ink.opacity(item.isCompleted ? 0.50 : 0.94))
                    .lineLimit(1)

                HStack(spacing: 7) {
                    Text("\(item.focusMinutes) min")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(ink.opacity(0.56))

                    if item.priority != .normal {
                        HStack(spacing: 2.5) {
                            Image(systemName: "flag.fill")
                                .font(.system(size: 8))
                            Text(item.priority.label)
                                .font(.system(size: 9, weight: .semibold))
                        }
                        .foregroundStyle(item.priority == .urgent ? NotchTheme.coral : ink.opacity(0.80))
                    }

                    HStack(spacing: 2.5) {
                        Image(systemName: item.category.symbol)
                            .font(.system(size: 8.5))
                        Text(item.category.rawValue)
                            .font(.system(size: 10, weight: .medium))
                    }
                    .foregroundStyle(NotchTheme.accent)

                    if let rem = item.reminderBadgeText, !item.isCompleted {
                        Button(action: onCycleReminder) {
                            HStack(spacing: 2.5) {
                                Image(systemName: "bell")
                                    .font(.system(size: 8.5))
                                Text(rem)
                                    .font(.system(size: 9, weight: .semibold))
                            }
                            .foregroundStyle(item.isDueOrOverdue ? NotchTheme.coral : ink.opacity(0.75))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            Spacer(minLength: 4)

            // Subtle Right Controls (▶ Focus + 🔔 Reminder + × Delete)
            HStack(spacing: 6) {
                if !item.isCompleted {
                    Button(action: onFocusPlay) {
                        Image(systemName: "play.fill")
                            .font(.system(size: 8.5))
                            .foregroundStyle(isSelectedForFocus ? NotchTheme.accent : NotchTheme.secondaryText)
                    }
                    .buttonStyle(NotchPressStyle(scale: 0.85))
                    .help("Focus on this task")
                }

                if isHovering {
                    Button(action: onCycleReminder) {
                        Image(systemName: "bell")
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundStyle(ink.opacity(0.65))
                    }
                    .buttonStyle(NotchPressStyle())
                    .help("Set / cycle reminder")

                    Button(action: onDelete) {
                        Image(systemName: "xmark")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(NotchTheme.secondaryText)
                    }
                    .buttonStyle(NotchPressStyle())
                    .help("Delete")
                }
            }
        }
        .padding(.vertical, 5)
        .padding(.horizontal, 4)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(isHovering ? NotchTheme.softSurfaceHover : Color.clear)
        )
        .onHover { h in
            withAnimation(NotchMotion.micro) {
                isHovering = h
            }
        }
    }
}
