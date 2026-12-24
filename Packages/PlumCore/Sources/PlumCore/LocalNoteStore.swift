import Foundation

/// Atomic, background-safe local JSON storage for the 7 fixed notes and CloudKit sync state.
public actor LocalNoteStore {
    public let baseDirectory: URL
    private let notesURL: URL
    private let backupURL: URL
    private let syncStateURL: URL
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    public init(baseDirectory: URL? = nil) {
        let dir: URL
        if let baseDirectory {
            dir = baseDirectory
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
            dir = appSupport.appendingPathComponent("Plum", isDirectory: true)
            Self.adoptNotes(from: appSupport.appendingPathComponent("Pip", isDirectory: true), into: dir)
        }
        self.baseDirectory = dir
        self.notesURL = dir.appendingPathComponent("notes.json", isDirectory: false)
        self.backupURL = dir.appendingPathComponent("notes.backup.json", isDirectory: false)
        self.syncStateURL = dir.appendingPathComponent("cloudkit-sync-state.plist", isDirectory: false)

        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        enc.outputFormatting = [.sortedKeys]
        self.encoder = enc

        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        self.decoder = dec
    }

    /// Plum was first named Pip and kept its notes in a "Pip" folder. The first time Plum runs,
    /// this copies those notes and their backup into Plum's folder. The Pip folder is left as it
    /// is, and nothing is copied once Plum has notes of its own.
    static func adoptNotes(from pipDirectory: URL, into directory: URL) {
        let files = FileManager.default
        let fileNames = ["notes.json", "notes.backup.json"]
        let hasOwnNotes = fileNames.contains { files.fileExists(atPath: directory.appendingPathComponent($0).path) }
        guard !hasOwnNotes, files.fileExists(atPath: pipDirectory.appendingPathComponent("notes.json").path) else { return }

        try? files.createDirectory(at: directory, withIntermediateDirectories: true)
        for name in fileNames {
            try? files.copyItem(at: pipDirectory.appendingPathComponent(name), to: directory.appendingPathComponent(name))
        }
    }

    private func ensureDirectoryExists() throws {
        try FileManager.default.createDirectory(at: baseDirectory, withIntermediateDirectories: true)
    }

    /// Loads the 7 fixed notes, normalizing missing or out-of-order slots and falling back to backup if needed.
    public func loadNotes() -> [NoteRecord] {
        if let loaded = decodeSnapshot(from: notesURL) {
            return normalizeSlots(loaded.notes)
        }
        if let backup = decodeSnapshot(from: backupURL) {
            return normalizeSlots(backup.notes)
        }
        return NoteRecord.defaultCollection()
    }

    /// Saves all 7 notes atomically, preserving the prior file as a rolling backup.
    public func saveNotes(_ notes: [NoteRecord]) throws {
        try ensureDirectoryExists()
        let normalized = normalizeSlots(notes)
        let snapshot = NoteCollectionSnapshot(notes: normalized, exportedAt: Date())
        let data = try encoder.encode(snapshot)

        if FileManager.default.fileExists(atPath: notesURL.path) {
            try? FileManager.default.removeItem(at: backupURL)
            try? FileManager.default.copyItem(at: notesURL, to: backupURL)
        }

        try data.write(to: notesURL, options: [.atomic])
    }

    /// Synchronous atomic save specifically for `applicationWillTerminate` where the main thread
    /// cannot block waiting for a `@MainActor` async hop.
    public nonisolated func saveNotesSynchronously(_ notes: [NoteRecord]) {
        let dir = baseDirectory
        let targetURL = dir.appendingPathComponent("notes.json", isDirectory: false)
        let backup = dir.appendingPathComponent("notes.backup.json", isDirectory: false)

        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        enc.outputFormatting = [.sortedKeys]

        var byIndex: [Int: NoteRecord] = [:]
        for note in notes where (0..<NotePalette.slotCount).contains(note.index) {
            byIndex[note.index] = note
        }
        let normalized = (0..<NotePalette.slotCount).map { byIndex[$0] ?? NoteRecord(index: $0) }
        let snapshot = NoteCollectionSnapshot(notes: normalized, exportedAt: Date())

        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let data = try enc.encode(snapshot)
            if FileManager.default.fileExists(atPath: targetURL.path) {
                try? FileManager.default.removeItem(at: backup)
                try? FileManager.default.copyItem(at: targetURL, to: backup)
            }
            try data.write(to: targetURL, options: [.atomic])
        } catch {
            // Best-effort flush during process termination.
        }
    }

    public func loadSyncStateData() -> Data? {
        try? Data(contentsOf: syncStateURL)
    }

    public func saveSyncStateData(_ data: Data) throws {
        try ensureDirectoryExists()
        try data.write(to: syncStateURL, options: [.atomic])
    }

    public func clearSyncStateData() {
        try? FileManager.default.removeItem(at: syncStateURL)
    }

    public func encodeExportSnapshot(_ notes: [NoteRecord]) throws -> Data {
        let prettyEncoder = JSONEncoder()
        prettyEncoder.dateEncodingStrategy = .iso8601
        prettyEncoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let snapshot = NoteCollectionSnapshot(notes: normalizeSlots(notes), exportedAt: Date())
        return try prettyEncoder.encode(snapshot)
    }

    public func decodeImportSnapshot(from data: Data) throws -> [NoteRecord] {
        let snapshot = try decoder.decode(NoteCollectionSnapshot.self, from: data)
        return normalizeSlots(snapshot.notes)
    }

    private func decodeSnapshot(from url: URL) -> NoteCollectionSnapshot? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? decoder.decode(NoteCollectionSnapshot.self, from: data)
    }

    private func normalizeSlots(_ incoming: [NoteRecord]) -> [NoteRecord] {
        var byIndex: [Int: NoteRecord] = [:]
        for note in incoming where (0..<NotePalette.slotCount).contains(note.index) {
            if let existing = byIndex[note.index] {
                if note.updatedAt >= existing.updatedAt {
                    byIndex[note.index] = note
                }
            } else {
                byIndex[note.index] = note
            }
        }
        return (0..<NotePalette.slotCount).map { idx in
            byIndex[idx] ?? NoteRecord(index: idx)
        }
    }
}
