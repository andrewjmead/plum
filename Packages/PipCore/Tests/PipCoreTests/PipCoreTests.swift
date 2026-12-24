import Foundation
import XCTest
@testable import PipCore

final class PipCoreTests: XCTestCase {
    func testDefaultCollectionHasSevenDeterministicSlots() {
        let notes = NoteRecord.defaultCollection()
        XCTAssertEqual(notes.count, 7)
        for idx in 0..<7 {
            XCTAssertEqual(notes[idx].index, idx)
            XCTAssertEqual(notes[idx].id, "pip-note-\(idx)")
            XCTAssertEqual(NoteRecord.index(fromRecordID: notes[idx].id), idx)
            XCTAssertTrue(notes[idx].isEmpty)
        }
        XCTAssertNil(NoteRecord.index(fromRecordID: "pip-note-7"))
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
