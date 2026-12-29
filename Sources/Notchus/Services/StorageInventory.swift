import Foundation
import UniformTypeIdentifiers

struct DownloadItem: Identifiable, Equatable, Sendable {
    let url: URL
    let size: Int64
    let modified: Date
    let device: dev_t
    let inode: ino_t
    var id: URL { url }

    init?(_ url: URL) {
        var info = stat()
        guard lstat(url.path, &info) == 0, info.st_mode & S_IFMT == S_IFREG else { return nil }
        self.url = url
        device = info.st_dev
        inode = info.st_ino
        size = info.st_size
        modified = Date(timeIntervalSince1970: Double(info.st_mtimespec.tv_sec) + Double(info.st_mtimespec.tv_nsec) / 1e9)
    }
}

struct DownloadFolder: Identifiable, Sendable {
    let url: URL
    var size: Int64 = 0
    var count = 0
    var id: URL { url }
}

struct StorageInventory: Sendable {
    var files: [DownloadItem] = []
    var folders: [DownloadFolder] = []
    var incomplete = false
    var total: Int64 { files.reduce(0) { $0 + $1.size } }

    static func downloads(at root: URL = .downloadsDirectory) throws -> Self {
        let fm = FileManager.default
        let root = root.standardizedFileURL
        let properties: Set<URLResourceKey> = [.isDirectoryKey, .isSymbolicLinkKey, .isPackageKey, .isAliasFileKey]
        let rootInfo = try root.resourceValues(forKeys: properties)
        guard rootInfo.isDirectory == true, rootInfo.isSymbolicLink != true else { throw CocoaError(.fileReadNoPermission) }
        var skipped = false
        guard let walk = fm.enumerator(at: root, includingPropertiesForKeys: Array(properties),
                                      options: [.skipsHiddenFiles, .skipsPackageDescendants],
                                      errorHandler: { _, _ in skipped = true; return true })
        else { throw CocoaError(.fileReadNoPermission) }
        var result = Self()
        var groups = [URL: DownloadFolder]()
        var topFolder: URL?
        for case let url as URL in walk {
            try Task.checkCancellation()
            if walk.level == 1 { topFolder = nil }
            guard let info = try? url.resourceValues(forKeys: properties) else {
                skipped = true
                if url.hasDirectoryPath { walk.skipDescendants() }
                continue
            }
            // The enumerator already skips links and package descendants.
            // Calling skipDescendants on a file can skip the next sibling directory.
            if info.isSymbolicLink == true || info.isAliasFile == true || info.isPackage == true { continue }
            if info.isDirectory == true {
                if walk.level == 1 { topFolder = url }
                continue
            }
            guard !["crdownload", "download", "part", "partial"].contains(url.pathExtension.lowercased()),
                  let file = DownloadItem(url) else { continue }
            result.files.append(file)
            if let topFolder {
                var group = groups[topFolder] ?? DownloadFolder(url: topFolder)
                group.size += file.size
                group.count += 1
                groups[topFolder] = group
            }
        }
        result.incomplete = skipped
        result.files.sort { $0.size == $1.size ? $0.url.path < $1.url.path : $0.size > $1.size }
        result.folders = groups.values.sorted { $0.size == $1.size ? $0.url.path < $1.url.path : $0.size > $1.size }
        return result
    }

    // Recheck the path and file identity after confirmation. Never follow an
    // intermediate link or trash a folder, replacement file or modified file.
    static func stillMatches(_ item: DownloadItem, root: URL) -> Bool {
        let root = root.standardizedFileURL
        let target = item.url.standardizedFileURL
        return target.path.hasPrefix(root.path + "/")
            && target.resolvingSymlinksInPath().path == target.path
            && DownloadItem(item.url) == item
    }

    static func trash(_ items: [DownloadItem], screenshots: Bool,
                      move: (URL) throws -> Void = { try FileManager.default.trashItem(at: $0, resultingItemURL: nil) }) -> Int {
        if screenshots {
            let folder = ScreenshotLibrary.folder
            guard let fresh = try? ScreenshotLibrary.scan(in: folder) else { return items.count }
            return fresh.trashCaptures(items, folder: folder, move: move)
        }
        return moveMatching(items, root: .downloadsDirectory, move: move)
    }

    // A screenshot can live outside the current save folder. Restrict that
    // exception to entries still present in a fresh screenshot inventory.
    func trashCaptures(_ items: [DownloadItem], folder: URL, home: URL = .homeDirectory,
                       move: (URL) throws -> Void) -> Int {
        let allowed = Set(files.map(\.id))
        let captures = items.filter { allowed.contains($0.id) }
        return items.count - captures.count + Self.moveMatching(captures, root: home, captureFolder: folder, move: move)
    }

    private static func moveMatching(_ items: [DownloadItem], root: URL, captureFolder: URL? = nil,
                                     move: (URL) throws -> Void) -> Int {
        var failed = 0
        for item in items {
            let allowedRoot: URL
            if let captureFolder, item.url.deletingLastPathComponent().standardizedFileURL.path == captureFolder.standardizedFileURL.path {
                allowedRoot = captureFolder
            } else {
                allowedRoot = root
            }
            guard stillMatches(item, root: allowedRoot) else { failed += 1; continue }
            do { try move(item.url) }
            catch { failed += 1 }
        }
        return failed
    }
}

enum ScreenshotLibrary {
    static var folder: URL {
        let prefs = UserDefaults(suiteName: "com.apple.screencapture")
        let location = prefs?.string(forKey: "location-screenshot") ?? prefs?.string(forKey: "location")
        guard let location, !location.isEmpty else { return .desktopDirectory }
        return URL(fileURLWithPath: (location as NSString).expandingTildeInPath, isDirectory: true)
    }

    static func scan(in folder: URL, home: URL = .homeDirectory) throws -> StorageInventory {
        // Spotlight finds renamed and moved captures. Read the configured folder
        // directly as well, since a fresh capture may not be indexed yet.
        let search = Process()
        search.executableURL = URL(fileURLWithPath: "/usr/bin/mdfind")
        search.arguments = ["-0", "-onlyin", home.path, "kMDItemIsScreenCapture == 1"]
        search.qualityOfService = .utility
        let pipe = Pipe()
        search.standardOutput = pipe
        search.standardError = FileHandle.nullDevice
        var urls = Set<URL>()
        var result = StorageInventory()
        do {
            try search.run()
            let hits = pipe.fileHandleForReading.readDataToEndOfFile()
            search.waitUntilExit()
            result.incomplete = search.terminationStatus != 0
            for path in hits.split(separator: 0) {
                urls.insert(URL(fileURLWithPath: String(decoding: path, as: UTF8.self)).standardizedFileURL)
            }
        } catch { result.incomplete = true }

        do {
            let contents = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)
            let prefix = UserDefaults(suiteName: "com.apple.screencapture")?.string(forKey: "name")
            for url in contents {
                try Task.checkCancellation()
                let name = url.lastPathComponent.lowercased()
                let named = ["screenshot", "screen shot", prefix?.lowercased()].compactMap { $0 }
                    .contains { !$0.isEmpty && name.hasPrefix($0) }
                if named || getxattr(url.path, "com.apple.metadata:kMDItemIsScreenCapture", nil, 0, 0, XATTR_NOFOLLOW) > 0 {
                    urls.insert(url.standardizedFileURL)
                }
            }
        } catch is CancellationError { throw CancellationError() }
        catch {
            if urls.isEmpty { throw error }
            result.incomplete = true
        }
        for url in urls {
            try Task.checkCancellation()
            guard let type = UTType(filenameExtension: url.pathExtension), type.conforms(to: .image) || type.conforms(to: .pdf),
                  !url.pathComponents.contains(".Trash"), let item = DownloadItem(url) else { continue }
            result.files.append(item)
        }
        result.files.sort { $0.modified > $1.modified }
        return result
    }
}
