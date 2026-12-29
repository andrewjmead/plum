import CloudKit
import Foundation
#if os(macOS)
import Security
#endif

public enum SyncStatus: Equatable, Sendable {
    case localOnly(reason: String)
    case idle(lastSynced: Date?)
    case syncing
    case error(String)

    public var displayTitle: String {
        switch self {
        case .localOnly:
            return "Local Storage"
        case .idle(let lastSynced):
            if let lastSynced {
                let formatter = RelativeDateTimeFormatter()
                formatter.unitsStyle = .abbreviated
                return "iCloud Synced (\(formatter.localizedString(for: lastSynced, relativeTo: Date())))"
            }
            return "iCloud Connected"
        case .syncing:
            return "Syncing with iCloud…"
        case .error(let message):
            return "Sync Issue: \(message)"
        }
    }

    public var isCloudEnabled: Bool {
        switch self {
        case .localOnly: return false
        case .idle, .syncing, .error: return true
        }
    }
}

public protocol NoteSyncService: AnyObject, Sendable {
    func start() async
    /// Marks a note as changed on this device, to be uploaded with the next send.
    func noteDidChange(index: Int) async
    /// Fetches and sends now, and shows it as a sync in progress: the Sync Now button.
    func syncNow() async
    /// Asks now for what changed on other devices, without showing a sync in progress.
    func fetchNow() async
    /// Uploads now the notes that changed on this device, without showing a sync in progress.
    func sendNow() async
}

/// Safely verifies whether the running process is code-signed with CloudKit entitlements.
/// Calling `CKContainer` without entitlements throws an uncatchable Objective-C exception,
/// so checking entitlements first allows ad-hoc / unsigned local builds to gracefully fall back to local storage.
/// iOS has no way to read its own signature, and needs none: an iPhone app only runs signed with
/// the entitlements of its target, which include CloudKit.
public enum CloudKitEntitlementChecker {
    public static func activeCloudKitContainerIdentifier(preferred: String? = nil) -> String? {
        #if os(macOS)
        var code: SecCode?
        guard SecCodeCopySelf([], &code) == errSecSuccess, let secCode = code else {
            return nil
        }
        var staticCode: SecStaticCode?
        guard SecCodeCopyStaticCode(secCode, [], &staticCode) == errSecSuccess, let secStatic = staticCode else {
            return nil
        }
        var infoRef: CFDictionary?
        let flags = SecCSFlags(rawValue: kSecCSSigningInformation)
        guard SecCodeCopySigningInformation(secStatic, flags, &infoRef) == errSecSuccess,
              let info = infoRef as? [String: Any],
              let entitlements = info[kSecCodeInfoEntitlementsDict as String] as? [String: Any] else {
            return nil
        }

        let services = entitlements["com.apple.developer.icloud-services"] as? [String] ?? []
        guard services.contains("CloudKit") else {
            return nil
        }

        let containers = entitlements["com.apple.developer.icloud-container-identifiers"] as? [String] ?? []
        guard !containers.isEmpty else {
            return nil
        }
        if let preferred, containers.contains(preferred) {
            return preferred
        }
        return containers.first
        #else
        return preferred
        #endif
    }
}

/// Native Apple CKSyncEngine wrapper shared across macOS 14+ and iOS 17+.
/// Syncs the 7 fixed notes (`plum-note-0` ... `plum-note-6`) inside a private `PlumNotesZone`.
///
/// An actor, as the engine calls its delegate from its own tasks while the app calls in from
/// the main actor.
public actor CloudKitNoteSyncEngine: NoteSyncService, CKSyncEngineDelegate {
    public static let defaultContainerIdentifier = "iCloud.com.grabplum.app"
    public static let zoneID = CKRecordZone.ID(zoneName: "PlumNotesZone", ownerName: CKCurrentUserDefaultName)
    public static let recordType = "PlumNote"

    private static let signedOutReason = "Sign in to iCloud to sync your notes between devices."

    private let store: LocalNoteStore
    private let noteProvider: @Sendable (Int) async -> NoteRecord?
    private let onRemoteNotes: @Sendable ([NoteRecord]) async -> Void
    private let onStatusChange: @Sendable (SyncStatus) async -> Void
    private let containerIdentifier: String?

    private var syncEngine: CKSyncEngine?
    private var container: CKContainer?
    /// The records as iCloud last held them. A save built on one tells iCloud which version it
    /// replaces; without one, iCloud answers with its own version and the newer of the two wins.
    private var cachedServerRecords: [CKRecord.ID: CKRecord] = [:]

    /// False while no iCloud account is signed in. The engine exists all the same, and says
    /// when one signs in.
    private var isAccountAvailable = false
    /// When iCloud last answered: changes fetched, notes saved, or a sync asked for by hand.
    private var lastSynced: Date?
    /// What went wrong the last time iCloud was asked, until it next answers.
    private var lastFailure: String?
    /// The latest fetch or send the app asked for. Each waits for the one before it, as the
    /// engine does not say what it does with a second request made during the first.
    private var lastRequest: Task<Void, Never>?
    /// How many requests are running that should not show as a sync in progress.
    private var quietRequests = 0

    private let jsonEncoder: JSONEncoder = {
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        return enc
    }()
    private let jsonDecoder: JSONDecoder = {
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        return dec
    }()

    public init(
        containerIdentifier: String? = CloudKitNoteSyncEngine.defaultContainerIdentifier,
        store: LocalNoteStore,
        noteProvider: @escaping @Sendable (Int) async -> NoteRecord?,
        onRemoteNotes: @escaping @Sendable ([NoteRecord]) async -> Void,
        onStatusChange: @escaping @Sendable (SyncStatus) async -> Void
    ) {
        self.containerIdentifier = containerIdentifier
        self.store = store
        self.noteProvider = noteProvider
        self.onRemoteNotes = onRemoteNotes
        self.onStatusChange = onStatusChange
    }

    public func start() async {
        guard let verifiedContainerID = CloudKitEntitlementChecker.activeCloudKitContainerIdentifier(
            preferred: containerIdentifier
        ) else {
            await onStatusChange(.localOnly(
                reason: "This copy of Plum is not signed for iCloud, so notes stay on this device."
            ))
            return
        }

        let container = CKContainer(identifier: verifiedContainerID)
        self.container = container

        var restoredState: CKSyncEngine.State.Serialization?
        if let stateData = await store.loadSyncStateData() {
            restoredState = try? PropertyListDecoder().decode(CKSyncEngine.State.Serialization.self, from: stateData)
        }

        // The engine is made even with no iCloud account signed in: it does nothing until
        // one is, and then says so with an account change.
        let config = CKSyncEngine.Configuration(
            database: container.privateCloudDatabase,
            stateSerialization: restoredState,
            delegate: self
        )
        syncEngine = CKSyncEngine(config)

        if restoredState == nil {
            // The first sync on this device: the notes it already has are not in iCloud yet.
            await enqueueEditedNotes()
        }
        await refreshAccountStatus()
        // Asked for by hand once, because only that reports what went wrong: the engine's own
        // syncs fail without saying why.
        await syncNow()
    }

    public func noteDidChange(index: Int) async {
        guard let engine = syncEngine else { return }
        let recordID = CKRecord.ID(recordName: NoteRecord.recordID(for: index), zoneID: Self.zoneID)
        engine.state.add(pendingRecordZoneChanges: [.saveRecord(recordID)])
    }

    public func syncNow() async {
        await request(fetch: true, send: true, showsProgress: true)
    }

    public func fetchNow() async {
        await request(fetch: true, send: false, showsProgress: false)
    }

    public func sendNow() async {
        await request(fetch: false, send: true, showsProgress: false)
    }

    /// Fetches, sends, or both, once every request made before this one has finished.
    ///
    /// The engine syncs by itself too, but in its own time: a send can wait many seconds after
    /// an edit, and a fetch waits for a push that may be late or never arrive. Asking is what
    /// makes a change show up on the other device while someone is looking at it.
    private func request(fetch: Bool, send: Bool, showsProgress: Bool) async {
        let previous = lastRequest
        let task = Task { [weak self] in
            await previous?.value
            await self?.perform(fetch: fetch, send: send, showsProgress: showsProgress)
        }
        lastRequest = task
        await task.value
    }

    private func perform(fetch: Bool, send: Bool, showsProgress: Bool) async {
        guard let engine = syncEngine, isAccountAvailable else { return }
        if showsProgress {
            await onStatusChange(.syncing)
        } else {
            quietRequests += 1
        }
        do {
            if fetch {
                try await engine.fetchChanges()
            }
            if send {
                try await engine.sendChanges()
            }
            iCloudAnswered()
        } catch {
            lastFailure = error.localizedDescription
        }
        if !showsProgress {
            quietRequests -= 1
        }
        await reportSettledStatus()
    }

    // MARK: - Status

    private func iCloudAnswered() {
        lastSynced = Date()
        lastFailure = nil
    }

    /// The status between syncs. The engine says when a sync ends but not whether it worked,
    /// so this reports what is known: the last failure, or when iCloud last answered.
    private func reportSettledStatus() async {
        guard isAccountAvailable else { return }
        if let lastFailure {
            await onStatusChange(.error(lastFailure))
        } else {
            await onStatusChange(.idle(lastSynced: lastSynced))
        }
    }

    /// Reads whether an iCloud account is signed in, and reports it.
    private func refreshAccountStatus() async {
        guard let container else { return }
        do {
            isAccountAvailable = try await container.accountStatus() == .available
            if isAccountAvailable {
                await reportSettledStatus()
            } else {
                await onStatusChange(.localOnly(reason: Self.signedOutReason))
            }
        } catch {
            isAccountAvailable = false
            await onStatusChange(.error(error.localizedDescription))
        }
    }

    /// Queues the notes zone and every note that has ever been edited for upload. A note the
    /// server already has comes back as a conflict, which the newer of the two wins.
    private func enqueueEditedNotes() async {
        guard let engine = syncEngine else { return }
        var changes: [CKSyncEngine.PendingRecordZoneChange] = []
        for index in 0..<NotePalette.slotCount {
            guard let note = await noteProvider(index), note.updatedAt > .distantPast else { continue }
            changes.append(.saveRecord(CKRecord.ID(recordName: NoteRecord.recordID(for: index), zoneID: Self.zoneID)))
        }
        engine.state.add(pendingDatabaseChanges: [.saveZone(CKRecordZone(zoneID: Self.zoneID))])
        engine.state.add(pendingRecordZoneChanges: changes)
    }

    // MARK: - CKSyncEngineDelegate

    public func handleEvent(_ event: CKSyncEngine.Event, syncEngine: CKSyncEngine) async {
        switch event {
        case .stateUpdate(let stateUpdate):
            if let data = try? PropertyListEncoder().encode(stateUpdate.stateSerialization) {
                try? await store.saveSyncStateData(data)
            }

        case .accountChange(let accountChange):
            // What iCloud last held belonged to the account before this change.
            cachedServerRecords.removeAll()
            lastSynced = nil
            lastFailure = nil
            switch accountChange.changeType {
            case .signOut:
                isAccountAvailable = false
                await store.clearSyncStateData()
                await onStatusChange(.localOnly(reason: Self.signedOutReason))
            case .signIn, .switchAccounts:
                // The engine also reports a sign-in the first time it runs with an account.
                // The notes on this device stay, and join the account's notes.
                await enqueueEditedNotes()
                await refreshAccountStatus()
            @unknown default:
                break
            }

        case .fetchedDatabaseChanges(let fetched):
            iCloudAnswered()
            // The notes zone was deleted from iCloud. The notes on this device stay; what
            // iCloud last held is forgotten, so the next edit starts the zone afresh.
            if fetched.deletions.contains(where: { $0.zoneID == Self.zoneID }) {
                cachedServerRecords.removeAll()
            }

        case .fetchedRecordZoneChanges(let fetched):
            iCloudAnswered()
            for modification in fetched.modifications {
                cachedServerRecords[modification.record.recordID] = modification.record
            }
            let decodedNotes = fetched.modifications.compactMap { Self.noteRecord(from: $0.record, decoder: jsonDecoder) }
            if !decodedNotes.isEmpty {
                await onRemoteNotes(decodedNotes)
            }

        case .sentDatabaseChanges(let sent):
            if let failure = sent.failedZoneSaves.first {
                lastFailure = failure.error.localizedDescription
            }

        case .sentRecordZoneChanges(let sent):
            for saved in sent.savedRecords {
                cachedServerRecords[saved.recordID] = saved
            }
            if !sent.savedRecords.isEmpty {
                iCloudAnswered()
            }
            var conflictWinners: [NoteRecord] = []
            for failedSave in sent.failedRecordSaves {
                let error = failedSave.error
                let recordID = failedSave.record.recordID
                switch error.code {
                case .zoneNotFound:
                    cachedServerRecords.removeAll()
                    syncEngine.state.add(pendingDatabaseChanges: [.saveZone(CKRecordZone(zoneID: Self.zoneID))])
                    syncEngine.state.add(pendingRecordZoneChanges: [.saveRecord(recordID)])
                case .unknownItem:
                    // iCloud no longer has the record this save was built on: save it as new.
                    cachedServerRecords[recordID] = nil
                    syncEngine.state.add(pendingRecordZoneChanges: [.saveRecord(recordID)])
                case .serverRecordChanged:
                    guard let serverRecord = error.serverRecord else { continue }
                    cachedServerRecords[recordID] = serverRecord
                    if let remoteNote = Self.noteRecord(from: serverRecord, decoder: jsonDecoder),
                       let localNote = Self.noteRecord(from: failedSave.record, decoder: jsonDecoder) {
                        if remoteNote.updatedAt >= localNote.updatedAt {
                            conflictWinners.append(remoteNote)
                        } else {
                            // Local is strictly newer: save again, now built on the server's record.
                            syncEngine.state.add(pendingRecordZoneChanges: [.saveRecord(recordID)])
                        }
                    }
                default:
                    // The engine tries again by itself after a passing failure, such as no
                    // network. Any other, such as a container that is not set up, stays shown.
                    lastFailure = error.localizedDescription
                }
            }
            if !conflictWinners.isEmpty {
                await onRemoteNotes(conflictWinners)
            }

        case .willFetchChanges, .willSendChanges:
            if isAccountAvailable, quietRequests == 0 {
                await onStatusChange(.syncing)
            }

        case .didFetchChanges, .didSendChanges:
            await reportSettledStatus()

        case .willFetchRecordZoneChanges, .didFetchRecordZoneChanges:
            break

        @unknown default:
            break
        }
    }

    public func nextRecordZoneChangeBatch(
        _ context: CKSyncEngine.SendChangesContext,
        syncEngine: CKSyncEngine
    ) async -> CKSyncEngine.RecordZoneChangeBatch? {
        let scope = context.options.scope
        let pending = syncEngine.state.pendingRecordZoneChanges.filter { scope.contains($0) }
        guard !pending.isEmpty else { return nil }

        return await CKSyncEngine.RecordZoneChangeBatch(pendingChanges: pending) { [weak self] recordID in
            await self?.record(toSave: recordID)
        }
    }

    /// The note for `recordID` as a record to save, built on the record iCloud last held.
    private func record(toSave recordID: CKRecord.ID) async -> CKRecord? {
        guard let index = NoteRecord.index(fromRecordID: recordID.recordName),
              let note = await noteProvider(index) else { return nil }
        let base = cachedServerRecords[recordID] ?? CKRecord(recordType: Self.recordType, recordID: recordID)
        return try? Self.populate(record: base, from: note, encoder: jsonEncoder)
    }

    // MARK: - CKRecord Mapping

    static func populate(
        record: CKRecord,
        from note: NoteRecord,
        encoder: JSONEncoder
    ) throws -> CKRecord {
        record["index"] = Int64(note.index) as CKRecordValue
        record["plainText"] = note.document.plainText as CKRecordValue
        record["contentJSON"] = try encoder.encode(note.document.normalized()) as CKRecordValue
        record["updatedAt"] = note.updatedAt as CKRecordValue
        record["deviceID"] = note.modifiedByDeviceID as CKRecordValue
        record["version"] = Int64(note.version) as CKRecordValue
        return record
    }

    static func noteRecord(from record: CKRecord, decoder: JSONDecoder) -> NoteRecord? {
        guard let index = NoteRecord.index(fromRecordID: record.recordID.recordName) else {
            return nil
        }
        let updatedAt = (record["updatedAt"] as? Date) ?? record.modificationDate ?? Date()
        let deviceID = (record["deviceID"] as? String) ?? ""
        let version = Int((record["version"] as? Int64) ?? 0)

        let document: RichTextDocument
        if let jsonData = record["contentJSON"] as? Data,
           let decoded = try? decoder.decode(RichTextDocument.self, from: jsonData) {
            document = decoded.normalized()
        } else if let plainText = record["plainText"] as? String {
            document = RichTextDocument(plainText: plainText, spans: [])
        } else {
            document = .empty
        }

        return NoteRecord(
            index: index,
            document: document,
            updatedAt: updatedAt,
            modifiedByDeviceID: deviceID,
            version: version
        )
    }
}
