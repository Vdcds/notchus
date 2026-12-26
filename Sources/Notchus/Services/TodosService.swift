import AppKit
import Foundation

enum TodoPriority: String, Codable, CaseIterable {
    case normal
    case high
    case urgent

    var label: String {
        switch self {
        case .normal: return "Normal"
        case .high: return "High"
        case .urgent: return "Urgent"
        }
    }
}

enum TodoCategory: String, Codable, CaseIterable {
    case work = "Work"
    case home = "Home"
    case focus = "Focus"

    var symbol: String {
        switch self {
        case .work: return "briefcase"
        case .home: return "house"
        case .focus: return "sparkles"
        }
    }
}

struct NotchTodoItem: Identifiable, Codable, Equatable {
    let id: UUID
    var title: String
    var isCompleted: Bool
    var priority: TodoPriority
    var category: TodoCategory
    var focusMinutes: Int
    var reminderDate: Date?
    var createdAt: Date
    var hasNotifiedReminder: Bool

    init(
        id: UUID = UUID(),
        title: String,
        isCompleted: Bool = false,
        priority: TodoPriority = .normal,
        category: TodoCategory = .work,
        focusMinutes: Int = 25,
        reminderDate: Date? = nil,
        createdAt: Date = Date(),
        hasNotifiedReminder: Bool = false
    ) {
        self.id = id
        self.title = title
        self.isCompleted = isCompleted
        self.priority = priority
        self.category = category
        self.focusMinutes = focusMinutes
        self.reminderDate = reminderDate
        self.createdAt = createdAt
        self.hasNotifiedReminder = hasNotifiedReminder
    }

    // Backwards-compatible decoding for existing todos.json
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        title = try c.decode(String.self, forKey: .title)
        isCompleted = try c.decode(Bool.self, forKey: .isCompleted)
        priority = try c.decodeIfPresent(TodoPriority.self, forKey: .priority) ?? .normal
        category = try c.decodeIfPresent(TodoCategory.self, forKey: .category) ?? .work
        focusMinutes = try c.decodeIfPresent(Int.self, forKey: .focusMinutes) ?? 25
        reminderDate = try c.decodeIfPresent(Date.self, forKey: .reminderDate)
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        hasNotifiedReminder = try c.decodeIfPresent(Bool.self, forKey: .hasNotifiedReminder) ?? false
    }

    var isDueOrOverdue: Bool {
        guard !isCompleted, let reminderDate else { return false }
        return reminderDate <= Date()
    }

    var reminderBadgeText: String? {
        guard let reminderDate else { return nil }
        let delta = reminderDate.timeIntervalSinceNow
        if delta <= 0 { return "Due" }
        let mins = Int(ceil(delta / 60))
        if mins < 60 { return "\(mins)m" }
        let f = DateFormatter()
        f.dateFormat = "h:mm a"
        return f.string(from: reminderDate)
    }
}

enum TodoSortOrder: String {
    case priority
    case newest
}

@MainActor
@Observable
final class TodosService {
    var items: [NotchTodoItem] = []
    var isAddingNew: Bool = false
    var draftTitle: String = ""
    var draftPriority: TodoPriority = .normal
    var draftCategory: TodoCategory = .work
    var draftReminderMinutes: Int? = nil
    var showCompletedTab: Bool = false
    var sortOrder: TodoSortOrder = .priority
    var selectedFocusTodoID: UUID? = nil

    @ObservationIgnored var onReminderDue: ((NotchTodoItem) -> Void)?
    @ObservationIgnored private let storageURL: URL
    @ObservationIgnored private var reminderTimer: Timer?

    init() {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support")
        let dir = appSupport.appendingPathComponent("Notchus", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        self.storageURL = dir.appendingPathComponent("todos.json")

        load()
        selectedFocusTodoID = activeItems.first?.id

        reminderTimer = Timer.scheduledTimer(withTimeInterval: 5.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.checkDueReminders()
            }
        }
    }

    var activeItems: [NotchTodoItem] {
        items
            .filter { !$0.isCompleted }
            .sorted { a, b in
                if sortOrder == .newest {
                    return a.createdAt > b.createdAt
                }
                if a.isDueOrOverdue != b.isDueOrOverdue { return a.isDueOrOverdue }
                if priorityRank(a.priority) != priorityRank(b.priority) {
                    return priorityRank(a.priority) > priorityRank(b.priority)
                }
                if let ra = a.reminderDate, let rb = b.reminderDate { return ra < rb }
                if (a.reminderDate != nil) != (b.reminderDate != nil) { return a.reminderDate != nil }
                return a.createdAt > b.createdAt
            }
    }

    var completedItems: [NotchTodoItem] {
        items.filter(\.isCompleted).sorted { $0.createdAt > $1.createdAt }
    }

    var visibleItems: [NotchTodoItem] {
        showCompletedTab ? completedItems : activeItems
    }

    var remainingCount: Int { activeItems.count }
    var completedCount: Int { completedItems.count }
    var dueCount: Int { items.filter(\.isDueOrOverdue).count }

    var focusedItem: NotchTodoItem? {
        if let id = selectedFocusTodoID, let found = items.first(where: { $0.id == id && !$0.isCompleted }) {
            return found
        }
        return activeItems.first
    }

    func selectForFocus(_ item: NotchTodoItem) {
        selectedFocusTodoID = item.id
    }

    func toggleSort() {
        sortOrder = (sortOrder == .priority) ? .newest : .priority
    }

    func commitDraft() {
        let trimmed = draftTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            isAddingNew = false
            return
        }
        let remDate = draftReminderMinutes.map { Date().addingTimeInterval(TimeInterval($0 * 60)) }
        let newItem = NotchTodoItem(
            title: trimmed,
            priority: draftPriority,
            category: draftCategory,
            focusMinutes: 25,
            reminderDate: remDate
        )
        items.insert(newItem, at: 0)
        selectedFocusTodoID = newItem.id
        draftTitle = ""
        draftPriority = .normal
        draftReminderMinutes = nil
        isAddingNew = false
        showCompletedTab = false
        save()
    }

    func toggleComplete(_ item: NotchTodoItem) {
        guard let idx = items.firstIndex(where: { $0.id == item.id }) else { return }
        items[idx].isCompleted.toggle()
        if items[idx].isCompleted {
            if let pop = NSSound(named: "Pop") {
                pop.volume = 0.35
                pop.play()
            }
            if selectedFocusTodoID == item.id {
                selectedFocusTodoID = activeItems.first?.id
            }
        }
        save()
    }

    func completeByID(_ id: UUID) {
        guard let idx = items.firstIndex(where: { $0.id == id }) else { return }
        items[idx].isCompleted = true
        if selectedFocusTodoID == id {
            selectedFocusTodoID = activeItems.first?.id
        }
        save()
    }

    func snooze(_ id: UUID, minutes: Int = 10) {
        guard let idx = items.firstIndex(where: { $0.id == id }) else { return }
        items[idx].reminderDate = Date().addingTimeInterval(TimeInterval(minutes * 60))
        items[idx].hasNotifiedReminder = false
        save()
    }

    func cycleReminder(_ item: NotchTodoItem) {
        guard let idx = items.firstIndex(where: { $0.id == item.id }) else { return }
        if items[idx].reminderDate == nil {
            items[idx].reminderDate = Date().addingTimeInterval(15 * 60)
            items[idx].hasNotifiedReminder = false
        } else if let d = items[idx].reminderDate, d.timeIntervalSinceNow < 30 * 60 {
            items[idx].reminderDate = Date().addingTimeInterval(60 * 60)
            items[idx].hasNotifiedReminder = false
        } else {
            items[idx].reminderDate = nil
            items[idx].hasNotifiedReminder = false
        }
        save()
    }

    func cycleFocusDuration(for item: NotchTodoItem) {
        guard let idx = items.firstIndex(where: { $0.id == item.id }) else { return }
        let presets = [15, 25, 45, 60]
        let current = items[idx].focusMinutes
        let next = presets.first(where: { $0 > current }) ?? presets[0]
        items[idx].focusMinutes = next
        save()
    }

    func delete(_ item: NotchTodoItem) {
        items.removeAll { $0.id == item.id }
        if selectedFocusTodoID == item.id {
            selectedFocusTodoID = activeItems.first?.id
        }
        save()
    }

    private func checkDueReminders() {
        let now = Date()
        var changed = false
        for idx in items.indices {
            if !items[idx].isCompleted,
               !items[idx].hasNotifiedReminder,
               let rem = items[idx].reminderDate,
               rem <= now {
                items[idx].hasNotifiedReminder = true
                changed = true
                onReminderDue?(items[idx])
            }
        }
        if changed { save() }
    }

    private func priorityRank(_ p: TodoPriority) -> Int {
        switch p {
        case .urgent: return 2
        case .high: return 1
        case .normal: return 0
        }
    }

    private func save() {
        if let data = try? JSONEncoder().encode(items) {
            try? data.write(to: storageURL, options: [.atomic])
        }
    }

    private func load() {
        guard let data = try? Data(contentsOf: storageURL),
              let decoded = try? JSONDecoder().decode([NotchTodoItem].self, from: data) else {
            return
        }
        items = decoded
    }
}
