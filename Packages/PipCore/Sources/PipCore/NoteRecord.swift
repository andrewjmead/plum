import Foundation

/// One of the 7 fixed note slots in Pip, designed for deterministic 1-to-1 CloudKit sync
/// between macOS and future iOS clients.
public struct NoteRecord: Identifiable, Codable, Equatable, Sendable {
    public let id: String
    public let index: Int
    public var document: RichTextDocument
    public var updatedAt: Date
    public var modifiedByDeviceID: String
    public var version: Int

    public init(
        index: Int,
        document: RichTextDocument = .empty,
        updatedAt: Date = .distantPast,
        modifiedByDeviceID: String = "",
        version: Int = 0
    ) {
        self.id = Self.recordID(for: index)
        self.index = index
        self.document = document
        self.updatedAt = updatedAt
        self.modifiedByDeviceID = modifiedByDeviceID
        self.version = version
    }

    public static func recordID(for index: Int) -> String {
        "pip-note-\(index)"
    }

    public static func index(fromRecordID recordID: String) -> Int? {
        guard recordID.hasPrefix("pip-note-") else { return nil }
        let suffix = recordID.dropFirst("pip-note-".count)
        guard let idx = Int(suffix), (0..<NotePalette.slotCount).contains(idx) else { return nil }
        return idx
    }

    public static func defaultCollection() -> [NoteRecord] {
        (0..<NotePalette.slotCount).map { NoteRecord(index: $0) }
    }

    public var isEmpty: Bool {
        document.isEmpty
    }

    public var palette: NotePalette {
        NotePalette.palette(for: index)
    }
}

public struct NoteCollectionSnapshot: Codable, Equatable, Sendable {
    public static let currentSchemaVersion = 1

    public let schemaVersion: Int
    public let notes: [NoteRecord]
    public let exportedAt: Date

    public init(
        schemaVersion: Int = Self.currentSchemaVersion,
        notes: [NoteRecord],
        exportedAt: Date = Date()
    ) {
        self.schemaVersion = schemaVersion
        self.notes = notes
        self.exportedAt = exportedAt
    }
}
