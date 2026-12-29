import SwiftUI
import ImageIO

enum StorageSection: String, CaseIterable {
    case files = "Largest files"
    case folders = "Folders"
    case screenshots = "Screenshots"
}

struct StorageBrowser: View {
    @State var section: StorageSection
    let usage: SystemUsage
    let close: () -> Void
    @State private var inventory: StorageInventory?
    @State private var folder: DownloadFolder?
    @State private var selected = Set<URL>()
    @State private var review = false
    @State private var moving = false
    @State private var error: String?
    @State private var notice: String?
    @State private var request = UUID()
    @State private var captures = ScreenshotLibrary.folder

    private var root: URL { section == .screenshots ? captures : .downloadsDirectory }
    private var files: [DownloadItem] {
        guard let list = inventory?.files else { return [] }
        if review { return list.filter { selected.contains($0.id) } }
        guard let folder else { return list }
        return list.filter { $0.url.path.hasPrefix(folder.url.path + "/") }
    }

    var body: some View {
        VStack(spacing: 7) {
            header
            Group {
                if let error {
                    VStack(spacing: 6) {
                        Text(error)
                        Button("Allow access in System Settings") {
                            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_FilesAndFolders") {
                                NSWorkspace.shared.open(url)
                            }
                        }
                        .buttonStyle(.plain).foregroundStyle(NotchTheme.accent)
                    }
                } else if let inventory {
                    if section == .screenshots && !review {
                        gallery(inventory.files)
                    } else if section == .folders && folder == nil {
                        folders(inventory.folders)
                    } else {
                        fileList(files)
                    }
                } else {
                    HStack { ProgressView().controlSize(.small); Text("Reading \(root.lastPathComponent)…") }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(NotchTheme.graphite, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            footer
        }
        .font(.system(size: 12, weight: .medium))
        .foregroundStyle(.white)
        .disabled(moving)
        .task(id: request) { await load() }
    }

    private var header: some View {
        HStack(spacing: 10) {
            if review {
                Image(systemName: "trash").foregroundStyle(NotchTheme.coral)
                let noun = section == .screenshots ? "screenshot" : "file"
                Text("Move \(selected.count) \(noun)\(selected.count == 1 ? "" : "s") to Trash?")
                    .font(.system(size: 14, weight: .semibold))
                Spacer()
                Text(section == .screenshots ? "Check original locations" : "From Downloads")
                    .foregroundStyle(NotchTheme.subtleText)
            } else {
                Button {
                    if folder != nil { folder = nil; resetSelection() } else { close() }
                } label: {
                    Label(folder == nil ? "Storage" : "Folders", systemImage: "chevron.left")
                        .frame(height: 28)
                }
                .buttonStyle(NotchPressStyle())
                Spacer(minLength: 2)
                if let folder {
                    Text(folder.url.lastPathComponent).lineLimit(1).truncationMode(.middle)
                    Spacer(minLength: 2)
                } else {
                    HStack(spacing: 2) {
                        ForEach(StorageSection.allCases, id: \.self) { tab in
                            Button {
                                guard section != tab else { return }
                                let rescan = section == .screenshots || tab == .screenshots
                                section = tab
                                resetSelection()
                                if rescan { reload() }
                            } label: {
                                Text(tab.rawValue).font(.system(size: 11.5, weight: .semibold))
                                    .padding(.horizontal, 12).frame(height: 24)
                                    .foregroundStyle(section == tab ? .black : NotchTheme.secondaryText)
                                    .background(section == tab ? SystemMetric.storage.tint : .clear, in: Capsule())
                            }
                            .buttonStyle(NotchPressStyle())
                            .accessibilityAddTraits(section == tab ? .isSelected : [])
                        }
                    }
                    .padding(2).background(NotchTheme.graphite, in: Capsule())
                    Spacer(minLength: 2)
                }
                HoverIconButton(symbol: "folder", helpText: "Open " + (folder?.url ?? root).path) {
                    NSWorkspace.shared.open(folder?.url ?? root)
                }
                HoverIconButton(symbol: "arrow.clockwise", helpText: "Refresh files") { reload() }
            }
        }
        .frame(height: 28)
        .padding(.horizontal, 4)
    }

    @ViewBuilder private func folders(_ groups: [DownloadFolder]) -> some View {
        if groups.isEmpty {
            Text("No folders with eligible files in Downloads").foregroundStyle(NotchTheme.subtleText)
        } else {
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(groups) { group in
                        Button {
                            folder = group
                            resetSelection()
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: "folder.fill").foregroundStyle(SystemMetric.storage.tint)
                                Text(group.url.lastPathComponent).lineLimit(1).truncationMode(.middle)
                                Spacer()
                                Text("\(group.count) \(group.count == 1 ? "file" : "files")").foregroundStyle(NotchTheme.subtleText)
                                sizeLabel(group.size)
                                Image(systemName: "chevron.right").font(.system(size: 10))
                            }
                            .padding(.horizontal, 14).frame(height: 33).contentShape(Rectangle())
                        }
                        .background(alignment: .leading) {
                            GeometryReader { proxy in
                                let fraction = CGFloat(group.size) / CGFloat(max(1, groups.first?.size ?? 0))
                                Capsule().fill(SystemMetric.storage.tint.opacity(0.46))
                                    .frame(width: proxy.size.width * fraction, height: 2)
                            }
                            .frame(height: 2)
                            .padding(.horizontal, 14).offset(y: 15)
                        }
                        .buttonStyle(NotchPressStyle(scale: 0.99))
                        .help("Review files in " + group.url.lastPathComponent)
                    }
                }
            }
        }
    }

    @ViewBuilder private func fileList(_ items: [DownloadItem]) -> some View {
        if items.isEmpty {
            Text("No eligible files in Downloads").foregroundStyle(NotchTheme.subtleText)
        } else {
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(items) { item in
                        HStack(spacing: 8) {
                            Button { toggle(item) } label: {
                                HStack(spacing: 10) {
                                    Image(systemName: selected.contains(item.id) ? "checkmark.circle.fill" : "circle")
                                        .font(.system(size: 15))
                                        .foregroundStyle(selected.contains(item.id) ? SystemMetric.storage.tint : NotchTheme.subtleText)
                                    if section == .screenshots {
                                        CaptureThumbnail(item: item, height: 26).frame(width: 40)
                                    }
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(item.url.lastPathComponent).lineLimit(1).truncationMode(.middle)
                                        let parent = item.url.deletingLastPathComponent()
                                        if section == .screenshots || parent.path != URL.downloadsDirectory.path {
                                            Text((parent.path as NSString).abbreviatingWithTildeInPath)
                                                .font(.system(size: 10)).lineLimit(1).truncationMode(.middle)
                                                .foregroundStyle(NotchTheme.subtleText)
                                        }
                                    }
                                    Spacer(minLength: 2)
                                    sizeLabel(item.size)
                                }
                                .frame(height: 33).contentShape(Rectangle())
                            }
                            .buttonStyle(NotchPressStyle(scale: 0.99))
                            .help(item.url.path)
                            .accessibilityAddTraits(selected.contains(item.id) ? .isSelected : [])
                            HoverIconButton(symbol: "magnifyingglass", helpText: "Reveal in Finder") {
                                NSWorkspace.shared.activateFileViewerSelecting([item.url])
                            }
                        }
                        .padding(.leading, 13).padding(.trailing, 8)
                        .background(selected.contains(item.id) ? SystemMetric.storage.tint.opacity(0.09) : .clear)
                    }
                }
            }
            .id(review)
        }
    }

    @ViewBuilder private func gallery(_ items: [DownloadItem]) -> some View {
        if items.isEmpty {
            Text("No screenshots found").foregroundStyle(NotchTheme.subtleText)
        } else {
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 5), spacing: 9) {
                    ForEach(items) { item in
                        let checked = selected.contains(item.id)
                        ZStack(alignment: .topTrailing) {
                            Button { toggle(item) } label: {
                                VStack(spacing: 4) {
                                    CaptureThumbnail(item: item)
                                        .overlay {
                                            RoundedRectangle(cornerRadius: 8)
                                                .strokeBorder(checked ? SystemMetric.storage.tint : NotchTheme.hairline,
                                                              lineWidth: checked ? 2 : 1)
                                        }
                                        .overlay(alignment: .topLeading) {
                                            Image(systemName: checked ? "checkmark.circle.fill" : "circle")
                                                .font(.system(size: 16, weight: .semibold))
                                                .foregroundStyle(checked ? SystemMetric.storage.tint : .white)
                                                .background(.black.opacity(0.65), in: Circle())
                                                .padding(5)
                                        }
                                    Text(item.modified, format: .dateTime.month(.abbreviated).day().hour().minute())
                                        .font(.system(size: 10).monospacedDigit())
                                        .foregroundStyle(checked ? SystemMetric.storage.tint : NotchTheme.secondaryText)
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(NotchPressStyle())
                            .help(item.url.path)
                            .accessibilityLabel(item.url.lastPathComponent)
                            .accessibilityAddTraits(checked ? .isSelected : [])
                            Button { NSWorkspace.shared.activateFileViewerSelecting([item.url]) } label: {
                                Image(systemName: "magnifyingglass")
                                    .font(.system(size: 10, weight: .semibold))
                                    .frame(width: 19, height: 19)
                                    .background(.black.opacity(0.65), in: Circle())
                                    .padding(4)
                            }
                            .buttonStyle(NotchPressStyle())
                            .accessibilityLabel("Reveal " + item.url.lastPathComponent + " in Finder")
                            .help("Reveal in Finder")
                        }
                    }
                }.padding(10)
            }
        }
    }

    private var footer: some View {
        HStack(spacing: 10) {
            if let inventory {
                let checking = !selected.isEmpty
                let grouping = section == .folders && folder == nil
                let count = checking ? selected.count : folder?.count ?? inventory.files.count
                let bytes = checking ? inventory.files.filter { selected.contains($0.id) }.reduce(0) { $0 + $1.size }
                                     : folder?.size ?? inventory.total
                if review {
                    action(moving ? "Moving…" : "Move to Trash", color: NotchTheme.coral) { moveSelected() }
                }
                if grouping {
                    let grouped = inventory.folders.reduce(0) { $0 + $1.size }
                    Text("\(inventory.folders.count) folders · \(format(grouped))").monospacedDigit()
                    if inventory.incomplete { Text("Partial scan").foregroundStyle(NotchTheme.amber) }
                } else if let notice {
                    Text(notice).foregroundStyle(NotchTheme.secondaryText)
                } else {
                    Text("\(count) \(checking ? "selected" : count == 1 ? "file" : "files") · \(format(bytes))").monospacedDigit()
                    if inventory.incomplete {
                        Text("Partial scan").foregroundStyle(NotchTheme.amber)
                    }
                }
                Spacer(minLength: 0)
                if review {
                    Button("Cancel") { review = false }.buttonStyle(.plain).frame(width: 84)
                } else if checking {
                    Button("Clear") { resetSelection() }.buttonStyle(.plain)
                    action("Review selection", color: SystemMetric.storage.tint) { review = true }
                } else if section == .screenshots {
                    Text((captures.path as NSString).abbreviatingWithTildeInPath)
                        .lineLimit(1).truncationMode(.middle).foregroundStyle(NotchTheme.subtleText)
                    if !inventory.files.isEmpty {
                        Button("Select all") {
                            selected = Set(inventory.files.map(\.id))
                            notice = nil
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(SystemMetric.storage.tint)
                        .fixedSize()
                    }
                } else if grouping {
                    let direct = bytes - inventory.folders.reduce(0) { $0 + $1.size }
                    Text("\(format(direct)) directly in Downloads").foregroundStyle(NotchTheme.subtleText)
                } else if !inventory.files.isEmpty {
                    Button("Select largest \(min(count, 10))") {
                        selected = Set(files.prefix(10).map(\.id))
                        notice = nil
                    }.buttonStyle(.plain).foregroundStyle(SystemMetric.storage.tint)
                }
            }
        }
        .lineLimit(1)
        .frame(height: 28)
        .padding(.horizontal, 6)
    }

    private func action(_ title: String, color: Color, _ perform: @escaping () -> Void) -> some View {
        Button(action: perform) {
            Text(title).fontWeight(.semibold).foregroundStyle(.black)
                .padding(.horizontal, 13).frame(height: 27).background(color, in: Capsule())
        }.buttonStyle(NotchPressStyle())
    }

    private func format(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }

    private func sizeLabel(_ bytes: Int64) -> some View {
        Text(format(bytes)).monospacedDigit().foregroundStyle(SystemMetric.storage.tint)
            .frame(width: 84, alignment: .trailing)
    }

    private func toggle(_ item: DownloadItem) {
        if !selected.insert(item.id).inserted { selected.remove(item.id) }
        notice = nil
        if selected.isEmpty { review = false }
    }

    private func resetSelection() {
        selected.removeAll()
        review = false
        notice = nil
    }

    private func reload() {
        resetSelection()
        folder = nil
        error = nil
        inventory = nil
        request = UUID()
    }

    private func load() async {
        captures = ScreenshotLibrary.folder
        let screenshots = section == .screenshots
        let directory = root
        let task = Task.detached(priority: .utility) {
            try screenshots ? ScreenshotLibrary.scan(in: directory) : StorageInventory.downloads()
        }
        do {
            let data = try await withTaskCancellationHandler(operation: { try await task.value }, onCancel: { task.cancel() })
            if !Task.isCancelled { inventory = data }
        } catch {
            guard !Task.isCancelled else { return }
            self.error = "Can’t read " + directory.lastPathComponent + ". Check folder access."
        }
    }

    private func moveSelected() {
        guard review, !moving, let inventory else { return }
        let screenshots = section == .screenshots
        let items = inventory.files.filter { selected.contains($0.id) }
        guard !items.isEmpty else { return }
        moving = true
        Task {
            let failed = await Task.detached(priority: .userInitiated) {
                StorageInventory.trash(items, screenshots: screenshots)
            }.value
            moving = false
            reload()
            notice = "\(items.count - failed) moved to Trash" + (failed > 0 ? " · \(failed) skipped or failed" : "")
            await usage.refresh()
        }
    }
}

private struct CaptureThumbnail: View {
    let item: DownloadItem
    var height: CGFloat = 68
    @State private var thumbnail: CGImage?

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8).fill(Color.black.opacity(0.45))
            if let thumbnail {
                Image(decorative: thumbnail, scale: 2).resizable().scaledToFit()
            } else {
                Image(systemName: "photo").foregroundStyle(NotchTheme.subtleText)
            }
        }
        .frame(height: height)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .task(id: item.modified) {
            let url = item.url
            let task = Task.detached(priority: .utility) { () -> CGImage? in
                if let values = try? url.resourceValues(forKeys: [.ubiquitousItemDownloadingStatusKey]),
                   values.ubiquitousItemDownloadingStatus == .notDownloaded { return nil }
                guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
                return CGImageSourceCreateThumbnailAtIndex(source, 0, [
                    kCGImageSourceCreateThumbnailFromImageAlways: true,
                    kCGImageSourceCreateThumbnailWithTransform: true,
                    kCGImageSourceThumbnailMaxPixelSize: 240
                ] as CFDictionary)
            }
            let image = await task.value
            if !Task.isCancelled { thumbnail = image }
        }
    }
}
