import Foundation

struct DocumentItem: Identifiable, Codable, Hashable {
    var id: UUID
    var title: String
    var fileName: String
    var kind: DocumentKind
    var createdAt: Date
    var updatedAt: Date
    var lastOpenedAt: Date?
    var isEditableCopy: Bool

    var fileURL: URL {
        DocumentPaths.documentsDirectory.appendingPathComponent(fileName)
    }

    var displayDate: String {
        updatedAt.formatted(date: .abbreviated, time: .shortened)
    }
}

struct EditableDocument: Identifiable {
    let id: UUID
    let original: DocumentItem
    var title: String
    var kind: DocumentKind
    var wordText: String
    var attributedWordText: NSAttributedString?
    var spreadsheetRows: [[String]]
    var slides: [SlideDraft]
}

struct SlideDraft: Identifiable, Codable, Hashable {
    var id = UUID()
    var title: String
    var body: String
}
