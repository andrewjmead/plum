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
            dir = appSupport.appendingPathComponent("Pip", isDirectory: true)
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

    /// Saves all 7 notes atomically. The first save through this store keeps the file it
    /// replaces as the backup, so the backup holds the notes as they were when the app
    /// launched. Copying on every save would double each write and leave a backup only one
    /// typing pause old.
    public func saveNotes(_ notes: [NoteRecord]) throws {
        try ensureDirectoryExists()
        let normalized = normalizeSlots(notes)
        let snapshot = NoteCollectionSnapshot(notes: normalized, exportedAt: Date())
        let data = try encoder.encode(snapshot)

        if !hasKeptBackup {
            hasKeptBackup = true
            if FileManager.default.fileExists(atPath: notesURL.path) {
                try? FileManager.default.removeItem(at: backupURL)
                try? FileManager.default.copyItem(at: notesURL, to: backupURL)
            }
        }

        try data.write(to: notesURL, options: [.atomic])
    }

    private var hasKeptBackup = false

    /// Synchronous atomic save specifically for `applicationWillTerminate` where the main thread
    /// cannot block waiting for a `@MainActor` async hop. Leaves the backup alone, so it still
    /// holds the notes from when the app launched.
    public nonisolated func saveNotesSynchronously(_ notes: [NoteRecord]) {
        let dir = baseDirectory
        let targetURL = dir.appendingPathComponent("notes.json", isDirectory: false)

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
