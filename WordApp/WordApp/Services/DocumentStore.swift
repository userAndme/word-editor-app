import Foundation
import PDFKit
import SwiftUI
import UIKit

enum DocumentPaths {
    static let documentsDirectory: URL = {
        let base = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let url = base.appendingPathComponent("LocalDocuments", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }()
}

@MainActor
final class DocumentStore: ObservableObject {
    @Published private(set) var documents: [DocumentItem] = []
    @Published var selectedFilter: DocumentKind?

    static let documentsDirectory = DocumentPaths.documentsDirectory

    private var metadataURL: URL {
        Self.documentsDirectory.appendingPathComponent("metadata.json")
    }

    var filteredDocuments: [DocumentItem] {
        let sorted = documents.sorted { $0.updatedAt > $1.updatedAt }
        guard let selectedFilter else { return sorted }
        return sorted.filter { $0.kind == selectedFilter }
    }

    var recentDocuments: [DocumentItem] {
        documents.sorted {
            ($0.lastOpenedAt ?? $0.updatedAt) > ($1.lastOpenedAt ?? $1.updatedAt)
        }
        .prefix(5)
        .map { $0 }
    }

    func load() {
        if ProcessInfo.processInfo.arguments.contains("-reset_documents") {
            resetDocuments()
        }

        do {
            let data = try Data(contentsOf: metadataURL)
            documents = try JSONDecoder().decode([DocumentItem].self, from: data)
        } catch {
            documents = []
        }

        if ProcessInfo.processInfo.arguments.contains("-seed_sample_documents"), documents.isEmpty {
            seedSampleDocuments()
        }
    }

    func importDocument(url: URL) throws {
        let hasAccess = url.startAccessingSecurityScopedResource()
        defer {
            if hasAccess { url.stopAccessingSecurityScopedResource() }
        }

        let kind = DocumentKind.infer(from: url)
        let sanitized = sanitizedFileName(url.lastPathComponent)
        let fileName = uniqueFileName(baseName: sanitized)
        let destination = Self.documentsDirectory.appendingPathComponent(fileName)
        if FileManager.default.fileExists(atPath: destination.path) {
            try FileManager.default.removeItem(at: destination)
        }
        try FileManager.default.copyItem(at: url, to: destination)

        let title = url.deletingPathExtension().lastPathComponent
        let item = DocumentItem(
            id: UUID(),
            title: title,
            fileName: fileName,
            kind: kind,
            createdAt: Date(),
            updatedAt: Date(),
            lastOpenedAt: nil,
            isEditableCopy: false
        )
        documents.insert(item, at: 0)
        saveMetadata()
        AnalyticsService.action("document_import", page: "home", parameters: ["document_type": kind.rawValue])
    }

    func createScannedPDF(images: [UIImage]) throws -> DocumentItem {
        let fileName = uniqueFileName(baseName: "Scan-\(Self.dateStamp()).pdf")
        let url = Self.documentsDirectory.appendingPathComponent(fileName)
        let pageBounds = CGRect(x: 0, y: 0, width: 612, height: 792)
        let renderer = UIGraphicsPDFRenderer(bounds: pageBounds)

        try renderer.writePDF(to: url) { context in
            for image in images {
                context.beginPage()
                let fit = image.aspectFit(in: pageBounds.insetBy(dx: 24, dy: 24))
                image.draw(in: fit)
            }
        }

        let item = DocumentItem(
            id: UUID(),
            title: "Scan \(Date().formatted(date: .numeric, time: .shortened))",
            fileName: fileName,
            kind: .pdf,
            createdAt: Date(),
            updatedAt: Date(),
            lastOpenedAt: Date(),
            isEditableCopy: true
        )
        documents.insert(item, at: 0)
        saveMetadata()
        AnalyticsService.action("scan_pdf_created", page: "scanner", parameters: ["page_count": images.count])
        return item
    }

    func markOpened(_ document: DocumentItem) {
        guard let index = documents.firstIndex(where: { $0.id == document.id }) else { return }
        documents[index].lastOpenedAt = Date()
        saveMetadata()
    }

    func rename(_ document: DocumentItem, title: String) {
        guard let index = documents.firstIndex(where: { $0.id == document.id }) else { return }
        documents[index].title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        documents[index].updatedAt = Date()
        saveMetadata()
    }

    func delete(_ document: DocumentItem) {
        documents.removeAll { $0.id == document.id }
        try? FileManager.default.removeItem(at: document.fileURL)
        saveMetadata()
        AnalyticsService.action("document_delete", page: "document_detail", parameters: ["document_type": document.kind.rawValue])
    }

    func createEditableCopy(document: DocumentItem) throws -> EditableDocument {
        let title = document.title + (document.isEditableCopy ? "" : " Copy")
        switch document.kind {
        case .word:
            let richText = attributedTextForWordDocument(url: document.fileURL)
            let plainText = richText?.string ?? (try? String(contentsOf: document.fileURL, encoding: .utf8))
            return EditableDocument(
                id: UUID(),
                original: document,
                title: title,
                kind: .word,
                wordText: plainText ?? "Start writing your document here.",
                attributedWordText: richText,
                spreadsheetRows: [],
                slides: []
            )
        case .excel:
            return EditableDocument(
                id: UUID(),
                original: document,
                title: title,
                kind: .excel,
                wordText: "",
                attributedWordText: nil,
                spreadsheetRows: [["Title", "Status", "Owner"], ["Q1 Plan", "Draft", "Team"]],
                slides: []
            )
        case .powerpoint:
            return EditableDocument(
                id: UUID(),
                original: document,
                title: title,
                kind: .powerpoint,
                wordText: "",
                attributedWordText: nil,
                spreadsheetRows: [],
                slides: [SlideDraft(title: "Executive Summary", body: "Add your key points.")]
            )
        default:
            throw DocumentError.unsupportedEditor
        }
    }

    func saveEditedDocument(_ draft: EditableDocument) throws -> DocumentItem {
        let baseName = sanitizedFileName(draft.title.isEmpty ? "Untitled" : draft.title)
        let fileName = uniqueFileName(baseName: "\(baseName).\(draft.kind.editableExtension)")
        let url = Self.documentsDirectory.appendingPathComponent(fileName)
        let data = try dataForDraft(draft)
        try data.write(to: url, options: .atomic)

        let item = DocumentItem(
            id: UUID(),
            title: draft.title,
            fileName: fileName,
            kind: draft.kind,
            createdAt: Date(),
            updatedAt: Date(),
            lastOpenedAt: Date(),
            isEditableCopy: true
        )
        documents.insert(item, at: 0)
        saveMetadata()
        AnalyticsService.action("document_edit_save", page: "editor", parameters: ["document_type": draft.kind.rawValue])
        return item
    }

    private func dataForDraft(_ draft: EditableDocument) throws -> Data {
        switch draft.kind {
        case .word:
            return try wordDocumentData(for: draft)
        case .excel:
            let csv = draft.spreadsheetRows.map { row in
                row.map { "\"\($0.replacingOccurrences(of: "\"", with: "\"\""))\"" }.joined(separator: ",")
            }.joined(separator: "\n")
            return csv.data(using: .utf8) ?? Data()
        case .powerpoint:
            let body = draft.slides.map { "# \($0.title)\n\($0.body)" }.joined(separator: "\n\n---\n\n")
            return body.data(using: .utf8) ?? Data()
        default:
            return Data()
        }
    }

    private func wordDocumentData(for draft: EditableDocument) throws -> Data {
        let attributedText = draft.attributedWordText ?? NSAttributedString(
            string: draft.wordText,
            attributes: [
                .font: UIFont.systemFont(ofSize: 17),
                .foregroundColor: UIColor.label
            ]
        )
        return makeDocxData(from: attributedText)
    }

    private func attributedTextForWordDocument(url: URL) -> NSAttributedString? {
        guard url.pathExtension.lowercased() == "rtf" else {
            return nil
        }
        return try? NSAttributedString(
            url: url,
            options: [.documentType: NSAttributedString.DocumentType.rtf],
            documentAttributes: nil
        )
    }

    private func makeDocxData(from attributedText: NSAttributedString) -> Data {
        let documentXML = wordDocumentXML(from: attributedText)
        let entries: [(String, Data)] = [
            ("[Content_Types].xml", Data(contentTypesXML.utf8)),
            ("_rels/.rels", Data(packageRelationshipsXML.utf8)),
            ("word/_rels/document.xml.rels", Data(documentRelationshipsXML.utf8)),
            ("word/document.xml", Data(documentXML.utf8))
        ]
        return zipData(entries: entries)
    }

    private func wordDocumentXML(from attributedText: NSAttributedString) -> String {
        var paragraphs: [String] = []
        let fullString = attributedText.string as NSString
        fullString.enumerateSubstrings(
            in: NSRange(location: 0, length: fullString.length),
            options: [.byParagraphs, .substringNotRequired]
        ) { _, range, _, _ in
            paragraphs.append(self.paragraphXML(for: attributedText, range: range))
        }

        if paragraphs.isEmpty {
            paragraphs = [paragraphXML(for: NSAttributedString(string: ""), range: NSRange(location: 0, length: 0))]
        }

        return """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">
          <w:body>
        \(paragraphs.joined(separator: "\n"))
            <w:sectPr><w:pgSz w:w="12240" w:h="15840"/><w:pgMar w:top="1440" w:right="1440" w:bottom="1440" w:left="1440"/></w:sectPr>
          </w:body>
        </w:document>
        """
    }

    private func paragraphXML(for attributedText: NSAttributedString, range: NSRange) -> String {
        var paragraphProperties = ""
        if range.length > 0,
           let style = attributedText.attribute(.paragraphStyle, at: range.location, effectiveRange: nil) as? NSParagraphStyle,
           let alignment = wordAlignment(for: style.alignment) {
            paragraphProperties = "<w:pPr><w:jc w:val=\"\(alignment)\"/></w:pPr>"
        }

        var runs: [String] = []
        if range.length == 0 {
            runs.append("<w:r><w:t></w:t></w:r>")
        } else {
            attributedText.enumerateAttributes(in: range) { attributes, runRange, _ in
                let runText = attributedText.attributedSubstring(from: runRange).string
                guard !runText.isEmpty else { return }
                runs.append(runXML(text: runText, attributes: attributes))
            }
        }

        return "    <w:p>\(paragraphProperties)\(runs.joined())</w:p>"
    }

    private func runXML(text: String, attributes: [NSAttributedString.Key: Any]) -> String {
        var properties: [String] = []

        if let font = attributes[.font] as? UIFont {
            let traits = font.fontDescriptor.symbolicTraits
            if traits.contains(.traitBold) {
                properties.append("<w:b/>")
            }
            if traits.contains(.traitItalic) {
                properties.append("<w:i/>")
            }
            properties.append("<w:sz w:val=\"\(Int(font.pointSize * 2))\"/>")
            let fontName = xmlEscaped(font.familyName)
            properties.append("<w:rFonts w:ascii=\"\(fontName)\" w:hAnsi=\"\(fontName)\"/>")
        }

        if attributes[.underlineStyle] != nil {
            properties.append("<w:u w:val=\"single\"/>")
        }
        if attributes[.strikethroughStyle] != nil {
            properties.append("<w:strike/>")
        }
        if let color = attributes[.foregroundColor] as? UIColor,
           let hex = hexColor(color),
           hex != "000000" {
            properties.append("<w:color w:val=\"\(hex)\"/>")
        }
        if let color = attributes[.backgroundColor] as? UIColor,
           let hex = hexColor(color) {
            properties.append("<w:shd w:val=\"clear\" w:color=\"auto\" w:fill=\"\(hex)\"/>")
        }

        let propertyXML = properties.isEmpty ? "" : "<w:rPr>\(properties.joined())</w:rPr>"
        return "<w:r>\(propertyXML)<w:t xml:space=\"preserve\">\(xmlEscaped(text))</w:t></w:r>"
    }

    private func wordAlignment(for alignment: NSTextAlignment) -> String? {
        switch alignment {
        case .left, .natural:
            return nil
        case .center:
            return "center"
        case .right:
            return "right"
        case .justified:
            return "both"
        @unknown default:
            return nil
        }
    }

    private func hexColor(_ color: UIColor) -> String? {
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        guard color.getRed(&red, green: &green, blue: &blue, alpha: &alpha), alpha > 0.01 else {
            return nil
        }
        return String(format: "%02X%02X%02X", Int(red * 255), Int(green * 255), Int(blue * 255))
    }

    private func xmlEscaped(_ value: String) -> String {
        value
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&apos;")
    }

    private var contentTypesXML: String {
        """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
          <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
          <Default Extension="xml" ContentType="application/xml"/>
          <Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>
        </Types>
        """
    }

    private var packageRelationshipsXML: String {
        """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
          <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>
        </Relationships>
        """
    }

    private var documentRelationshipsXML: String {
        """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"/>
        """
    }

    private func zipData(entries: [(String, Data)]) -> Data {
        var output = Data()
        var centralDirectory = Data()

        for entry in entries {
            let nameData = Data(entry.0.utf8)
            let localHeaderOffset = UInt32(output.count)
            let checksum = crc32(entry.1)
            let size = UInt32(entry.1.count)

            output.appendUInt32(0x04034b50)
            output.appendUInt16(20)
            output.appendUInt16(0)
            output.appendUInt16(0)
            output.appendUInt16(0)
            output.appendUInt16(0)
            output.appendUInt32(checksum)
            output.appendUInt32(size)
            output.appendUInt32(size)
            output.appendUInt16(UInt16(nameData.count))
            output.appendUInt16(0)
            output.append(nameData)
            output.append(entry.1)

            centralDirectory.appendUInt32(0x02014b50)
            centralDirectory.appendUInt16(20)
            centralDirectory.appendUInt16(20)
            centralDirectory.appendUInt16(0)
            centralDirectory.appendUInt16(0)
            centralDirectory.appendUInt16(0)
            centralDirectory.appendUInt16(0)
            centralDirectory.appendUInt32(checksum)
            centralDirectory.appendUInt32(size)
            centralDirectory.appendUInt32(size)
            centralDirectory.appendUInt16(UInt16(nameData.count))
            centralDirectory.appendUInt16(0)
            centralDirectory.appendUInt16(0)
            centralDirectory.appendUInt16(0)
            centralDirectory.appendUInt16(0)
            centralDirectory.appendUInt32(0)
            centralDirectory.appendUInt32(localHeaderOffset)
            centralDirectory.append(nameData)
        }

        let centralDirectoryOffset = UInt32(output.count)
        output.append(centralDirectory)
        output.appendUInt32(0x06054b50)
        output.appendUInt16(0)
        output.appendUInt16(0)
        output.appendUInt16(UInt16(entries.count))
        output.appendUInt16(UInt16(entries.count))
        output.appendUInt32(UInt32(centralDirectory.count))
        output.appendUInt32(centralDirectoryOffset)
        output.appendUInt16(0)
        return output
    }

    private func crc32(_ data: Data) -> UInt32 {
        var crc: UInt32 = 0xffffffff
        for byte in data {
            var value = (crc ^ UInt32(byte)) & 0xff
            for _ in 0..<8 {
                value = (value & 1) == 1 ? (0xedb88320 ^ (value >> 1)) : (value >> 1)
            }
            crc = (crc >> 8) ^ value
        }
        return crc ^ 0xffffffff
    }

    private func saveMetadata() {
        do {
            let data = try JSONEncoder().encode(documents)
            try data.write(to: metadataURL, options: .atomic)
        } catch {
            AnalyticsService.log("document_metadata_save_error", parameters: ["reason": error.localizedDescription])
        }
    }

    private func resetDocuments() {
        let fileManager = FileManager.default
        guard let contents = try? fileManager.contentsOfDirectory(at: Self.documentsDirectory, includingPropertiesForKeys: nil) else {
            return
        }
        for url in contents {
            try? fileManager.removeItem(at: url)
        }
        documents = []
    }

    private func seedSampleDocuments() {
        do {
            let now = Date()
            let samples: [(String, DocumentKind, Data)] = [
                ("Business Brief.docx", .word, Data("Quarterly business brief\n\nRevenue is tracking above plan. Add notes here.".utf8)),
                ("Sales Tracker.xlsx", .excel, Data("Region,Pipeline,Owner\nNorth,$120K,Ava\nWest,$98K,Noah".utf8)),
                ("Board Update.pptx", .powerpoint, Data("# Board Update\nOperating highlights and key risks.\n\n---\n\n# Next Steps\nConfirm launch readiness.".utf8))
            ]

            var seeded: [DocumentItem] = []
            for sample in samples {
                let fileName = uniqueFileName(baseName: sample.0)
                try sample.2.write(to: Self.documentsDirectory.appendingPathComponent(fileName), options: .atomic)
                seeded.append(DocumentItem(
                    id: UUID(),
                    title: (sample.0 as NSString).deletingPathExtension,
                    fileName: fileName,
                    kind: sample.1,
                    createdAt: now,
                    updatedAt: now,
                    lastOpenedAt: nil,
                    isEditableCopy: false
                ))
            }

            let pdfName = uniqueFileName(baseName: "Scanned Contract.pdf")
            let pdfURL = Self.documentsDirectory.appendingPathComponent(pdfName)
            let renderer = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 612, height: 792))
            try renderer.writePDF(to: pdfURL) { context in
                context.beginPage()
                let title = "Scanned Contract"
                let body = "Sample PDF generated for functional testing.\n\nShare, print and preview actions should be available."
                title.draw(at: CGPoint(x: 72, y: 96), withAttributes: [
                    .font: UIFont.boldSystemFont(ofSize: 28),
                    .foregroundColor: UIColor.black
                ])
                body.draw(in: CGRect(x: 72, y: 150, width: 468, height: 220), withAttributes: [
                    .font: UIFont.systemFont(ofSize: 18),
                    .foregroundColor: UIColor.darkGray
                ])
            }
            seeded.append(DocumentItem(
                id: UUID(),
                title: "Scanned Contract",
                fileName: pdfName,
                kind: .pdf,
                createdAt: now,
                updatedAt: now,
                lastOpenedAt: nil,
                isEditableCopy: true
            ))

            documents = seeded
            saveMetadata()
        } catch {
            AnalyticsService.log("sample_seed_error", parameters: ["reason": error.localizedDescription])
        }
    }

    private func sanitizedFileName(_ value: String) -> String {
        let invalid = CharacterSet(charactersIn: "/\\?%*|\"<>:")
        return value.components(separatedBy: invalid).joined(separator: "-")
    }

    private func uniqueFileName(baseName: String) -> String {
        let name = (baseName as NSString).deletingPathExtension
        let ext = (baseName as NSString).pathExtension
        var candidate = baseName
        var index = 1
        while FileManager.default.fileExists(atPath: Self.documentsDirectory.appendingPathComponent(candidate).path) {
            candidate = ext.isEmpty ? "\(name)-\(index)" : "\(name)-\(index).\(ext)"
            index += 1
        }
        return candidate
    }

    private static func dateStamp() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        return formatter.string(from: Date())
    }

    enum DocumentError: LocalizedError {
        case unsupportedEditor

        var errorDescription: String? {
            "This file type does not support light editing."
        }
    }
}

private extension UIImage {
    func aspectFit(in rect: CGRect) -> CGRect {
        let scale = min(rect.width / size.width, rect.height / size.height)
        let width = size.width * scale
        let height = size.height * scale
        return CGRect(
            x: rect.midX - width / 2,
            y: rect.midY - height / 2,
            width: width,
            height: height
        )
    }
}

private extension Data {
    mutating func appendUInt16(_ value: UInt16) {
        append(UInt8(value & 0xff))
        append(UInt8((value >> 8) & 0xff))
    }

    mutating func appendUInt32(_ value: UInt32) {
        append(UInt8(value & 0xff))
        append(UInt8((value >> 8) & 0xff))
        append(UInt8((value >> 16) & 0xff))
        append(UInt8((value >> 24) & 0xff))
    }
}
