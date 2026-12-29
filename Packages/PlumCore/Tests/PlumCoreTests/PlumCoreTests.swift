import CloudKit
import Foundation
import XCTest
@testable import PlumCore

final class PlumCoreTests: XCTestCase {
    func testDefaultCollectionHasSevenDeterministicSlots() {
        let notes = NoteRecord.defaultCollection()
        XCTAssertEqual(notes.count, 7)
        for idx in 0..<7 {
            XCTAssertEqual(notes[idx].index, idx)
            XCTAssertEqual(notes[idx].id, "plum-note-\(idx)")
            XCTAssertEqual(NoteRecord.index(fromRecordID: notes[idx].id), idx)
            XCTAssertTrue(notes[idx].isEmpty)
        }
        XCTAssertNil(NoteRecord.index(fromRecordID: "plum-note-7"))
        XCTAssertNil(NoteRecord.index(fromRecordID: "invalid"))
    }

    func testRichTextDocumentNormalizationMergesAndClampsSpans() {
        let doc = RichTextDocument(
            plainText: "Hello World",
            spans: [
                FormatSpan(location: 0, length: 3, styles: [.bold]),
                FormatSpan(location: 3, length: 2, styles: [.bold]),
                FormatSpan(location: 6, length: 99, styles: [.italic], link: "https://example.com"),
                FormatSpan(location: 0, length: 2, styles: []) // empty styling, should be dropped
            ]
        )

        let normalized = doc.normalized()
        XCTAssertEqual(normalized.spans.count, 2)
        XCTAssertEqual(normalized.spans[0], FormatSpan(location: 0, length: 5, styles: [.bold]))
        XCTAssertEqual(normalized.spans[1], FormatSpan(location: 6, length: 5, styles: [.italic], link: "https://example.com"))
    }

    func testNormalizationKeepsHeadingsOffLineBreaks() {
        // The empty line above "Title" must not be a heading itself.
        let leadingBreak = RichTextDocument(
            plainText: "\nTitle\nbody",
            spans: [FormatSpan(location: 0, length: 6, styles: [.heading])]
        )
        XCTAssertEqual(leadingBreak.normalized().spans, [FormatSpan(location: 1, length: 5, styles: [.heading])])

        // Other styles and text after the break keep what they had.
        let acrossLines = RichTextDocument(
            plainText: "One\nTwo",
            spans: [FormatSpan(location: 0, length: 7, styles: [.heading, .bold])]
        )
        XCTAssertEqual(acrossLines.normalized().spans, [
            FormatSpan(location: 0, length: 3, styles: [.heading, .bold]),
            FormatSpan(location: 3, length: 1, styles: [.bold]),
            FormatSpan(location: 4, length: 3, styles: [.heading, .bold])
        ])
    }

    func testRichTextDocumentMarkdownExport() {
        let doc = RichTextDocument(
            plainText: "People\n\nEli - California",
            spans: [
                FormatSpan(location: 0, length: 6, styles: [.bold]),
                FormatSpan(location: 8, length: 3, styles: [.bold])
            ]
        )
        XCTAssertEqual(doc.toMarkdown(), "**People**\n\n**Eli** - California")
        XCTAssertEqual(doc.firstLinePreview(), "People")
    }

    func testLocalNoteStoreRoundTrip() async throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let store = LocalNoteStore(baseDirectory: tempDir)
        var notes = NoteRecord.defaultCollection()
        notes[6].document = RichTextDocument(
            plainText: "People\nEli",
            spans: [FormatSpan(location: 0, length: 6, styles: [.bold])]
        )
        notes[6].updatedAt = Date(timeIntervalSince1970: 1_700_000_000)
        notes[6].version = 3

        try await store.saveNotes(notes)
        let loaded = await store.loadNotes()

        XCTAssertEqual(loaded.count, 7)
        XCTAssertEqual(loaded[6].document.plainText, "People\nEli")
        XCTAssertEqual(loaded[6].document.spans.count, 1)
        XCTAssertEqual(loaded[6].version, 3)
    }

    func testBackupHoldsTheNotesFromBeforeTheLastSave() async throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        func notes(_ text: String) -> [NoteRecord] {
            var notes = NoteRecord.defaultCollection()
            notes[0].document = RichTextDocument(plainText: text)
            return notes
        }

        let store = LocalNoteStore(baseDirectory: tempDir)
        try await store.saveNotes(notes("first edit"))
        try await store.saveNotes(notes("second edit"))
        try await store.saveNotes(notes("third edit"))

        // With notes.json gone, loading falls back to the backup.
        try FileManager.default.removeItem(at: tempDir.appendingPathComponent("notes.json"))
        let recovered = await LocalNoteStore(baseDirectory: tempDir).loadNotes()
        XCTAssertEqual(recovered[0].document.plainText, "second edit")
    }

    func testNotesSavedByPipAreAdoptedOnceAndLeftInPlace() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let pipDirectory = root.appendingPathComponent("Pip", isDirectory: true)
        let plumDirectory = root.appendingPathComponent("Plum", isDirectory: true)
        try FileManager.default.createDirectory(at: pipDirectory, withIntermediateDirectories: true)

        // A file as Pip wrote it: every note carries a "pip-note-N" id.
        let pipFile = """
        {"exportedAt":"2026-12-23T12:00:00Z","schemaVersion":1,"notes":[
          {"id":"pip-note-2","index":2,"version":4,"updatedAt":"2026-12-23T12:00:00Z","modifiedByDeviceID":"mac",
           "document":{"plainText":"Groceries","spans":[{"location":0,"length":9,"styles":1}]}}
        ]}
        """
        let pipNotesURL = pipDirectory.appendingPathComponent("notes.json")
        try Data(pipFile.utf8).write(to: pipNotesURL)

        LocalNoteStore.adoptNotes(from: pipDirectory, into: plumDirectory)
        let store = LocalNoteStore(baseDirectory: plumDirectory)
        let adopted = await store.loadNotes()
        XCTAssertEqual(adopted[2].document.plainText, "Groceries")
        XCTAssertEqual(adopted[2].document.spans, [FormatSpan(location: 0, length: 9, styles: [.bold])])
        XCTAssertEqual(adopted[2].version, 4)
        XCTAssertEqual(adopted[2].id, "plum-note-2")
        XCTAssertEqual(try Data(contentsOf: pipNotesURL), Data(pipFile.utf8), "Pip's own file is untouched")

        // Once Plum has notes of its own, a later launch must not bring Pip's back over them.
        var edited = adopted
        edited[2].document = RichTextDocument(plainText: "Edited in Plum")
        try await store.saveNotes(edited)
        LocalNoteStore.adoptNotes(from: pipDirectory, into: plumDirectory)
        let reloaded = await LocalNoteStore(baseDirectory: plumDirectory).loadNotes()
        XCTAssertEqual(reloaded[2].document.plainText, "Edited in Plum")
    }

    func testDocumentIsEmptyWhenItHoldsOnlyWhitespace() {
        XCTAssertTrue(RichTextDocument(plainText: "").isEmpty)
        XCTAssertTrue(RichTextDocument(plainText: " \n\t\n ").isEmpty)
        XCTAssertFalse(RichTextDocument(plainText: " \n x \n").isEmpty)
    }

    @MainActor
    func testNoteRepositoryMergePrefersNewerTimestamp() async {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let store = LocalNoteStore(baseDirectory: tempDir)
        let repo = NoteRepository(store: store, deviceID: "mac-1", enableCloudSync: false, saveDebounceMilliseconds: 0)
        await repo.load()

        repo.updateNote(at: 2, document: RichTextDocument(plainText: "Local draft"))
        let localDate = repo.note(at: 2).updatedAt

        // Older remote update should be ignored.
        let olderRemote = NoteRecord(
            index: 2,
            document: RichTextDocument(plainText: "Stale remote"),
            updatedAt: localDate.addingTimeInterval(-60),
            modifiedByDeviceID: "iphone-1",
            version: 10
        )
        repo.mergeRemoteNotes([olderRemote])
        XCTAssertEqual(repo.note(at: 2).document.plainText, "Local draft")

        // Newer remote update should win.
        let newerRemote = NoteRecord(
            index: 2,
            document: RichTextDocument(plainText: "Fresh from iPhone"),
            updatedAt: localDate.addingTimeInterval(60),
            modifiedByDeviceID: "iphone-1",
            version: 2
        )
        repo.mergeRemoteNotes([newerRemote])
        XCTAssertEqual(repo.note(at: 2).document.plainText, "Fresh from iPhone")
    }

    /// What one device saves to iCloud is what another reads back: the text, its styles and
    /// links, and the time that decides which edit wins.
    @MainActor
    func testEditsAreUploadedOnceAtAPauseInTyping() async throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let sync = RecordingSyncService()
        let repo = NoteRepository(
            store: LocalNoteStore(baseDirectory: tempDir), deviceID: "mac-1", syncService: sync,
            saveDebounceMilliseconds: 0, uploadDelayMilliseconds: 300
        )

        repo.updateNote(at: 4, document: RichTextDocument(plainText: "Buy"))
        try await Task.sleep(nanoseconds: 100_000_000)
        repo.updateNote(at: 4, document: RichTextDocument(plainText: "Buy milk"))
        try await Task.sleep(nanoseconds: 100_000_000)
        // Still typing: the note is marked as changed, and nothing has been uploaded.
        let whileTyping = await sync.events
        XCTAssertEqual(whileTyping, ["changed 4", "changed 4"])

        try await Task.sleep(nanoseconds: 900_000_000)
        let afterThePause = await sync.events
        XCTAssertEqual(afterThePause, ["changed 4", "changed 4", "send"])
    }

    @MainActor
    func testNotesOnScreenAreCheckedAndUploadedAsTheyLeave() async throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let sync = RecordingSyncService()
        // The save and the upload both wait far longer than this test runs.
        let repo = NoteRepository(
            store: LocalNoteStore(baseDirectory: tempDir), deviceID: "iphone-1", syncService: sync,
            saveDebounceMilliseconds: 60_000, uploadDelayMilliseconds: 60_000, checkIntervalMilliseconds: 100
        )

        repo.notesDidAppear()
        try await Task.sleep(nanoseconds: 550_000_000)
        let fetchesWhileShowing = await sync.events.filter { $0 == "fetch" }.count
        XCTAssertGreaterThanOrEqual(fetchesWhileShowing, 3)

        // Typed just before the app is put away: saved on the spot, as the apps do, which
        // must not lose track of the note still owed to the sync service.
        repo.updateNote(at: 1, document: RichTextDocument(plainText: "Typed, then gone"))
        repo.flushPendingSavesSynchronously()
        await repo.notesDidDisappear()
        let afterLeaving = await sync.events.filter { $0 != "fetch" }
        XCTAssertEqual(afterLeaving, ["changed 1", "send"])

        let fetchesAtLeaving = await sync.events.filter { $0 == "fetch" }.count
        try await Task.sleep(nanoseconds: 400_000_000)
        let fetchesLater = await sync.events.filter { $0 == "fetch" }.count
        XCTAssertEqual(fetchesLater, fetchesAtLeaving)
    }

    func testNoteSurvivesTheTripThroughAnICloudRecord() throws {
        let note = NoteRecord(
            index: 5,
            document: RichTextDocument(
                plainText: "Title\nsee the docs",
                spans: [
                    FormatSpan(location: 0, length: 5, styles: .heading),
                    FormatSpan(location: 10, length: 8, styles: [.bold, .italic], link: "https://grabplum.com")
                ]
            ),
            updatedAt: Date(timeIntervalSince1970: 1_800_000_000),
            modifiedByDeviceID: "mac-1",
            version: 7
        )
        let recordID = CKRecord.ID(recordName: NoteRecord.recordID(for: 5), zoneID: CloudKitNoteSyncEngine.zoneID)
        let record = try CloudKitNoteSyncEngine.populate(
            record: CKRecord(recordType: CloudKitNoteSyncEngine.recordType, recordID: recordID),
            from: note,
            encoder: JSONEncoder()
        )

        XCTAssertEqual(CloudKitNoteSyncEngine.noteRecord(from: record, decoder: JSONDecoder()), note)
    }

    func testAllSevenPalettesPresent() {
        XCTAssertEqual(NotePalette.all.count, 7)
        for idx in 0..<7 {
            let p = NotePalette.palette(for: idx)
            XCTAssertEqual(p.index, idx)
            XCTAssertFalse(p.name.isEmpty)
        }
    }

    func testListItemPrefixReadsMarkersAndGivesTheNextItem() {
        let bullet = ListItemPrefix(line: "• milk")
        XCTAssertEqual(bullet, ListItemPrefix(indent: "", marker: .bullet))
        XCTAssertEqual(bullet?.next.text, "• ")

        // The next number can be a digit longer, and the indent carries over.
        let nine = ListItemPrefix(line: "\t 9. nine")
        XCTAssertEqual(nine, ListItemPrefix(indent: "\t ", marker: .number(9)))
        XCTAssertEqual(nine?.next.text, "\t 10. ")

        // An item with no text yet is still an item.
        XCTAssertEqual(ListItemPrefix(line: "1. ")?.marker, .number(1))

        for line in ["1 apple", "1.5 litres", "1.", "2) two", "01. one", "1234567. big", "a1. x", "- dash", "It was 1. Then"] {
            XCTAssertNil(ListItemPrefix(line: line), line)
        }
    }
}

/// Stands in for iCloud: keeps what the repository asked of it, in order.
private actor RecordingSyncService: NoteSyncService {
    private(set) var events: [String] = []

    func start() {}
    func noteDidChange(index: Int) { events.append("changed \(index)") }
    func syncNow() { events.append("sync") }
    func fetchNow() { events.append("fetch") }
    func sendNow() { events.append("send") }
}
