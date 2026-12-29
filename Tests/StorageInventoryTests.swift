// swiftc -parse-as-library Sources/Notchus/Services/StorageInventory.swift Tests/StorageInventoryTests.swift -o /tmp/inventory-tests && /tmp/inventory-tests
import Foundation

@main
struct StorageInventoryTests {
    static func main() throws {
        let fm = FileManager.default
        let base = fm.temporaryDirectory.resolvingSymlinksInPath().appending(path: UUID().uuidString)
        let root = base.appending(path: "Downloads")
        let first = root.appending(path: "Albums/One")
        let sibling = base.appending(path: "Downloads-old")
        for folder in [first, root.appending(path: "Backups"), sibling, root.appending(path: "Test.app/Contents")] {
            try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        }
        defer { try? fm.removeItem(at: base) }
        func write(_ dir: URL, _ name: String, _ size: Int) throws -> URL {
            let file = dir.appending(path: name)
            try Data(repeating: 42, count: size).write(to: file)
            return file
        }

        let largest = try write(first, "large.zip", 420)
        _ = try write(first, "other.png", 35)
        _ = try write(root, "file.zip", 120)
        _ = try write(root, "Backups/data", 72)
        _ = try write(root, "Test.app/Contents/asset", 2000)
        _ = try write(root, ".hidden", 5050)
        _ = try write(root, "unfinished.crdownload", 20000)
        let outside = try write(sibling, "secret", 2000)
        try fm.createSymbolicLink(at: root.appending(path: "linkedDir"), withDestinationURL: sibling)
        try fm.createSymbolicLink(at: root.appending(path: "linkedFile"), withDestinationURL: outside)
        let result = try StorageInventory.downloads(at: root)
        precondition(result.total == 647 && !result.incomplete)
        precondition(result.files.map(\.size) == [420, 120, 72, 35])
        precondition(result.folders.map(\.size) == [455, 72])
        precondition(result.folders.map(\.count) == [2, 1])
        let original = result.files[0]
        precondition(StorageInventory.stillMatches(original, root: root))
        precondition(!StorageInventory.stillMatches(DownloadItem(outside)!, root: root))
        precondition(DownloadItem(root.appending(path: "linkedFile")) == nil)
        precondition(!StorageInventory.stillMatches(DownloadItem(root.appending(path: "linkedDir/secret"))!, root: root))
        try fm.moveItem(at: largest, to: first.appending(path: "renamed"))
        _ = try write(first, "large.zip", 420)
        precondition(!StorageInventory.stillMatches(original, root: root))
        let replacement = DownloadItem(largest)!
        try Data([0]).write(to: largest)
        precondition(!StorageInventory.stillMatches(replacement, root: root))
        let captures = base.appending(path: "captures")
        try fm.createDirectory(at: captures, withIntermediateDirectories: true)
        _ = try write(captures, "Screenshot 1.png", 10)
        _ = try write(captures, "Screenshot 2.mov", 4)
        _ = try write(captures, "other.jpg", 4)
        let library = try ScreenshotLibrary.scan(in: captures, home: captures)
        precondition(library.files.map(\.size) == [10])
        // Exercise the same confirmation checks with a recording move operation.
        let selected = library.files[0]
        let second = try write(captures, "Screenshot 3.png", 11)
        let ignored = DownloadItem(captures.appending(path: "other.jpg"))!
        let indexed = DownloadItem(try write(sibling, "Renamed.png", 42))!
        let secondItem = DownloadItem(second)!
        var fresh = try ScreenshotLibrary.scan(in: captures, home: captures)
        fresh.files.append(indexed)
        var moved: [URL] = []
        let skipped = fresh.trashCaptures([selected, indexed, ignored], folder: captures, home: base) { moved.append($0) }
        precondition(skipped == 1 && moved == [selected.url, indexed.url])
        precondition(!moved.contains(second))
        try Data([5, 6]).write(to: second)
        let changed = fresh.trashCaptures([secondItem], folder: captures, home: base) { _ in
            preconditionFailure("Should skip changed screenshot")
        }
        precondition(changed == 1)
        let disappeared = library.trashCaptures([indexed], folder: captures, home: base) { _ in
            preconditionFailure("Should skip screenshot missing from new scan")
        }
        precondition(disappeared == 1)
        let denied = fresh.trashCaptures([selected], folder: captures, home: base) { _ in
            throw CocoaError(.fileWriteNoPermission)
        }
        precondition(denied == 1)
        let wrongScope = StorageInventory.trash([selected], screenshots: false) { _ in
            preconditionFailure("Downloads should reject a screenshot outside Downloads")
        }
        precondition(wrongScope == 1)
        print("Inventory, folders, links, screenshot selections, changed files and permission errors passed")
    }
}
