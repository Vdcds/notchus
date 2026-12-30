import AppKit
import Foundation
import SwiftUI

enum NotchMode: Equatable {
    case collapsed
    case peekingSpaces
    case notifyingAlert
    case dictating
    case cleaning
    case expanded
}

struct NotchAlertBanner: Equatable {
    enum Kind: Equatable {
        case t3Completed
        case t3Failed
        case t3ApprovalNeeded
        case timerFinished
        case reminderDue(todoID: UUID)
        case upcomingMeeting(meeting: UpcomingMeeting)
    }

    let id: String
    let kind: Kind
    let badgeTitle: String
    let headline: String
    let subtitle: String
    let metaText: String
}

enum NotchTab: String, CaseIterable, Identifiable {
    case overview
    case drop
    case media
    case agents
    case clock
    case todos
    case spaces
    case teleprompter
    case tray
    case system

    var id: String { rawValue }

    var title: String {
        switch self {
        case .overview: return "Home"
        case .drop: return "Drop"
        case .media: return "Media"
        case .agents: return "Agents"
        case .clock: return "Clock"
        case .todos: return "Tasks"
        case .spaces: return "Spaces"
        case .teleprompter: return "Prompt"
        case .tray: return "Tray"
        case .system: return "System"
        }
    }

    var symbol: String {
        switch self {
        case .overview: return "square.grid.2x2.fill"
        case .drop: return "tray.and.arrow.down.fill"
        case .media: return "music.note"
        case .agents: return "cpu"
        case .clock: return "timer"
        case .todos: return "checklist"
        case .spaces: return "macwindow.on.rectangle"
        case .teleprompter: return "text.quote"
        case .tray: return "switch.2"
        case .system: return "gauge.with.dots.needle.50percent"
        }
    }
}

@MainActor
@Observable
final class NotchState {
    var mode: NotchMode = .collapsed
    var activeTab: NotchTab = .overview
    var isPinned: Bool = false
    var isSearching: Bool = false
    var searchQuery: String = ""
    var showSettings: Bool = false
    var isInteractingWithControl: Bool = false
    var isHoveringNotification: Bool = false
    var activeAlert: NotchAlertBanner? = nil
    private(set) var limitNotices: [T3LowLimit] = []
    @ObservationIgnored private var limitDismissTask: Task<Void, Never>?

    var geometry: NotchGeometry = .current()

    // User preferences
    var showFullScreenSpaceReminder: Bool {
        didSet { UserDefaults.standard.set(showFullScreenSpaceReminder, forKey: "Notchus.showFullScreenSpaceReminder") }
    }
    var showAmbientWings: Bool {
        didSet { UserDefaults.standard.set(showAmbientWings, forKey: "Notchus.showAmbientWings") }
    }
    var notifyOnT3Completion: Bool {
        didSet { UserDefaults.standard.set(notifyOnT3Completion, forKey: "Notchus.notifyOnT3Completion") }
    }
    var notifySoundEnabled: Bool {
        didSet { UserDefaults.standard.set(notifySoundEnabled, forKey: "Notchus.notifySoundEnabled") }
    }
    var hoverDelayMs: Int {
        didSet { UserDefaults.standard.set(hoverDelayMs, forKey: "Notchus.hoverDelayMs") }
    }

    // Core services
    let media: MediaService
    let spaces: SpacesService
    let t3Code: T3CodeService
    let displays: DisplayService
    let menuBarApps: MenuBarAppsService
    let dictation: DictationService
    let teleprompter: TeleprompterService
    let battery = BatteryService()
    let systemUsage = SystemUsage()
    var systemMetric: SystemMetric = .battery
    let clock: TimerStopwatchService
    let todos: TodosService
    let calendar: CalendarService
    let fileDrop: FileDropService
    let cleanMode: CleanModeService

    @ObservationIgnored var onNeedsKeyFocusChanged: ((Bool) -> Void)?
    @ObservationIgnored var onShowArtwork: ((_ showLyrics: Bool) -> Void)?
    @ObservationIgnored var onCleanStateChanged: ((_ isActive: Bool, _ target: CleanModeTarget?) -> Void)?

    @ObservationIgnored private var peekDismissTask: Task<Void, Never>?
    @ObservationIgnored private var dictationDismissTask: Task<Void, Never>?
    @ObservationIgnored private var alertDismissTask: Task<Void, Never>?

    init() {
        let defaults = UserDefaults.standard
        self.showFullScreenSpaceReminder = defaults.object(forKey: "Notchus.showFullScreenSpaceReminder") as? Bool ?? true
        self.showAmbientWings = defaults.object(forKey: "Notchus.showAmbientWings") as? Bool ?? true
        self.notifyOnT3Completion = defaults.object(forKey: "Notchus.notifyOnT3Completion") as? Bool ?? true
        self.notifySoundEnabled = defaults.object(forKey: "Notchus.notifySoundEnabled") as? Bool ?? true
        self.hoverDelayMs = defaults.object(forKey: "Notchus.hoverDelayMs") as? Int ?? 85

        self.media = MediaService()
        self.spaces = SpacesService()
        self.t3Code = T3CodeService()
        self.displays = DisplayService()
        self.menuBarApps = MenuBarAppsService()
        self.dictation = DictationService()
        self.teleprompter = TeleprompterService()
        self.clock = TimerStopwatchService()
        self.todos = TodosService()
        self.calendar = CalendarService()
        self.fileDrop = FileDropService()
        self.cleanMode = CleanModeService()

        self.cleanMode.onStateChanged = { [weak self] isActive, target in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if isActive, let target {
                    self.peekDismissTask?.cancel()
                    self.alertDismissTask?.cancel()
                    if target.blacksOutDisplay {
                        self.isPinned = false
                        self.collapse(force: true)
                    } else {
                        self.isSearching = false
                        self.showSettings = false
                        withAnimation(NotchMotion.morph) {
                            self.mode = .cleaning
                        }
                    }
                    self.onCleanStateChanged?(true, target)
                } else {
                    if self.mode == .cleaning {
                        withAnimation(NotchMotion.collapse) {
                            self.mode = .collapsed
                        }
                    }
                    self.onCleanStateChanged?(false, target)
                }
            }
        }

        self.calendar.onMeetingSoon = { [weak self] meeting in
            Task { @MainActor [weak self] in
                self?.presentAlert(
                    NotchAlertBanner(
                        id: "meeting-\(meeting.id)",
                        kind: .upcomingMeeting(meeting: meeting),
                        badgeTitle: "Upcoming",
                        headline: meeting.title,
                        subtitle: meeting.relativeSubtitle,
                        metaText: meeting.startTimeText
                    ),
                    soundName: "Glass",
                    durationSeconds: 8.0
                )
            }
        }

        self.spaces.onSpaceChangedToFullScreen = { [weak self] _, _ in
            Task { @MainActor [weak self] in
                self?.triggerFullScreenSpacePeek()
            }
        }

        self.spaces.onWillSwitchSpace = { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if self.mode == .expanded || self.mode == .peekingSpaces {
                    self.isPinned = false
                    self.collapse(force: true)
                }
            }
        }

        self.t3Code.onLowLimits = { [weak self] warnings in
            self?.showLimitNotices(warnings)
        }

        self.t3Code.onRunCompleted = { [weak self] run in
            Task { @MainActor [weak self] in
                guard let self, self.notifyOnT3Completion else { return }
                self.presentAlert(
                    NotchAlertBanner(
                        id: run.id,
                        kind: run.status == "failed" ? .t3Failed : .t3Completed,
                        badgeTitle: run.status == "failed" ? "Task Failed" : "Task Finished",
                        headline: run.threadTitle,
                        subtitle: "\(run.projectTitle) · \(run.cleanProviderName)",
                        metaText: run.elapsedText
                    ),
                    soundName: run.status == "failed" ? "Basso" : "Glass"
                )
            }
        }

        self.t3Code.onApprovalRequested = { [weak self] run in
            Task { @MainActor [weak self] in
                guard let self, self.notifyOnT3Completion else { return }
                self.presentAlert(
                    NotchAlertBanner(
                        id: "approval-\(run.id)",
                        kind: .t3ApprovalNeeded,
                        badgeTitle: "Needs Input",
                        headline: run.threadTitle,
                        subtitle: "\(run.projectTitle) · \(run.cleanProviderName)",
                        metaText: run.elapsedText
                    ),
                    soundName: "Ping"
                )
            }
        }

        self.clock.onTimerFinished = { [weak self] label, total in
            Task { @MainActor [weak self] in
                self?.presentAlert(
                    NotchAlertBanner(
                        id: "timer-\(UUID().uuidString)",
                        kind: .timerFinished,
                        badgeTitle: "Timer Done",
                        headline: label,
                        subtitle: "\(TimerStopwatchService.formatCompact(total)) elapsed",
                        metaText: "00:00"
                    ),
                    soundName: "Hero",
                    durationSeconds: 7.0
                )
            }
        }

        self.todos.onReminderDue = { [weak self] item in
            Task { @MainActor [weak self] in
                self?.presentAlert(
                    NotchAlertBanner(
                        id: "todo-\(item.id.uuidString)",
                        kind: .reminderDue(todoID: item.id),
                        badgeTitle: "Reminder",
                        headline: item.title,
                        subtitle: "Scheduled reminder is due now",
                        metaText: "Now"
                    ),
                    soundName: "Glass",
                    durationSeconds: 7.0
                )
            }
        }
    }

    var hasLiveAmbientActivity: Bool {
        if dictation.isRecording || clock.hasActiveClockForWings || !limitNotices.isEmpty || fileDrop.isProcessing || cleanMode.isActive { return true }
        guard showAmbientWings else { return false }
        return media.track.isPlaying
            || media.isAudioActiveOnSystem
            || !t3Code.activeRuns.isEmpty
            || t3Code.pendingApprovalsCount > 0
            || todos.dueCount > 0
            || (spaces.isCurrentSpaceFullScreen && spaces.spaces.count > 1)
    }

    var needsKeyboardFocus: Bool {
        guard mode == .expanded else { return false }
        return isSearching
            || (activeTab == .teleprompter && teleprompter.isEditing)
            || (activeTab == .todos && todos.isAddingNew)
    }

    static let limitNoticeHeight: CGFloat = 42

    var currentSurfaceSize: CGSize {
        let base = baseSurfaceSize
        guard !limitNotices.isEmpty else { return base }
        return CGSize(width: max(490, base.width), height: base.height + Self.limitNoticeHeight)
    }

    var baseSurfaceSize: CGSize {
        switch mode {
        case .collapsed:
            if hasLiveAmbientActivity {
                let extra: CGFloat = clock.hasActiveClockForWings ? 156 : 132
                return CGSize(
                    width: geometry.physicalNotchWidth + extra,
                    height: max(geometry.physicalNotchHeight, 32)
                )
            }
            return CGSize(
                width: geometry.physicalNotchWidth,
                height: geometry.hasPhysicalNotch ? geometry.physicalNotchHeight : 28
            )

        case .peekingSpaces:
            let count = max(2, min(spaces.spaces.count, 5))
            let width = min(580, max(380, CGFloat(count) * 116 + 52))
            return CGSize(
                width: width,
                height: geometry.physicalNotchHeight + 54
            )

        case .notifyingAlert:
            return CGSize(
                width: 376,
                height: geometry.physicalNotchHeight + 92
            )

        case .dictating:
            return CGSize(
                width: 492,
                height: geometry.physicalNotchHeight + 74
            )

        case .cleaning:
            return CGSize(
                width: 468,
                height: geometry.physicalNotchHeight + 62
            )

        case .expanded:
            let extra = max(0, geometry.physicalNotchHeight + 4 - NotchGeometry.toolbarHeight)
            if showsHome {
                return CGSize(width: min(NotchGeometry.expandedWidth, max(526, geometry.physicalNotchWidth + 342)), height: 206 + extra)
            }
            if usesCompactPrompt {
                return CGSize(width: 530, height: 174 + extra)
            }
            if !showSettings && !isSearching && activeTab == .drop {
                return CGSize(width: NotchGeometry.expandedWidth, height: NotchGeometry.dropExpandedHeight + extra)
            }
            return CGSize(width: NotchGeometry.expandedWidth, height: NotchGeometry.expandedHeight + extra)
        }
    }

    var showsHome: Bool {
        !showSettings && !isSearching && activeTab == .overview
    }

    var usesCompactPrompt: Bool {
        !showSettings && !isSearching && activeTab == .teleprompter
            && teleprompter.isCompactEyeLine && !teleprompter.isEditing
    }

    func selectTab(_ tab: NotchTab) {
        if isSearching { closeSearch() }
        if activeTab != tab {
            if needsKeyboardFocus { releaseKeyboardFocus() }
            teleprompter.isEditing = false
            todos.isAddingNew = false
        }
        showSettings = false
        activeTab = tab
        if tab == .drop {
            fileDrop.refreshRecentScreenshots()
        }
    }

    func beginFileDragHover() {
        peekDismissTask?.cancel()
        dictationDismissTask?.cancel()
        alertDismissTask?.cancel()
        showSettings = false
        if isSearching { closeSearch() }
        fileDrop.isDragTargeted = true
        if mode != .expanded || activeTab != .drop {
            withAnimation(NotchMotion.morph) {
                activeTab = .drop
                mode = .expanded
            }
            fileDrop.refreshRecentScreenshots()
        }
    }

    func endFileDragHover() {
        if fileDrop.isDragTargeted {
            fileDrop.isDragTargeted = false
        }
    }

    func handleDroppedFiles(_ urls: [URL], append: Bool = false) {
        fileDrop.isDragTargeted = false
        showSettings = false
        if isSearching { closeSearch() }
        fileDrop.stageDroppedURLs(urls, append: append)
        if mode != .expanded || activeTab != .drop {
            withAnimation(NotchMotion.morph) {
                activeTab = .drop
                mode = .expanded
            }
        }
    }

    func handleDroppedImageData(_ data: Data) {
        fileDrop.isDragTargeted = false
        showSettings = false
        if isSearching { closeSearch() }
        fileDrop.stageImageData(data)
        if mode != .expanded || activeTab != .drop {
            withAnimation(NotchMotion.morph) {
                activeTab = .drop
                mode = .expanded
            }
        }
    }

    func expand(tab: NotchTab? = nil) {
        peekDismissTask?.cancel()
        dictationDismissTask?.cancel()
        alertDismissTask?.cancel()
        if let tab { activeTab = tab }
        withAnimation(NotchMotion.morph) {
            mode = .expanded
        }
        refreshOnExpand()
    }

    func collapse(force: Bool = false) {
        if (dictation.isRecording || cleanMode.isActive) && !force {
            return
        }
        if !force && (isPinned || isInteractingWithControl || isSearching || teleprompter.isPlaying || teleprompter.isEditing || todos.isAddingNew || fileDrop.isDragTargeted || fileDrop.isProcessing) {
            return
        }
        peekDismissTask?.cancel()
        alertDismissTask?.cancel()
        withAnimation(NotchMotion.collapse) {
            mode = .collapsed
            showSettings = false
            if force {
                isSearching = false
                searchQuery = ""
                teleprompter.isEditing = false
                teleprompter.pause()
                todos.isAddingNew = false
            }
        }
    }

    func toggleExpanded() {
        if mode == .expanded {
            isPinned = false
            collapse(force: true)
        } else {
            expand()
        }
    }

    // A separate strip keeps a limit warning visible alongside a completion
    // banner, a pinned panel, or dictation without changing keyboard focus.
    func showLimitNotices(_ warnings: [T3LowLimit]) {
        guard !warnings.isEmpty else { return }
        let incoming = Set(warnings.map(\.id))
        limitNotices = warnings + limitNotices.filter { !incoming.contains($0.id) }
        if notifySoundEnabled, !dictation.isRecording, let sound = NSSound(named: "Ping") {
            sound.volume = 0.48
            sound.play()
        }
        limitDismissTask?.cancel()
        limitDismissTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(8))
            guard !Task.isCancelled else { return }
            self?.limitNotices = []
        }
    }

    func openUsageLimits() {
        limitDismissTask?.cancel()
        limitNotices = []
        selectTab(.agents)
        if mode != .expanded { expand() }
    }

    // MARK: - Unified Dynamic Island Alert Banner (T3 / Timer / Reminder)

    func presentAlert(_ alert: NotchAlertBanner, soundName: NSSound.Name = "Glass", durationSeconds: Double = 5.2) {
        activeAlert = alert

        if notifySoundEnabled, let sound = NSSound(named: soundName) {
            sound.volume = 0.48
            sound.play()
        }

        guard mode != .dictating, !teleprompter.isPlaying else { return }

        peekDismissTask?.cancel()
        alertDismissTask?.cancel()

        if mode != .expanded {
            withAnimation(NotchMotion.morph) {
                mode = .notifyingAlert
            }
            scheduleAlertDismiss(seconds: durationSeconds)
        }
    }

    func dismissAlert() {
        alertDismissTask?.cancel()
        withAnimation(NotchMotion.collapse) {
            if mode == .notifyingAlert {
                mode = .collapsed
            }
            activeAlert = nil
        }
    }

    func scheduleAlertDismiss(seconds: Double) {
        alertDismissTask?.cancel()
        alertDismissTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            guard !Task.isCancelled else { return }
            await MainActor.run {
                guard let self, self.mode == .notifyingAlert else { return }
                if self.isHoveringNotification {
                    self.scheduleAlertDismiss(seconds: 2.0)
                    return
                }
                withAnimation(NotchMotion.collapse) {
                    self.mode = .collapsed
                    self.activeAlert = nil
                }
            }
        }
    }

    func triggerTestT3Notification() {
        showSettings = false
        isPinned = false
        mode = .collapsed
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) { [weak self] in
            self?.presentAlert(
                NotchAlertBanner(
                    id: UUID().uuidString,
                    kind: .t3Completed,
                    badgeTitle: "Task Finished",
                    headline: "Notchus website update",
                    subtitle: "notchus · Codex · 1m 42s",
                    metaText: "1m 42s"
                )
            )
        }
    }

    func triggerTestMeetingNotification() {
        showSettings = false
        isPinned = false
        mode = .collapsed
        let sample = UpcomingMeeting(
            id: UUID().uuidString,
            title: "Design review",
            startDate: Date().addingTimeInterval(5 * 60),
            endDate: Date().addingTimeInterval(35 * 60),
            joinURL: URL(string: "https://zoom.us"),
            joinLabel: "Join Zoom"
        )
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) { [weak self] in
            self?.presentAlert(
                NotchAlertBanner(
                    id: "sample-meeting-\(UUID().uuidString)",
                    kind: .upcomingMeeting(meeting: sample),
                    badgeTitle: "Upcoming",
                    headline: sample.title,
                    subtitle: sample.relativeSubtitle,
                    metaText: sample.startTimeText
                ),
                soundName: "Glass",
                durationSeconds: 7.0
            )
        }
    }

    // MARK: - Global Dictation Flow

    func toggleDictation() {
        dictationDismissTask?.cancel()
        peekDismissTask?.cancel()
        alertDismissTask?.cancel()

        if dictation.isRecording {
            dictation.stopAndInsert()
            dictationDismissTask = Task { [weak self] in
                try? await Task.sleep(nanoseconds: 1_500_000_000)
                guard !Task.isCancelled else { return }
                await MainActor.run {
                    guard let self, !self.dictation.isRecording, self.mode == .dictating else { return }
                    withAnimation(NotchMotion.collapse) {
                        self.mode = .collapsed
                    }
                }
            }
        } else {
            isSearching = false
            showSettings = false
            teleprompter.isEditing = false
            todos.isAddingNew = false
            withAnimation(NotchMotion.morph) {
                mode = .dictating
            }
            dictation.startDictation()
        }
    }

    func cancelDictation() {
        dictationDismissTask?.cancel()
        dictation.cancel()
        withAnimation(NotchMotion.collapse) {
            mode = .collapsed
        }
    }

    func triggerFullScreenSpacePeek() {
        guard showFullScreenSpaceReminder, mode != .expanded, mode != .dictating, mode != .notifyingAlert, spaces.spaces.count > 1 else { return }
        peekDismissTask?.cancel()
        withAnimation(NotchMotion.morph) {
            mode = .peekingSpaces
        }
        peekDismissTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_800_000_000)
            guard !Task.isCancelled else { return }
            await MainActor.run {
                guard let self, self.mode == .peekingSpaces else { return }
                withAnimation(NotchMotion.collapse) {
                    self.mode = .collapsed
                }
            }
        }
    }

    func requestKeyboardFocus() {
        onNeedsKeyFocusChanged?(true)
    }

    func releaseKeyboardFocus() {
        onNeedsKeyFocusChanged?(false)
    }

    func openSearch() {
        showSettings = false
        teleprompter.isEditing = false
        todos.isAddingNew = false
        isSearching = true
        if mode != .expanded {
            expand()
        }
        requestKeyboardFocus()
    }

    func closeSearch() {
        isSearching = false
        searchQuery = ""
        releaseKeyboardFocus()
    }

    func refreshOnExpand() {
        media.refreshNowPlaying()
        media.refreshVolume()
        spaces.refresh(triggerPeekIfFullScreen: false)
        t3Code.refresh()
        displays.refreshBrightnessValues()
        menuBarApps.refreshRunningApps()
        if activeTab == .drop {
            fileDrop.refreshRecentScreenshots()
        }
    }
}
