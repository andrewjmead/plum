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
    func noteDidChange(index: Int) async
    func syncNow() async
}

/// Safely verifies whether the running process is code-signed with CloudKit entitlements.
/// Calling `CKContainer` without entitlements on macOS throws an uncatchable Objective-C exception,
/// so checking entitlements first allows ad-hoc / unsigned local builds to gracefully fall back to local storage.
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
public final class CloudKitNoteSyncEngine: NSObject, NoteSyncService, CKSyncEngineDelegate, @unchecked Sendable {
    public static let defaultContainerIdentifier = "iCloud.com.grabplum.app"
    public static let zoneID = CKRecordZone.ID(zoneName: "PlumNotesZone", ownerName: CKCurrentUserDefaultName)
    public static let recordType = "PlumNote"

    private let store: LocalNoteStore
    private let noteProvider: @Sendable (Int) async -> NoteRecord?
    private let onRemoteNotes: @Sendable ([NoteRecord]) async -> Void
    private let onStatusChange: @Sendable (SyncStatus) async -> Void
    private let containerIdentifier: String?

    private var syncEngine: CKSyncEngine?
    private let recordCacheLock = NSLock()
    private var cachedServerRecords: [CKRecord.ID: CKRecord] = [:]

    private func cacheRecord(_ record: CKRecord) {
        recordCacheLock.lock()
        cachedServerRecords[record.recordID] = record
        recordCacheLock.unlock()
    }

    private func baseRecord(for recordID: CKRecord.ID) -> CKRecord {
        recordCacheLock.lock()
        let existing = cachedServerRecords[recordID]
        recordCacheLock.unlock()
        return existing ?? CKRecord(recordType: Self.recordType, recordID: recordID)
    }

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
        super.init()
    }

    public func start() async {
        guard let verifiedContainerID = CloudKitEntitlementChecker.activeCloudKitContainerIdentifier(
            preferred: containerIdentifier
        ) else {
            await onStatusChange(.localOnly(
                reason: "Notes are saved locally. Enable iCloud & Apple Developer signing in Xcode to sync with iOS."
            ))
            return
        }

        let container = CKContainer(identifier: verifiedContainerID)
        do {
            let status = try await container.accountStatus()
            guard status == .available else {
                await onStatusChange(.localOnly(reason: "Sign into iCloud in System Settings to enable sync."))
                return
            }
        } catch {
            await onStatusChange(.error(error.localizedDescription))
            return
        }

        var restoredState: CKSyncEngine.State.Serialization?
        if let stateData = await store.loadSyncStateData() {
            restoredState = try? PropertyListDecoder().decode(CKSyncEngine.State.Serialization.self, from: stateData)
        }

        let config = CKSyncEngine.Configuration(
            database: container.privateCloudDatabase,
            stateSerialization: restoredState,
            delegate: self
        )
        let engine = CKSyncEngine(config)
        self.syncEngine = engine

        // Ensure the custom zone exists on first run.
        engine.state.add(pendingDatabaseChanges: [.saveZone(CKRecordZone(zoneID: Self.zoneID))])
        await onStatusChange(.idle(lastSynced: nil))
    }

    public func noteDidChange(index: Int) async {
        guard let engine = syncEngine else { return }
        let recordID = CKRecord.ID(recordName: NoteRecord.recordID(for: index), zoneID: Self.zoneID)
        engine.state.add(pendingRecordZoneChanges: [.saveRecord(recordID)])
    }

    public func syncNow() async {
        guard let engine = syncEngine else { return }
        await onStatusChange(.syncing)
        do {
            try await engine.fetchChanges()
            try await engine.sendChanges()
            await onStatusChange(.idle(lastSynced: Date()))
        } catch {
            await onStatusChange(.error(error.localizedDescription))
        }
    }

    // MARK: - CKSyncEngineDelegate

    public func handleEvent(_ event: CKSyncEngine.Event, syncEngine: CKSyncEngine) {
        switch event {
        case .stateUpdate(let stateUpdate):
            let serialization = stateUpdate.stateSerialization
            Task {
                if let data = try? PropertyListEncoder().encode(serialization) {
                    try? await store.saveSyncStateData(data)
                }
            }

        case .accountChange(let accountChange):
            switch accountChange.changeType {
            case .signOut:
                Task {
                    await store.clearSyncStateData()
                    await onStatusChange(.localOnly(reason: "Signed out of iCloud."))
                }
            case .signIn, .switchAccounts:
                Task {
                    await syncNow()
                }
            @unknown default:
                break
            }

        case .fetchedRecordZoneChanges(let fetched):
            for modification in fetched.modifications {
                cacheRecord(modification.record)
            }
            let decodedNotes = fetched.modifications.compactMap { Self.noteRecord(from: $0.record, decoder: jsonDecoder) }
            if !decodedNotes.isEmpty {
                Task {
                    await onRemoteNotes(decodedNotes)
                }
            }

        case .sentRecordZoneChanges(let sent):
            for saved in sent.savedRecords {
                cacheRecord(saved)
            }
            var conflictWinners: [NoteRecord] = []
            for failedSave in sent.failedRecordSaves {
                let error = failedSave.error
                if error.code == .zoneNotFound {
                    syncEngine.state.add(pendingDatabaseChanges: [.saveZone(CKRecordZone(zoneID: Self.zoneID))])
                    syncEngine.state.add(pendingRecordZoneChanges: [.saveRecord(failedSave.record.recordID)])
                } else if error.code == .serverRecordChanged, let serverRecord = error.serverRecord {
                    cacheRecord(serverRecord)
                    if let remoteNote = Self.noteRecord(from: serverRecord, decoder: jsonDecoder),
                       let localNote = Self.noteRecord(from: failedSave.record, decoder: jsonDecoder) {
                        if remoteNote.updatedAt >= localNote.updatedAt {
                            conflictWinners.append(remoteNote)
                        } else {
                            // Local is strictly newer; retry using the cached serverRecord's changeTag.
                            syncEngine.state.add(pendingRecordZoneChanges: [.saveRecord(serverRecord.recordID)])
                        }
                    }
                }
            }
            if !conflictWinners.isEmpty {
                Task {
                    await onRemoteNotes(conflictWinners)
                }
            }

        case .willFetchChanges, .willSendChanges:
            Task { await onStatusChange(.syncing) }

        case .didFetchChanges, .didSendChanges:
            Task { await onStatusChange(.idle(lastSynced: Date())) }

        case .fetchedDatabaseChanges, .sentDatabaseChanges,
             .willFetchRecordZoneChanges, .didFetchRecordZoneChanges:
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
            guard let self, let index = NoteRecord.index(fromRecordID: recordID.recordName) else {
                return nil
            }
            guard let note = await self.noteProvider(index) else { return nil }
            let record = self.baseRecord(for: recordID)
            return try? Self.populate(record: record, from: note, encoder: self.jsonEncoder)
        }
    }

    // MARK: - CKRecord Mapping

    private static func populate(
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

    private static func noteRecord(from record: CKRecord, decoder: JSONDecoder) -> NoteRecord? {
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
