import AppKit
import Carbon.HIToolbox
import SwiftUI

final class NotchPanel: NSPanel {
    var allowsKeyFocus: Bool = false

    override var canBecomeKey: Bool {
        allowsKeyFocus
    }

    override var canBecomeMain: Bool {
        false
    }
}

final class NotchDropContainerView: NSView {
    var onDragEntered: (() -> Void)?
    var onDragExited: (() -> Void)?
    var onDropURLs: (([URL], Bool) -> Void)?
    var onDropImageData: ((Data) -> Void)?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        registerForDraggedTypes([.fileURL, .png, .tiff])
    }

    required init?(coder: NSCoder) { nil }

    private func extractFileURLs(from pb: NSPasteboard) -> [URL] {
        (pb.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL]) ?? []
    }

    private func canAccept(_ sender: NSDraggingInfo) -> Bool {
        // Ignore drags originating inside the notch itself (e.g. dragging a screenshot or output file out).
        guard sender.draggingSource == nil else { return false }
        let pb = sender.draggingPasteboard
        if !extractFileURLs(from: pb).isEmpty { return true }
        return pb.data(forType: .png) != nil || pb.data(forType: .tiff) != nil
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard canAccept(sender) else { return [] }
        onDragEntered?()
        return .copy
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard canAccept(sender) else { return [] }
        return .copy
    }

    override func draggingExited(_ sender: NSDraggingInfo?) {
        onDragExited?()
    }

    override func draggingEnded(_ sender: NSDraggingInfo) {
        onDragExited?()
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        guard sender.draggingSource == nil else { return false }
        let pb = sender.draggingPasteboard
        let append = NSEvent.modifierFlags.contains(.option)
        let urls = extractFileURLs(from: pb)
        if !urls.isEmpty {
            onDropURLs?(urls, append)
            return true
        }
        if let png = pb.data(forType: .png) {
            onDropImageData?(png)
            return true
        }
        if let tiff = pb.data(forType: .tiff) {
            onDropImageData?(tiff)
            return true
        }
        onDragExited?()
        return false
    }
}

@MainActor
final class NotchWindowController {
    let state: NotchState
    private let panel: NotchPanel
    private var artworkPanel: ArtworkPanel?
    private let cleanBlackout = CleanBlackoutController()
    private let hostingView: NSHostingView<NotchRootView>

    private var globalMouseMoveMonitor: Any?
    private var localMouseMoveMonitor: Any?
    private var globalMouseDownMonitor: Any?
    private var globalMouseUpMonitor: Any?
    private var localKeyMonitor: Any?
    private var screenObserver: NSObjectProtocol?
    private var toggleHotKeyRef: EventHotKeyRef?
    private var dictateHotKeyRef: EventHotKeyRef?
    private var hotKeyHandlerRef: EventHandlerRef?

    private var hoverOpenTask: Task<Void, Never>?
    private var hoverCloseTask: Task<Void, Never>?
    private var lastObservedDragChangeCount: Int = NSPasteboard(name: .drag).changeCount
    private var externalFileDragActive: Bool = false

    init(state: NotchState) {
        self.state = state

        let initialGeom = state.geometry
        let panel = NotchPanel(
            contentRect: initialGeom.hostPanelFrame,
            styleMask: [.borderless, .nonactivatingPanel, .utilityWindow],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.isMovable = false
        panel.acceptsMouseMovedEvents = true
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.worksWhenModal = true
        panel.becomesKeyOnlyIfNeeded = true
        panel.ignoresMouseEvents = true
        panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.statusWindow)) + 3)
        panel.collectionBehavior = [
            .canJoinAllSpaces,
            .stationary,
            .ignoresCycle,
            .fullScreenAuxiliary
        ]

        let rootView = NotchRootView(state: state)
        let hosting = NSHostingView(rootView: rootView)
        hosting.frame = NSRect(origin: .zero, size: initialGeom.hostPanelFrame.size)
        hosting.autoresizingMask = [.width, .height]
        hosting.wantsLayer = true
        hosting.layer?.backgroundColor = NSColor.clear.cgColor

        let container = NotchDropContainerView(frame: NSRect(origin: .zero, size: initialGeom.hostPanelFrame.size))
        container.autoresizingMask = [.width, .height]
        container.wantsLayer = true
        container.layer?.backgroundColor = NSColor.clear.cgColor
        container.addSubview(hosting)

        panel.contentView = container
        self.panel = panel
        self.hostingView = hosting

        container.onDragEntered = { [weak self] in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.hoverCloseTask?.cancel()
                self.hoverCloseTask = nil
                self.state.beginFileDragHover()
                self.panel.ignoresMouseEvents = false
                self.panel.orderFrontRegardless()
            }
        }
        container.onDragExited = { [weak self] in
            Task { @MainActor [weak self] in
                self?.state.endFileDragHover()
            }
        }
        container.onDropURLs = { [weak self] urls, append in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.externalFileDragActive = false
                self.state.handleDroppedFiles(urls, append: append)
                self.panel.ignoresMouseEvents = false
                self.panel.orderFrontRegardless()
            }
        }
        container.onDropImageData = { [weak self] data in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.externalFileDragActive = false
                self.state.handleDroppedImageData(data)
                self.panel.ignoresMouseEvents = false
                self.panel.orderFrontRegardless()
            }
        }

        setupMonitors()
        registerGlobalHotKeys()
        observeScreenChanges()

        state.onShowArtwork = { [weak self] in self?.showArtwork(lyrics: $0) }
        state.onCleanStateChanged = { [weak self] active, target in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if active, let target {
                    self.artworkPanel?.dismiss()
                    self.hoverOpenTask?.cancel()
                    self.hoverOpenTask = nil
                    self.hoverCloseTask?.cancel()
                    self.hoverCloseTask = nil
                    if target.blacksOutDisplay {
                        self.panel.ignoresMouseEvents = true
                        self.cleanBlackout.present(service: self.state.cleanMode)
                    } else {
                        self.cleanBlackout.dismiss()
                        self.panel.ignoresMouseEvents = false
                        self.panel.orderFrontRegardless()
                    }
                } else {
                    self.cleanBlackout.dismiss()
                    self.handlePointerMove(at: NSEvent.mouseLocation)
                }
            }
        }
        state.onNeedsKeyFocusChanged = { [weak self] wantsFocus in
            Task { @MainActor [weak self] in
                self?.setKeyFocus(wantsFocus)
            }
        }
    }

    deinit {
        if let m = globalMouseMoveMonitor { NSEvent.removeMonitor(m) }
        if let m = localMouseMoveMonitor { NSEvent.removeMonitor(m) }
        if let m = globalMouseDownMonitor { NSEvent.removeMonitor(m) }
        if let m = globalMouseUpMonitor { NSEvent.removeMonitor(m) }
        if let m = localKeyMonitor { NSEvent.removeMonitor(m) }
        if let obs = screenObserver { NotificationCenter.default.removeObserver(obs) }
        if let hk = toggleHotKeyRef { UnregisterEventHotKey(hk) }
        if let hk = dictateHotKeyRef { UnregisterEventHotKey(hk) }
        if let handler = hotKeyHandlerRef { RemoveEventHandler(handler) }
    }

    func show() {
        repositionPanel()
        panel.orderFrontRegardless()
    }

    private func observeScreenChanges() {
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.repositionPanel()
            }
        }
    }

    private func repositionPanel() {
        if let screen = NSScreen.screens.first {
            artworkPanel?.setFrame(screen.frame, display: true)
        }
        let geom = NotchGeometry.current()
        state.geometry = geom
        panel.setFrame(geom.hostPanelFrame, display: true)
    }

    private func showArtwork(lyrics: Bool) {
        guard artworkPanel == nil, lyrics ? state.media.track.hasContent : state.media.track.artwork != nil,
              let screen = NSScreen.screens.first else { return }
        hoverOpenTask?.cancel()
        hoverOpenTask = nil
        hoverCloseTask?.cancel()
        hoverCloseTask = nil
        state.collapse()
        panel.ignoresMouseEvents = true
        state.media.showsLyrics = lyrics
        let artwork = ArtworkPanel(frame: screen.frame, media: state.media) { [weak self] in
            self?.artworkPanel = nil
            self?.handlePointerMove(at: NSEvent.mouseLocation)
        }
        artworkPanel = artwork
        artwork.present()
    }

    private func setupMonitors() {
        globalMouseMoveMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged]) { [weak self] event in
            let loc = NSEvent.mouseLocation
            let isDragEvent = event.type == .leftMouseDragged
            Task { @MainActor [weak self] in
                if isDragEvent {
                    self?.handleExternalDragMove(at: loc)
                }
                self?.handlePointerMove(at: loc)
            }
        }

        localMouseMoveMonitor = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged]) { [weak self] event in
            let loc = NSEvent.mouseLocation
            Task { @MainActor [weak self] in
                self?.handlePointerMove(at: loc)
            }
            return event
        }

        globalMouseDownMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            let loc = NSEvent.mouseLocation
            Task { @MainActor [weak self] in
                self?.handleGlobalClick(at: loc)
            }
        }

        globalMouseUpMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseUp]) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.externalFileDragActive = false
                self.state.endFileDragHover()
            }
        }

        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { [weak self] event in
            guard let self else { return event }
            if let artwork = self.artworkPanel {
                return artwork.handleKey(event) ? nil : event
            }
            if event.keyCode == 53 { // Escape
                if self.state.mode == .dictating {
                    self.state.cancelDictation()
                    return nil
                } else if self.state.mode == .notifyingAlert {
                    self.state.dismissAlert()
                    return nil
                } else if self.state.isSearching {
                    self.state.closeSearch()
                    self.syncKeyFocus()
                    return nil
                } else if self.state.teleprompter.isEditing {
                    self.state.teleprompter.isEditing = false
                    self.syncKeyFocus()
                    return nil
                } else if self.state.todos.isAddingNew {
                    self.state.todos.isAddingNew = false
                    self.syncKeyFocus()
                    return nil
                } else if self.state.mode == .expanded {
                    self.state.isPinned = false
                    self.state.collapse(force: true)
                    return nil
                }
            }
            return event
        }
    }

    private func handleExternalDragMove(at mousePoint: NSPoint) {
        guard artworkPanel == nil, !cleanBlackout.isPresented, state.mode != .dictating, state.mode != .cleaning else { return }
        let dragPB = NSPasteboard(name: .drag)
        let currentChange = dragPB.changeCount
        if currentChange != lastObservedDragChangeCount {
            lastObservedDragChangeCount = currentChange
            let types = Set(dragPB.types ?? [])
            externalFileDragActive = types.contains(.fileURL) || types.contains(.png) || types.contains(.tiff)
        }
        guard externalFileDragActive else { return }

        let geom = state.geometry
        let currentSize = state.currentSurfaceSize
        let inDropWake = geom.dropWakeTriggerRect.contains(mousePoint)
        let inExpandedSurface = state.mode == .expanded && geom.surfaceScreenRect(
            width: currentSize.width,
            height: currentSize.height,
            padding: 16
        ).contains(mousePoint)

        if inDropWake || inExpandedSurface {
            hoverOpenTask?.cancel()
            hoverOpenTask = nil
            hoverCloseTask?.cancel()
            hoverCloseTask = nil
            state.beginFileDragHover()
            panel.ignoresMouseEvents = false
            panel.orderFrontRegardless()
        }
    }

    private func handlePointerMove(at mousePoint: NSPoint) {
        guard artworkPanel == nil, !cleanBlackout.isPresented else { return }
        let geom = state.geometry
        let currentSize = state.currentSurfaceSize
        let surfaceRect = geom.surfaceScreenRect(width: currentSize.width, height: currentSize.height, padding: 10)
        let triggerRect = geom.hoverTriggerRect

        let insideSurface = surfaceRect.contains(mousePoint)
        let insideTrigger = triggerRect.contains(mousePoint)

        // Capture pointer events ONLY when hovering over the visible notch surface
        let shouldAcceptMouse = state.fileDrop.isDragTargeted
            || (state.mode == .expanded && insideSurface)
            || (state.mode == .dictating && insideSurface)
            || (state.mode == .cleaning && insideSurface)
            || (state.mode == .notifyingAlert && insideSurface)
            || (state.mode == .peekingSpaces && insideSurface)
            || (state.mode == .collapsed && state.hasLiveAmbientActivity && insideSurface)

        if panel.ignoresMouseEvents == shouldAcceptMouse {
            panel.ignoresMouseEvents = !shouldAcceptMouse
        }

        if state.mode == .notifyingAlert {
            state.isHoveringNotification = insideSurface
        } else if state.isHoveringNotification {
            state.isHoveringNotification = false
        }

        syncKeyFocus()

        switch state.mode {
        case .dictating, .cleaning:
            hoverOpenTask?.cancel()
            hoverOpenTask = nil
            hoverCloseTask?.cancel()
            hoverCloseTask = nil

        case .notifyingAlert:
            hoverOpenTask?.cancel()
            hoverOpenTask = nil
            hoverCloseTask?.cancel()
            hoverCloseTask = nil

        case .collapsed, .peekingSpaces:
            if insideTrigger || (state.mode == .peekingSpaces && insideSurface) {
                hoverCloseTask?.cancel()
                if hoverOpenTask == nil {
                    let delayNs = UInt64(max(20, state.hoverDelayMs)) * 1_000_000
                    hoverOpenTask = Task { [weak self] in
                        try? await Task.sleep(nanoseconds: delayNs)
                        guard !Task.isCancelled else { return }
                        await MainActor.run {
                            guard let self, self.state.mode != .dictating else { return }
                            self.hoverOpenTask = nil
                            let latestPoint = NSEvent.mouseLocation
                            if self.state.geometry.hoverTriggerRect.contains(latestPoint)
                                || (self.state.mode == .peekingSpaces && self.state.geometry.surfaceScreenRect(
                                    width: self.state.currentSurfaceSize.width,
                                    height: self.state.currentSurfaceSize.height,
                                    padding: 12
                                ).contains(latestPoint)) {
                                self.state.expand()
                                self.panel.ignoresMouseEvents = false
                                self.panel.orderFrontRegardless()
                            }
                        }
                    }
                }
            } else {
                hoverOpenTask?.cancel()
                hoverOpenTask = nil
            }

        case .expanded:
            if insideSurface || insideTrigger {
                hoverCloseTask?.cancel()
                hoverCloseTask = nil
            } else {
            if !state.isPinned
                && !state.isInteractingWithControl
                && !state.isSearching
                && !state.teleprompter.isPlaying
                && !state.teleprompter.isEditing
                && !state.todos.isAddingNew
                && !state.fileDrop.isDragTargeted
                && !state.fileDrop.isProcessing
                && hoverCloseTask == nil {
                    hoverCloseTask = Task { [weak self] in
                        try? await Task.sleep(nanoseconds: 300_000_000)
                        guard !Task.isCancelled else { return }
                        await MainActor.run {
                            guard let self else { return }
                            self.hoverCloseTask = nil
                            let latestPoint = NSEvent.mouseLocation
                            let latestRect = self.state.geometry.surfaceScreenRect(
                                width: self.state.currentSurfaceSize.width,
                                height: self.state.currentSurfaceSize.height,
                                padding: 12
                            )
                            if !latestRect.contains(latestPoint)
                                && !self.state.isPinned
                                && !self.state.isInteractingWithControl
                                && !self.state.isSearching
                                && !self.state.teleprompter.isPlaying
                                && !self.state.teleprompter.isEditing
                                && !self.state.todos.isAddingNew
                                && !self.state.fileDrop.isDragTargeted
                                && !self.state.fileDrop.isProcessing {
                                self.state.collapse()
                                self.panel.ignoresMouseEvents = true
                                self.syncKeyFocus()
                            }
                        }
                    }
                }
            }
        }
    }

    private func handleGlobalClick(at mousePoint: NSPoint) {
        if let artworkPanel, !artworkPanel.frame.contains(mousePoint) {
            artworkPanel.dismiss()
            return
        }
        guard state.mode == .expanded else { return }
        let rect = state.geometry.surfaceScreenRect(
            width: state.currentSurfaceSize.width,
            height: state.currentSurfaceSize.height,
            padding: 8
        )
        if !rect.contains(mousePoint) {
            if state.isSearching {
                state.closeSearch()
                syncKeyFocus()
            }
            if state.teleprompter.isEditing {
                state.teleprompter.isEditing = false
                syncKeyFocus()
            }
            if state.todos.isAddingNew {
                state.todos.isAddingNew = false
                syncKeyFocus()
            }
            if !state.isPinned && !state.teleprompter.isPlaying {
                state.collapse(force: true)
                panel.ignoresMouseEvents = true
            }
        }
    }

    private func setKeyFocus(_ needsKey: Bool) {
        if panel.allowsKeyFocus != needsKey {
            panel.allowsKeyFocus = needsKey
        }
        if needsKey {
            panel.ignoresMouseEvents = false
            NSApp.activate(ignoringOtherApps: true)
            panel.makeKeyAndOrderFront(nil)
        } else {
            panel.resignKey()
        }
    }

    private func syncKeyFocus() {
        let needsKey = state.needsKeyboardFocus
        if panel.allowsKeyFocus != needsKey {
            setKeyFocus(needsKey)
        }
    }

    // MARK: - Global Hotkeys (⌃⌥N Toggle Notch, ⌃⌥D Global Dictation)

    private func registerGlobalHotKeys() {
        var eventSpec = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )

        let selfPtr = Unmanaged.passUnretained(self).toOpaque()
        let callback: EventHandlerUPP = { _, event, userData in
            guard let userData, let event else { return noErr }
            var hkID = EventHotKeyID()
            GetEventParameter(
                event,
                EventParamName(kEventParamDirectObject),
                EventParamType(typeEventHotKeyID),
                nil,
                MemoryLayout<EventHotKeyID>.size,
                nil,
                &hkID
            )
            let controller = Unmanaged<NotchWindowController>.fromOpaque(userData).takeUnretainedValue()
            let id = hkID.id
            Task { @MainActor in
                if id == 1 {
                    controller.toggleNotchFromHotKey()
                } else if id == 2 {
                    controller.toggleDictationFromHotKey()
                }
            }
            return noErr
        }

        InstallEventHandler(
            GetApplicationEventTarget(),
            callback,
            1,
            &eventSpec,
            selfPtr,
            &hotKeyHandlerRef
        )

        let modifiers = UInt32(controlKey | optionKey)

        let notchKeyID = EventHotKeyID(signature: OSType(0x4E544348), id: 1) // 'NTCH'
        RegisterEventHotKey(UInt32(kVK_ANSI_N), modifiers, notchKeyID, GetApplicationEventTarget(), 0, &toggleHotKeyRef)

        let dictateKeyID = EventHotKeyID(signature: OSType(0x4E544348), id: 2)
        RegisterEventHotKey(UInt32(kVK_ANSI_D), modifiers, dictateKeyID, GetApplicationEventTarget(), 0, &dictateHotKeyRef)
    }

    private func toggleNotchFromHotKey() {
        artworkPanel?.dismiss()
        state.toggleExpanded()
        let isExpanded = state.mode == .expanded
        panel.ignoresMouseEvents = !isExpanded
        if isExpanded {
            panel.orderFrontRegardless()
        }
    }

    private func toggleDictationFromHotKey() {
        artworkPanel?.dismiss()
        state.toggleDictation()
        panel.allowsKeyFocus = false // NEVER steal focus from the app where the user's cursor sits!
        panel.orderFrontRegardless()
    }
}
