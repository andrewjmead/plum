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

    /// Notes edited since the sync service was last told. Kept apart from `saveTasks`, which
    /// the save made as the app quits or leaves the screen empties without telling it.
    private var unannouncedEdits: Set<Int> = []
    /// The upload waiting for a pause in typing.
    private var uploadTask: Task<Void, Never>?
    private let uploadDelayNanoseconds: UInt64
    /// Asks the sync service what changed elsewhere, again and again while the notes are on
    /// screen.
    private var checkTask: Task<Void, Never>?
    private let checkIntervalNanoseconds: UInt64

    public convenience init(
        store: LocalNoteStore = LocalNoteStore(),
        deviceID: String = NoteRepository.resolveDeviceID(),
        enableCloudSync: Bool = true,
        saveDebounceMilliseconds: UInt64 = 250
    ) {
        self.init(store: store, deviceID: deviceID, syncService: nil, saveDebounceMilliseconds: saveDebounceMilliseconds)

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

    /// - Parameters:
    ///   - uploadDelayMilliseconds: How long after an edit is saved its upload is asked for,
    ///     so a note is uploaded at a pause in typing and not once per word.
    ///   - checkIntervalMilliseconds: How often, while the notes are on screen, the sync
    ///     service is asked what changed on other devices.
    init(
        store: LocalNoteStore,
        deviceID: String,
        syncService: NoteSyncService?,
        saveDebounceMilliseconds: UInt64,
        uploadDelayMilliseconds: UInt64 = 1000,
        checkIntervalMilliseconds: UInt64 = 10_000
    ) {
        self.store = store
        self.deviceID = deviceID
        self.notes = NoteRecord.defaultCollection()
        self.syncService = syncService
        self.saveDebounceNanoseconds = saveDebounceMilliseconds * 1_000_000
        self.uploadDelayNanoseconds = uploadDelayMilliseconds * 1_000_000
        self.checkIntervalNanoseconds = checkIntervalMilliseconds * 1_000_000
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
        for (_, task) in saveTasks {
            task.cancel()
        }
        saveTasks.removeAll()

        let snapshot = notes
        try? await store.saveNotes(snapshot)
        await announceEdits()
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

    /// Call when the notes come on screen. Asks now what changed on other devices, and again
    /// every few seconds while the notes stay there: the push that announces a change can be
    /// late, or never arrive.
    public func notesDidAppear() {
        guard checkTask == nil, let syncService else { return }
        let interval = checkIntervalNanoseconds
        checkTask = Task {
            while !Task.isCancelled {
                await syncService.fetchNow()
                try? await Task.sleep(nanoseconds: interval)
            }
        }
    }

    /// Call when the notes leave the screen. Stops asking for changes, and uploads what was
    /// typed now rather than at the next pause: an iPhone app is put to sleep soon after.
    public func notesDidDisappear() async {
        guard let checkTask else { return }
        checkTask.cancel()
        self.checkTask = nil

        await flushPendingSaves()
        uploadTask?.cancel()
        uploadTask = nil
        await syncService?.sendNow()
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
            unannouncedEdits.insert(idx)
        }
        await announceEdits()
        scheduleUpload()
    }

    private func scheduleSave(for index: Int) {
        saveTasks[index]?.cancel()
        unannouncedEdits.insert(index)
        let debounce = saveDebounceNanoseconds
        saveTasks[index] = Task { [weak self] in
            if debounce > 0 {
                try? await Task.sleep(nanoseconds: debounce)
            }
            guard !Task.isCancelled, let self else { return }
            let snapshot = self.notes
            try? await self.store.saveNotes(snapshot)
            await self.announceEdits()
            self.scheduleUpload()
            self.saveTasks[index] = nil
        }
    }

    /// Tells the sync service about every note edited since it was last told.
    private func announceEdits() async {
        guard let syncService else { return }
        let edited = unannouncedEdits.sorted()
        unannouncedEdits.removeAll()
        for index in edited {
            await syncService.noteDidChange(index: index)
        }
    }

    /// Asks for an upload once nothing more has been saved for a moment. Left to itself the
    /// sync service uploads in its own time, which can be much later.
    private func scheduleUpload() {
        guard let syncService else { return }
        uploadTask?.cancel()
        let delay = uploadDelayNanoseconds
        uploadTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: delay)
            // Checked and cleared in one step, so a later edit cannot cancel a send under way.
            guard !Task.isCancelled, let self else { return }
            self.uploadTask = nil
            await syncService.sendNow()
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
