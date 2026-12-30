import PlumCore
import UIKit
import UniformTypeIdentifiers

@MainActor
protocol NoteTextViewDelegate: AnyObject {
    /// The note's text or styles changed by the user's hand.
    func noteTextViewDidChangeContent(_ textView: NoteTextView)
    /// The caret moved or the styles being typed changed, so the format bar may need to change.
    func noteTextViewDidChangeTypingStyles(_ textView: NoteTextView)
    /// The note took or gave up the keyboard.
    func noteTextViewDidChangeEditing(_ textView: NoteTextView)
}

/// The two kinds of list the format bar makes. A list is plain text: each item's line starts
/// with a marker, which `ListItemPrefix` reads.
enum ListKind: String, CaseIterable {
    case numbered
    case bulleted

    var name: String { self == .numbered ? "Numbered List" : "Bulleted List" }
    var symbolName: String { self == .numbered ? "list.number" : "list.bullet" }
}

/// One note's editor. The iPhone counterpart of the Mac app's `PlumTextView`: it keeps the same
/// styles on the same text, through `RichTextBridge`, so a note reads the same on both.
final class NoteTextView: UITextView, UITextViewDelegate, NSTextStorageDelegate {
    let slotIndex: Int
    weak var noteDelegate: NoteTextViewDelegate?

    private(set) var themeColors: NoteThemeColors
    private(set) var typography: EditorTypography
    /// Typing "- " or "* " starts a bullet list, and Return continues bullet and numbered lists.
    var smartListsEnabled = true

    /// True while the text is being set by the app, which is not an edit to save.
    private var isProgrammaticUpdate = false

    /// The styles picked for the text typed next, and the caret they were picked at. UIKit
    /// resets its own typing attributes when it chooses to, such as when the keyboard finishes
    /// arriving, so the pick is kept here and holds until the caret moves or text is typed.
    private var pickedTyping: (styles: TextStyleFlags, link: String?, caret: Int)?

    init(slotIndex: Int, colors: NoteThemeColors, typography: EditorTypography) {
        self.slotIndex = slotIndex
        self.themeColors = colors
        self.typography = typography

        // The Mac editor's text system, so paragraph spacing and layout match it.
        let storage = NSTextStorage()
        let layoutManager = NSLayoutManager()
        storage.addLayoutManager(layoutManager)
        let container = NSTextContainer(size: CGSize(width: 0, height: CGFloat.greatestFiniteMagnitude))
        container.widthTracksTextView = true
        layoutManager.addTextContainer(container)

        super.init(frame: .zero, textContainer: container)
        storage.delegate = self
        delegate = self

        backgroundColor = .clear
        alwaysBounceVertical = true
        keyboardDismissMode = .interactive
        textContainerInset = UIEdgeInsets(top: 16, left: 18, bottom: 16, right: 18)
        // The edit menu's Format items, which the overrides below point at Plum's own styles.
        allowsEditingTextAttributes = true
        smartQuotesType = .no
        smartDashesType = .no
        applyTheme(colors: colors, typography: typography, restyleStorage: false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Content

    func loadDocument(_ document: RichTextDocument) {
        isProgrammaticUpdate = true
        let selected = selectedRange
        textStorage.setAttributedString(
            RichTextBridge.attributedString(from: document, colors: themeColors, typography: typography)
        )
        RichTextBridge.fitParagraphSpacing(
            in: textStorage,
            range: NSRange(location: 0, length: textStorage.length),
            typography: typography
        )
        selectedRange = NSRange(location: min(selected.location, textStorage.length), length: 0)
        pickedTyping = nil
        typingAttributes = plainAttributes
        undoManager?.removeAllActions()
        isProgrammaticUpdate = false
    }

    func exportDocument() -> RichTextDocument {
        // Text an input method was still composing when it arrived was left unmarked then.
        if markedTextRange == nil {
            isProgrammaticUpdate = true
            adoptUnmarkedText(in: NSRange(location: 0, length: textStorage.length))
            isProgrammaticUpdate = false
        }
        return RichTextBridge.document(from: textStorage)
    }

    /// True when the editor holds nothing but whitespace.
    var isBlank: Bool {
        textStorage.mutableString.rangeOfCharacter(from: CharacterSet.whitespacesAndNewlines.inverted).location == NSNotFound
    }

    func applyTheme(colors: NoteThemeColors, typography: EditorTypography, restyleStorage: Bool = true) {
        themeColors = colors
        self.typography = typography
        tintColor = colors.caretColor.platformColor

        if restyleStorage, textStorage.length > 0 {
            isProgrammaticUpdate = true
            RichTextBridge.restyleInPlace(textStorage: textStorage, colors: colors, typography: typography)
            RichTextBridge.fitParagraphSpacing(
                in: textStorage,
                range: NSRange(location: 0, length: textStorage.length),
                typography: typography
            )
            isProgrammaticUpdate = false
        }

        // The styles being typed carry over into the new look.
        let typing = typingStylesAndLink
        typingAttributes = attributes(for: typing.styles, link: typing.link)
    }

    private var plainAttributes: [NSAttributedString.Key: Any] {
        attributes(for: [])
    }

    private func attributes(for styles: TextStyleFlags, link: String? = nil) -> [NSAttributedString.Key: Any] {
        RichTextBridge.attributes(for: styles, link: link, colors: themeColors, typography: typography)
    }

    // MARK: - The Styles Being Typed

    /// The styles the next typed character takes, for the format bar.
    var typingStyles: TextStyleFlags { typingStylesAndLink.styles }

    /// UIKit keeps the typing attributes Plum sets, but each time it works them out again from
    /// the text, after a keystroke or when the caret moves, it leaves out Plum's style marker.
    /// Without the marker, the styles are read from the text at the caret instead.
    private var typingStylesAndLink: (styles: TextStyleFlags, link: String?) {
        if let picked = pickedTyping, selectedRange == NSRange(location: picked.caret, length: 0) {
            return (picked.styles, picked.link)
        }
        let attrs = typingAttributes
        if attrs[.plumStyleFlags] != nil {
            return (RichTextBridge.extractStyles(from: attrs), RichTextBridge.extractLink(from: attrs))
        }
        return stylesAndLink(forTextInsertedAt: selectedRange)
    }

    /// What text put in place of `range` should look like: the text before it on its line, or
    /// at the start of a line the text after it. A link carries on only inside the link, so
    /// text added at either end of one is not part of it.
    private func stylesAndLink(forTextInsertedAt range: NSRange) -> (styles: TextStyleFlags, link: String?) {
        let length = textStorage.length
        guard length > 0, range.location <= length else { return ([], nil) }
        let text = textStorage.mutableString

        func marked(at location: Int) -> [NSAttributedString.Key: Any]? {
            guard location >= 0, location < length else { return nil }
            let attrs = textStorage.attributes(at: location, effectiveRange: nil)
            return attrs[.plumStyleFlags] == nil ? nil : attrs
        }
        func isLineBreak(at location: Int) -> Bool {
            CharacterSet.newlines.contains(UnicodeScalar(text.character(at: location)) ?? " ")
        }

        let end = NSMaxRange(range)
        let before = marked(at: range.location - 1)
        let after = marked(at: end)
        let startsLine = range.location == 0 || isLineBreak(at: range.location - 1)
        let source: [NSAttributedString.Key: Any]?
        if range.length > 0, let first = marked(at: range.location) {
            // Typing over a selection takes the look of the text it replaces.
            source = first
        } else if startsLine, end < length, !isLineBreak(at: end), let after {
            source = after
        } else {
            source = before
        }
        guard let source else { return ([], nil) }

        var link = RichTextBridge.extractLink(from: source)
        if link != nil {
            let linkBefore = before.flatMap(RichTextBridge.extractLink(from:))
            let linkAfter = after.flatMap(RichTextBridge.extractLink(from:))
            if linkBefore != link || linkAfter != link {
                link = nil
            }
        }
        return (RichTextBridge.extractStyles(from: source), link)
    }

    /// Gives the typing attributes Plum's marker and look before text is typed, when UIKit has
    /// worked them out from the text.
    private func prepareTypingAttributes() {
        if let picked = pickedTyping, selectedRange == NSRange(location: picked.caret, length: 0) {
            typingAttributes = attributes(for: picked.styles, link: picked.link)
            return
        }
        guard typingAttributes[.plumStyleFlags] == nil else { return }
        let typing = stylesAndLink(forTextInsertedAt: selectedRange)
        typingAttributes = attributes(for: typing.styles, link: typing.link)
    }

    /// Picks the styles of the text typed next at the caret.
    private func pickTyping(_ styles: TextStyleFlags, link: String? = nil) {
        pickedTyping = (styles, link, selectedRange.location)
        typingAttributes = attributes(for: styles, link: link)
    }

    /// Text that arrives without Plum's marker did not come through `insertText`: dictation, an
    /// autocorrection, a keyboard suggestion. It takes the styles of the text it joins.
    private func adoptUnmarkedText(in range: NSRange) {
        var unmarked: [NSRange] = []
        textStorage.enumerateAttribute(.plumStyleFlags, in: range, options: []) { value, subRange, _ in
            if value == nil {
                unmarked.append(subRange)
            }
        }
        for subRange in unmarked {
            // As if the text were not there yet, and about to be typed at this spot.
            let typing = stylesAndLink(forTextInsertedAt: NSRange(location: subRange.location, length: 0))
            textStorage.setAttributes(attributes(for: typing.styles, link: typing.link), range: subRange)
        }
    }

    // MARK: - Editing Through the Text Input System

    /// Replaces characters the way the keyboard does, so the change undoes in step with the
    /// typing around it. The new text takes `attributes`.
    private func replaceCharacters(in range: NSRange, with string: String, attributes: [NSAttributedString.Key: Any]? = nil) {
        guard let start = position(from: beginningOfDocument, offset: range.location),
              let end = position(from: start, offset: range.length),
              let textRange = textRange(from: start, to: end) else { return }
        replace(textRange, withText: string)

        let inserted = NSRange(location: range.location, length: (string as NSString).length)
        if let attributes, inserted.length > 0, NSMaxRange(inserted) <= textStorage.length {
            textStorage.setAttributes(attributes, range: inserted)
        }
        selectedRange = NSRange(location: NSMaxRange(inserted), length: 0)
    }

    /// Changes the styles of `range` in place and makes the change undoable. The characters
    /// stay as they are, so the text view's own undo steps on either side still apply.
    private func restyle(_ range: NSRange, _ change: (NSTextStorage) -> Void) {
        guard range.length > 0 else { return }
        let before = textStorage.attributedSubstring(from: range)
        textStorage.beginEditing()
        change(textStorage)
        textStorage.endEditing()
        registerUndo(restoring: before, at: range.location)
    }

    private func registerUndo(restoring styled: NSAttributedString, at location: Int) {
        undoManager?.registerUndo(withTarget: self) { view in
            let range = NSRange(location: location, length: styled.length)
            guard NSMaxRange(range) <= view.textStorage.length else { return }
            let current = view.textStorage.attributedSubstring(from: range)
            view.textStorage.replaceCharacters(in: range, with: styled)
            view.registerUndo(restoring: current, at: location)
        }
        undoManager?.setActionName("Style")
    }

    // MARK: - Formatting

    func toggleStyleFlag(_ flag: TextStyleFlags) {
        if flag == .heading {
            toggleHeading()
            return
        }
        let range = selectedRange

        if range.length == 0 {
            let typing = typingStylesAndLink
            pickTyping(typing.styles.symmetricDifference(flag), link: typing.link)
            noteDelegate?.noteTextViewDidChangeTypingStyles(self)
            return
        }

        // The style comes off only when the whole selection already has it.
        var allHaveFlag = true
        textStorage.enumerateAttributes(in: range, options: []) { attrs, _, stop in
            if !RichTextBridge.extractStyles(from: attrs).contains(flag) {
                allHaveFlag = false
                stop.pointee = true
            }
        }
        let shouldEnable = !allHaveFlag

        restyle(range) { storage in
            var updates: [(NSRange, TextStyleFlags, String?)] = []
            storage.enumerateAttributes(in: range, options: []) { attrs, subRange, _ in
                var styles = RichTextBridge.extractStyles(from: attrs)
                if shouldEnable {
                    styles.insert(flag)
                } else {
                    styles.remove(flag)
                }
                updates.append((subRange, styles, RichTextBridge.extractLink(from: attrs)))
            }
            for (subRange, styles, link) in updates {
                storage.setAttributes(attributes(for: styles, link: link), range: subRange)
            }
        }
        noteDelegate?.noteTextViewDidChangeTypingStyles(self)
    }

    /// Toggles the heading style for every line the selection touches. A heading is a style of
    /// a whole line, so a caret anywhere on a line is enough to switch that line.
    func toggleHeading() {
        let text = textStorage.mutableString
        let lines = text.paragraphRange(for: selectedRange)

        // The text of each touched line, without its line break. An empty line has none.
        var lineTexts: [NSRange] = []
        text.enumerateSubstrings(in: lines, options: [.byParagraphs, .substringNotRequired]) { _, lineText, _, _ in
            if lineText.length > 0 {
                lineTexts.append(lineText)
            }
        }

        let typing = typingStylesAndLink
        var styles = typing.styles

        // An empty line has nothing to restyle yet, so the text typed next takes the style.
        var makeHeading = !styles.contains(.heading)
        if !lineTexts.isEmpty {
            var isAllHeading = true
            for lineText in lineTexts where isAllHeading {
                textStorage.enumerateAttributes(in: lineText, options: []) { attrs, _, stop in
                    if !RichTextBridge.extractStyles(from: attrs).contains(.heading) {
                        isAllHeading = false
                        stop.pointee = true
                    }
                }
            }
            makeHeading = !isAllHeading

            let selected = selectedRange
            restyle(lines) { storage in
                for lineText in lineTexts {
                    RichTextBridge.setHeading(makeHeading, in: lineText, of: storage, colors: themeColors, typography: typography)
                }
            }
            selectedRange = selected
        }

        // Text typed next matches the line's new style.
        if makeHeading {
            styles.insert(.heading)
            styles.remove(.code)
        } else {
            styles.remove(.heading)
        }
        pickTyping(styles, link: typing.link)
        noteDelegate?.noteTextViewDidChangeTypingStyles(self)
    }

    // MARK: - Lists

    private typealias ListLine = (start: Int, indent: String, item: ListItemPrefix?)

    /// The lines of the selection that a list is made of or taken off: each one with text,
    /// or the caret's own line when it has none yet.
    private var selectedListLines: [ListLine] {
        let text = textStorage.string as NSString
        let touched = text.lineRange(for: selectedRange)
        var lines: [ListLine] = []
        var blank: ListLine?
        var start = touched.location
        repeat {
            let lineRange = text.lineRange(for: NSRange(location: start, length: 0))
            let line = text.substring(with: lineRange).trimmingCharacters(in: .newlines)
            let indent = String(line.prefix(while: { $0 == " " || $0 == "\t" }))
            let item = ListItemPrefix(line: line)
            if item != nil || indent.count < line.count {
                lines.append((lineRange.location, indent, item))
            } else if blank == nil {
                blank = (lineRange.location, indent, nil)
            }
            start = NSMaxRange(lineRange)
        } while start < NSMaxRange(touched)

        if lines.isEmpty, let blank {
            lines.append(blank)
        }
        return lines
    }

    /// The kind of list every selected line is an item of, for the format bar. Nil when one
    /// of them is not an item, or they are of both kinds.
    var selectedListKind: ListKind? {
        var shared: ListKind?
        for line in selectedListLines {
            guard let marker = line.item?.marker else { return nil }
            let kind: ListKind = marker == .bullet ? .bulleted : .numbered
            guard shared == nil || shared == kind else { return nil }
            shared = kind
        }
        return shared
    }

    /// Makes the selected lines items of a `kind` list, or takes their markers off when they
    /// already are.
    func toggleList(_ kind: ListKind) {
        setList(selectedListKind == kind ? nil : kind)
    }

    /// Makes the selected lines items of a `kind` list, or with nil takes their markers off.
    /// Numbers run on from a numbered item on the line above.
    func setList(_ kind: ListKind?) {
        let lines = selectedListLines
        let text = textStorage.string as NSString
        let selection = selectedRange
        let typing = typingStylesAndLink

        var number = 1
        if kind == .numbered, let first = lines.first, first.start > 0 {
            let above = text.lineRange(for: NSRange(location: first.start - 1, length: 0))
            if let item = ListItemPrefix(line: text.substring(with: above)),
               item.indent == first.indent, case .number(let last) = item.marker {
                number = last + 1
            }
        }

        // Each line's indent and marker, and what goes in their place.
        var edits: [(range: NSRange, prefix: String, isHeading: Bool)] = []
        for line in lines {
            let old = line.item?.text ?? line.indent
            let new: String
            switch kind {
            case .numbered:
                new = ListItemPrefix(indent: line.indent, marker: .number(number)).text
                number += 1
            case .bulleted:
                new = ListItemPrefix(indent: line.indent, marker: .bullet).text
            case nil:
                new = line.indent
            }
            guard new != old else { continue }

            // A marker on a heading's line is part of the heading. On a line with no text
            // yet, that is for the text about to be typed to say.
            let range = NSRange(location: line.start, length: old.utf16.count)
            var styles = typing.styles
            let textStart = NSMaxRange(range)
            if textStart < text.length, !CharacterSet.newlines.contains(UnicodeScalar(text.character(at: textStart)) ?? " ") {
                styles = RichTextBridge.extractStyles(from: textStorage.attributes(at: textStart, effectiveRange: nil))
            }
            edits.append((range, new, styles.contains(.heading)))
        }
        guard !edits.isEmpty else { return }

        // Where a place in the text is once the edits are made. A place in a marker that is
        // replaced comes out just after the new one.
        func moved(_ position: Int) -> Int {
            var shift = 0
            for edit in edits {
                let newLength = edit.prefix.utf16.count
                if position >= NSMaxRange(edit.range) {
                    shift += newLength - edit.range.length
                } else if position >= edit.range.location {
                    return edit.range.location + shift + newLength
                } else {
                    break
                }
            }
            return position + shift
        }
        let start = moved(selection.location)
        let end = moved(NSMaxRange(selection))

        // Last line first, so the ranges above an edit still point at their lines.
        for edit in edits.reversed() {
            replaceCharacters(in: edit.range, with: edit.prefix, attributes: attributes(for: edit.isHeading ? .heading : []))
        }
        selectedRange = NSRange(location: start, length: end - start)
        if selection.length == 0 {
            // The text typed next keeps the styles it was going to have.
            pickTyping(typing.styles, link: typing.link)
        }
        noteDelegate?.noteTextViewDidChangeTypingStyles(self)
    }

    /// Asks for a URL and links the selection to it, or with nothing selected inserts the URL
    /// as a link. A blank answer takes the link off.
    func promptForLink(presenter: UIViewController) {
        let range = selectedRange
        let existing: String
        if range.length > 0 {
            existing = RichTextBridge.extractLink(from: textStorage.attributes(at: range.location, effectiveRange: nil)) ?? ""
        } else {
            existing = RichTextBridge.extractLink(from: typingAttributes) ?? ""
        }

        let alert = UIAlertController(
            title: existing.isEmpty ? "Add Link" : "Edit Link",
            message: range.length > 0 ? "Enter a URL for the selected text. Leave blank to remove the link." : "Enter a URL to insert.",
            preferredStyle: .alert
        )
        alert.addTextField { field in
            field.placeholder = "https://example.com"
            field.text = existing
            field.keyboardType = .URL
            field.autocapitalizationType = .none
            field.autocorrectionType = .no
            field.clearButtonMode = .whileEditing
        }
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel) { [weak self] _ in
            self?.becomeFirstResponder()
        })
        let apply = UIAlertAction(title: "Apply", style: .default) { [weak self, weak alert] _ in
            guard let self else { return }
            var url = alert?.textFields?.first?.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if !url.isEmpty, !url.contains("://") {
                url = "https://" + url
            }
            self.becomeFirstResponder()
            self.applyLink(url.isEmpty ? nil : url, to: range)
        }
        alert.addAction(apply)
        // Return on the keyboard applies.
        alert.preferredAction = apply
        presenter.present(alert, animated: true)
    }

    private func applyLink(_ link: String?, to range: NSRange) {
        guard NSMaxRange(range) <= textStorage.length else { return }
        if range.length == 0 {
            guard let link else { return }
            replaceCharacters(in: range, with: link, attributes: attributes(for: [], link: link))
            pickTyping([])
            return
        }
        restyle(range) { storage in
            var updates: [(NSRange, TextStyleFlags)] = []
            storage.enumerateAttributes(in: range, options: []) { attrs, subRange, _ in
                updates.append((subRange, RichTextBridge.extractStyles(from: attrs)))
            }
            for (subRange, styles) in updates {
                storage.setAttributes(attributes(for: styles, link: link), range: subRange)
            }
        }
        selectedRange = NSRange(location: NSMaxRange(range), length: 0)
    }

    // MARK: - Caret and Selection Height

    /// UIKit draws the caret as tall as its line together with the line and paragraph spacing
    /// around it, so with wide spacing it hangs far below the text. This keeps it to the text.
    override func caretRect(for position: UITextPosition) -> CGRect {
        var rect = super.caretRect(for: position)
        guard !rect.isNull, !rect.isInfinite else { return rect }

        if let span = textSpan(ofLineAt: rect.midY, x: rect.midX) {
            rect.origin.y = span.lowerBound
            rect.size.height = span.upperBound - span.lowerBound
        } else if let font = typingAttributes[.font] as? UIFont {
            // Below the last line, where the next character typed starts a new one.
            rect.size.height = min(rect.height, font.lineHeight)
        }
        return rect
    }

    /// The same for a selection. UIKit gives the highlight as rectangles, and each handle as
    /// one more with no width, as tall as its line and the spacing around it. The handles are
    /// kept to the text of their lines, as the caret is, and the highlight starts at the top
    /// of its first line's text and stops at the bottom of its last line's. Between its lines
    /// the highlight stays one unbroken block.
    override func selectionRects(for range: UITextRange) -> [UITextSelectionRect] {
        let rects = super.selectionRects(for: range)
        let isHandle = { (rect: UITextSelectionRect) in rect.containsStart || rect.containsEnd }
        let highlight = rects.filter { !isHandle($0) && !$0.rect.isNull && !$0.rect.isInfinite }
        let highlightTop = highlight.map(\.rect.minY).min()
        let highlightBottom = highlight.map(\.rect.maxY).max()

        return rects.map { original in
            let frame = original.rect
            guard !frame.isNull, !frame.isInfinite else { return original }
            // A little way in from each edge, to be on the line and not on the one next to it.
            let reach = min(frame.height / 2, 6)
            var top = frame.minY
            var bottom = frame.maxY
            if isHandle(original) || frame.minY == highlightTop,
               let span = textSpan(ofLineAt: frame.minY + reach, x: frame.minX) {
                top = max(top, span.lowerBound)
            }
            if isHandle(original) || frame.maxY == highlightBottom,
               let span = textSpan(ofLineAt: frame.maxY - reach, x: frame.maxX) {
                bottom = min(bottom, span.upperBound)
            }
            guard bottom > top, top != frame.minY || bottom != frame.maxY else { return original }
            return TrimmedSelectionRect(
                original,
                rect: CGRect(x: frame.minX, y: top, width: frame.width, height: bottom - top)
            )
        }
    }

    /// `RichTextBridge.textSpan` for a point in this view's coordinates, and back in them.
    private func textSpan(ofLineAt y: CGFloat, x: CGFloat) -> ClosedRange<CGFloat>? {
        let inset = textContainerInset
        let point = CGPoint(x: x - inset.left, y: y - inset.top)
        guard let span = RichTextBridge.textSpan(ofLineAt: point, in: textContainer) else { return nil }
        return (span.lowerBound + inset.top)...(span.upperBound + inset.top)
    }

    // The edit menu's Format items and ⌘B, ⌘I, ⌘U on a hardware keyboard arrive here.
    override func toggleBoldface(_ sender: Any?) { toggleStyleFlag(.bold) }
    override func toggleItalics(_ sender: Any?) { toggleStyleFlag(.italic) }
    override func toggleUnderline(_ sender: Any?) { toggleStyleFlag(.underline) }

    // MARK: - Copy and Paste (Plum's Styles for Notes, Colorless Rich Text for Other Apps)

    private static func write(_ text: NSAttributedString, to pasteboard: UIPasteboard = .general) {
        var item: [String: Any] = [UTType.utf8PlainText.identifier: text.string]
        if let own = try? JSONEncoder().encode(RichTextBridge.document(from: text)) {
            item[RichTextBridge.clipboardType] = own
        }
        if let rtf = RichTextBridge.rtfWithoutColors(text) {
            item[UTType.rtf.identifier] = rtf
        }
        pasteboard.items = [item]
    }

    override func copy(_ sender: Any?) {
        guard selectedRange.length > 0 else { return }
        Self.write(textStorage.attributedSubstring(from: selectedRange))
    }

    override func cut(_ sender: Any?) {
        guard selectedRange.length > 0 else { return }
        let selection = textStorage.attributedSubstring(from: selectedRange)
        replaceCharacters(in: selectedRange, with: "")
        Self.write(selection)
    }

    /// Copies the whole note to the clipboard, as Select All then Copy would.
    func copyNote() {
        guard textStorage.length > 0 else { return }
        Self.write(textStorage)
    }

    /// Deletes everything in the note as one step that Undo brings back.
    func clearNote() {
        guard textStorage.length > 0 else { return }
        replaceCharacters(in: NSRange(location: 0, length: textStorage.length), with: "")
        pickTyping([])
    }

    override func paste(_ sender: Any?) {
        let pasteboard = UIPasteboard.general
        if let data = pasteboard.data(forPasteboardType: RichTextBridge.clipboardType),
           let document = try? JSONDecoder().decode(RichTextDocument.self, from: data) {
            insert(document)
        } else if let data = pasteboard.data(forPasteboardType: UTType.rtf.identifier),
                  let rich = try? NSAttributedString(
                      data: data,
                      options: [.documentType: NSAttributedString.DocumentType.rtf],
                      documentAttributes: nil
                  ) {
            insert(RichTextBridge.document(from: rich))
        } else if let plain = pasteboard.string {
            insert(RichTextDocument(plainText: plain))
        }
    }

    /// Replaces the selection with `document`, in this note's colors and the current typography.
    private func insert(_ document: RichTextDocument) {
        let pasted = RichTextBridge.attributedString(from: document, colors: themeColors, typography: typography)
        let range = selectedRange
        RichTextBridge.matchHeadings(of: pasted, toLinesAround: range, in: textStorage, colors: themeColors, typography: typography)
        replaceCharacters(in: range, with: pasted.string)

        // The characters went in through the keyboard's door; their styles follow.
        let inserted = NSRange(location: range.location, length: pasted.length)
        if NSMaxRange(inserted) <= textStorage.length, textStorage.attributedSubstring(from: inserted).string == pasted.string {
            textStorage.replaceCharacters(in: inserted, with: pasted)
            selectedRange = NSRange(location: NSMaxRange(inserted), length: 0)
        }
    }

    // MARK: - Typing: Smart Lists and Return

    override func insertText(_ text: String) {
        if text == "\n" {
            insertNewline()
            return
        }
        if smartListsEnabled, text == " ", convertTypedListMarker() {
            return
        }
        prepareTypingAttributes()
        insertTyped(text)
    }

    /// Inserts text as the keyboard does. The typed text then carries any picked styles, and
    /// the text after it follows from that, so the pick is used up.
    private func insertTyped(_ text: String) {
        super.insertText(text)
        pickedTyping = nil
    }

    /// A space typed after "-" or "*" at the start of a line turns the mark into a bullet.
    private func convertTypedListMarker() -> Bool {
        let selection = selectedRange
        guard selection.length == 0 else { return false }
        let text = textStorage.string as NSString
        let lineRange = text.lineRange(for: NSRange(location: selection.location, length: 0))
        let prefixLength = selection.location - lineRange.location
        guard prefixLength > 0 else { return false }

        let prefix = text.substring(with: NSRange(location: lineRange.location, length: prefixLength))
        let mark = prefix.trimmingCharacters(in: CharacterSet(charactersIn: " \t"))
        guard mark == "-" || mark == "*" else { return false }

        let indent = String(prefix.prefix(while: { $0 == " " || $0 == "\t" }))
        replaceCharacters(
            in: NSRange(location: lineRange.location, length: prefixLength),
            with: indent + "• ",
            attributes: plainAttributes
        )
        pickTyping([])
        return true
    }

    private func insertNewline() {
        if smartListsEnabled, insertNewlineInListItem() { return }

        // A heading does not carry over to a new line: after Return at the end of a heading,
        // typing continues as body text. Return in the middle or at the start of a heading
        // leaves the caret on heading text, which keeps its style.
        prepareTypingAttributes()
        let wasHeading = typingStyles.contains(.heading)
        insertTyped("\n")
        if wasHeading, caretIsOnEmptyLine {
            pickTyping([])
            noteDelegate?.noteTextViewDidChangeTypingStyles(self)
        }
    }

    /// True when the caret sits on a line with no text.
    private var caretIsOnEmptyLine: Bool {
        let text = textStorage.mutableString
        let caret = selectedRange.location
        let lineStart = text.paragraphRange(for: NSRange(location: min(caret, text.length), length: 0)).location
        guard lineStart < text.length else { return true }
        return CharacterSet.newlines.contains(UnicodeScalar(text.character(at: lineStart)) ?? " ")
    }

    /// Return in a list item, a line that starts with "• " or a number such as "1. ": starts the
    /// next item, or ends the list when the item has no text. Returns false, having done nothing,
    /// when the caret is not in the text of a list item.
    private func insertNewlineInListItem() -> Bool {
        let selection = selectedRange
        guard selection.length == 0 else { return false }

        let text = textStorage.string as NSString
        let lineRange = text.lineRange(for: NSRange(location: selection.location, length: 0))
        let lineText = text.substring(with: lineRange).trimmingCharacters(in: .newlines)
        guard let prefix = ListItemPrefix(line: lineText) else { return false }

        // With the caret before or inside the marker, Return is an ordinary line break.
        let prefixLength = prefix.text.utf16.count
        guard selection.location - lineRange.location >= prefixLength else { return false }

        let body = (lineText as NSString).substring(from: prefixLength).trimmingCharacters(in: .whitespaces)
        if body.isEmpty {
            // An empty item ends the list: remove its marker and stay on the line.
            replaceCharacters(in: NSRange(location: lineRange.location, length: selection.location - lineRange.location), with: "")
            pickTyping([])
            return true
        }

        let next = prefix.next
        insertTyped("\n")
        pickTyping([])
        insertTyped(next.text)
        if case .number(let number) = next.marker {
            renumberListItems(belowLineAt: selectedRange.location, indent: next.indent, startingAt: number)
        }
        return true
    }

    /// After an item numbered `number` is inserted, the items below it that carried on from that
    /// number each move up by one, so the list does not repeat a number. Items that were not in
    /// sequence are left as written.
    private func renumberListItems(belowLineAt location: Int, indent: String, startingAt number: Int) {
        let text = textStorage.string as NSString
        var edits: [(range: NSRange, replacement: String)] = []
        var expected = number
        var lineStart = NSMaxRange(text.lineRange(for: NSRange(location: location, length: 0)))

        while lineStart < text.length {
            let lineRange = text.lineRange(for: NSRange(location: lineStart, length: 0))
            guard let item = ListItemPrefix(line: text.substring(with: lineRange)),
                  item.indent == indent, item.marker == .number(expected) else { break }
            edits.append((NSRange(location: lineRange.location + indent.utf16.count, length: "\(expected)".utf16.count), "\(expected + 1)"))
            expected += 1
            lineStart = NSMaxRange(lineRange)
        }

        // Last item first, so the ranges above an edit still point at their digits.
        let caret = selectedRange
        for edit in edits.reversed() {
            replaceCharacters(in: edit.range, with: edit.replacement, attributes: plainAttributes)
        }
        selectedRange = caret
    }

    // MARK: - UITextViewDelegate

    func textViewDidChangeSelection(_ textView: UITextView) {
        if let picked = pickedTyping, selectedRange != NSRange(location: picked.caret, length: 0) {
            pickedTyping = nil
        }
        noteDelegate?.noteTextViewDidChangeTypingStyles(self)
    }

    func textViewDidBeginEditing(_ textView: UITextView) {
        noteDelegate?.noteTextViewDidChangeEditing(self)
    }

    func textViewDidEndEditing(_ textView: UITextView) {
        noteDelegate?.noteTextViewDidChangeEditing(self)
    }

    // MARK: - NSTextStorageDelegate

    func textStorage(
        _ textStorage: NSTextStorage,
        didProcessEditing editedMask: NSTextStorage.EditActions,
        range editedRange: NSRange,
        changeInLength delta: Int
    ) {
        // Not while an input method is composing: the text is still the keyboard's to style.
        if editedMask.contains(.editedCharacters), !isProgrammaticUpdate, markedTextRange == nil {
            adoptUnmarkedText(in: editedRange)
        }
        RichTextBridge.removeHeadingFromLineBreaks(in: textStorage, range: editedRange, colors: themeColors, typography: typography)
        RichTextBridge.fitParagraphSpacing(in: textStorage, range: editedRange, typography: typography)
        if !isProgrammaticUpdate {
            noteDelegate?.noteTextViewDidChangeContent(self)
        }
    }
}


/// A selection rectangle UIKit made, with another frame.
private final class TrimmedSelectionRect: UITextSelectionRect {
    private let original: UITextSelectionRect
    private let frame: CGRect

    init(_ original: UITextSelectionRect, rect: CGRect) {
        self.original = original
        self.frame = rect
    }

    override var rect: CGRect { frame }
    override var writingDirection: NSWritingDirection { original.writingDirection }
    override var containsStart: Bool { original.containsStart }
    override var containsEnd: Bool { original.containsEnd }
    override var isVertical: Bool { original.isVertical }
}
