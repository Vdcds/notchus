import AppKit
import Foundation
import UniformTypeIdentifiers

enum DroppedFileCategory: String, CaseIterable, Sendable {
    case image
    case pdf
    case spreadsheet
    case json
    case video
    case audio
    case document
    case archive
    case folder
    case other

    var displayName: String {
        switch self {
        case .image: return "Photo"
        case .pdf: return "PDF"
        case .spreadsheet: return "Spreadsheet"
        case .json: return "JSON"
        case .video: return "Video"
        case .audio: return "Audio"
        case .document: return "Document"
        case .archive: return "Archive"
        case .folder: return "Folder"
        case .other: return "File"
        }
    }

    var badgeLabel: String {
        switch self {
        case .image: return "IMG"
        case .pdf: return "PDF"
        case .spreadsheet: return "SHEET"
        case .json: return "JSON"
        case .video: return "VID"
        case .audio: return "AUDIO"
        case .document: return "DOC"
        case .archive: return "ZIP"
        case .folder: return "DIR"
        case .other: return "FILE"
        }
    }

    var symbol: String {
        switch self {
        case .image: return "photo.fill"
        case .pdf: return "doc.richtext.fill"
        case .spreadsheet: return "tablecells.fill"
        case .json: return "curlybraces"
        case .video: return "film.fill"
        case .audio: return "waveform"
        case .document: return "doc.text.fill"
        case .archive: return "archivebox.fill"
        case .folder: return "folder.fill"
        case .other: return "doc.fill"
        }
    }

    static func classify(url: URL) -> DroppedFileCategory {
        var isDir: ObjCBool = false
        if FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue {
            // Treat .app / packages as files rather than plain folders
            let isPackage = (try? url.resourceValues(forKeys: [.isPackageKey]).isPackage) ?? false
            if !isPackage { return .folder }
        }

        let ext = url.pathExtension.lowercased()
        switch ext {
        case "png", "jpg", "jpeg", "webp", "heic", "heif", "avif", "tiff", "tif", "gif", "bmp", "ico":
            return .image
        case "pdf":
            return .pdf
        case "xlsx", "xls", "csv", "tsv", "numbers":
            return .spreadsheet
        case "json", "jsonl", "geojson":
            return .json
        case "mp4", "mov", "m4v", "mkv", "webm", "avi", "mpeg", "mpg", "wmv":
            return .video
        case "mp3", "m4a", "wav", "aiff", "aif", "flac", "aac", "ogg", "opus", "caf":
            return .audio
        case "docx", "doc", "rtf", "rtfd", "md", "markdown", "txt", "html", "htm", "xml", "yaml", "yml":
            return .document
        case "zip", "tar", "gz", "tgz", "bz2", "xz", "7z", "rar":
            return .archive
        default:
            break
        }

        if let utType = UTType(filenameExtension: ext) {
            if utType.conforms(to: .pdf) { return .pdf }
            if utType.conforms(to: .image) { return .image }
            if utType.conforms(to: .spreadsheet) || utType.conforms(to: .commaSeparatedText) || utType.conforms(to: .tabSeparatedText) {
                return .spreadsheet
            }
            if utType.conforms(to: .json) { return .json }
            if utType.conforms(to: .movie) || utType.conforms(to: .video) { return .video }
            if utType.conforms(to: .audio) { return .audio }
            if utType.conforms(to: .archive) { return .archive }
            if utType.conforms(to: .text) || utType.conforms(to: .rtf) || utType.conforms(to: .html) {
                return .document
            }
        }
        return .other
    }
}

struct DroppedFileItem: Identifiable, Equatable {
    let id: UUID
    let url: URL
    let name: String
    let ext: String
    let sizeBytes: Int64
    let modified: Date
    let category: DroppedFileCategory
    let isScreenshot: Bool
    var metadataSummary: String?
    var thumbnail: NSImage?

    static func == (lhs: DroppedFileItem, rhs: DroppedFileItem) -> Bool {
        lhs.id == rhs.id
            && lhs.url == rhs.url
            && lhs.sizeBytes == rhs.sizeBytes
            && lhs.metadataSummary == rhs.metadataSummary
            && (lhs.thumbnail != nil) == (rhs.thumbnail != nil)
    }

    init(url: URL, isScreenshot: Bool = false, metadataSummary: String? = nil, thumbnail: NSImage? = nil) {
        let std = url.standardizedFileURL
        self.id = UUID()
        self.url = std
        self.name = std.lastPathComponent
        self.ext = std.pathExtension.lowercased()
        let values = try? std.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
        self.sizeBytes = Int64(values?.fileSize ?? 0)
        self.modified = values?.contentModificationDate ?? Date()
        self.category = DroppedFileCategory.classify(url: std)
        self.isScreenshot = isScreenshot
        self.metadataSummary = metadataSummary
        self.thumbnail = thumbnail
    }

    var formattedSize: String {
        ByteCountFormatter.string(fromByteCount: sizeBytes, countStyle: .file)
    }
}

enum FileActionGroup: String, CaseIterable, Identifiable, Sendable {
    case all = "All"
    case convert = "Convert"
    case optimize = "Optimize"
    case extract = "Extract"
    case utility = "Utility"

    var id: String { rawValue }
}

enum FileActionAccent: Sendable {
    case mint
    case amber
    case coral
    case sky
    case purple
}

enum FileActionKind: String, Sendable, Equatable {
    // Image actions
    case imageCompress
    case imageRemoveBackground
    case imageOCR
    case imageToPNG
    case imageToJPG
    case imageToHEIC
    case imageToWebP
    case imageToPDF
    case imageResizeHalf
    case imageResize1280
    case imageSquare1024
    case imageStripEXIF
    case imageGrayscale
    case imageRotate90

    // Multi-image
    case imagesCombinePDF
    case imagesBatchCompress
    case imagesBatchJPG

    // PDF actions
    case pdfCompress
    case pdfExtractText
    case pdfToPNGs
    case pdfSplitPages
    case pdfRotate90
    case pdfReversePages
    case pdfStripMetadata
    case pdfMerge

    // Spreadsheet / Excel / CSV actions
    case sheetToCSV
    case sheetToXLSX
    case sheetToJSON
    case sheetToMarkdown
    case sheetToPDF
    case sheetDeduplicate
    case sheetTranspose

    // JSON actions
    case jsonPretty
    case jsonMinify
    case jsonToTypeScript
    case jsonToCSV
    case jsonToXLSX

    // Video actions
    case videoCompress
    case videoToMP4
    case videoToGIF
    case videoExtractAudio
    case videoMute
    case videoGrabFrame
    case videoSpeed2x

    // Audio actions
    case audioToM4A
    case audioToWAV
    case audioToMP3
    case audioTranscribe

    // Document actions
    case docToPDF
    case docToPlainText
    case docToHTML
    case docWordStats

    // Archive actions
    case archiveExtract

    // Universal actions
    case zipFiles
    case copySHA256
    case copyBase64
    case copyPath
}

struct FileAction: Identifiable, Equatable, Sendable {
    let kind: FileActionKind
    let title: String
    let subtitle: String
    let symbol: String
    let accent: FileActionAccent
    let group: FileActionGroup

    var id: String { kind.rawValue }
}

struct FileActionResult: Identifiable, Equatable {
    let id = UUID()
    let actionTitle: String
    let headline: String
    let detail: String
    let outputURLs: [URL]
    let copiedText: String?
    let beforeBytes: Int64?
    let afterBytes: Int64?

    var primaryURL: URL? { outputURLs.first }

    var savingsBadge: String? {
        guard let before = beforeBytes, let after = afterBytes, before > 0 else { return nil }
        let delta = before - after
        let pct = Int(round((Double(delta) / Double(before)) * 100))
        let beforeText = ByteCountFormatter.string(fromByteCount: before, countStyle: .file)
        let afterText = ByteCountFormatter.string(fromByteCount: after, countStyle: .file)
        if pct > 0 {
            return "\(beforeText) → \(afterText) (−\(pct)%)"
        }
        return "\(beforeText) → \(afterText)"
    }
}

enum FileActionCatalog {
    static func actions(for items: [DroppedFileItem], hasFFmpeg: Bool) -> [FileAction] {
        guard let first = items.first else { return [] }
        var actions: [FileAction] = []

        if items.count > 1 {
            let categories = Set(items.map(\.category))
            if categories == [.pdf] {
                actions.append(FileAction(
                    kind: .pdfMerge,
                    title: "Merge \(items.count) PDFs",
                    subtitle: "Combine into one document",
                    symbol: "doc.on.doc.fill",
                    accent: .mint,
                    group: .convert
                ))
            } else if categories == [.image] {
                actions.append(contentsOf: [
                    FileAction(
                        kind: .imagesCombinePDF,
                        title: "Combine to PDF",
                        subtitle: "\(items.count) photos → 1 multi-page PDF",
                        symbol: "doc.richtext.fill",
                        accent: .mint,
                        group: .convert
                    ),
                    FileAction(
                        kind: .imagesBatchCompress,
                        title: "Batch Compress",
                        subtitle: "Shrink all \(items.count) images locally",
                        symbol: "arrow.down.right.and.arrow.up.left",
                        accent: .amber,
                        group: .optimize
                    ),
                    FileAction(
                        kind: .imagesBatchJPG,
                        title: "Batch → JPG",
                        subtitle: "Convert all \(items.count) to JPEG",
                        symbol: "photo.stack.fill",
                        accent: .sky,
                        group: .convert
                    )
                ])
            }
            actions.append(FileAction(
                kind: .zipFiles,
                title: "Zip \(items.count) Items",
                subtitle: "Create compressed .zip archive",
                symbol: "archivebox.fill",
                accent: .purple,
                group: .utility
            ))
            actions.append(FileAction(
                kind: .copyPath,
                title: "Copy Paths",
                subtitle: "Copy all file paths to clipboard",
                symbol: "link",
                accent: .sky,
                group: .utility
            ))
            return actions
        }

        // Single-file tailored toolset (Jellykit style)
        switch first.category {
        case .image:
            actions.append(contentsOf: [
                FileAction(kind: .imageCompress, title: "Compress Photo", subtitle: "Smaller file, crisp quality", symbol: "arrow.down.right.and.arrow.up.left", accent: .mint, group: .optimize),
                FileAction(kind: .imageRemoveBackground, title: "Remove Background", subtitle: "On-device subject cutout PNG", symbol: "person.crop.rectangle.badge.plus", accent: .purple, group: .extract),
                FileAction(kind: .imageOCR, title: "Extract Text (OCR)", subtitle: "Read text & copy to clipboard", symbol: "text.viewfinder", accent: .amber, group: .extract),
                FileAction(kind: .imageToPDF, title: "Convert → PDF", subtitle: "Wrap photo in a crisp PDF", symbol: "doc.richtext", accent: .coral, group: .convert)
            ])
            if first.ext != "png" {
                actions.append(FileAction(kind: .imageToPNG, title: "Convert → PNG", subtitle: "Lossless PNG output", symbol: "photo", accent: .sky, group: .convert))
            }
            if first.ext != "jpg" && first.ext != "jpeg" {
                actions.append(FileAction(kind: .imageToJPG, title: "Convert → JPG", subtitle: "Lightweight 85% JPEG", symbol: "photo.fill", accent: .sky, group: .convert))
            }
            if hasFFmpeg && first.ext != "webp" {
                actions.append(FileAction(kind: .imageToWebP, title: "Convert → WebP", subtitle: "Modern web-optimized WebP", symbol: "globe", accent: .mint, group: .convert))
            }
            if first.ext != "heic" {
                actions.append(FileAction(kind: .imageToHEIC, title: "Convert → HEIC", subtitle: "Apple high-efficiency format", symbol: "sparkles.rectangle.stack", accent: .mint, group: .convert))
            }
            actions.append(contentsOf: [
                FileAction(kind: .imageResizeHalf, title: "Resize 50%", subtitle: "Halve pixel dimensions", symbol: "arrow.down.left.and.arrow.up.right", accent: .amber, group: .optimize),
                FileAction(kind: .imageResize1280, title: "Fit 1280px Wide", subtitle: "Web & deck ready width", symbol: "aspectratio", accent: .amber, group: .optimize),
                FileAction(kind: .imageSquare1024, title: "Square 1024×1024", subtitle: "Center-crop avatar / icon", symbol: "crop", accent: .purple, group: .optimize),
                FileAction(kind: .imageStripEXIF, title: "Strip EXIF / GPS", subtitle: "Remove camera & location data", symbol: "eye.slash.fill", accent: .coral, group: .utility),
                FileAction(kind: .imageGrayscale, title: "Grayscale", subtitle: "Monochrome B&W filter", symbol: "circle.lefthalf.filled", accent: .sky, group: .optimize),
                FileAction(kind: .imageRotate90, title: "Rotate 90° CW", subtitle: "Turn clockwise & save", symbol: "rotate.right", accent: .sky, group: .optimize)
            ])

        case .pdf:
            actions.append(contentsOf: [
                FileAction(kind: .pdfCompress, title: "Compress PDF", subtitle: "Shrink size for sharing", symbol: "arrow.down.right.and.arrow.up.left", accent: .mint, group: .optimize),
                FileAction(kind: .pdfExtractText, title: "Extract Text / OCR", subtitle: "Text + auto Vision OCR", symbol: "text.viewfinder", accent: .amber, group: .extract),
                FileAction(kind: .pdfToPNGs, title: "PDF → PNG Pages", subtitle: "Export each page at 2× PNG", symbol: "photo.on.rectangle.angled", accent: .sky, group: .convert),
                FileAction(kind: .pdfSplitPages, title: "Split Pages", subtitle: "One PDF per page in folder", symbol: "rectangle.split.2x1", accent: .purple, group: .extract),
                FileAction(kind: .pdfRotate90, title: "Rotate 90° CW", subtitle: "Rotate all pages clockwise", symbol: "rotate.right", accent: .sky, group: .optimize),
                FileAction(kind: .pdfReversePages, title: "Reverse Pages", subtitle: "Flip page order end-to-start", symbol: "arrow.up.arrow.down", accent: .amber, group: .optimize),
                FileAction(kind: .pdfStripMetadata, title: "Strip Metadata", subtitle: "Remove author & PDF tags", symbol: "eye.slash.fill", accent: .coral, group: .utility)
            ])

        case .spreadsheet:
            let isExcel = first.ext == "xlsx" || first.ext == "xls"
            if isExcel {
                actions.append(contentsOf: [
                    FileAction(kind: .sheetToCSV, title: "Excel → CSV", subtitle: "Clean comma-separated table", symbol: "tablecells", accent: .mint, group: .convert),
                    FileAction(kind: .sheetToJSON, title: "Excel → JSON", subtitle: "Keyed JSON records array", symbol: "curlybraces", accent: .sky, group: .convert),
                    FileAction(kind: .sheetToMarkdown, title: "Excel → Markdown", subtitle: "Copy & save GFM table", symbol: "text.alignleft", accent: .purple, group: .extract),
                    FileAction(kind: .sheetToPDF, title: "Excel → PDF", subtitle: "Styled printable table PDF", symbol: "doc.richtext", accent: .coral, group: .convert),
                    FileAction(kind: .sheetDeduplicate, title: "Deduplicate Rows", subtitle: "Remove duplicate rows → CSV", symbol: "line.3.horizontal.decrease.circle", accent: .amber, group: .optimize),
                    FileAction(kind: .sheetTranspose, title: "Transpose Sheet", subtitle: "Swap rows & columns → CSV", symbol: "arrow.triangle.swap", accent: .sky, group: .optimize)
                ])
            } else {
                actions.append(contentsOf: [
                    FileAction(kind: .sheetToXLSX, title: "CSV → Excel (.xlsx)", subtitle: "Native Excel workbook", symbol: "tablecells.fill", accent: .mint, group: .convert),
                    FileAction(kind: .sheetToJSON, title: "CSV → JSON", subtitle: "Keyed JSON objects array", symbol: "curlybraces", accent: .sky, group: .convert),
                    FileAction(kind: .sheetToMarkdown, title: "CSV → Markdown", subtitle: "Copy & save GFM table", symbol: "text.alignleft", accent: .purple, group: .extract),
                    FileAction(kind: .sheetToPDF, title: "CSV → PDF", subtitle: "Styled printable table PDF", symbol: "doc.richtext", accent: .coral, group: .convert),
                    FileAction(kind: .sheetDeduplicate, title: "Deduplicate Rows", subtitle: "Remove exact duplicate rows", symbol: "line.3.horizontal.decrease.circle", accent: .amber, group: .optimize),
                    FileAction(kind: .sheetTranspose, title: "Transpose Table", subtitle: "Flip rows & columns", symbol: "arrow.triangle.swap", accent: .sky, group: .optimize)
                ])
            }

        case .json:
            actions.append(contentsOf: [
                FileAction(kind: .jsonPretty, title: "Format / Prettify", subtitle: "2-space sorted JSON", symbol: "text.alignleft", accent: .mint, group: .optimize),
                FileAction(kind: .jsonMinify, title: "Minify JSON", subtitle: "Compact single-line JSON", symbol: "arrow.down.right.and.arrow.up.left", accent: .amber, group: .optimize),
                FileAction(kind: .jsonToTypeScript, title: "JSON → TypeScript", subtitle: "Generate interfaces & copy", symbol: "chevron.left.forwardslash.chevron.right", accent: .sky, group: .extract),
                FileAction(kind: .jsonToCSV, title: "JSON → CSV", subtitle: "Flatten array to table", symbol: "tablecells", accent: .purple, group: .convert),
                FileAction(kind: .jsonToXLSX, title: "JSON → Excel (.xlsx)", subtitle: "Export records to Excel", symbol: "tablecells.fill", accent: .mint, group: .convert)
            ])

        case .video:
            actions.append(contentsOf: [
                FileAction(kind: .videoCompress, title: "Compress Video", subtitle: hasFFmpeg ? "H.264 CRF26 web MP4" : "Compact H.264 MP4", symbol: "arrow.down.right.and.arrow.up.left", accent: .mint, group: .optimize),
                FileAction(kind: .videoToGIF, title: "Video → GIF", subtitle: "Crisp looping animated GIF", symbol: "sparkles.tv", accent: .purple, group: .convert),
                FileAction(kind: .videoExtractAudio, title: "Extract Audio", subtitle: hasFFmpeg ? "Save audio track as MP3" : "Save audio track as M4A", symbol: "waveform", accent: .amber, group: .extract),
                FileAction(kind: .videoMute, title: "Remove Audio", subtitle: "Silent video, zero re-encode", symbol: "speaker.slash.fill", accent: .coral, group: .optimize),
                FileAction(kind: .videoGrabFrame, title: "Grab Poster Frame", subtitle: "Export crisp PNG frame", symbol: "camera.viewfinder", accent: .sky, group: .extract)
            ])
            if first.ext != "mp4" {
                actions.append(FileAction(kind: .videoToMP4, title: "Convert → MP4", subtitle: "Universal H.264 MP4", symbol: "film", accent: .sky, group: .convert))
            }
            if hasFFmpeg {
                actions.append(FileAction(kind: .videoSpeed2x, title: "Speed Up 2×", subtitle: "Double playback speed MP4", symbol: "hare.fill", accent: .amber, group: .optimize))
            }

        case .audio:
            actions.append(contentsOf: [
                FileAction(kind: .audioTranscribe, title: "Transcribe Speech", subtitle: "On-device voice → text", symbol: "waveform.and.mic", accent: .purple, group: .extract)
            ])
            if first.ext != "m4a" {
                actions.append(FileAction(kind: .audioToM4A, title: "Convert → M4A", subtitle: "Compact Apple AAC audio", symbol: "music.note", accent: .mint, group: .convert))
            }
            if hasFFmpeg && first.ext != "mp3" {
                actions.append(FileAction(kind: .audioToMP3, title: "Convert → MP3", subtitle: "Universal 192kbps MP3", symbol: "opticaldisc", accent: .sky, group: .convert))
            }
            if first.ext != "wav" {
                actions.append(FileAction(kind: .audioToWAV, title: "Convert → WAV", subtitle: "Uncompressed PCM WAV", symbol: "waveform.path", accent: .amber, group: .convert))
            }

        case .document:
            actions.append(contentsOf: [
                FileAction(kind: .docToPDF, title: "Convert → PDF", subtitle: "Clean printable PDF", symbol: "doc.richtext", accent: .coral, group: .convert),
                FileAction(kind: .docToPlainText, title: "Extract Plain Text", subtitle: "Clean .txt + copy", symbol: "doc.plaintext", accent: .mint, group: .extract),
                FileAction(kind: .docToHTML, title: "Convert → HTML", subtitle: "Styled HTML page", symbol: "chevron.left.forwardslash.chevron.right", accent: .sky, group: .convert),
                FileAction(kind: .docWordStats, title: "Word & Line Stats", subtitle: "Count words, chars & lines", symbol: "textformat.123", accent: .purple, group: .extract)
            ])

        case .archive:
            actions.append(FileAction(
                kind: .archiveExtract,
                title: "Extract Archive",
                subtitle: "Unpack into sibling folder",
                symbol: "arrow.up.bin.fill",
                accent: .mint,
                group: .extract
            ))

        case .folder, .other:
            break
        }

        // Universal utilities appended at the end
        if first.category != .archive {
            actions.append(FileAction(kind: .zipFiles, title: "Compress → ZIP", subtitle: "Archive cleanly with ditto", symbol: "archivebox", accent: .purple, group: .utility))
        }
        if first.category != .folder {
            actions.append(FileAction(kind: .copySHA256, title: "Copy SHA-256", subtitle: "Compute & copy checksum", symbol: "number.square", accent: .sky, group: .utility))
            if first.sizeBytes > 0 && first.sizeBytes <= 5 * 1024 * 1024 {
                actions.append(FileAction(kind: .copyBase64, title: "Copy Base64", subtitle: "Data URI / base64 string", symbol: "doc.on.clipboard", accent: .amber, group: .utility))
            }
        }
        actions.append(FileAction(kind: .copyPath, title: "Copy Path", subtitle: "POSIX file path to clipboard", symbol: "link", accent: .sky, group: .utility))

        return actions
    }
}
