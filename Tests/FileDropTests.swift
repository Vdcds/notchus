// swiftc -parse-as-library Sources/Notchus/Services/FileDropTypes.swift Sources/Notchus/Services/SpreadsheetCodec.swift Sources/Notchus/Services/FileActionProcessor.swift Tests/FileDropTests.swift -o /tmp/filedrop-tests && /tmp/filedrop-tests
import AppKit
import CoreGraphics
import Foundation
import ImageIO
import PDFKit
import UniformTypeIdentifiers

@main
struct FileDropTests {
    static func main() async throws {
        let fm = FileManager.default
        let base = fm.temporaryDirectory.appendingPathComponent("notchus-drop-tests-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: base, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: base) }

        // 1. Category classification
        precondition(DroppedFileCategory.classify(url: base.appendingPathComponent("budget.xlsx")) == .spreadsheet)
        precondition(DroppedFileCategory.classify(url: base.appendingPathComponent("report.pdf")) == .pdf)
        precondition(DroppedFileCategory.classify(url: base.appendingPathComponent("shot.png")) == .image)
        precondition(DroppedFileCategory.classify(url: base.appendingPathComponent("demo.mov")) == .video)
        precondition(DroppedFileCategory.classify(url: base.appendingPathComponent("config.json")) == .json)
        precondition(DroppedFileCategory.classify(url: base.appendingPathComponent("notes.docx")) == .document)
        precondition(DroppedFileCategory.classify(url: base.appendingPathComponent("bundle.zip")) == .archive)
        precondition(DroppedFileCategory.classify(url: base) == .folder)

        // 2. Native XLSX round-trip & conversions
        let rows: [[String]] = [
            ["Name", "Role", "Score", "Notes"],
            ["Alice & Bob", "Engineer", "98", "Top, \"A+\""],
            ["Charlie", "Designer", "91.5", "Great"],
            ["Charlie", "Designer", "91.5", "Great"]
        ]
        let xlsxURL = base.appendingPathComponent("team.xlsx")
        try SpreadsheetCodec.writeXLSX(sheets: [SpreadsheetSheet(name: "Team", rows: rows)], to: xlsxURL)
        let workbook = try SpreadsheetCodec.read(url: xlsxURL)
        precondition(workbook.sheets.count == 1)
        precondition(workbook.primarySheet.name == "Team")
        precondition(workbook.primarySheet.rows == rows)

        // Verify Excel actions exist for .xlsx
        let xlsxItem = DroppedFileItem(url: xlsxURL)
        let excelActions = FileActionCatalog.actions(for: [xlsxItem], hasFFmpeg: true)
        precondition(excelActions.contains(where: { $0.kind == .sheetToCSV }))
        precondition(excelActions.contains(where: { $0.kind == .sheetToJSON }))
        precondition(excelActions.contains(where: { $0.kind == .sheetToMarkdown }))
        precondition(excelActions.contains(where: { $0.kind == .sheetToPDF }))

        // Run Excel → CSV, JSON, Markdown, PDF, Deduplicate, Transpose
        let toCSV = excelActions.first(where: { $0.kind == .sheetToCSV })!
        let csvRes = try await FileActionProcessor.run(action: toCSV, on: [xlsxURL])
        precondition(csvRes.primaryURL?.pathExtension == "csv")
        let parsedCSV = try SpreadsheetCodec.read(url: csvRes.primaryURL!)
        precondition(parsedCSV.primarySheet.rows == rows)

        let toJSON = excelActions.first(where: { $0.kind == .sheetToJSON })!
        let jsonRes = try await FileActionProcessor.run(action: toJSON, on: [xlsxURL])
        precondition(jsonRes.primaryURL?.pathExtension == "json")
        let jsonObj = try JSONSerialization.jsonObject(with: Data(contentsOf: jsonRes.primaryURL!)) as? [[String: Any]]
        precondition(jsonObj?.count == 3)

        let toMD = excelActions.first(where: { $0.kind == .sheetToMarkdown })!
        let mdRes = try await FileActionProcessor.run(action: toMD, on: [xlsxURL])
        precondition(mdRes.copiedText?.contains("| Name | Role | Score | Notes |") == true)

        let toPDF = excelActions.first(where: { $0.kind == .sheetToPDF })!
        let sheetPDFRes = try await FileActionProcessor.run(action: toPDF, on: [xlsxURL])
        precondition(PDFDocument(url: sheetPDFRes.primaryURL!)?.pageCount ?? 0 >= 1)

        let dedup = excelActions.first(where: { $0.kind == .sheetDeduplicate })!
        let dedupRes = try await FileActionProcessor.run(action: dedup, on: [xlsxURL])
        let dedupedRows = try SpreadsheetCodec.read(url: dedupRes.primaryURL!).primarySheet.rows
        precondition(dedupedRows.count == 3)

        // 3. JSON → TypeScript & Excel
        let jsonFile = jsonRes.primaryURL!
        let jsonItem = DroppedFileItem(url: jsonFile)
        let jsonActions = FileActionCatalog.actions(for: [jsonItem], hasFFmpeg: false)
        let toTS = jsonActions.first(where: { $0.kind == .jsonToTypeScript })!
        let tsRes = try await FileActionProcessor.run(action: toTS, on: [jsonFile])
        precondition(tsRes.copiedText?.contains("export interface") == true)

        // 4. Image actions (create a synthetic 200x120 PNG)
        let pngURL = base.appendingPathComponent("sample.png")
        try makeTestPNG(at: pngURL, width: 200, height: 120)
        let imgItem = DroppedFileItem(url: pngURL)
        let imgActions = FileActionCatalog.actions(for: [imgItem], hasFFmpeg: false)
        precondition(imgActions.contains(where: { $0.kind == .imageCompress }))
        precondition(imgActions.contains(where: { $0.kind == .imageRemoveBackground }))
        precondition(imgActions.contains(where: { $0.kind == .imageOCR }))

        let imgMeta = await FileActionProcessor.inspectMetadata(url: pngURL, category: .image)
        precondition(imgMeta == "200 × 120 px")

        let halfRes = try await FileActionProcessor.run(
            action: imgActions.first(where: { $0.kind == .imageResizeHalf })!,
            on: [pngURL]
        )
        let halfMeta = await FileActionProcessor.inspectMetadata(url: halfRes.primaryURL!, category: .image)
        precondition(halfMeta == "100 × 60 px")

        let jpgRes = try await FileActionProcessor.run(
            action: imgActions.first(where: { $0.kind == .imageToJPG })!,
            on: [pngURL]
        )
        precondition(jpgRes.primaryURL?.pathExtension == "jpg")

        let imgPDFRes = try await FileActionProcessor.run(
            action: imgActions.first(where: { $0.kind == .imageToPDF })!,
            on: [pngURL]
        )
        let pdf1 = imgPDFRes.primaryURL!
        precondition(PDFDocument(url: pdf1)?.pageCount == 1)

        // 5. PDF actions: Merge 2 PDFs, Split, Rotate, Compress
        let pdf2 = base.appendingPathComponent("second.pdf")
        try fm.copyItem(at: pdf1, to: pdf2)
        let multiPDFActions = FileActionCatalog.actions(for: [DroppedFileItem(url: pdf1), DroppedFileItem(url: pdf2)], hasFFmpeg: false)
        let mergeAction = multiPDFActions.first(where: { $0.kind == .pdfMerge })!
        let mergedRes = try await FileActionProcessor.run(action: mergeAction, on: [pdf1, pdf2])
        let mergedURL = mergedRes.primaryURL!
        precondition(PDFDocument(url: mergedURL)?.pageCount == 2)

        let singlePDFActions = FileActionCatalog.actions(for: [DroppedFileItem(url: mergedURL)], hasFFmpeg: false)
        let splitRes = try await FileActionProcessor.run(
            action: singlePDFActions.first(where: { $0.kind == .pdfSplitPages })!,
            on: [mergedURL]
        )
        let splitContents = try fm.contentsOfDirectory(atPath: splitRes.primaryURL!.path)
        precondition(splitContents.count == 2)

        let compressedPDF = try await FileActionProcessor.run(
            action: singlePDFActions.first(where: { $0.kind == .pdfCompress })!,
            on: [mergedURL]
        )
        precondition(PDFDocument(url: compressedPDF.primaryURL!)?.pageCount == 2)

        // 6. Universal ZIP + SHA-256 + Base64
        let shaRes = try await FileActionProcessor.run(
            action: imgActions.first(where: { $0.kind == .copySHA256 })!,
            on: [pngURL]
        )
        precondition(shaRes.copiedText?.count == 64)

        let zipRes = try await FileActionProcessor.run(
            action: imgActions.first(where: { $0.kind == .zipFiles })!,
            on: [pngURL]
        )
        precondition(zipRes.primaryURL?.pathExtension == "zip")

        let archiveActions = FileActionCatalog.actions(for: [DroppedFileItem(url: zipRes.primaryURL!)], hasFFmpeg: false)
        let extractRes = try await FileActionProcessor.run(
            action: archiveActions.first(where: { $0.kind == .archiveExtract })!,
            on: [zipRes.primaryURL!]
        )
        precondition(fm.fileExists(atPath: extractRes.primaryURL!.path))

        print("All FileDrop, SpreadsheetCodec (XLSX/CSV/JSON/MD/PDF/TS), Image, PDF, and Archive tests passed!")
    }

    private static func makeTestPNG(at url: URL, width: Int, height: Int) throws {
        let cs = CGColorSpaceCreateDeviceRGB()
        let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: cs,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        ctx.setFillColor(NSColor(calibratedRed: 0.12, green: 0.65, blue: 0.50, alpha: 1).cgColor)
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let cg = ctx.makeImage()!
        let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(dest, cg, nil)
        precondition(CGImageDestinationFinalize(dest))
    }
}
