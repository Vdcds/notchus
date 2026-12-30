import AppKit
import AVFoundation
import CoreImage
import CryptoKit
import Foundation
import ImageIO
import PDFKit
import Speech
import UniformTypeIdentifiers
import Vision

enum FileActionError: LocalizedError {
    case noFiles
    case imageLoadFailed
    case imageExportFailed
    case noSubjectFound
    case noTextFound
    case pdfLoadFailed
    case videoExportFailed(String)
    case commandFailed(String)
    case transcriptionUnavailable(String)

    var errorDescription: String? {
        switch self {
        case .noFiles: return "Drop a file first."
        case .imageLoadFailed: return "Could not decode this image."
        case .imageExportFailed: return "Could not save output image."
        case .noSubjectFound: return "No foreground subject detected in this photo."
        case .noTextFound: return "No readable text found."
        case .pdfLoadFailed: return "Could not open this PDF."
        case .videoExportFailed(let msg): return msg
        case .commandFailed(let msg): return msg
        case .transcriptionUnavailable(let msg): return msg
        }
    }
}

enum FileActionProcessor {
    static let ffmpegPath: String? = {
        let candidates = ["/opt/homebrew/bin/ffmpeg", "/usr/local/bin/ffmpeg", "/usr/bin/ffmpeg"]
        return candidates.first { FileManager.default.isExecutableFile(atPath: $0) }
    }()

    static var hasFFmpeg: Bool { ffmpegPath != nil }

    // MARK: - Lightweight File Metadata Inspection

    static func inspectMetadata(url: URL, category: DroppedFileCategory) async -> String? {
        await Task.detached(priority: .utility) {
            switch category {
            case .image:
                guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
                      let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any],
                      let w = props[kCGImagePropertyPixelWidth] as? Int,
                      let h = props[kCGImagePropertyPixelHeight] as? Int else { return nil }
                return "\(w) × \(h) px"

            case .pdf:
                guard let doc = PDFDocument(url: url) else { return nil }
                let n = doc.pageCount
                return "\(n) \(n == 1 ? "page" : "pages")"

            case .spreadsheet:
                if let wb = try? SpreadsheetCodec.read(url: url) {
                    return wb.summaryText
                }
                return nil

            case .json:
                if let data = try? Data(contentsOf: url),
                   let obj = try? JSONSerialization.jsonObject(with: data) {
                    if let arr = obj as? [Any] {
                        return "\(arr.count) \(arr.count == 1 ? "item" : "items")"
                    }
                    if let dict = obj as? [String: Any] {
                        return "\(dict.count) \(dict.count == 1 ? "key" : "keys")"
                    }
                }
                return nil

            case .video:
                let asset = AVURLAsset(url: url)
                let duration = (try? await asset.load(.duration)).map { CMTimeGetSeconds($0) } ?? 0
                var parts: [String] = []
                if duration.isFinite && duration > 0 {
                    parts.append(formatDuration(duration))
                }
                if let track = try? await asset.loadTracks(withMediaType: .video).first,
                   let naturalSize = try? await track.load(.naturalSize),
                   let transform = try? await track.load(.preferredTransform) {
                    let transformed = naturalSize.applying(transform)
                    let w = Int(abs(transformed.width))
                    let h = Int(abs(transformed.height))
                    if w > 0 && h > 0 { parts.append("\(w)×\(h)") }
                }
                return parts.isEmpty ? nil : parts.joined(separator: " · ")

            case .audio:
                let asset = AVURLAsset(url: url)
                let duration = (try? await asset.load(.duration)).map { CMTimeGetSeconds($0) } ?? 0
                if duration.isFinite && duration > 0 {
                    return formatDuration(duration)
                }
                return nil

            case .document:
                if let text = try? String(contentsOf: url, encoding: .utf8) {
                    let words = text.split { $0.isWhitespace || $0.isNewline }.count
                    return "\(words) words"
                }
                return nil

            case .folder:
                let count = (try? FileManager.default.contentsOfDirectory(atPath: url.path).count) ?? 0
                return "\(count) \(count == 1 ? "item" : "items")"

            default:
                return nil
            }
        }.value
    }

    static func generateThumbnail(url: URL, category: DroppedFileCategory, maxPixelSize: CGFloat = 180) async -> NSImage? {
        await Task.detached(priority: .utility) {
            switch category {
            case .image:
                guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
                let opts: [CFString: Any] = [
                    kCGImageSourceCreateThumbnailFromImageAlways: true,
                    kCGImageSourceShouldCacheImmediately: true,
                    kCGImageSourceCreateThumbnailWithTransform: true,
                    kCGImageSourceThumbnailMaxPixelSize: maxPixelSize
                ]
                guard let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) else { return nil }
                return NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))

            case .pdf:
                guard let doc = PDFDocument(url: url), let page = doc.page(at: 0) else { return nil }
                return page.thumbnail(of: NSSize(width: maxPixelSize, height: maxPixelSize), for: .mediaBox)

            case .video:
                let asset = AVURLAsset(url: url)
                let generator = AVAssetImageGenerator(asset: asset)
                generator.appliesPreferredTrackTransform = true
                generator.maximumSize = CGSize(width: maxPixelSize, height: maxPixelSize)
                let time = CMTime(seconds: 0.5, preferredTimescale: 600)
                if let result = try? await generator.image(at: time) {
                    let cg = result.image
                    return NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
                }
                if let result = try? await generator.image(at: .zero) {
                    let cg = result.image
                    return NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
                }
                return nil

            default:
                return NSWorkspace.shared.icon(forFile: url.path)
            }
        }.value
    }

    // MARK: - Main Action Execution

    static func run(action: FileAction, on urls: [URL]) async throws -> FileActionResult {
        guard let primary = urls.first else { throw FileActionError.noFiles }

        return try await Task.detached(priority: .userInitiated) {
            switch action.kind {
            // MARK: Images
            case .imageCompress:
                return try compressImage(primary, title: action.title)
            case .imageRemoveBackground:
                return try removeImageBackground(primary, title: action.title)
            case .imageOCR:
                return try ocrImage(primary, title: action.title)
            case .imageToPNG:
                return try convertImage(primary, uti: UTType.png.identifier, ext: "png", quality: nil, title: action.title)
            case .imageToJPG:
                return try convertImage(primary, uti: UTType.jpeg.identifier, ext: "jpg", quality: 0.85, title: action.title)
            case .imageToHEIC:
                return try convertImage(primary, uti: UTType.heic.identifier, ext: "heic", quality: 0.82, title: action.title)
            case .imageToWebP:
                return try convertImageToWebP(primary, title: action.title)
            case .imageToPDF:
                return try combineImagesToPDF([primary], title: action.title)
            case .imageResizeHalf:
                return try resizeImage(primary, mode: .half, title: action.title)
            case .imageResize1280:
                return try resizeImage(primary, mode: .maxWidth(1280), title: action.title)
            case .imageSquare1024:
                return try resizeImage(primary, mode: .square(1024), title: action.title)
            case .imageStripEXIF:
                return try stripImageEXIF(primary, title: action.title)
            case .imageGrayscale:
                return try grayscaleImage(primary, title: action.title)
            case .imageRotate90:
                return try rotateImage90(primary, title: action.title)

            // MARK: Multi-Image
            case .imagesCombinePDF:
                return try combineImagesToPDF(urls, title: action.title)
            case .imagesBatchCompress:
                return try batchImages(urls, mode: .compress, title: action.title)
            case .imagesBatchJPG:
                return try batchImages(urls, mode: .jpg, title: action.title)

            // MARK: PDF
            case .pdfCompress:
                return try compressPDF(primary, title: action.title)
            case .pdfExtractText:
                return try extractTextFromPDF(primary, title: action.title)
            case .pdfToPNGs:
                return try renderPDFToPNGs(primary, title: action.title)
            case .pdfSplitPages:
                return try splitPDFPages(primary, title: action.title)
            case .pdfRotate90:
                return try rotatePDF90(primary, title: action.title)
            case .pdfReversePages:
                return try reversePDFPages(primary, title: action.title)
            case .pdfStripMetadata:
                return try stripPDFMetadata(primary, title: action.title)
            case .pdfMerge:
                return try mergePDFs(urls, title: action.title)

            // MARK: Spreadsheets
            case .sheetToCSV:
                let wb = try SpreadsheetCodec.read(url: primary)
                let csv = SpreadsheetCodec.encodeCSV(rows: wb.primarySheet.rows)
                let out = uniqueOutputURL(near: primary, suffix: "", ext: "csv")
                try csv.write(to: out, atomically: true, encoding: .utf8)
                return FileActionResult(
                    actionTitle: action.title,
                    headline: out.lastPathComponent,
                    detail: "\(wb.primarySheet.rowCount) rows exported to CSV",
                    outputURLs: [out],
                    copiedText: nil,
                    beforeBytes: fileSize(primary),
                    afterBytes: fileSize(out)
                )

            case .sheetToXLSX:
                let wb = try SpreadsheetCodec.read(url: primary)
                let out = uniqueOutputURL(near: primary, suffix: "", ext: "xlsx")
                try SpreadsheetCodec.writeXLSX(sheets: wb.sheets, to: out)
                return FileActionResult(
                    actionTitle: action.title,
                    headline: out.lastPathComponent,
                    detail: "\(wb.primarySheet.rowCount) rows saved as Excel workbook",
                    outputURLs: [out],
                    copiedText: nil,
                    beforeBytes: fileSize(primary),
                    afterBytes: fileSize(out)
                )

            case .sheetToJSON:
                let wb = try SpreadsheetCodec.read(url: primary)
                let data = try SpreadsheetCodec.encodeJSON(rows: wb.primarySheet.rows)
                let out = uniqueOutputURL(near: primary, suffix: "", ext: "json")
                try data.write(to: out)
                return FileActionResult(
                    actionTitle: action.title,
                    headline: out.lastPathComponent,
                    detail: "\(max(0, wb.primarySheet.rowCount - 1)) JSON records written",
                    outputURLs: [out],
                    copiedText: String(data: data, encoding: .utf8),
                    beforeBytes: fileSize(primary),
                    afterBytes: fileSize(out)
                )

            case .sheetToMarkdown:
                let wb = try SpreadsheetCodec.read(url: primary)
                let md = SpreadsheetCodec.encodeMarkdown(rows: wb.primarySheet.rows)
                let out = uniqueOutputURL(near: primary, suffix: "-table", ext: "md")
                try md.write(to: out, atomically: true, encoding: .utf8)
                return FileActionResult(
                    actionTitle: action.title,
                    headline: "Markdown table ready",
                    detail: "Saved \(out.lastPathComponent) & copied",
                    outputURLs: [out],
                    copiedText: md,
                    beforeBytes: nil,
                    afterBytes: fileSize(out)
                )

            case .sheetToPDF:
                let wb = try SpreadsheetCodec.read(url: primary)
                let out = uniqueOutputURL(near: primary, suffix: "", ext: "pdf")
                try SpreadsheetCodec.renderTablePDF(sheet: wb.primarySheet, title: primary.deletingPathExtension().lastPathComponent, to: out)
                return FileActionResult(
                    actionTitle: action.title,
                    headline: out.lastPathComponent,
                    detail: "Rendered \(wb.primarySheet.rowCount) rows into styled PDF",
                    outputURLs: [out],
                    copiedText: nil,
                    beforeBytes: fileSize(primary),
                    afterBytes: fileSize(out)
                )

            case .sheetDeduplicate:
                let wb = try SpreadsheetCodec.read(url: primary)
                let (uniqueRows, removed) = SpreadsheetCodec.deduplicate(rows: wb.primarySheet.rows)
                let csv = SpreadsheetCodec.encodeCSV(rows: uniqueRows)
                let out = uniqueOutputURL(near: primary, suffix: "-deduped", ext: "csv")
                try csv.write(to: out, atomically: true, encoding: .utf8)
                return FileActionResult(
                    actionTitle: action.title,
                    headline: out.lastPathComponent,
                    detail: removed == 0 ? "No duplicate rows found (\(uniqueRows.count) rows)" : "Removed \(removed) duplicate \(removed == 1 ? "row" : "rows")",
                    outputURLs: [out],
                    copiedText: nil,
                    beforeBytes: fileSize(primary),
                    afterBytes: fileSize(out)
                )

            case .sheetTranspose:
                let wb = try SpreadsheetCodec.read(url: primary)
                let transposed = SpreadsheetCodec.transpose(rows: wb.primarySheet.rows)
                let csv = SpreadsheetCodec.encodeCSV(rows: transposed)
                let out = uniqueOutputURL(near: primary, suffix: "-transposed", ext: "csv")
                try csv.write(to: out, atomically: true, encoding: .utf8)
                return FileActionResult(
                    actionTitle: action.title,
                    headline: out.lastPathComponent,
                    detail: "Swapped to \(transposed.count) rows × \(transposed.first?.count ?? 0) cols",
                    outputURLs: [out],
                    copiedText: nil,
                    beforeBytes: fileSize(primary),
                    afterBytes: fileSize(out)
                )

            // MARK: JSON
            case .jsonPretty:
                let data = try Data(contentsOf: primary)
                let obj = try JSONSerialization.jsonObject(with: data)
                let pretty = try JSONSerialization.data(withJSONObject: obj, options: [.prettyPrinted, .sortedKeys])
                let out = uniqueOutputURL(near: primary, suffix: "-pretty", ext: "json")
                try pretty.write(to: out)
                return FileActionResult(
                    actionTitle: action.title,
                    headline: out.lastPathComponent,
                    detail: "Formatted & sorted JSON saved",
                    outputURLs: [out],
                    copiedText: String(data: pretty, encoding: .utf8),
                    beforeBytes: fileSize(primary),
                    afterBytes: fileSize(out)
                )

            case .jsonMinify:
                let data = try Data(contentsOf: primary)
                let obj = try JSONSerialization.jsonObject(with: data)
                let mini = try JSONSerialization.data(withJSONObject: obj, options: [])
                let out = uniqueOutputURL(near: primary, suffix: "-min", ext: "json")
                try mini.write(to: out)
                return FileActionResult(
                    actionTitle: action.title,
                    headline: out.lastPathComponent,
                    detail: "Minified single-line JSON",
                    outputURLs: [out],
                    copiedText: String(data: mini, encoding: .utf8),
                    beforeBytes: fileSize(primary),
                    afterBytes: fileSize(out)
                )

            case .jsonToTypeScript:
                let data = try Data(contentsOf: primary)
                let ts = try SpreadsheetCodec.generateTypeScript(from: data, rootName: primary.deletingPathExtension().lastPathComponent)
                let out = uniqueOutputURL(near: primary, suffix: "-types", ext: "ts")
                try ts.write(to: out, atomically: true, encoding: .utf8)
                return FileActionResult(
                    actionTitle: action.title,
                    headline: out.lastPathComponent,
                    detail: "TypeScript interfaces generated & copied",
                    outputURLs: [out],
                    copiedText: ts,
                    beforeBytes: nil,
                    afterBytes: fileSize(out)
                )

            case .jsonToCSV:
                let wb = try SpreadsheetCodec.read(url: primary)
                let csv = SpreadsheetCodec.encodeCSV(rows: wb.primarySheet.rows)
                let out = uniqueOutputURL(near: primary, suffix: "", ext: "csv")
                try csv.write(to: out, atomically: true, encoding: .utf8)
                return FileActionResult(
                    actionTitle: action.title,
                    headline: out.lastPathComponent,
                    detail: "Flattened \(wb.primarySheet.rowCount) rows to CSV",
                    outputURLs: [out],
                    copiedText: nil,
                    beforeBytes: fileSize(primary),
                    afterBytes: fileSize(out)
                )

            case .jsonToXLSX:
                let wb = try SpreadsheetCodec.read(url: primary)
                let out = uniqueOutputURL(near: primary, suffix: "", ext: "xlsx")
                try SpreadsheetCodec.writeXLSX(sheets: wb.sheets, to: out)
                return FileActionResult(
                    actionTitle: action.title,
                    headline: out.lastPathComponent,
                    detail: "Exported \(wb.primarySheet.rowCount) rows to Excel",
                    outputURLs: [out],
                    copiedText: nil,
                    beforeBytes: fileSize(primary),
                    afterBytes: fileSize(out)
                )

            // MARK: Video
            case .videoCompress:
                return try await compressVideo(primary, title: action.title)
            case .videoToMP4:
                return try await convertVideoToMP4(primary, title: action.title)
            case .videoToGIF:
                return try await convertVideoToGIF(primary, title: action.title)
            case .videoExtractAudio:
                return try await extractAudioFromVideo(primary, title: action.title)
            case .videoMute:
                return try await muteVideo(primary, title: action.title)
            case .videoGrabFrame:
                return try await grabVideoFrame(primary, title: action.title)
            case .videoSpeed2x:
                return try speedUpVideo2x(primary, title: action.title)

            // MARK: Audio
            case .audioToM4A:
                return try await convertAudio(primary, format: .m4a, title: action.title)
            case .audioToWAV:
                return try await convertAudio(primary, format: .wav, title: action.title)
            case .audioToMP3:
                return try await convertAudio(primary, format: .mp3, title: action.title)
            case .audioTranscribe:
                return try await transcribeAudio(primary, title: action.title)

            // MARK: Document
            case .docToPDF:
                return try convertDocumentToPDF(primary, title: action.title)
            case .docToPlainText:
                return try convertDocumentWithTextutil(primary, format: "txt", ext: "txt", title: action.title)
            case .docToHTML:
                return try convertDocumentWithTextutil(primary, format: "html", ext: "html", title: action.title)
            case .docWordStats:
                return try computeWordStats(primary, title: action.title)

            // MARK: Archive & Universal
            case .archiveExtract:
                return try extractArchive(primary, title: action.title)
            case .zipFiles:
                return try zipURLs(urls, title: action.title)
            case .copySHA256:
                return try computeSHA256(primary, title: action.title)
            case .copyBase64:
                return try encodeBase64(primary, title: action.title)
            case .copyPath:
                let joined = urls.map(\.path).joined(separator: "\n")
                return FileActionResult(
                    actionTitle: action.title,
                    headline: urls.count == 1 ? "Path copied" : "\(urls.count) paths copied",
                    detail: joined,
                    outputURLs: [],
                    copiedText: joined,
                    beforeBytes: nil,
                    afterBytes: nil
                )
            }
        }.value
    }

    // MARK: - Image Implementation

    private static func loadCGImage(_ url: URL) throws -> CGImage {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
              let cg = CGImageSourceCreateImageAtIndex(src, 0, [kCGImageSourceShouldCache: true] as CFDictionary) else {
            throw FileActionError.imageLoadFailed
        }
        // Apply EXIF orientation cleanly via CIImage when needed
        if let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any],
           let orient = props[kCGImagePropertyOrientation] as? UInt32,
           orient != 1 {
            let ci = CIImage(cgImage: cg).oriented(forExifOrientation: Int32(orient))
            let ctx = CIContext(options: [.cacheIntermediates: false])
            if let fixed = ctx.createCGImage(ci, from: ci.extent) {
                return fixed
            }
        }
        return cg
    }

    private static func writeCGImage(_ image: CGImage, to url: URL, uti: String, quality: Double? = nil) throws {
        guard let dest = CGImageDestinationCreateWithURL(url as CFURL, uti as CFString, 1, nil) else {
            throw FileActionError.imageExportFailed
        }
        var opts: [CFString: Any] = [:]
        if let quality {
            opts[kCGImageDestinationLossyCompressionQuality] = quality
        }
        CGImageDestinationAddImage(dest, image, opts.isEmpty ? nil : opts as CFDictionary)
        guard CGImageDestinationFinalize(dest) else {
            throw FileActionError.imageExportFailed
        }
    }

    private static func compressImage(_ url: URL, title: String) throws -> FileActionResult {
        let cg = try loadCGImage(url)
        let before = fileSize(url)
        let hasAlpha = hasMeaningfulAlpha(cg)
        let targetUTI: String
        let targetExt: String
        if hasAlpha {
            // Preserve transparency using HEIC (huge savings + alpha) if possible, else PNG
            targetUTI = UTType.heic.identifier
            targetExt = "heic"
        } else {
            targetUTI = UTType.jpeg.identifier
            targetExt = "jpg"
        }
        let out = uniqueOutputURL(near: url, suffix: "-compressed", ext: targetExt)
        do {
            try writeCGImage(cg, to: out, uti: targetUTI, quality: 0.72)
        } catch {
            // Fallback to JPEG
            let fallback = uniqueOutputURL(near: url, suffix: "-compressed", ext: "jpg")
            try writeCGImage(cg, to: fallback, uti: UTType.jpeg.identifier, quality: 0.72)
            return FileActionResult(
                actionTitle: title,
                headline: fallback.lastPathComponent,
                detail: "\(cg.width)×\(cg.height) compressed",
                outputURLs: [fallback],
                copiedText: nil,
                beforeBytes: before,
                afterBytes: fileSize(fallback)
            )
        }
        return FileActionResult(
            actionTitle: title,
            headline: out.lastPathComponent,
            detail: "\(cg.width)×\(cg.height) optimized",
            outputURLs: [out],
            copiedText: nil,
            beforeBytes: before,
            afterBytes: fileSize(out)
        )
    }

    private static func hasMeaningfulAlpha(_ image: CGImage) -> Bool {
        switch image.alphaInfo {
        case .none, .noneSkipFirst, .noneSkipLast:
            return false
        default:
            return true
        }
    }

    private static func convertImage(_ url: URL, uti: String, ext: String, quality: Double?, title: String) throws -> FileActionResult {
        let cg = try loadCGImage(url)
        let out = uniqueOutputURL(near: url, suffix: "", ext: ext)
        try writeCGImage(cg, to: out, uti: uti, quality: quality)
        return FileActionResult(
            actionTitle: title,
            headline: out.lastPathComponent,
            detail: "Converted \(cg.width)×\(cg.height) to \(ext.uppercased())",
            outputURLs: [out],
            copiedText: nil,
            beforeBytes: fileSize(url),
            afterBytes: fileSize(out)
        )
    }

    private static func convertImageToWebP(_ url: URL, title: String) throws -> FileActionResult {
        guard let ffmpeg = ffmpegPath else {
            throw FileActionError.commandFailed("WebP encoding requires ffmpeg.")
        }
        let out = uniqueOutputURL(near: url, suffix: "", ext: "webp")
        try runProcess(ffmpeg, args: ["-y", "-i", url.path, "-c:v", "libwebp", "-quality", "82", out.path])
        return FileActionResult(
            actionTitle: title,
            headline: out.lastPathComponent,
            detail: "Converted to WebP (q82)",
            outputURLs: [out],
            copiedText: nil,
            beforeBytes: fileSize(url),
            afterBytes: fileSize(out)
        )
    }

    private static func removeImageBackground(_ url: URL, title: String) throws -> FileActionResult {
        let cg = try loadCGImage(url)
        let input = CIImage(cgImage: cg)
        let request = VNGenerateForegroundInstanceMaskRequest()
        let handler = VNImageRequestHandler(ciImage: input)
        try handler.perform([request])
        guard let mask = request.results?.first, !mask.allInstances.isEmpty else {
            throw FileActionError.noSubjectFound
        }
        let buffer = try mask.generateMaskedImage(ofInstances: mask.allInstances, from: handler, croppedToInstancesExtent: false)
        let cutout = CIImage(cvPixelBuffer: buffer)
        let ctx = CIContext(options: [.cacheIntermediates: false])
        guard let outCG = ctx.createCGImage(cutout, from: cutout.extent) else {
            throw FileActionError.imageExportFailed
        }
        let out = uniqueOutputURL(near: url, suffix: "-nobg", ext: "png")
        try writeCGImage(outCG, to: out, uti: UTType.png.identifier)
        return FileActionResult(
            actionTitle: title,
            headline: out.lastPathComponent,
            detail: "Subject cutout PNG saved (transparent)",
            outputURLs: [out],
            copiedText: nil,
            beforeBytes: fileSize(url),
            afterBytes: fileSize(out)
        )
    }

    private static func ocrImage(_ url: URL, title: String) throws -> FileActionResult {
        let cg = try loadCGImage(url)
        let text = try recognizeText(in: cg)
        guard !text.isEmpty else { throw FileActionError.noTextFound }
        let out = uniqueOutputURL(near: url, suffix: "-ocr", ext: "txt")
        try text.write(to: out, atomically: true, encoding: .utf8)
        let wordCount = text.split { $0.isWhitespace || $0.isNewline }.count
        return FileActionResult(
            actionTitle: title,
            headline: "Extracted \(wordCount) \(wordCount == 1 ? "word" : "words")",
            detail: "Copied to clipboard & saved \(out.lastPathComponent)",
            outputURLs: [out],
            copiedText: text,
            beforeBytes: nil,
            afterBytes: nil
        )
    }

    private static func recognizeText(in cgImage: CGImage) throws -> String {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
        try handler.perform([request])
        let lines = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
        return lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private enum ResizeMode {
        case half
        case maxWidth(Int)
        case square(Int)
    }

    private static func resizeImage(_ url: URL, mode: ResizeMode, title: String) throws -> FileActionResult {
        let cg = try loadCGImage(url)
        let srcW = cg.width
        let srcH = cg.height
        let outCG: CGImage
        let suffix: String

        switch mode {
        case .half:
            let w = max(1, srcW / 2)
            let h = max(1, srcH / 2)
            outCG = try redraw(cg, width: w, height: h, cropSquare: false)
            suffix = "-50pct"
        case .maxWidth(let maxW):
            let scale = min(1.0, Double(maxW) / Double(max(1, srcW)))
            let w = max(1, Int(round(Double(srcW) * scale)))
            let h = max(1, Int(round(Double(srcH) * scale)))
            outCG = try redraw(cg, width: w, height: h, cropSquare: false)
            suffix = "-\(w)w"
        case .square(let side):
            outCG = try redraw(cg, width: side, height: side, cropSquare: true)
            suffix = "-\(side)sq"
        }

        let ext = ["jpg", "jpeg"].contains(url.pathExtension.lowercased()) ? "jpg" : "png"
        let uti = ext == "jpg" ? UTType.jpeg.identifier : UTType.png.identifier
        let out = uniqueOutputURL(near: url, suffix: suffix, ext: ext)
        try writeCGImage(outCG, to: out, uti: uti, quality: ext == "jpg" ? 0.88 : nil)
        return FileActionResult(
            actionTitle: title,
            headline: out.lastPathComponent,
            detail: "\(srcW)×\(srcH) → \(outCG.width)×\(outCG.height)",
            outputURLs: [out],
            copiedText: nil,
            beforeBytes: fileSize(url),
            afterBytes: fileSize(out)
        )
    }

    private static func redraw(_ image: CGImage, width: Int, height: Int, cropSquare: Bool) throws -> CGImage {
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            throw FileActionError.imageExportFailed
        }
        ctx.interpolationQuality = .high
        let source: CGImage
        if cropSquare {
            let side = min(image.width, image.height)
            let cropRect = CGRect(
                x: (image.width - side) / 2,
                y: (image.height - side) / 2,
                width: side,
                height: side
            )
            source = image.cropping(to: cropRect) ?? image
        } else {
            source = image
        }
        ctx.draw(source, in: CGRect(x: 0, y: 0, width: width, height: height))
        guard let result = ctx.makeImage() else { throw FileActionError.imageExportFailed }
        return result
    }

    private static func stripImageEXIF(_ url: URL, title: String) throws -> FileActionResult {
        let cg = try loadCGImage(url)
        let ext = ["jpg", "jpeg"].contains(url.pathExtension.lowercased()) ? "jpg" : "png"
        let uti = ext == "jpg" ? UTType.jpeg.identifier : UTType.png.identifier
        let out = uniqueOutputURL(near: url, suffix: "-clean", ext: ext)
        // Re-encoding fresh CGImage drops EXIF, GPS, IPTC, TIFF camera tags cleanly
        try writeCGImage(cg, to: out, uti: uti, quality: ext == "jpg" ? 0.90 : nil)
        return FileActionResult(
            actionTitle: title,
            headline: out.lastPathComponent,
            detail: "Stripped EXIF, GPS & camera metadata",
            outputURLs: [out],
            copiedText: nil,
            beforeBytes: fileSize(url),
            afterBytes: fileSize(out)
        )
    }

    private static func grayscaleImage(_ url: URL, title: String) throws -> FileActionResult {
        let cg = try loadCGImage(url)
        let ci = CIImage(cgImage: cg)
            .applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 0.0])
        let ctx = CIContext(options: [.cacheIntermediates: false])
        guard let outCG = ctx.createCGImage(ci, from: ci.extent) else {
            throw FileActionError.imageExportFailed
        }
        let ext = ["jpg", "jpeg"].contains(url.pathExtension.lowercased()) ? "jpg" : "png"
        let uti = ext == "jpg" ? UTType.jpeg.identifier : UTType.png.identifier
        let out = uniqueOutputURL(near: url, suffix: "-bw", ext: ext)
        try writeCGImage(outCG, to: out, uti: uti, quality: ext == "jpg" ? 0.88 : nil)
        return FileActionResult(
            actionTitle: title,
            headline: out.lastPathComponent,
            detail: "Saved monochrome version",
            outputURLs: [out],
            copiedText: nil,
            beforeBytes: fileSize(url),
            afterBytes: fileSize(out)
        )
    }

    private static func rotateImage90(_ url: URL, title: String) throws -> FileActionResult {
        let cg = try loadCGImage(url)
        let ci = CIImage(cgImage: cg).oriented(.right)
        let ctx = CIContext(options: [.cacheIntermediates: false])
        guard let outCG = ctx.createCGImage(ci, from: ci.extent) else {
            throw FileActionError.imageExportFailed
        }
        let ext = ["jpg", "jpeg"].contains(url.pathExtension.lowercased()) ? "jpg" : "png"
        let uti = ext == "jpg" ? UTType.jpeg.identifier : UTType.png.identifier
        let out = uniqueOutputURL(near: url, suffix: "-rotated", ext: ext)
        try writeCGImage(outCG, to: out, uti: uti, quality: ext == "jpg" ? 0.90 : nil)
        return FileActionResult(
            actionTitle: title,
            headline: out.lastPathComponent,
            detail: "Rotated 90° CW (\(outCG.width)×\(outCG.height))",
            outputURLs: [out],
            copiedText: nil,
            beforeBytes: fileSize(url),
            afterBytes: fileSize(out)
        )
    }

    private static func combineImagesToPDF(_ urls: [URL], title: String) throws -> FileActionResult {
        guard let first = urls.first else { throw FileActionError.noFiles }
        let out = uniqueOutputURL(near: first, suffix: urls.count > 1 ? "-combined" : "", ext: "pdf")
        let doc = PDFDocument()
        for (idx, url) in urls.enumerated() {
            let cg = try loadCGImage(url)
            let nsImg = NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
            if let page = PDFPage(image: nsImg) {
                doc.insert(page, at: idx)
            }
        }
        guard doc.pageCount > 0, doc.write(to: out) else {
            throw FileActionError.imageExportFailed
        }
        return FileActionResult(
            actionTitle: title,
            headline: out.lastPathComponent,
            detail: "\(doc.pageCount) \(doc.pageCount == 1 ? "page" : "pages") PDF created",
            outputURLs: [out],
            copiedText: nil,
            beforeBytes: urls.reduce(0) { $0 + fileSize($1) },
            afterBytes: fileSize(out)
        )
    }

    private enum BatchImageMode { case compress, jpg }

    private static func batchImages(_ urls: [URL], mode: BatchImageMode, title: String) throws -> FileActionResult {
        var outputs: [URL] = []
        var beforeTotal: Int64 = 0
        var afterTotal: Int64 = 0
        for url in urls {
            beforeTotal += fileSize(url)
            let res: FileActionResult
            switch mode {
            case .compress: res = try compressImage(url, title: title)
            case .jpg: res = try convertImage(url, uti: UTType.jpeg.identifier, ext: "jpg", quality: 0.85, title: title)
            }
            if let out = res.primaryURL {
                outputs.append(out)
                afterTotal += fileSize(out)
            }
        }
        return FileActionResult(
            actionTitle: title,
            headline: "\(outputs.count) images processed",
            detail: "Saved alongside originals",
            outputURLs: outputs,
            copiedText: nil,
            beforeBytes: beforeTotal,
            afterBytes: afterTotal
        )
    }

    // MARK: - PDF Implementation

    private static func compressPDF(_ url: URL, title: String) throws -> FileActionResult {
        guard let doc = PDFDocument(url: url), doc.pageCount > 0 else {
            throw FileActionError.pdfLoadFailed
        }
        let out = uniqueOutputURL(near: url, suffix: "-compressed", ext: "pdf")
        var defaultBox = CGRect(x: 0, y: 0, width: 612, height: 792)
        guard let pdfCtx = CGContext(out as CFURL, mediaBox: &defaultBox, nil) else {
            throw FileActionError.pdfLoadFailed
        }

        let scale: CGFloat = 1.45 // ~105 DPI — sharp text, big file reduction on image-heavy PDFs
        for idx in 0..<doc.pageCount {
            guard let page = doc.page(at: idx) else { continue }
            var bounds = page.bounds(for: .mediaBox)
            let pixelW = max(1, Int(bounds.width * scale))
            let pixelH = max(1, Int(bounds.height * scale))

            guard let bmp = CGContext(
                data: nil,
                width: pixelW,
                height: pixelH,
                bitsPerComponent: 8,
                bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
            ) else { continue }

            bmp.setFillColor(NSColor.white.cgColor)
            bmp.fill(CGRect(x: 0, y: 0, width: pixelW, height: pixelH))
            bmp.scaleBy(x: scale, y: scale)
            bmp.translateBy(x: -bounds.origin.x, y: -bounds.origin.y)
            page.draw(with: .mediaBox, to: bmp)

            guard let rendered = bmp.makeImage(),
                  let jpegData = encodeJPEGData(rendered, quality: 0.62),
                  let provider = CGDataProvider(data: jpegData as CFData),
                  let jpegCG = CGImage(jpegDataProviderSource: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
            else { continue }

            let pageInfo: [CFString: Any] = [
                kCGPDFContextMediaBox: Data(bytes: &bounds, count: MemoryLayout<CGRect>.size)
            ]
            pdfCtx.beginPDFPage(pageInfo as CFDictionary)
            pdfCtx.draw(jpegCG, in: CGRect(origin: .zero, size: bounds.size))
            pdfCtx.endPDFPage()
        }
        pdfCtx.closePDF()

        return FileActionResult(
            actionTitle: title,
            headline: out.lastPathComponent,
            detail: "\(doc.pageCount) \(doc.pageCount == 1 ? "page" : "pages") compressed",
            outputURLs: [out],
            copiedText: nil,
            beforeBytes: fileSize(url),
            afterBytes: fileSize(out)
        )
    }

    private static func encodeJPEGData(_ image: CGImage, quality: Double) -> Data? {
        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(dest, image, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
        guard CGImageDestinationFinalize(dest) else { return nil }
        return data as Data
    }

    private static func extractTextFromPDF(_ url: URL, title: String) throws -> FileActionResult {
        guard let doc = PDFDocument(url: url), doc.pageCount > 0 else {
            throw FileActionError.pdfLoadFailed
        }
        var chunks: [String] = []
        var usedOCR = false

        for idx in 0..<doc.pageCount {
            guard let page = doc.page(at: idx) else { continue }
            let nativeText = (page.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if !nativeText.isEmpty {
                chunks.append(nativeText)
            } else {
                // Scanned page fallback: render & run Vision OCR
                let bounds = page.bounds(for: .mediaBox)
                let scale: CGFloat = 2.0
                let w = max(1, Int(bounds.width * scale))
                let h = max(1, Int(bounds.height * scale))
                if let bmp = CGContext(
                    data: nil,
                    width: w,
                    height: h,
                    bitsPerComponent: 8,
                    bytesPerRow: 0,
                    space: CGColorSpaceCreateDeviceRGB(),
                    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
                ) {
                    bmp.setFillColor(NSColor.white.cgColor)
                    bmp.fill(CGRect(x: 0, y: 0, width: w, height: h))
                    bmp.scaleBy(x: scale, y: scale)
                    page.draw(with: .mediaBox, to: bmp)
                    if let cg = bmp.makeImage(), let ocr = try? recognizeText(in: cg), !ocr.isEmpty {
                        usedOCR = true
                        chunks.append(ocr)
                    }
                }
            }
        }

        let fullText = chunks.joined(separator: "\n\n")
        guard !fullText.isEmpty else { throw FileActionError.noTextFound }
        let out = uniqueOutputURL(near: url, suffix: "-text", ext: "txt")
        try fullText.write(to: out, atomically: true, encoding: .utf8)
        let words = fullText.split { $0.isWhitespace || $0.isNewline }.count
        return FileActionResult(
            actionTitle: title,
            headline: "\(words) words extracted\(usedOCR ? " (OCR)" : "")",
            detail: "Copied to clipboard & saved \(out.lastPathComponent)",
            outputURLs: [out],
            copiedText: fullText,
            beforeBytes: nil,
            afterBytes: fileSize(out)
        )
    }

    private static func renderPDFToPNGs(_ url: URL, title: String) throws -> FileActionResult {
        guard let doc = PDFDocument(url: url), doc.pageCount > 0 else {
            throw FileActionError.pdfLoadFailed
        }
        let folder = uniqueFolderURL(near: url, suffix: "-pages")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        let scale: CGFloat = 2.0
        for idx in 0..<doc.pageCount {
            guard let page = doc.page(at: idx) else { continue }
            let bounds = page.bounds(for: .mediaBox)
            let w = max(1, Int(bounds.width * scale))
            let h = max(1, Int(bounds.height * scale))
            guard let bmp = CGContext(
                data: nil,
                width: w,
                height: h,
                bitsPerComponent: 8,
                bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
            ) else { continue }
            bmp.setFillColor(NSColor.white.cgColor)
            bmp.fill(CGRect(x: 0, y: 0, width: w, height: h))
            bmp.scaleBy(x: scale, y: scale)
            bmp.translateBy(x: -bounds.origin.x, y: -bounds.origin.y)
            page.draw(with: .mediaBox, to: bmp)
            if let cg = bmp.makeImage() {
                let pageURL = folder.appendingPathComponent(String(format: "page-%03d.png", idx + 1))
                try writeCGImage(cg, to: pageURL, uti: UTType.png.identifier)
            }
        }
        return FileActionResult(
            actionTitle: title,
            headline: folder.lastPathComponent,
            detail: "Exported \(doc.pageCount) crisp 2× PNG pages",
            outputURLs: [folder],
            copiedText: nil,
            beforeBytes: nil,
            afterBytes: nil
        )
    }

    private static func splitPDFPages(_ url: URL, title: String) throws -> FileActionResult {
        guard let doc = PDFDocument(url: url), doc.pageCount > 0 else {
            throw FileActionError.pdfLoadFailed
        }
        let folder = uniqueFolderURL(near: url, suffix: "-split")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for idx in 0..<doc.pageCount {
            guard let page = doc.page(at: idx) else { continue }
            let single = PDFDocument()
            single.insert(page, at: 0)
            let pageURL = folder.appendingPathComponent(String(format: "page-%03d.pdf", idx + 1))
            single.write(to: pageURL)
        }
        return FileActionResult(
            actionTitle: title,
            headline: folder.lastPathComponent,
            detail: "Split into \(doc.pageCount) individual PDFs",
            outputURLs: [folder],
            copiedText: nil,
            beforeBytes: nil,
            afterBytes: nil
        )
    }

    private static func rotatePDF90(_ url: URL, title: String) throws -> FileActionResult {
        guard let doc = PDFDocument(url: url), doc.pageCount > 0 else {
            throw FileActionError.pdfLoadFailed
        }
        for idx in 0..<doc.pageCount {
            if let page = doc.page(at: idx) {
                page.rotation = (page.rotation + 90) % 360
            }
        }
        let out = uniqueOutputURL(near: url, suffix: "-rotated", ext: "pdf")
        guard doc.write(to: out) else { throw FileActionError.pdfLoadFailed }
        return FileActionResult(
            actionTitle: title,
            headline: out.lastPathComponent,
            detail: "Rotated \(doc.pageCount) pages 90° clockwise",
            outputURLs: [out],
            copiedText: nil,
            beforeBytes: fileSize(url),
            afterBytes: fileSize(out)
        )
    }

    private static func reversePDFPages(_ url: URL, title: String) throws -> FileActionResult {
        guard let doc = PDFDocument(url: url), doc.pageCount > 0 else {
            throw FileActionError.pdfLoadFailed
        }
        let reversed = PDFDocument()
        for idx in stride(from: doc.pageCount - 1, through: 0, by: -1) {
            if let page = doc.page(at: idx) {
                reversed.insert(page, at: reversed.pageCount)
            }
        }
        let out = uniqueOutputURL(near: url, suffix: "-reversed", ext: "pdf")
        guard reversed.write(to: out) else { throw FileActionError.pdfLoadFailed }
        return FileActionResult(
            actionTitle: title,
            headline: out.lastPathComponent,
            detail: "Reversed order of \(doc.pageCount) pages",
            outputURLs: [out],
            copiedText: nil,
            beforeBytes: fileSize(url),
            afterBytes: fileSize(out)
        )
    }

    private static func stripPDFMetadata(_ url: URL, title: String) throws -> FileActionResult {
        guard let doc = PDFDocument(url: url), doc.pageCount > 0 else {
            throw FileActionError.pdfLoadFailed
        }
        doc.documentAttributes = [:]
        let out = uniqueOutputURL(near: url, suffix: "-clean", ext: "pdf")
        guard doc.write(to: out) else { throw FileActionError.pdfLoadFailed }
        return FileActionResult(
            actionTitle: title,
            headline: out.lastPathComponent,
            detail: "Cleared author, creator & PDF metadata",
            outputURLs: [out],
            copiedText: nil,
            beforeBytes: fileSize(url),
            afterBytes: fileSize(out)
        )
    }

    private static func mergePDFs(_ urls: [URL], title: String) throws -> FileActionResult {
        guard let first = urls.first else { throw FileActionError.noFiles }
        let merged = PDFDocument()
        for url in urls {
            guard let doc = PDFDocument(url: url) else { continue }
            for idx in 0..<doc.pageCount {
                if let page = doc.page(at: idx) {
                    merged.insert(page, at: merged.pageCount)
                }
            }
        }
        guard merged.pageCount > 0 else { throw FileActionError.pdfLoadFailed }
        let out = uniqueOutputURL(near: first, suffix: "-merged", ext: "pdf")
        guard merged.write(to: out) else { throw FileActionError.pdfLoadFailed }
        return FileActionResult(
            actionTitle: title,
            headline: out.lastPathComponent,
            detail: "Merged \(urls.count) PDFs (\(merged.pageCount) pages)",
            outputURLs: [out],
            copiedText: nil,
            beforeBytes: urls.reduce(0) { $0 + fileSize($1) },
            afterBytes: fileSize(out)
        )
    }

    // MARK: - Video Implementation

    private static func compressVideo(_ url: URL, title: String) async throws -> FileActionResult {
        let out = uniqueOutputURL(near: url, suffix: "-compressed", ext: "mp4")
        if let ffmpeg = ffmpegPath {
            try runProcess(ffmpeg, args: [
                "-y", "-i", url.path,
                "-vcodec", "libx264", "-crf", "26", "-preset", "fast",
                "-movflags", "+faststart",
                "-acodec", "aac", "-b:a", "128k",
                out.path
            ])
        } else {
            try await exportAVAsset(url: url, preset: AVAssetExportPresetMediumQuality, fileType: .mp4, to: out)
        }
        return FileActionResult(
            actionTitle: title,
            headline: out.lastPathComponent,
            detail: "Compressed web-ready MP4",
            outputURLs: [out],
            copiedText: nil,
            beforeBytes: fileSize(url),
            afterBytes: fileSize(out)
        )
    }

    private static func convertVideoToMP4(_ url: URL, title: String) async throws -> FileActionResult {
        let out = uniqueOutputURL(near: url, suffix: "", ext: "mp4")
        if let ffmpeg = ffmpegPath {
            try runProcess(ffmpeg, args: [
                "-y", "-i", url.path,
                "-c:v", "libx264", "-crf", "20", "-preset", "fast",
                "-movflags", "+faststart",
                "-c:a", "aac", "-b:a", "160k",
                out.path
            ])
        } else {
            try await exportAVAsset(url: url, preset: AVAssetExportPresetHighestQuality, fileType: .mp4, to: out)
        }
        return FileActionResult(
            actionTitle: title,
            headline: out.lastPathComponent,
            detail: "Converted to universal MP4",
            outputURLs: [out],
            copiedText: nil,
            beforeBytes: fileSize(url),
            afterBytes: fileSize(out)
        )
    }

    private static func convertVideoToGIF(_ url: URL, title: String) async throws -> FileActionResult {
        let out = uniqueOutputURL(near: url, suffix: "", ext: "gif")
        if let ffmpeg = ffmpegPath {
            try runProcess(ffmpeg, args: [
                "-y", "-t", "15", "-i", url.path,
                "-vf", "fps=12,scale=540:-1:flags=lanczos,split[s0][s1];[s0]palettegen[p];[s1][p]paletteuse",
                "-loop", "0",
                out.path
            ])
        } else {
            // Native AVAssetImageGenerator + ImageIO animated GIF fallback
            let asset = AVURLAsset(url: url)
            let dur = min(10.0, max(0.5, (try? await asset.load(.duration)).map { CMTimeGetSeconds($0) } ?? 5.0))
            let fps = 8.0
            let frameCount = max(1, Int(dur * fps))
            let generator = AVAssetImageGenerator(asset: asset)
            generator.appliesPreferredTrackTransform = true
            generator.maximumSize = CGSize(width: 480, height: 480)
            guard let dest = CGImageDestinationCreateWithURL(out as CFURL, UTType.gif.identifier as CFString, frameCount, nil) else {
                throw FileActionError.videoExportFailed("Could not initialize GIF encoder.")
            }
            let fileProps: [CFString: Any] = [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]]
            CGImageDestinationSetProperties(dest, fileProps as CFDictionary)
            let frameProps: [CFString: Any] = [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: 1.0 / fps]]
            for i in 0..<frameCount {
                let t = CMTime(seconds: Double(i) / fps, preferredTimescale: 600)
                if let result = try? await generator.image(at: t) {
                    CGImageDestinationAddImage(dest, result.image, frameProps as CFDictionary)
                }
            }
            guard CGImageDestinationFinalize(dest) else {
                throw FileActionError.videoExportFailed("GIF encoding failed.")
            }
        }
        return FileActionResult(
            actionTitle: title,
            headline: out.lastPathComponent,
            detail: "Looping GIF created (up to 15s)",
            outputURLs: [out],
            copiedText: nil,
            beforeBytes: fileSize(url),
            afterBytes: fileSize(out)
        )
    }

    private static func extractAudioFromVideo(_ url: URL, title: String) async throws -> FileActionResult {
        if let ffmpeg = ffmpegPath {
            let out = uniqueOutputURL(near: url, suffix: "-audio", ext: "mp3")
            try runProcess(ffmpeg, args: ["-y", "-i", url.path, "-vn", "-acodec", "libmp3lame", "-q:a", "2", out.path])
            return FileActionResult(
                actionTitle: title,
                headline: out.lastPathComponent,
                detail: "Extracted audio track as MP3",
                outputURLs: [out],
                copiedText: nil,
                beforeBytes: fileSize(url),
                afterBytes: fileSize(out)
            )
        } else {
            let out = uniqueOutputURL(near: url, suffix: "-audio", ext: "m4a")
            try await exportAVAsset(url: url, preset: AVAssetExportPresetAppleM4A, fileType: .m4a, to: out)
            return FileActionResult(
                actionTitle: title,
                headline: out.lastPathComponent,
                detail: "Extracted audio track as M4A",
                outputURLs: [out],
                copiedText: nil,
                beforeBytes: fileSize(url),
                afterBytes: fileSize(out)
            )
        }
    }

    private static func muteVideo(_ url: URL, title: String) async throws -> FileActionResult {
        let out = uniqueOutputURL(near: url, suffix: "-muted", ext: "mp4")
        if let ffmpeg = ffmpegPath {
            try runProcess(ffmpeg, args: ["-y", "-i", url.path, "-c:v", "copy", "-an", out.path])
        } else {
            let asset = AVURLAsset(url: url)
            let comp = AVMutableComposition()
            guard let srcTrack = try await asset.loadTracks(withMediaType: .video).first,
                  let dstTrack = comp.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) else {
                throw FileActionError.videoExportFailed("No video track found.")
            }
            let duration = try await asset.load(.duration)
            let transform = try await srcTrack.load(.preferredTransform)
            dstTrack.preferredTransform = transform
            try dstTrack.insertTimeRange(CMTimeRange(start: .zero, duration: duration), of: srcTrack, at: .zero)
            try await exportAVComposition(comp, preset: AVAssetExportPresetPassthrough, fileType: .mp4, to: out)
        }
        return FileActionResult(
            actionTitle: title,
            headline: out.lastPathComponent,
            detail: "Removed audio track cleanly",
            outputURLs: [out],
            copiedText: nil,
            beforeBytes: fileSize(url),
            afterBytes: fileSize(out)
        )
    }

    private static func grabVideoFrame(_ url: URL, title: String) async throws -> FileActionResult {
        let asset = AVURLAsset(url: url)
        let duration = (try? await asset.load(.duration)).map { CMTimeGetSeconds($0) } ?? 0
        let sampleSec = duration.isFinite && duration > 1 ? min(2.0, duration * 0.2) : 0
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        let image = try await generator.image(at: CMTime(seconds: sampleSec, preferredTimescale: 600)).image
        let out = uniqueOutputURL(near: url, suffix: "-frame", ext: "png")
        try writeCGImage(image, to: out, uti: UTType.png.identifier)
        return FileActionResult(
            actionTitle: title,
            headline: out.lastPathComponent,
            detail: "Captured \(image.width)×\(image.height) PNG frame",
            outputURLs: [out],
            copiedText: nil,
            beforeBytes: nil,
            afterBytes: fileSize(out)
        )
    }

    private static func speedUpVideo2x(_ url: URL, title: String) throws -> FileActionResult {
        guard let ffmpeg = ffmpegPath else {
            throw FileActionError.videoExportFailed("2× speed requires ffmpeg.")
        }
        let out = uniqueOutputURL(near: url, suffix: "-2x", ext: "mp4")
        try runProcess(ffmpeg, args: [
            "-y", "-i", url.path,
            "-filter_complex", "[0:v]setpts=0.5*PTS[v];[0:a]atempo=2.0[a]",
            "-map", "[v]", "-map", "[a]?",
            "-c:v", "libx264", "-crf", "22", "-preset", "fast",
            out.path
        ])
        return FileActionResult(
            actionTitle: title,
            headline: out.lastPathComponent,
            detail: "Saved 2× speed MP4",
            outputURLs: [out],
            copiedText: nil,
            beforeBytes: fileSize(url),
            afterBytes: fileSize(out)
        )
    }

    private static func exportAVAsset(url: URL, preset: String, fileType: AVFileType, to out: URL) async throws {
        let asset = AVURLAsset(url: url)
        guard let session = AVAssetExportSession(asset: asset, presetName: preset) else {
            throw FileActionError.videoExportFailed("Could not initialize media exporter.")
        }
        session.shouldOptimizeForNetworkUse = true
        try await session.export(to: out, as: fileType)
    }

    private static func exportAVComposition(_ comp: AVMutableComposition, preset: String, fileType: AVFileType, to out: URL) async throws {
        guard let session = AVAssetExportSession(asset: comp, presetName: preset) else {
            throw FileActionError.videoExportFailed("Could not initialize video exporter.")
        }
        try await session.export(to: out, as: fileType)
    }

    // MARK: - Audio Implementation

    private enum AudioFormat { case m4a, wav, mp3 }

    private static func convertAudio(_ url: URL, format: AudioFormat, title: String) async throws -> FileActionResult {
        switch format {
        case .m4a:
            let out = uniqueOutputURL(near: url, suffix: "", ext: "m4a")
            if let ffmpeg = ffmpegPath {
                try runProcess(ffmpeg, args: ["-y", "-i", url.path, "-c:a", "aac", "-b:a", "192k", out.path])
            } else {
                try await exportAVAsset(url: url, preset: AVAssetExportPresetAppleM4A, fileType: .m4a, to: out)
            }
            return FileActionResult(actionTitle: title, headline: out.lastPathComponent, detail: "Converted to M4A", outputURLs: [out], copiedText: nil, beforeBytes: fileSize(url), afterBytes: fileSize(out))

        case .wav:
            let out = uniqueOutputURL(near: url, suffix: "", ext: "wav")
            if let ffmpeg = ffmpegPath {
                try runProcess(ffmpeg, args: ["-y", "-i", url.path, out.path])
            } else {
                try runProcess("/usr/bin/afconvert", args: ["-f", "WAVE", "-d", "LEI16", url.path, out.path])
            }
            return FileActionResult(actionTitle: title, headline: out.lastPathComponent, detail: "Converted to PCM WAV", outputURLs: [out], copiedText: nil, beforeBytes: fileSize(url), afterBytes: fileSize(out))

        case .mp3:
            guard let ffmpeg = ffmpegPath else { throw FileActionError.commandFailed("MP3 export requires ffmpeg.") }
            let out = uniqueOutputURL(near: url, suffix: "", ext: "mp3")
            try runProcess(ffmpeg, args: ["-y", "-i", url.path, "-acodec", "libmp3lame", "-b:a", "192k", out.path])
            return FileActionResult(actionTitle: title, headline: out.lastPathComponent, detail: "Converted to 192kbps MP3", outputURLs: [out], copiedText: nil, beforeBytes: fileSize(url), afterBytes: fileSize(out))
        }
    }

    private static func transcribeAudio(_ url: URL, title: String) async throws -> FileActionResult {
        let auth = await withCheckedContinuation { cont in
            SFSpeechRecognizer.requestAuthorization { status in
                cont.resume(returning: status)
            }
        }
        guard auth == .authorized else {
            throw FileActionError.transcriptionUnavailable("Enable Speech Recognition in System Settings.")
        }
        guard let recognizer = SFSpeechRecognizer(), recognizer.isAvailable else {
            throw FileActionError.transcriptionUnavailable("On-device speech recognizer is unavailable.")
        }
        let req = SFSpeechURLRecognitionRequest(url: url)
        req.shouldReportPartialResults = false
        req.requiresOnDeviceRecognition = recognizer.supportsOnDeviceRecognition

        let transcript: String = try await withCheckedThrowingContinuation { cont in
            var resumed = false
            recognizer.recognitionTask(with: req) { result, error in
                guard !resumed else { return }
                if let error {
                    resumed = true
                    cont.resume(throwing: error)
                    return
                }
                if let result, result.isFinal {
                    resumed = true
                    cont.resume(returning: result.bestTranscription.formattedString)
                }
            }
        }

        let trimmed = transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw FileActionError.noTextFound }
        let out = uniqueOutputURL(near: url, suffix: "-transcript", ext: "txt")
        try trimmed.write(to: out, atomically: true, encoding: .utf8)
        let words = trimmed.split { $0.isWhitespace || $0.isNewline }.count
        return FileActionResult(
            actionTitle: title,
            headline: "Transcribed \(words) words",
            detail: "Copied to clipboard & saved \(out.lastPathComponent)",
            outputURLs: [out],
            copiedText: trimmed,
            beforeBytes: nil,
            afterBytes: fileSize(out)
        )
    }

    // MARK: - Documents

    private static func convertDocumentWithTextutil(_ url: URL, format: String, ext: String, title: String) throws -> FileActionResult {
        let out = uniqueOutputURL(near: url, suffix: "", ext: ext)
        try runProcess("/usr/bin/textutil", args: ["-convert", format, "-output", out.path, url.path])
        let copied = (format == "txt") ? (try? String(contentsOf: out, encoding: .utf8)) : nil
        return FileActionResult(
            actionTitle: title,
            headline: out.lastPathComponent,
            detail: format == "txt" ? "Plain text extracted & copied" : "Converted to \(ext.uppercased())",
            outputURLs: [out],
            copiedText: copied,
            beforeBytes: fileSize(url),
            afterBytes: fileSize(out)
        )
    }

    private static func convertDocumentToPDF(_ url: URL, title: String) throws -> FileActionResult {
        let plainText: String
        let ext = url.pathExtension.lowercased()
        if ["docx", "doc", "rtf", "rtfd", "html", "htm"].contains(ext) {
            let tmpTxt = FileManager.default.temporaryDirectory.appendingPathComponent("notchus-doc-\(UUID().uuidString).txt")
            defer { try? FileManager.default.removeItem(at: tmpTxt) }
            try runProcess("/usr/bin/textutil", args: ["-convert", "txt", "-output", tmpTxt.path, url.path])
            plainText = try String(contentsOf: tmpTxt, encoding: .utf8)
        } else {
            plainText = try String(contentsOf: url, encoding: .utf8)
        }
        let out = uniqueOutputURL(near: url, suffix: "", ext: "pdf")
        try renderTextToPDF(text: plainText, title: url.deletingPathExtension().lastPathComponent, to: out)
        return FileActionResult(
            actionTitle: title,
            headline: out.lastPathComponent,
            detail: "Rendered clean printable PDF",
            outputURLs: [out],
            copiedText: nil,
            beforeBytes: fileSize(url),
            afterBytes: fileSize(out)
        )
    }

    private static func renderTextToPDF(text: String, title: String, to out: URL) throws {
        var pageBox = CGRect(x: 0, y: 0, width: 612, height: 792)
        guard let ctx = CGContext(out as CFURL, mediaBox: &pageBox, nil) else {
            throw FileActionError.pdfLoadFailed
        }
        let margin: CGFloat = 48
        let contentRect = CGRect(x: margin, y: margin, width: pageBox.width - margin * 2, height: pageBox.height - margin * 2)
        let para = NSMutableParagraphStyle()
        para.lineSpacing = 4
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 10.5),
            .foregroundColor: NSColor(calibratedWhite: 0.12, alpha: 1),
            .paragraphStyle: para
        ]
        let attributed = NSAttributedString(string: text, attributes: attrs)
        let framesetter = CTFramesetterCreateWithAttributedString(attributed as CFAttributedString)
        var currentRange = CFRange(location: 0, length: 0)
        let totalLength = attributed.length

        repeat {
            ctx.beginPDFPage(nil)
            let path = CGPath(rect: contentRect, transform: nil)
            let frame = CTFramesetterCreateFrame(framesetter, currentRange, path, nil)
            CTFrameDraw(frame, ctx)
            let visible = CTFrameGetVisibleStringRange(frame)
            ctx.endPDFPage()
            if visible.length <= 0 { break }
            currentRange.location += visible.length
        } while currentRange.location < totalLength

        ctx.closePDF()
    }

    private static func computeWordStats(_ url: URL, title: String) throws -> FileActionResult {
        let text: String
        let ext = url.pathExtension.lowercased()
        if ["docx", "doc", "rtf", "html", "htm"].contains(ext) {
            let tmpTxt = FileManager.default.temporaryDirectory.appendingPathComponent("notchus-stats-\(UUID().uuidString).txt")
            defer { try? FileManager.default.removeItem(at: tmpTxt) }
            try runProcess("/usr/bin/textutil", args: ["-convert", "txt", "-output", tmpTxt.path, url.path])
            text = try String(contentsOf: tmpTxt, encoding: .utf8)
        } else {
            text = try String(contentsOf: url, encoding: .utf8)
        }
        let words = text.split { $0.isWhitespace || $0.isNewline }.count
        let chars = text.count
        let lines = text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).count
        let summary = "\(words) words · \(chars) chars · \(lines) lines"
        return FileActionResult(
            actionTitle: title,
            headline: summary,
            detail: "Stats copied to clipboard",
            outputURLs: [],
            copiedText: summary,
            beforeBytes: nil,
            afterBytes: nil
        )
    }

    // MARK: - Archives & Universal Utilities

    private static func extractArchive(_ url: URL, title: String) throws -> FileActionResult {
        let folder = uniqueFolderURL(near: url, suffix: "")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        if url.pathExtension.lowercased() == "zip" {
            try runProcess("/usr/bin/ditto", args: ["-x", "-k", url.path, folder.path])
        } else {
            try runProcess("/usr/bin/tar", args: ["-xf", url.path, "-C", folder.path])
        }
        let count = (try? FileManager.default.contentsOfDirectory(atPath: folder.path).count) ?? 0
        return FileActionResult(
            actionTitle: title,
            headline: folder.lastPathComponent,
            detail: "Extracted \(count) top-level \(count == 1 ? "item" : "items")",
            outputURLs: [folder],
            copiedText: nil,
            beforeBytes: nil,
            afterBytes: nil
        )
    }

    private static func zipURLs(_ urls: [URL], title: String) throws -> FileActionResult {
        guard let first = urls.first else { throw FileActionError.noFiles }
        let out = uniqueOutputURL(near: first, suffix: urls.count > 1 ? "-archive" : "", ext: "zip")
        if urls.count == 1 {
            try runProcess("/usr/bin/ditto", args: ["-c", "-k", "--sequesterRsrc", "--keepParent", first.path, out.path])
        } else {
            let staging = FileManager.default.temporaryDirectory.appendingPathComponent("notchus-zip-\(UUID().uuidString)", isDirectory: true)
            defer { try? FileManager.default.removeItem(at: staging) }
            try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: true)
            for url in urls {
                let dst = staging.appendingPathComponent(url.lastPathComponent)
                try FileManager.default.copyItem(at: url, to: dst)
            }
            try runProcess("/usr/bin/ditto", args: ["-c", "-k", "--sequesterRsrc", staging.path, out.path])
        }
        return FileActionResult(
            actionTitle: title,
            headline: out.lastPathComponent,
            detail: "Archived \(urls.count) \(urls.count == 1 ? "item" : "items")",
            outputURLs: [out],
            copiedText: nil,
            beforeBytes: urls.reduce(0) { $0 + fileSize($1) },
            afterBytes: fileSize(out)
        )
    }

    private static func computeSHA256(_ url: URL, title: String) throws -> FileActionResult {
        let data = try Data(contentsOf: url, options: .mappedIfSafe)
        let digest = SHA256.hash(data: data)
        let hex = digest.map { String(format: "%02x", $0) }.joined()
        return FileActionResult(
            actionTitle: title,
            headline: "SHA-256 copied",
            detail: hex,
            outputURLs: [],
            copiedText: hex,
            beforeBytes: nil,
            afterBytes: nil
        )
    }

    private static func encodeBase64(_ url: URL, title: String) throws -> FileActionResult {
        let data = try Data(contentsOf: url)
        let b64 = data.base64EncodedString()
        let mime = UTType(filenameExtension: url.pathExtension)?.preferredMIMEType
        let payload = mime.map { "data:\($0);base64,\(b64)" } ?? b64
        return FileActionResult(
            actionTitle: title,
            headline: "Base64 copied (\(ByteCountFormatter.string(fromByteCount: Int64(payload.count), countStyle: .file)))",
            detail: mime != nil ? "Copied as data:\(mime!) URI" : "Copied raw Base64 string",
            outputURLs: [],
            copiedText: payload,
            beforeBytes: nil,
            afterBytes: nil
        )
    }

    // MARK: - Helpers

    private static func runProcess(_ executable: String, args: [String]) throws {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: executable)
        proc.arguments = args
        let errPipe = Pipe()
        proc.standardOutput = FileHandle.nullDevice
        proc.standardError = errPipe
        try proc.run()
        let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
        proc.waitUntilExit()
        guard proc.terminationStatus == 0 else {
            let msg = String(data: errData, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "Command failed"
            let lastLine = msg.split(whereSeparator: \.isNewline).last.map(String.init) ?? "Operation failed"
            throw FileActionError.commandFailed(lastLine)
        }
    }

    static func uniqueOutputURL(near source: URL, suffix: String, ext: String) -> URL {
        let dir = source.deletingLastPathComponent()
        let base = source.deletingPathExtension().lastPathComponent + suffix
        var candidate = dir.appendingPathComponent(base).appendingPathExtension(ext)
        var counter = 2
        while FileManager.default.fileExists(atPath: candidate.path) {
            candidate = dir.appendingPathComponent("\(base)-\(counter)").appendingPathExtension(ext)
            counter += 1
        }
        return candidate
    }

    static func uniqueFolderURL(near source: URL, suffix: String) -> URL {
        let dir = source.deletingLastPathComponent()
        let base = source.deletingPathExtension().lastPathComponent + suffix
        var candidate = dir.appendingPathComponent(base, isDirectory: true)
        var counter = 2
        while FileManager.default.fileExists(atPath: candidate.path) {
            candidate = dir.appendingPathComponent("\(base)-\(counter)", isDirectory: true)
            counter += 1
        }
        return candidate
    }

    private static func fileSize(_ url: URL) -> Int64 {
        Int64((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
    }

    private static func formatDuration(_ seconds: Double) -> String {
        let total = Int(round(seconds))
        let mins = total / 60
        let secs = total % 60
        return String(format: "%d:%02d", mins, secs)
    }
}
