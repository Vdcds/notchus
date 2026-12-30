import AppKit
import CoreGraphics
import Foundation

struct SpreadsheetSheet: Equatable, Sendable {
    let name: String
    let rows: [[String]]

    var rowCount: Int { rows.count }
    var columnCount: Int { rows.map(\.count).max() ?? 0 }
}

struct SpreadsheetWorkbook: Equatable, Sendable {
    let sheets: [SpreadsheetSheet]

    var primarySheet: SpreadsheetSheet {
        sheets.first ?? SpreadsheetSheet(name: "Sheet1", rows: [])
    }

    var summaryText: String {
        let s = primarySheet
        if sheets.count > 1 {
            return "\(sheets.count) sheets · \(s.rowCount) rows × \(s.columnCount) cols"
        }
        return "\(s.rowCount) rows × \(s.columnCount) cols"
    }
}

enum SpreadsheetError: LocalizedError {
    case unsupportedFormat(String)
    case emptyWorkbook
    case invalidArchive(String)
    case invalidJSON

    var errorDescription: String? {
        switch self {
        case .unsupportedFormat(let ext): return "Unsupported spreadsheet format: .\(ext)"
        case .emptyWorkbook: return "The file has no readable rows."
        case .invalidArchive(let msg): return "Could not read Excel workbook: \(msg)"
        case .invalidJSON: return "Could not parse JSON file."
        }
    }
}

enum SpreadsheetCodec {
    // MARK: - Reading

    static func read(url: URL) throws -> SpreadsheetWorkbook {
        let ext = url.pathExtension.lowercased()
        switch ext {
        case "xlsx":
            return try readXLSX(url: url)
        case "csv":
            let text = try String(contentsOf: url, encoding: .utf8)
            let rows = parseDelimited(text, delimiter: ",")
            return SpreadsheetWorkbook(sheets: [SpreadsheetSheet(name: url.deletingPathExtension().lastPathComponent, rows: rows)])
        case "tsv":
            let text = try String(contentsOf: url, encoding: .utf8)
            let rows = parseDelimited(text, delimiter: "\t")
            return SpreadsheetWorkbook(sheets: [SpreadsheetSheet(name: url.deletingPathExtension().lastPathComponent, rows: rows)])
        case "json", "jsonl":
            let data = try Data(contentsOf: url)
            let rows = try jsonToRows(data: data)
            return SpreadsheetWorkbook(sheets: [SpreadsheetSheet(name: url.deletingPathExtension().lastPathComponent, rows: rows)])
        default:
            throw SpreadsheetError.unsupportedFormat(ext)
        }
    }

    static func readXLSX(url: URL) throws -> SpreadsheetWorkbook {
        let entries = try listZipEntries(at: url)
        let entrySet = Set(entries)

        // 1. Shared strings (optional in xlsx)
        var sharedStrings: [String] = []
        if entrySet.contains("xl/sharedStrings.xml"),
           let data = try? extractZipEntry(at: url, entry: "xl/sharedStrings.xml") {
            sharedStrings = SharedStringsXMLParser.parse(data: data)
        }

        // 2. Workbook sheet names & relationship IDs
        var sheetDescriptors: [(name: String, path: String)] = []
        if entrySet.contains("xl/workbook.xml"),
           let wbData = try? extractZipEntry(at: url, entry: "xl/workbook.xml") {
            let rels: [String: String]
            if entrySet.contains("xl/_rels/workbook.xml.rels"),
               let relData = try? extractZipEntry(at: url, entry: "xl/_rels/workbook.xml.rels") {
                rels = WorkbookRelsXMLParser.parse(data: relData)
            } else {
                rels = [:]
            }
            let declared = WorkbookXMLParser.parse(data: wbData)
            for (idx, item) in declared.enumerated() {
                let target = rels[item.relId] ?? "worksheets/sheet\(idx + 1).xml"
                let normalized: String
                if target.hasPrefix("/") {
                    normalized = String(target.dropFirst())
                } else if target.hasPrefix("xl/") {
                    normalized = target
                } else {
                    normalized = "xl/\(target)"
                }
                if entrySet.contains(normalized) {
                    sheetDescriptors.append((item.name, normalized))
                }
            }
        }

        if sheetDescriptors.isEmpty {
            let fallbackPaths = entries
                .filter { $0.hasPrefix("xl/worksheets/sheet") && $0.hasSuffix(".xml") }
                .sorted()
            for (idx, path) in fallbackPaths.enumerated() {
                sheetDescriptors.append(("Sheet\(idx + 1)", path))
            }
        }

        guard !sheetDescriptors.isEmpty else {
            throw SpreadsheetError.invalidArchive("No worksheet XML found inside .xlsx")
        }

        var sheets: [SpreadsheetSheet] = []
        for desc in sheetDescriptors {
            if let sheetData = try? extractZipEntry(at: url, entry: desc.path) {
                let rows = WorksheetXMLParser.parse(data: sheetData, sharedStrings: sharedStrings)
                sheets.append(SpreadsheetSheet(name: desc.name, rows: rows))
            }
        }
        guard !sheets.isEmpty else { throw SpreadsheetError.emptyWorkbook }
        return SpreadsheetWorkbook(sheets: sheets)
    }

    // MARK: - CSV / TSV Parsing & Encoding

    static func parseDelimited(_ text: String, delimiter: Character) -> [[String]] {
        var rows: [[String]] = []
        var currentRow: [String] = []
        var currentField = ""
        var inQuotes = false
        let chars = Array(text)
        var i = 0

        while i < chars.count {
            let c = chars[i]
            if inQuotes {
                if c == "\"" {
                    if i + 1 < chars.count && chars[i + 1] == "\"" {
                        currentField.append("\"")
                        i += 1
                    } else {
                        inQuotes = false
                    }
                } else {
                    currentField.append(c)
                }
            } else {
                if c == "\"" && currentField.isEmpty {
                    inQuotes = true
                } else if c == delimiter {
                    currentRow.append(currentField)
                    currentField = ""
                } else if c == "\r" {
                    if i + 1 < chars.count && chars[i + 1] == "\n" { i += 1 }
                    currentRow.append(currentField)
                    currentField = ""
                    if !(currentRow.count == 1 && currentRow[0].isEmpty) {
                        rows.append(currentRow)
                    }
                    currentRow = []
                } else if c == "\n" {
                    currentRow.append(currentField)
                    currentField = ""
                    if !(currentRow.count == 1 && currentRow[0].isEmpty) {
                        rows.append(currentRow)
                    }
                    currentRow = []
                } else {
                    currentField.append(c)
                }
            }
            i += 1
        }

        if !currentField.isEmpty || !currentRow.isEmpty {
            currentRow.append(currentField)
            if !(currentRow.count == 1 && currentRow[0].isEmpty) {
                rows.append(currentRow)
            }
        }
        return rows
    }

    static func encodeCSV(rows: [[String]]) -> String {
        rows.map { row in
            row.map { field in
                if field.contains(",") || field.contains("\"") || field.contains("\n") || field.contains("\r") {
                    return "\"\(field.replacingOccurrences(of: "\"", with: "\"\""))\""
                }
                return field
            }.joined(separator: ",")
        }.joined(separator: "\n")
    }

    // MARK: - Markdown / JSON / Transforms

    static func encodeMarkdown(rows: [[String]]) -> String {
        guard let first = rows.first, !first.isEmpty else { return "" }
        let colCount = rows.map(\.count).max() ?? first.count
        func pad(_ row: [String]) -> [String] {
            var copy = row.map { $0.replacingOccurrences(of: "|", with: "\\|").replacingOccurrences(of: "\n", with: " ") }
            while copy.count < colCount { copy.append("") }
            return copy
        }
        let header = "| " + pad(first).joined(separator: " | ") + " |"
        let sep = "| " + Array(repeating: "---", count: colCount).joined(separator: " | ") + " |"
        let body = rows.dropFirst().map { "| " + pad($0).joined(separator: " | ") + " |" }
        return ([header, sep] + body).joined(separator: "\n")
    }

    static func encodeJSON(rows: [[String]]) throws -> Data {
        guard !rows.isEmpty else { throw SpreadsheetError.emptyWorkbook }
        if rows.count == 1 {
            return try JSONSerialization.data(withJSONObject: rows, options: [.prettyPrinted, .sortedKeys])
        }
        let rawHeaders = rows[0]
        let colCount = max(rawHeaders.count, rows.dropFirst().map(\.count).max() ?? 0)
        var headers: [String] = []
        var seen: [String: Int] = [:]
        for idx in 0..<colCount {
            let base = (idx < rawHeaders.count ? rawHeaders[idx] : "").trimmingCharacters(in: .whitespacesAndNewlines)
            let name = base.isEmpty ? "column_\(idx + 1)" : base
            if let count = seen[name] {
                seen[name] = count + 1
                headers.append("\(name)_\(count + 1)")
            } else {
                seen[name] = 1
                headers.append(name)
            }
        }
        var objects: [[String: Any]] = []
        for row in rows.dropFirst() {
            var obj: [String: Any] = [:]
            for (idx, key) in headers.enumerated() {
                let raw = idx < row.count ? row[idx] : ""
                if let intVal = Int(raw), String(intVal) == raw {
                    obj[key] = intVal
                } else if let dblVal = Double(raw), raw.contains("."), !raw.hasSuffix(".") {
                    obj[key] = dblVal
                } else if raw.lowercased() == "true" {
                    obj[key] = true
                } else if raw.lowercased() == "false" {
                    obj[key] = false
                } else {
                    obj[key] = raw
                }
            }
            objects.append(obj)
        }
        return try JSONSerialization.data(withJSONObject: objects, options: [.prettyPrinted, .sortedKeys])
    }

    static func jsonToRows(data: Data) throws -> [[String]] {
        let obj = try JSONSerialization.jsonObject(with: data)
        if let arr = obj as? [[String: Any]] {
            var keys: [String] = []
            var keySet = Set<String>()
            for dict in arr {
                for key in dict.keys.sorted() where !keySet.contains(key) {
                    keySet.insert(key)
                    keys.append(key)
                }
            }
            var rows: [[String]] = [keys]
            for dict in arr {
                let row = keys.map { key -> String in
                    guard let value = dict[key], !(value is NSNull) else { return "" }
                    if let s = value as? String { return s }
                    if let b = value as? Bool { return b ? "true" : "false" }
                    if let n = value as? NSNumber { return n.stringValue }
                    if let nested = try? JSONSerialization.data(withJSONObject: value),
                       let s = String(data: nested, encoding: .utf8) {
                        return s
                    }
                    return String(describing: value)
                }
                rows.append(row)
            }
            return rows
        }
        if let arr = obj as? [[Any]] {
            return arr.map { row in row.map { $0 is NSNull ? "" : String(describing: $0) } }
        }
        if let dict = obj as? [String: Any] {
            var rows: [[String]] = [["Key", "Value"]]
            for key in dict.keys.sorted() {
                let val = dict[key]
                let str: String
                if let s = val as? String { str = s }
                else if let n = val as? NSNumber { str = n.stringValue }
                else if let v = val, JSONSerialization.isValidJSONObject(v),
                        let d = try? JSONSerialization.data(withJSONObject: v),
                        let s = String(data: d, encoding: .utf8) { str = s }
                else { str = val.map { String(describing: $0) } ?? "" }
                rows.append([key, str])
            }
            return rows
        }
        throw SpreadsheetError.invalidJSON
    }

    static func deduplicate(rows: [[String]]) -> (rows: [[String]], removed: Int) {
        var seen = Set<[String]>()
        var unique: [[String]] = []
        var removed = 0
        for row in rows {
            if seen.insert(row).inserted {
                unique.append(row)
            } else {
                removed += 1
            }
        }
        return (unique, removed)
    }

    static func transpose(rows: [[String]]) -> [[String]] {
        let maxCols = rows.map(\.count).max() ?? 0
        guard maxCols > 0 else { return [] }
        var result: [[String]] = []
        for c in 0..<maxCols {
            result.append(rows.map { c < $0.count ? $0[c] : "" })
        }
        return result
    }

    // MARK: - Native XLSX Writing (Minimal OOXML + /usr/bin/zip)

    static func writeXLSX(sheets: [SpreadsheetSheet], to destinationURL: URL) throws {
        let fm = FileManager.default
        let staging = fm.temporaryDirectory.appendingPathComponent("notchus-xlsx-\(UUID().uuidString)", isDirectory: true)
        defer { try? fm.removeItem(at: staging) }

        let relsDir = staging.appendingPathComponent("_rels", isDirectory: true)
        let xlDir = staging.appendingPathComponent("xl", isDirectory: true)
        let xlRelsDir = xlDir.appendingPathComponent("_rels", isDirectory: true)
        let worksheetsDir = xlDir.appendingPathComponent("worksheets", isDirectory: true)

        for dir in [relsDir, xlRelsDir, worksheetsDir] {
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        }

        let cleanSheets = sheets.isEmpty ? [SpreadsheetSheet(name: "Sheet1", rows: [])] : sheets

        let sheetOverrides = cleanSheets.enumerated().map { idx, _ in
            "<Override PartName=\"/xl/worksheets/sheet\(idx + 1).xml\" ContentType=\"application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml\"/>"
        }.joined(separator: "\n  ")

        let contentTypes = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
          <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
          <Default Extension="xml" ContentType="application/xml"/>
          <Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>
          \(sheetOverrides)
        </Types>
        """
        try contentTypes.write(to: staging.appendingPathComponent("[Content_Types].xml"), atomically: true, encoding: .utf8)

        let rootRels = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
          <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>
        </Relationships>
        """
        try rootRels.write(to: relsDir.appendingPathComponent(".rels"), atomically: true, encoding: .utf8)

        let sheetEntries = cleanSheets.enumerated().map { idx, sheet in
            let safeName = xmlEscape(String(sheet.name.prefix(31)).replacingOccurrences(of: "/", with: "-"))
            return "<sheet name=\"\(safeName.isEmpty ? "Sheet\(idx + 1)" : safeName)\" sheetId=\"\(idx + 1)\" r:id=\"rId\(idx + 1)\"/>"
        }.joined(separator: "\n    ")

        let workbookXML = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">
          <sheets>
            \(sheetEntries)
          </sheets>
        </workbook>
        """
        try workbookXML.write(to: xlDir.appendingPathComponent("workbook.xml"), atomically: true, encoding: .utf8)

        let wbRelEntries = cleanSheets.enumerated().map { idx, _ in
            "<Relationship Id=\"rId\(idx + 1)\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet\" Target=\"worksheets/sheet\(idx + 1).xml\"/>"
        }.joined(separator: "\n  ")

        let wbRels = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
          \(wbRelEntries)
        </Relationships>
        """
        try wbRels.write(to: xlRelsDir.appendingPathComponent("workbook.xml.rels"), atomically: true, encoding: .utf8)

        for (idx, sheet) in cleanSheets.enumerated() {
            var xml = """
            <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
            <worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">
              <sheetData>
            """
            for (rIdx, row) in sheet.rows.enumerated() {
                xml += "\n    <row r=\"\(rIdx + 1)\">"
                for (cIdx, val) in row.enumerated() {
                    let ref = "\(columnLetters(for: cIdx))\(rIdx + 1)"
                    if let num = Double(val), !val.isEmpty, !val.hasPrefix("0") || val == "0" || val.hasPrefix("0."), num.isFinite {
                        xml += "<c r=\"\(ref)\"><v>\(val)</v></c>"
                    } else {
                        xml += "<c r=\"\(ref)\" t=\"inlineStr\"><is><t>\(xmlEscape(val))</t></is></c>"
                    }
                }
                xml += "</row>"
            }
            xml += "\n  </sheetData>\n</worksheet>"
            try xml.write(to: worksheetsDir.appendingPathComponent("sheet\(idx + 1).xml"), atomically: true, encoding: .utf8)
        }

        if fm.fileExists(atPath: destinationURL.path) {
            try fm.removeItem(at: destinationURL)
        }

        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/zip")
        proc.currentDirectoryURL = staging
        proc.arguments = ["-q", "-r", destinationURL.path, "[Content_Types].xml", "_rels", "xl"]
        let errPipe = Pipe()
        proc.standardError = errPipe
        try proc.run()
        proc.waitUntilExit()
        guard proc.terminationStatus == 0 else {
            let msg = String(data: errPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? "zip failed"
            throw SpreadsheetError.invalidArchive(msg)
        }
    }

    // MARK: - Table → Styled Multi-Page PDF (CoreGraphics)

    static func renderTablePDF(sheet: SpreadsheetSheet, title: String, to destinationURL: URL) throws {
        guard !sheet.rows.isEmpty else { throw SpreadsheetError.emptyWorkbook }
        let pageSize = CGRect(x: 0, y: 0, width: 792, height: 612) // Landscape US Letter
        var mediaBox = pageSize
        guard let ctx = CGContext(destinationURL as CFURL, mediaBox: &mediaBox, nil) else {
            throw SpreadsheetError.invalidArchive("Failed to initialize PDF context")
        }

        let margin: CGFloat = 34
        let contentW = pageSize.width - margin * 2
        let cols = max(1, min(sheet.columnCount, 12))
        let colW = contentW / CGFloat(cols)
        let rowH: CGFloat = 20
        let headerY = pageSize.height - margin - 26

        let titleAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 13, weight: .bold),
            .foregroundColor: NSColor(calibratedWhite: 0.12, alpha: 1)
        ]
        let metaAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 9, weight: .medium),
            .foregroundColor: NSColor(calibratedWhite: 0.42, alpha: 1)
        ]
        let headAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 8.5, weight: .semibold),
            .foregroundColor: NSColor.white
        ]
        let cellAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 8.2, weight: .regular),
            .foregroundColor: NSColor(calibratedWhite: 0.15, alpha: 1)
        ]

        let headerRow = sheet.rows[0]
        let bodyRows = Array(sheet.rows.dropFirst().prefix(1500))
        let rowsPerPage = max(1, Int((headerY - margin - rowH - 8) / rowH))
        let totalPages = max(1, Int(ceil(Double(max(1, bodyRows.count)) / Double(rowsPerPage))))

        for pageIndex in 0..<totalPages {
            ctx.beginPDFPage(nil)
            let nsCtx = NSGraphicsContext(cgContext: ctx, flipped: false)
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = nsCtx

            // Title & metadata
            NSString(string: title).draw(at: NSPoint(x: margin, y: pageSize.height - margin - 14), withAttributes: titleAttrs)
            let meta = "\(sheet.name) · \(sheet.rowCount) rows × \(sheet.columnCount) cols · Page \(pageIndex + 1)/\(totalPages)"
            NSString(string: meta).draw(at: NSPoint(x: margin, y: pageSize.height - margin - 26), withAttributes: metaAttrs)

            // Header bar
            let headerRect = CGRect(x: margin, y: headerY - rowH, width: contentW, height: rowH)
            ctx.setFillColor(NSColor(calibratedRed: 0.11, green: 0.14, blue: 0.16, alpha: 1).cgColor)
            ctx.fill(headerRect)

            for c in 0..<cols {
                let text = c < headerRow.count ? headerRow[c] : ""
                let rect = CGRect(x: margin + CGFloat(c) * colW + 5, y: headerY - rowH + 4, width: colW - 10, height: rowH - 6)
                NSString(string: text).draw(with: rect, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine], attributes: headAttrs)
            }

            let start = pageIndex * rowsPerPage
            let end = min(bodyRows.count, start + rowsPerPage)
            var currentY = headerY - rowH * 2

            for r in start..<end {
                let row = bodyRows[r]
                if (r - start).isMultiple(of: 2) {
                    ctx.setFillColor(NSColor(calibratedWhite: 0.96, alpha: 1).cgColor)
                    ctx.fill(CGRect(x: margin, y: currentY, width: contentW, height: rowH))
                }
                ctx.setStrokeColor(NSColor(calibratedWhite: 0.87, alpha: 1).cgColor)
                ctx.setLineWidth(0.5)
                ctx.move(to: CGPoint(x: margin, y: currentY))
                ctx.addLine(to: CGPoint(x: margin + contentW, y: currentY))
                ctx.strokePath()

                for c in 0..<cols {
                    let text = c < row.count ? row[c] : ""
                    let rect = CGRect(x: margin + CGFloat(c) * colW + 5, y: currentY + 4, width: colW - 10, height: rowH - 6)
                    NSString(string: text).draw(with: rect, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine], attributes: cellAttrs)
                }
                currentY -= rowH
            }

            NSGraphicsContext.restoreGraphicsState()
            ctx.endPDFPage()
        }
        ctx.closePDF()
    }

    // MARK: - JSON → TypeScript Generator

    static func generateTypeScript(from data: Data, rootName: String) throws -> String {
        let obj = try JSONSerialization.jsonObject(with: data)
        var interfaces: [(name: String, body: String)] = []
        var usedNames = Set<String>()

        func cleanTypeName(_ raw: String) -> String {
            let parts = raw.components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }
            let joined = parts.map { $0.prefix(1).uppercased() + $0.dropFirst() }.joined()
            var candidate = joined.isEmpty ? "Item" : joined
            if candidate.first?.isNumber == true { candidate = "T" + candidate }
            var unique = candidate
            var n = 2
            while usedNames.contains(unique) {
                unique = "\(candidate)\(n)"
                n += 1
            }
            usedNames.insert(unique)
            return unique
        }

        func inferType(_ value: Any, hint: String) -> String {
            if value is NSNull { return "null" }
            if let num = value as? NSNumber {
                if CFGetTypeID(num) == CFBooleanGetTypeID() { return "boolean" }
                return "number"
            }
            if value is String { return "string" }
            if let arr = value as? [Any] {
                guard !arr.isEmpty else { return "unknown[]" }
                if let dicts = arr as? [[String: Any]] {
                    var merged: [String: Any] = [:]
                    for d in dicts {
                        for (k, v) in d where merged[k] == nil || merged[k] is NSNull {
                            merged[k] = v
                        }
                    }
                    let name = cleanTypeName(hint.hasSuffix("s") ? String(hint.dropLast()) : hint)
                    emitInterface(name: name, dict: merged, allDicts: dicts)
                    return "\(name)[]"
                }
                let elemTypes = Array(Set(arr.map { inferType($0, hint: hint) })).sorted()
                return elemTypes.count == 1 ? "\(elemTypes[0])[]" : "(\(elemTypes.joined(separator: " | ")))[]"
            }
            if let dict = value as? [String: Any] {
                let name = cleanTypeName(hint)
                emitInterface(name: name, dict: dict, allDicts: [dict])
                return name
            }
            return "unknown"
        }

        func emitInterface(name: String, dict: [String: Any], allDicts: [[String: Any]]) {
            var lines: [String] = ["export interface \(name) {"]
            for key in dict.keys.sorted() {
                let isOptional = allDicts.contains { $0[key] == nil || $0[key] is NSNull }
                let typeStr = inferType(dict[key] ?? NSNull(), hint: key)
                let validIdent = key.range(of: "^[A-Za-z_$][A-Za-z0-9_$]*$", options: .regularExpression) != nil
                let propName = validIdent ? key : "\"\(key)\""
                lines.append("  \(propName)\(isOptional ? "?" : ""): \(typeStr);")
            }
            lines.append("}")
            interfaces.append((name, lines.joined(separator: "\n")))
        }

        let cleanRoot = cleanTypeName(rootName)
        if let dict = obj as? [String: Any] {
            emitInterface(name: cleanRoot, dict: dict, allDicts: [dict])
        } else if let dicts = obj as? [[String: Any]] {
            var merged: [String: Any] = [:]
            for d in dicts {
                for (k, v) in d where merged[k] == nil || merged[k] is NSNull { merged[k] = v }
            }
            emitInterface(name: cleanRoot, dict: merged, allDicts: dicts)
            interfaces.append(("RootAlias", "export type \(cleanRoot)List = \(cleanRoot)[];"))
        } else {
            let inferred = inferType(obj, hint: cleanRoot)
            interfaces.append((cleanRoot, "export type \(cleanRoot) = \(inferred);"))
        }

        return interfaces.map(\.body).joined(separator: "\n\n") + "\n"
    }

    // MARK: - Helpers

    static func columnLetters(for zeroBasedIndex: Int) -> String {
        var n = zeroBasedIndex + 1
        var out = ""
        while n > 0 {
            let rem = (n - 1) % 26
            out = String(UnicodeScalar(65 + rem)!) + out
            n = (n - 1) / 26
        }
        return out
    }

    static func columnIndex(from cellRef: String) -> Int? {
        let letters = cellRef.prefix { $0.isLetter }.uppercased()
        guard !letters.isEmpty else { return nil }
        var idx = 0
        for scalar in letters.unicodeScalars {
            let v = Int(scalar.value) - 64
            guard (1...26).contains(v) else { return nil }
            idx = idx * 26 + v
        }
        return idx - 1
    }

    private static func xmlEscape(_ text: String) -> String {
        text
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&apos;")
    }

    private static func listZipEntries(at url: URL) throws -> [String] {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
        proc.arguments = ["-Z1", url.path]
        let out = Pipe()
        proc.standardOutput = out
        proc.standardError = FileHandle.nullDevice
        try proc.run()
        let data = out.fileHandleForReading.readDataToEndOfFile()
        proc.waitUntilExit()
        guard proc.terminationStatus == 0 else {
            throw SpreadsheetError.invalidArchive("Not a valid .xlsx archive")
        }
        return String(decoding: data, as: UTF8.self)
            .split(whereSeparator: \.isNewline)
            .map(String.init)
    }

    private static func extractZipEntry(at url: URL, entry: String) throws -> Data {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
        proc.arguments = ["-p", url.path, entry]
        let out = Pipe()
        proc.standardOutput = out
        proc.standardError = FileHandle.nullDevice
        try proc.run()
        let data = out.fileHandleForReading.readDataToEndOfFile()
        proc.waitUntilExit()
        return data
    }
}

// MARK: - Lightweight OOXML Parsers

private final class SharedStringsXMLParser: NSObject, XMLParserDelegate {
    private var strings: [String] = []
    private var inSI = false
    private var inT = false
    private var buffer = ""

    static func parse(data: Data) -> [String] {
        let delegate = SharedStringsXMLParser()
        let parser = XMLParser(data: data)
        parser.delegate = delegate
        parser.parse()
        return delegate.strings
    }

    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName qName: String?, attributes: [String: String]) {
        if name == "si" {
            inSI = true
            buffer = ""
        } else if inSI && name == "t" {
            inT = true
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if inSI && inT { buffer.append(string) }
    }

    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName qName: String?) {
        if name == "t" {
            inT = false
        } else if name == "si" {
            strings.append(buffer)
            inSI = false
        }
    }
}

private final class WorkbookXMLParser: NSObject, XMLParserDelegate {
    private var items: [(name: String, relId: String)] = []

    static func parse(data: Data) -> [(name: String, relId: String)] {
        let delegate = WorkbookXMLParser()
        let parser = XMLParser(data: data)
        parser.delegate = delegate
        parser.parse()
        return delegate.items
    }

    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName qName: String?, attributes: [String: String]) {
        if name == "sheet", let sheetName = attributes["name"] {
            let rel = attributes["r:id"] ?? attributes["id"] ?? ""
            items.append((sheetName, rel))
        }
    }
}

private final class WorkbookRelsXMLParser: NSObject, XMLParserDelegate {
    private var rels: [String: String] = [:]

    static func parse(data: Data) -> [String: String] {
        let delegate = WorkbookRelsXMLParser()
        let parser = XMLParser(data: data)
        parser.delegate = delegate
        parser.parse()
        return delegate.rels
    }

    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName qName: String?, attributes: [String: String]) {
        if name == "Relationship", let id = attributes["Id"], let target = attributes["Target"] {
            rels[id] = target
        }
    }
}

private final class WorksheetXMLParser: NSObject, XMLParserDelegate {
    private let sharedStrings: [String]
    private var rows: [[String]] = []
    private var currentRow: [String] = []
    private var currentCellType: String = ""
    private var currentColIndex: Int?
    private var capturingValue = false
    private var buffer = ""

    init(sharedStrings: [String]) {
        self.sharedStrings = sharedStrings
    }

    static func parse(data: Data, sharedStrings: [String]) -> [[String]] {
        let delegate = WorksheetXMLParser(sharedStrings: sharedStrings)
        let parser = XMLParser(data: data)
        parser.delegate = delegate
        parser.parse()
        return delegate.rows
    }

    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName qName: String?, attributes: [String: String]) {
        switch name {
        case "row":
            currentRow = []
        case "c":
            currentCellType = attributes["t"] ?? ""
            currentColIndex = attributes["r"].flatMap(SpreadsheetCodec.columnIndex(from:))
            buffer = ""
        case "v", "t":
            capturingValue = true
        default:
            break
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if capturingValue { buffer.append(string) }
    }

    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName qName: String?) {
        switch name {
        case "v", "t":
            capturingValue = false
        case "c":
            let value: String
            switch currentCellType {
            case "s":
                if let idx = Int(buffer), idx >= 0, idx < sharedStrings.count {
                    value = sharedStrings[idx]
                } else {
                    value = buffer
                }
            case "b":
                value = buffer == "1" ? "TRUE" : "FALSE"
            default:
                value = buffer
            }
            if let col = currentColIndex {
                while currentRow.count < col { currentRow.append("") }
                if col == currentRow.count {
                    currentRow.append(value)
                } else {
                    currentRow[col] = value
                }
            } else {
                currentRow.append(value)
            }
        case "row":
            if currentRow.contains(where: { !$0.isEmpty }) {
                rows.append(currentRow)
            }
        default:
            break
        }
    }
}
