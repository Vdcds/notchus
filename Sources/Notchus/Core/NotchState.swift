import Foundation
import SwiftUI

enum NotchMode: Equatable {
    case collapsed
    case peekingSpaces
    case dictating
    case expanded
}

enum NotchTab: String, CaseIterable, Identifiable {
    case overview
    case media
    case agents
    case spaces
    case teleprompter
    case tray

    var id: String { rawValue }

    var title: String {
        switch self {
        case .overview: return "Home"
        case .media: return "Media"
        case .agents: return "T3"
        case .spaces: return "Spaces"
        case .teleprompter: return "Prompt"
        case .tray: return "Tray"
        }
    }

    var symbol: String {
        switch self {
        case .overview: return "square.grid.2x2.fill"
        case .media: return "music.note"
        case .agents: return "cpu"
        case .spaces: return "macwindow.on.rectangle"
        case .teleprompter: return "text.quote"
        case .tray: return "menubar.rectangle"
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

    var geometry: NotchGeometry = .current()

    // User preferences
    var showFullScreenSpaceReminder: Bool {
        didSet { UserDefaults.standard.set(showFullScreenSpaceReminder, forKey: "Notchus.showFullScreenSpaceReminder") }
    }
    var showAmbientWings: Bool {
        didSet { UserDefaults.standard.set(showAmbientWings, forKey: "Notchus.showAmbientWings") }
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

    @ObservationIgnored private var peekDismissTask: Task<Void, Never>?
    @ObservationIgnored private var dictationDismissTask: Task<Void, Never>?

    init() {
        let defaults = UserDefaults.standard
        self.showFullScreenSpaceReminder = defaults.object(forKey: "Notchus.showFullScreenSpaceReminder") as? Bool ?? true
        self.showAmbientWings = defaults.object(forKey: "Notchus.showAmbientWings") as? Bool ?? true
        self.hoverDelayMs = defaults.object(forKey: "Notchus.hoverDelayMs") as? Int ?? 85

        self.media = MediaService()
        self.spaces = SpacesService()
        self.t3Code = T3CodeService()
        self.displays = DisplayService()
        self.menuBarApps = MenuBarAppsService()
        self.dictation = DictationService()
        self.teleprompter = TeleprompterService()

        self.spaces.onSpaceChangedToFullScreen = { [weak self] _, _ in
            Task { @MainActor [weak self] in
                self?.triggerFullScreenSpacePeek()
            }
        }
    }

    var hasLiveAmbientActivity: Bool {
        if dictation.isRecording { return true }
        guard showAmbientWings else { return false }
        return media.track.isPlaying
            || media.isAudioActiveOnSystem
            || !t3Code.activeRuns.isEmpty
            || t3Code.pendingApprovalsCount > 0
            || (spaces.isCurrentSpaceFullScreen && spaces.spaces.count > 1)
    }

    var needsKeyboardFocus: Bool {
        guard mode == .expanded else { return false }
        return isSearching || (activeTab == .teleprompter && teleprompter.isEditing)
    }

    var currentSurfaceSize: CGSize {
        switch mode {
        case .collapsed:
            if hasLiveAmbientActivity {
                let extra: CGFloat = 128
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
            let width = min(540, max(360, CGFloat(count) * 108 + 48))
            return CGSize(
                width: width,
                height: geometry.physicalNotchHeight + 50
            )

        case .dictating:
            return CGSize(
                width: 472,
                height: geometry.physicalNotchHeight + 70
            )

        case .expanded:
            if showSettings {
                return CGSize(width: NotchGeometry.expandedWidth, height: 268)
            }
            if isSearching {
                return CGSize(width: NotchGeometry.expandedWidth, height: 276)
            }
            if activeTab == .teleprompter {
                if teleprompter.isEditing {
                    return CGSize(width: NotchGeometry.expandedWidth, height: 272)
                }
                if teleprompter.isCompactEyeLine {
                    return CGSize(width: 496, height: 156)
                }
                return CGSize(width: NotchGeometry.expandedWidth, height: 236)
            }
            return CGSize(width: NotchGeometry.expandedWidth, height: NotchGeometry.expandedHeight)
        }
    }

    func expand(tab: NotchTab? = nil) {
        peekDismissTask?.cancel()
        dictationDismissTask?.cancel()
        if let tab { activeTab = tab }
        withAnimation(.spring(response: 0.32, dampingFraction: 0.82, blendDuration: 0.06)) {
            mode = .expanded
        }
        refreshOnExpand()
    }

    func collapse(force: Bool = false) {
        if dictation.isRecording && !force {
            return
        }
        if !force && (isPinned || isInteractingWithControl || isSearching || teleprompter.isPlaying || teleprompter.isEditing) {
            return
        }
        peekDismissTask?.cancel()
        withAnimation(.spring(response: 0.28, dampingFraction: 0.85, blendDuration: 0.06)) {
            mode = .collapsed
            showSettings = false
            if force {
                isSearching = false
                searchQuery = ""
                teleprompter.isEditing = false
                teleprompter.pause()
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

    // MARK: - Global Dictation Flow

    func toggleDictation() {
        dictationDismissTask?.cancel()
        peekDismissTask?.cancel()

        if dictation.isRecording {
            dictation.stopAndInsert()
            // Keep the notch pill briefly visible to confirm insertion, then smoothly collapse
            dictationDismissTask = Task { [weak self] in
                try? await Task.sleep(nanoseconds: 1_400_000_000)
                guard !Task.isCancelled else { return }
                await MainActor.run {
                    guard let self, !self.dictation.isRecording, self.mode == .dictating else { return }
                    withAnimation(.spring(response: 0.30, dampingFraction: 0.85)) {
                        self.mode = .collapsed
                    }
                }
            }
        } else {
            isSearching = false
            showSettings = false
            teleprompter.isEditing = false
            withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) {
                mode = .dictating
            }
            dictation.startDictation()
        }
    }

    func cancelDictation() {
        dictationDismissTask?.cancel()
        dictation.cancel()
        withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
            mode = .collapsed
        }
    }

    func triggerFullScreenSpacePeek() {
        guard showFullScreenSpaceReminder, mode != .expanded, mode != .dictating, spaces.spaces.count > 1 else { return }
        peekDismissTask?.cancel()
        withAnimation(.spring(response: 0.34, dampingFraction: 0.82)) {
            mode = .peekingSpaces
        }
        peekDismissTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_800_000_000)
            guard !Task.isCancelled else { return }
            await MainActor.run {
                guard let self, self.mode == .peekingSpaces else { return }
                withAnimation(.spring(response: 0.30, dampingFraction: 0.86)) {
                    self.mode = .collapsed
                }
            }
        }
    }

    func openSearch() {
        showSettings = false
        teleprompter.isEditing = false
        isSearching = true
        if mode != .expanded {
            expand()
        }
    }

    func closeSearch() {
        isSearching = false
        searchQuery = ""
    }

    func refreshOnExpand() {
        media.refreshNowPlaying()
        media.refreshVolume()
        spaces.refresh(triggerPeekIfFullScreen: false)
        t3Code.refresh()
        displays.refreshBrightnessValues()
        menuBarApps.refreshRunningApps()
    }
}
