import AppKit
import Foundation
import ImageIO
import UniformTypeIdentifiers

@MainActor
@Observable
final class FileDropService {
    var items: [DroppedFileItem] = []
    var selectedGroup: FileActionGroup = .all
    var isDragTargeted: Bool = false
    var isProcessing: Bool = false
    var activeActionTitle: String?
    var lastResult: FileActionResult?
    var errorMessage: String?
    var copiedFeedback: Bool = false

    var recentScreenshots: [DroppedFileItem] = []
    var isLoadingScreenshots: Bool = false

    @ObservationIgnored private var screenshotTask: Task<Void, Never>?
    @ObservationIgnored private var actionTask: Task<Void, Never>?
    @ObservationIgnored private var folderWatchSource: DispatchSourceFileSystemObject?
    @ObservationIgnored private var folderWatchFD: Int32 = -1
    @ObservationIgnored private var thumbnailCache: [String: NSImage] = [:]
    @ObservationIgnored private var lastScreenshotScan: Date = .distantPast

    let hasFFmpeg: Bool = FileActionProcessor.hasFFmpeg

    init() {
        startWatchingScreenshotFolder()
        refreshRecentScreenshots(force: true)
    }

    deinit {
        folderWatchSource?.cancel()
        if folderWatchFD >= 0 {
            close(folderWatchFD)
        }
    }

    var availableActions: [FileAction] {
        FileActionCatalog.actions(for: items, hasFFmpeg: hasFFmpeg)
    }

    var filteredActions: [FileAction] {
        let all = availableActions
        if selectedGroup == .all { return all }
        let subset = all.filter { $0.group == selectedGroup }
        return subset.isEmpty ? all : subset
    }

    var availableGroups: [FileActionGroup] {
        let groups = Set(availableActions.map(\.group))
        return FileActionGroup.allCases.filter { $0 == .all || groups.contains($0) }
    }

    var primaryCategoryLabel: String {
        guard let first = items.first else { return "Drop" }
        if items.count > 1 {
            let cats = Set(items.map(\.category))
            if cats.count == 1 {
                return "\(items.count) \(first.category.displayName)s"
            }
            return "\(items.count) Files"
        }
        if first.ext == "xlsx" || first.ext == "xls" { return "Excel" }
        if first.ext == "csv" { return "CSV" }
        if first.ext == "tsv" { return "TSV" }
        return first.category.displayName
    }

    // MARK: - Staging Files

    func stageDroppedURLs(_ urls: [URL], append: Bool = false) {
        let valid = urls
            .map(\.standardizedFileURL)
            .filter { FileManager.default.fileExists(atPath: $0.path) }
        guard !valid.isEmpty else { return }

        errorMessage = nil
        lastResult = nil
        selectedGroup = .all

        let existingPaths = Set(items.map { $0.url.path })
        let newItems = valid.compactMap { url -> DroppedFileItem? in
            if append && existingPaths.contains(url.path) { return nil }
            let cachedThumb = cachedThumbnail(for: url)
            return DroppedFileItem(url: url, thumbnail: cachedThumb)
        }

        if append {
            items.append(contentsOf: newItems)
        } else {
            items = newItems
        }

        for item in newItems {
            hydrateMetadataAndThumbnail(for: item.id, url: item.url, category: item.category)
        }
    }

    func stageImageData(_ data: Data, suggestedName: String = "Dropped-Image") {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("NotchusDrop", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let formatter = DateFormatter()
        formatter.dateFormat = "HHmmss"
        let stamp = formatter.string(from: Date())
        let out = dir.appendingPathComponent("\(suggestedName)-\(stamp).png")
        if let nsImage = NSImage(data: data),
           let tiff = nsImage.tiffRepresentation,
           let rep = NSBitmapImageRep(data: tiff),
           let png = rep.representation(using: .png, properties: [:]) {
            do {
                try png.write(to: out)
                stageDroppedURLs([out])
            } catch {
                errorMessage = "Could not save clipboard image."
            }
        } else {
            do {
                try data.write(to: out)
                stageDroppedURLs([out])
            } catch {
                errorMessage = "Could not save dropped image."
            }
        }
    }

    func selectScreenshot(_ item: DroppedFileItem, append: Bool = false) {
        if append {
            if !items.contains(where: { $0.url == item.url }) {
                var copy = item
                copy.thumbnail = item.thumbnail ?? cachedThumbnail(for: item.url)
                items.append(copy)
                hydrateMetadataAndThumbnail(for: copy.id, url: copy.url, category: copy.category)
            }
            lastResult = nil
            errorMessage = nil
        } else {
            stageDroppedURLs([item.url], append: false)
        }
    }

    func removeItem(_ item: DroppedFileItem) {
        items.removeAll { $0.id == item.id }
        if items.isEmpty {
            lastResult = nil
            errorMessage = nil
            selectedGroup = .all
        }
    }

    func clearItems() {
        actionTask?.cancel()
        isProcessing = false
        activeActionTitle = nil
        items = []
        lastResult = nil
        errorMessage = nil
        selectedGroup = .all
    }

    func pasteFromClipboard() {
        let pb = NSPasteboard.general
        if let urls = pb.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL],
           !urls.isEmpty {
            stageDroppedURLs(urls)
            return
        }
        if let png = pb.data(forType: .png) {
            stageImageData(png, suggestedName: "Clipboard")
            return
        }
        if let tiff = pb.data(forType: .tiff) {
            stageImageData(tiff, suggestedName: "Clipboard")
            return
        }
        if let text = pb.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty {
            // Check if clipboard text is a valid local file path
            let expanded = (text as NSString).expandingTildeInPath
            if FileManager.default.fileExists(atPath: expanded) {
                stageDroppedURLs([URL(fileURLWithPath: expanded)])
                return
            }
            // Otherwise if valid JSON text, save as temp JSON so user can format / TS-convert / CSV!
            if let data = text.data(using: .utf8),
               (try? JSONSerialization.jsonObject(with: data)) != nil {
                let dir = FileManager.default.temporaryDirectory.appendingPathComponent("NotchusDrop", isDirectory: true)
                try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                let out = dir.appendingPathComponent("Clipboard-\(Int(Date().timeIntervalSince1970)).json")
                if (try? data.write(to: out)) != nil {
                    stageDroppedURLs([out])
                    return
                }
            }
        }
        errorMessage = "Clipboard has no file, image, or JSON."
    }

    func pickFiles(onPanelVisibilityChanged: ((Bool) -> Void)? = nil) {
        onPanelVisibilityChanged?(true)
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        panel.prompt = "Drop in Notch"
        panel.begin { [weak self] response in
            Task { @MainActor [weak self] in
                onPanelVisibilityChanged?(false)
                guard let self, response == .OK, !panel.urls.isEmpty else { return }
                self.stageDroppedURLs(panel.urls)
            }
        }
    }

    // MARK: - Running Actions

    func runAction(_ action: FileAction) {
        guard !items.isEmpty, !isProcessing else { return }
        let urls = items.map(\.url)
        isProcessing = true
        activeActionTitle = action.title
        errorMessage = nil
        lastResult = nil
        copiedFeedback = false

        actionTask?.cancel()
        actionTask = Task { [weak self] in
            do {
                let result = try await FileActionProcessor.run(action: action, on: urls)
                guard !Task.isCancelled else { return }
                await MainActor.run {
                    guard let self else { return }
                    self.isProcessing = false
                    self.activeActionTitle = nil
                    self.lastResult = result
                    if let text = result.copiedText, !text.isEmpty {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(text, forType: .string)
                        self.flashCopied()
                    }
                    if let sound = NSSound(named: "Pop") {
                        sound.volume = 0.35
                        sound.play()
                    }
                }
            } catch {
                guard !Task.isCancelled else { return }
                await MainActor.run {
                    guard let self else { return }
                    self.isProcessing = false
                    self.activeActionTitle = nil
                    self.errorMessage = error.localizedDescription
                }
            }
        }
    }

    func copyResultToClipboard() {
        guard let result = lastResult else { return }
        let pb = NSPasteboard.general
        pb.clearContents()
        if let text = result.copiedText, !text.isEmpty {
            pb.setString(text, forType: .string)
            flashCopied()
            return
        }
        if !result.outputURLs.isEmpty {
            // Write file URLs; for single image also include image data so pasting into apps works directly
            if result.outputURLs.count == 1,
               let url = result.primaryURL,
               DroppedFileCategory.classify(url: url) == .image,
               let img = NSImage(contentsOf: url) {
                pb.writeObjects([url as NSURL, img])
            } else {
                pb.writeObjects(result.outputURLs as [NSURL])
            }
            flashCopied()
        }
    }

    func revealResultInFinder() {
        guard let result = lastResult, !result.outputURLs.isEmpty else { return }
        NSWorkspace.shared.activateFileViewerSelecting(result.outputURLs)
    }

    func useResultAsInput() {
        guard let result = lastResult, !result.outputURLs.isEmpty else { return }
        stageDroppedURLs(result.outputURLs)
    }

    func openResultWithDefaultApp() {
        guard let url = lastResult?.primaryURL else { return }
        NSWorkspace.shared.open(url)
    }

    private func flashCopied() {
        copiedFeedback = true
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(1.6))
            self?.copiedFeedback = false
        }
    }

    // MARK: - Recent Screenshots Watcher & Loader

    func refreshRecentScreenshots(force: Bool = false) {
        if !force && Date().timeIntervalSince(lastScreenshotScan) < 3.0 && !recentScreenshots.isEmpty {
            return
        }
        lastScreenshotScan = Date()
        screenshotTask?.cancel()
        if recentScreenshots.isEmpty {
            isLoadingScreenshots = true
        }
        let folder = ScreenshotLibrary.folder
        screenshotTask = Task.detached(priority: .utility) {
            let scanned = (try? ScreenshotLibrary.scan(in: folder))?.files ?? []
            let top = Array(scanned.prefix(14))
            var built: [DroppedFileItem] = []
            for entry in top {
                guard !Task.isCancelled else { return }
                let thumb = await FileActionProcessor.generateThumbnail(url: entry.url, category: .image, maxPixelSize: 160)
                let item = DroppedFileItem(url: entry.url, isScreenshot: true, thumbnail: thumb)
                built.append(item)
            }
            guard !Task.isCancelled else { return }
            let finalItems = built
            await MainActor.run { [weak self] in
                guard let self else { return }
                self.isLoadingScreenshots = false
                self.recentScreenshots = finalItems
                for item in finalItems {
                    if let thumb = item.thumbnail {
                        self.storeThumbnail(thumb, for: item.url)
                    }
                }
            }
        }
    }

    private func startWatchingScreenshotFolder() {
        let folder = ScreenshotLibrary.folder
        let fd = open(folder.path, O_EVTONLY)
        guard fd >= 0 else { return }
        folderWatchFD = fd
        let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: [.write, .rename], queue: .global(qos: .utility))
        source.setEventHandler { [weak self] in
            Task { @MainActor [weak self] in
                // Small settle delay so macOS finishes flushing the PNG to disk
                try? await Task.sleep(for: .milliseconds(350))
                self?.refreshRecentScreenshots(force: true)
            }
        }
        source.resume()
        folderWatchSource = source
    }

    // MARK: - Metadata & Thumbnail Hydration

    private func hydrateMetadataAndThumbnail(for itemID: UUID, url: URL, category: DroppedFileCategory) {
        Task { [weak self] in
            async let meta = FileActionProcessor.inspectMetadata(url: url, category: category)
            async let thumb = FileActionProcessor.generateThumbnail(url: url, category: category, maxPixelSize: 180)
            let (resolvedMeta, resolvedThumb) = await (meta, thumb)
            await MainActor.run { [weak self] in
                guard let self, let idx = self.items.firstIndex(where: { $0.id == itemID }) else { return }
                if let resolvedMeta {
                    self.items[idx].metadataSummary = resolvedMeta
                }
                if let resolvedThumb {
                    self.items[idx].thumbnail = resolvedThumb
                    self.storeThumbnail(resolvedThumb, for: url)
                }
            }
        }
    }

    private func cacheKey(for url: URL) -> String {
        let mtime = (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate?.timeIntervalSince1970) ?? 0
        return "\(url.path)#\(Int(mtime))"
    }

    private func cachedThumbnail(for url: URL) -> NSImage? {
        thumbnailCache[cacheKey(for: url)]
    }

    private func storeThumbnail(_ image: NSImage, for url: URL) {
        if thumbnailCache.count > 64 {
            thumbnailCache.removeAll(keepingCapacity: true)
        }
        thumbnailCache[cacheKey(for: url)] = image
    }
}
