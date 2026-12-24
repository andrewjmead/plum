import Combine
import Foundation

/// Main-actor repository owning all 7 fixed notes in memory for zero-latency switching,
/// while persisting locally and syncing via CloudKit in the background.
@MainActor
public final class NoteRepository: ObservableObject {
    @Published public private(set) var notes: [NoteRecord]
    @Published public private(set) var syncStatus: SyncStatus = .localOnly(reason: "Initializing…")

    /// Emits the index of any note updated externally (e.g., CloudKit sync or JSON import)
    /// so live text editors can refresh without interfering with active typing.
    public let externalNoteUpdateSubject = PassthroughSubject<Int, Never>()

    public let deviceID: String
    private let store: LocalNoteStore
    private var syncService: NoteSyncService?
    private var saveTasks: [Int: Task<Void, Never>] = [:]
    private let saveDebounceNanoseconds: UInt64

    public init(
        store: LocalNoteStore = LocalNoteStore(),
        deviceID: String = NoteRepository.resolveDeviceID(),
        enableCloudSync: Bool = true,
        saveDebounceMilliseconds: UInt64 = 250
    ) {
        self.store = store
        self.deviceID = deviceID
        self.notes = NoteRecord.defaultCollection()
        self.saveDebounceNanoseconds = saveDebounceMilliseconds * 1_000_000

        if enableCloudSync {
            self.syncService = CloudKitNoteSyncEngine(
                store: store,
                noteProvider: { [weak self] index in
                    guard let repo = self else { return nil }
                    return await repo.note(at: index)
                },
                onRemoteNotes: { [weak self] incoming in
                    guard let repo = self else { return }
                    await repo.mergeRemoteNotes(incoming)
                },
                onStatusChange: { [weak self] status in
                    guard let repo = self else { return }
                    await repo.setSyncStatus(status)
                }
            )
        } else {
            self.syncStatus = .localOnly(reason: "Cloud sync disabled.")
        }
    }

    /// Loads persisted notes from disk and starts CloudKit sync if available.
    public func load() async {
        let loaded = await store.loadNotes()
        self.notes = loaded
        for idx in 0..<NotePalette.slotCount {
            externalNoteUpdateSubject.send(idx)
        }
        if let syncService {
            await syncService.start()
        }
    }

    public func note(at index: Int) -> NoteRecord {
        let clamped = max(0, min(NotePalette.slotCount - 1, index))
        return notes[clamped]
    }

    /// Updates a note immediately in memory and schedules a debounced background save + CloudKit push.
    public func updateNote(at index: Int, document: RichTextDocument) {
        guard (0..<NotePalette.slotCount).contains(index) else { return }
        let normalized = document.normalized()
        guard notes[index].document != normalized else { return }

        var updated = notes[index]
        updated.document = normalized
        updated.updatedAt = Date()
        updated.modifiedByDeviceID = deviceID
        updated.version += 1
        notes[index] = updated

        scheduleSave(for: index)
    }

    /// Forces an immediate flush of all pending writes (e.g., on applicationWillTerminate).
    public func flushPendingSaves() async {
        let pendingIndices = Array(saveTasks.keys)
        for (_, task) in saveTasks {
            task.cancel()
        }
        saveTasks.removeAll()

        let snapshot = notes
        try? await store.saveNotes(snapshot)
        if let syncService {
            for idx in pendingIndices {
                await syncService.noteDidChange(index: idx)
            }
        }
    }

    /// Synchronous atomic disk flush safe to call directly from `applicationWillTerminate`.
    public func flushPendingSavesSynchronously() {
        for (_, task) in saveTasks {
            task.cancel()
        }
        saveTasks.removeAll()
        store.saveNotesSynchronously(notes)
    }

    /// Merges remote notes using last-writer-wins timestamp comparison.
    public func mergeRemoteNotes(_ incoming: [NoteRecord]) {
        var didChangeAny = false
        for remote in incoming where (0..<NotePalette.slotCount).contains(remote.index) {
            let local = notes[remote.index]
            let isStrictlyNewer = remote.updatedAt > local.updatedAt
            let isSameTimestampHigherVersion = remote.updatedAt == local.updatedAt && remote.version > local.version

            if (isStrictlyNewer || isSameTimestampHigherVersion) && remote.document != local.document {
                notes[remote.index] = remote
                externalNoteUpdateSubject.send(remote.index)
                didChangeAny = true
            }
        }
        if didChangeAny {
            let snapshot = notes
            Task {
                try? await store.saveNotes(snapshot)
            }
        }
    }

    public func triggerSyncNow() {
        guard let syncService else { return }
        Task {
            await syncService.syncNow()
        }
    }

    public func exportJSON() async throws -> Data {
        try await store.encodeExportSnapshot(notes)
    }

    public func exportMarkdown() -> String {
        var sections: [String] = []
        for note in notes {
            let palette = note.palette
            let body = note.document.toMarkdown().trimmingCharacters(in: .whitespacesAndNewlines)
            if body.isEmpty {
                sections.append("# \(note.index + 1). \(palette.name)\n\n_(empty)_")
            } else {
                sections.append("# \(note.index + 1). \(palette.name)\n\n\(body)")
            }
        }
        return sections.joined(separator: "\n\n---\n\n") + "\n"
    }

    public func importJSON(_ data: Data) async throws {
        let imported = try await store.decodeImportSnapshot(from: data)
        let now = Date()
        var updatedNotes = notes
        for item in imported where (0..<NotePalette.slotCount).contains(item.index) {
            var stamped = item
            stamped.updatedAt = now
            stamped.modifiedByDeviceID = deviceID
            stamped.version = max(notes[item.index].version + 1, item.version + 1)
            updatedNotes[item.index] = stamped
        }
        self.notes = updatedNotes
        try await store.saveNotes(updatedNotes)
        for idx in 0..<NotePalette.slotCount {
            externalNoteUpdateSubject.send(idx)
            await syncService?.noteDidChange(index: idx)
        }
    }

    private func scheduleSave(for index: Int) {
        saveTasks[index]?.cancel()
        let debounce = saveDebounceNanoseconds
        saveTasks[index] = Task { [weak self] in
            if debounce > 0 {
                try? await Task.sleep(nanoseconds: debounce)
            }
            guard !Task.isCancelled, let self else { return }
            let snapshot = self.notes
            try? await self.store.saveNotes(snapshot)
            await self.syncService?.noteDidChange(index: index)
            self.saveTasks[index] = nil
        }
    }

    private func setSyncStatus(_ status: SyncStatus) {
        self.syncStatus = status
    }

    public nonisolated static func resolveDeviceID() -> String {
        let key = "plum.deviceID"
        if let existing = UserDefaults.standard.string(forKey: key), !existing.isEmpty {
            return existing
        }
        let generated = UUID().uuidString
        UserDefaults.standard.set(generated, forKey: key)
        return generated
    }
}
