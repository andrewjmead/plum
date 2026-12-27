import AppKit
import Foundation
import PlumCore

@MainActor
public protocol PlumTextViewCommandDelegate: AnyObject {
    func plumTextViewDidChangeContent(_ textView: PlumTextView, slotIndex: Int)
    func plumTextView(_ textView: PlumTextView, didRequestSelectSlot index: Int)
    func plumTextViewDidRequestSelectNextSlot(_ textView: PlumTextView)
    func plumTextViewDidRequestSelectPreviousSlot(_ textView: PlumTextView)
    func plumTextViewDidRequestSelectFirstEmptySlot(_ textView: PlumTextView)
    func plumTextViewDidRequestToggleFloating(_ textView: PlumTextView)
    func plumTextViewDidRequestOpenSettings(_ textView: PlumTextView)
    func plumTextViewDidRequestHideWindow(_ textView: PlumTextView)
}

/// Fast, native AppKit rich-text editor tuned for Plum's 7 colored notes.
/// Keeps all formatting semantic so tinted headings and bold text follow the active note's palette
/// and adapt instantaneously to Light/Dark mode and font size changes.
public final class PlumTextView: NSTextView, NSLayoutManagerDelegate, NSTextStorageDelegate {
    public let slotIndex: Int
    public weak var commandDelegate: PlumTextViewCommandDelegate?
    public var shortcutResolver: ((NSEvent) -> EditorShortcutAction?)?

    public private(set) var themeColors: NoteThemeColors
    public private(set) var typography: EditorTypography
    /// Typing "- " or "* " starts a bullet list, and Return continues bullet and numbered lists.
    public var smartListsEnabled: Bool = true
    public var escapeHidesWindow: Bool = true

    /// Underline misspelled words as you type.
    public var checksSpelling: Bool = true {
        didSet { if checksSpelling != oldValue { applyTextChecking() } }
    }

    /// Underline grammar mistakes as you type.
    public var checksGrammar: Bool = true {
        didSet { if checksGrammar != oldValue { applyTextChecking() } }
    }

    /// Extra space below the last line of text (clears bottom fade + dock normally,
    /// or up to `viewportHeight - 56` with Virtual Space) without shrinking NSScrollView's scroller track.
    public var extraBottomPadding: CGFloat = 112 {
        didSet {
            if abs(extraBottomPadding - oldValue) > 0.5 {
                updateDocumentHeight()
            }
        }
    }

    /// Vertical safe insets keeping the active caret line cleanly outside top/bottom scroll fades.
    public var safeTopInset: CGFloat = 34
    public var safeBottomInset: CGFloat = 112

    public var minimumViewportHeight: CGFloat = 442 {
        didSet {
            if abs(minimumViewportHeight - oldValue) > 0.5 {
                updateDocumentHeight()
            }
        }
    }

    private var isProgrammaticUpdate = false
    private var isUpdatingDocumentHeight = false

    public init(
        slotIndex: Int,
        colors: NoteThemeColors,
        typography: EditorTypography
    ) {
        self.slotIndex = slotIndex
        self.themeColors = colors
        self.typography = typography

        let textStorage = NSTextStorage()
        let layoutManager = NSLayoutManager()
        textStorage.addLayoutManager(layoutManager)
        let textContainer = NSTextContainer(size: NSSize(width: 400, height: CGFloat.greatestFiniteMagnitude))
        textContainer.widthTracksTextView = true
        layoutManager.addTextContainer(textContainer)

        super.init(frame: .zero, textContainer: textContainer)
        layoutManager.delegate = self
        textStorage.delegate = self
        configureEditor()
        applyTheme(colors: colors, typography: typography, restyleStorage: false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func configureEditor() {
        isEditable = true
        isSelectable = true
        isRichText = true
        importsGraphics = false
        allowsUndo = true
        usesFontPanel = false
        usesRuler = false
        isAutomaticQuoteSubstitutionEnabled = false
        isAutomaticDashSubstitutionEnabled = false
        isAutomaticTextReplacementEnabled = true
        isAutomaticSpellingCorrectionEnabled = false
        applyTextChecking()
        isAutomaticLinkDetectionEnabled = true
        isVerticallyResizable = false
        isHorizontallyResizable = false
        autoresizingMask = [.width]
        maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        minSize = NSSize(width: 0, height: 0)
        textContainerInset = NSSize(width: 24, height: 28)
        drawsBackground = false
        backgroundColor = .clear
    }

    public func updateDocumentHeight() {
        guard !isUpdatingDocumentHeight,
              let layoutManager,
              let textContainer else { return }
        isUpdatingDocumentHeight = true
        defer { isUpdatingDocumentHeight = false }

        layoutManager.ensureLayout(for: textContainer)
        let usedHeight = ceil(layoutManager.usedRect(for: textContainer).height)
        let topInset = textContainerInset.height
        let contentWithOverscroll = topInset + usedHeight + extraBottomPadding
        let targetHeight = max(minimumViewportHeight, contentWithOverscroll)

        if abs(frame.height - targetHeight) > 0.5 {
            super.setFrameSize(NSSize(width: frame.width, height: targetHeight))
        }
    }

    public override func setFrameSize(_ newSize: NSSize) {
        let widthChanged = abs(newSize.width - frame.width) > 0.5

        // AppKit scrolls the caret into view whenever a text view is resized. That helps while
        // the user drags the window's edge, but the layout pass that first sizes the window
        // would use it to push the visible note's first line under the top fade. Outside a
        // live resize, keep the scroll position where it was.
        let clipView = inLiveResize ? nil : enclosingScrollView?.contentView
        let scrollOrigin = clipView?.bounds.origin
        super.setFrameSize(newSize)
        if let clipView, let scrollOrigin, clipView.bounds.origin != scrollOrigin {
            let restored = clipView.constrainBoundsRect(NSRect(origin: scrollOrigin, size: clipView.bounds.size))
            clipView.scroll(to: restored.origin)
            enclosingScrollView?.reflectScrolledClipView(clipView)
        }

        if widthChanged && !isUpdatingDocumentHeight {
            updateDocumentHeight()
        }
    }

    public func layoutManager(
        _ layoutManager: NSLayoutManager,
        didCompleteLayoutFor textContainer: NSTextContainer?,
        atEnd layoutFinishedFlag: Bool
    ) {
        if layoutFinishedFlag {
            updateDocumentHeight()
        }
    }

    public override func setSelectedRanges(
        _ ranges: [NSValue],
        affinity: NSSelectionAffinity,
        stillSelecting stillSelectingFlag: Bool
    ) {
        let previous = selectedRange()
        super.setSelectedRanges(ranges, affinity: affinity, stillSelecting: stillSelectingFlag)
        guard !isProgrammaticUpdate, !stillSelectingFlag else { return }
        if selectedRange() != previous {
            ensureCaretInUnfadedZone()
        }
    }

    // MARK: - Spelling & Grammar

    /// AppKit checks grammar only as part of checking spelling, so the checker runs when
    /// either is wanted, and `handleTextCheckingResults` drops the spelling results when only
    /// grammar is.
    private func applyTextChecking() {
        // Turning the checker off clears the marks it has drawn.
        isContinuousSpellCheckingEnabled = false
        isGrammarCheckingEnabled = checksGrammar
        isContinuousSpellCheckingEnabled = checksSpelling || checksGrammar

        // Turned back on, the checker only looks at text as it is edited, so text already in
        // the note is checked here. Only these two kinds are asked for: the others, such as
        // text replacement, would change the note.
        guard isContinuousSpellCheckingEnabled, let length = textStorage?.length, length > 0 else { return }
        var kinds: NSTextCheckingResult.CheckingType = .spelling
        if checksGrammar {
            kinds.insert(.grammar)
        }
        checkText(in: NSRange(location: 0, length: length), types: kinds.rawValue, options: [:])
    }

    public override func handleTextCheckingResults(
        _ results: [NSTextCheckingResult],
        forRange range: NSRange,
        types checkingTypes: NSTextCheckingTypes,
        options: [NSSpellChecker.OptionKey: Any] = [:],
        orthography: NSOrthography,
        wordCount: Int
    ) {
        let wanted = checksSpelling ? results : results.filter { $0.resultType != .spelling }
        super.handleTextCheckingResults(
            wanted,
            forRange: range,
            types: checkingTypes,
            options: options,
            orthography: orthography,
            wordCount: wordCount
        )
    }

    // MARK: - Pointer

    /// A text view shows its I-beam wherever its frame reaches, also under the drag strips and
    /// the bottom bar that lie over it. Those set their own pointer, so stay out of the way
    /// unless the pointer is over the editor itself.
    private func pointerIsOverEditor(_ event: NSEvent) -> Bool {
        guard let contentView = window?.contentView, let scrollView = enclosingScrollView else { return true }
        let point = contentView.superview?.convert(event.locationInWindow, from: nil) ?? event.locationInWindow
        guard let hit = contentView.hitTest(point) else { return false }
        return hit.isDescendant(of: scrollView)
    }

    public override func mouseEntered(with event: NSEvent) {
        // Sent also when a note is shown under a pointer that is not moving, as when the
        // dock is scrubbed.
        guard pointerIsOverEditor(event) else { return }
        super.mouseEntered(with: event)
    }

    public override func mouseMoved(with event: NSEvent) {
        guard pointerIsOverEditor(event) else { return }
        super.mouseMoved(with: event)
    }

    public override func cursorUpdate(with event: NSEvent) {
        guard pointerIsOverEditor(event) else { return }
        super.cursorUpdate(with: event)
    }

    public override func scrollRangeToVisible(_ range: NSRange) {
        super.scrollRangeToVisible(range)
        guard !isProgrammaticUpdate else { return }
        ensureCaretInUnfadedZone()
    }

    /// Ensures the line containing the caret sits cleanly inside the unfaded reading area
    /// (below the top fade and above the bottom fade / floating dock).
    public func ensureCaretInUnfadedZone() {
        guard let scrollView = enclosingScrollView,
              let lineRect = caretLineRectInView() else { return }

        let clipView = scrollView.contentView
        let viewportHeight = clipView.bounds.height
        guard viewportHeight > 40 else { return }

        let topMargin = min(safeTopInset, max(0, (viewportHeight - lineRect.height) * 0.3))
        let bottomMargin = min(safeBottomInset, max(0, viewportHeight - topMargin - lineRect.height - 8))

        let visibleMinY = clipView.bounds.minY + topMargin
        let visibleMaxY = clipView.bounds.maxY - bottomMargin
        let maxScrollY = max(0, frame.height - viewportHeight)

        var targetY: CGFloat?
        if lineRect.maxY > visibleMaxY {
            targetY = min(maxScrollY, lineRect.maxY - (viewportHeight - bottomMargin))
        } else if lineRect.minY < visibleMinY {
            targetY = max(0, lineRect.minY - topMargin)
        }

        if let targetY, abs(targetY - clipView.bounds.origin.y) > 0.5 {
            clipView.scroll(to: NSPoint(x: clipView.bounds.origin.x, y: targetY))
            scrollView.reflectScrolledClipView(clipView)
        }
    }

    private func caretLineRectInView() -> NSRect? {
        guard let layoutManager, let textContainer else { return nil }
        layoutManager.ensureLayout(for: textContainer)

        let storageLen = textStorage?.length ?? 0
        let sel = selectedRange()
        let loc = min(sel.location, storageLen)
        let origin = textContainerOrigin

        var rect: NSRect
        if loc == storageLen && layoutManager.extraLineFragmentRect.height > 0 {
            rect = layoutManager.extraLineFragmentRect
        } else if storageLen == 0 {
            rect = NSRect(x: 0, y: 0, width: 2, height: max(20, typography.fontSize * 1.45))
        } else {
            let safeCharIdx = min(loc, storageLen - 1)
            let glyphIdx = layoutManager.glyphIndexForCharacter(at: safeCharIdx)
            rect = layoutManager.lineFragmentRect(forGlyphAt: glyphIdx, effectiveRange: nil)
        }

        rect.origin.x += origin.x
        rect.origin.y += origin.y
        return rect
    }

    public func applyTheme(
        colors: NoteThemeColors,
        typography: EditorTypography,
        restyleStorage: Bool = true
    ) {
        self.themeColors = colors
        self.typography = typography

        drawsBackground = false
        backgroundColor = .clear
        insertionPointColor = colors.caretColor.nsColor
        selectedTextAttributes = [
            .backgroundColor: colors.selectionTint.nsColor
        ]
        linkTextAttributes = [
            .foregroundColor: colors.linkText.nsColor,
            .underlineStyle: NSUnderlineStyle.single.rawValue,
            .cursor: NSCursor.pointingHand
        ]

        if restyleStorage, let storage = textStorage {
            isProgrammaticUpdate = true
            RichTextBridge.restyleInPlace(
                textStorage: storage,
                colors: colors,
                typography: typography
            )
            isProgrammaticUpdate = false
            updateDocumentHeight()
        }

        // Refresh typing attributes while preserving active inline flags (e.g. bold caret).
        let currentStyles = RichTextBridge.extractStyles(from: typingAttributes)
        let currentLink = RichTextBridge.extractLink(from: typingAttributes)
        typingAttributes = RichTextBridge.attributes(
            for: currentStyles,
            link: currentLink,
            colors: colors,
            typography: typography
        )
    }

    public func loadDocument(_ document: RichTextDocument) {
        guard let storage = textStorage else { return }
        let selected = selectedRange()

        isProgrammaticUpdate = true
        let hydrated = RichTextBridge.attributedString(
            from: document,
            colors: themeColors,
            typography: typography
        )
        storage.setAttributedString(hydrated)
        let clampedLoc = min(selected.location, storage.length)
        let clampedLen = min(selected.length, max(0, storage.length - clampedLoc))
        setSelectedRange(NSRange(location: clampedLoc, length: clampedLen))
        typingAttributes = RichTextBridge.attributes(
            for: [],
            colors: themeColors,
            typography: typography
        )
        isProgrammaticUpdate = false
        updateDocumentHeight()
    }

    public func exportDocument() -> RichTextDocument {
        guard let storage = textStorage else { return .empty }
        return RichTextBridge.document(from: storage)
    }

    /// True when the editor holds nothing but whitespace, matching `RichTextDocument.isEmpty`
    /// without exporting the note. Stops at the first visible character.
    public var isBlank: Bool {
        guard let storage = textStorage else { return true }
        return storage.mutableString.rangeOfCharacter(from: Self.visibleCharacters).location == NSNotFound
    }

    private static let visibleCharacters = CharacterSet.whitespacesAndNewlines.inverted

    public override func didChangeText() {
        super.didChangeText()
        updateDocumentHeight()
        guard !isProgrammaticUpdate else { return }
        ensureCaretInUnfadedZone()
        commandDelegate?.plumTextViewDidChangeContent(self, slotIndex: slotIndex)
    }

    // MARK: - Formatting Actions

    public func toggleStyleFlag(_ flag: TextStyleFlags) {
        if flag == .heading {
            toggleHeading()
            return
        }
        guard let storage = textStorage else { return }
        let range = selectedRange()

        if range.length == 0 {
            var current = RichTextBridge.extractStyles(from: typingAttributes)
            if current.contains(flag) {
                current.remove(flag)
            } else {
                current.insert(flag)
                if flag == .heading {
                    current.remove(.code)
                }
            }
            let currentLink = RichTextBridge.extractLink(from: typingAttributes)
            typingAttributes = RichTextBridge.attributes(
                for: current,
                link: currentLink,
                colors: themeColors,
                typography: typography
            )
            return
        }

        // Determine if entire selection already has the flag enabled.
        var allHaveFlag = true
        storage.enumerateAttributes(in: range, options: []) { attrs, _, stop in
            let styles = RichTextBridge.extractStyles(from: attrs)
            if !styles.contains(flag) {
                allHaveFlag = false
                stop.pointee = true
            }
        }

        let shouldEnable = !allHaveFlag
        guard shouldChangeText(in: range, replacementString: nil) else { return }

        var updates: [(NSRange, TextStyleFlags, String?)] = []
        storage.enumerateAttributes(in: range, options: []) { attrs, subRange, _ in
            var styles = RichTextBridge.extractStyles(from: attrs)
            if shouldEnable {
                styles.insert(flag)
                if flag == .heading { styles.remove(.code) }
            } else {
                styles.remove(flag)
            }
            updates.append((subRange, styles, RichTextBridge.extractLink(from: attrs)))
        }

        storage.beginEditing()
        for (subRange, styles, link) in updates {
            let newAttrs = RichTextBridge.attributes(
                for: styles,
                link: link,
                colors: themeColors,
                typography: typography
            )
            storage.setAttributes(newAttrs, range: subRange)
        }
        storage.endEditing()
        didChangeText()
    }

    /// Toggles the heading style for every line the selection touches. A heading is a style of
    /// a whole line, so a caret anywhere on a line is enough to switch that line.
    public func toggleHeading() {
        guard let storage = textStorage else { return }
        let text = storage.mutableString
        let lines = text.paragraphRange(for: selectedRange())

        // The text of each touched line, without its line break. An empty line has none.
        var lineTexts: [NSRange] = []
        text.enumerateSubstrings(in: lines, options: [.byParagraphs, .substringNotRequired]) { _, lineText, _, _ in
            if lineText.length > 0 {
                lineTexts.append(lineText)
            }
        }

        var typingStyles = RichTextBridge.extractStyles(from: typingAttributes)
        let typingLink = RichTextBridge.extractLink(from: typingAttributes)

        // An empty line has nothing to restyle yet, so the text typed next takes the style.
        var makeHeading = !typingStyles.contains(.heading)
        if !lineTexts.isEmpty {
            var isAllHeading = true
            for lineText in lineTexts where isAllHeading {
                storage.enumerateAttributes(in: lineText, options: []) { attrs, _, stop in
                    if !RichTextBridge.extractStyles(from: attrs).contains(.heading) {
                        isAllHeading = false
                        stop.pointee = true
                    }
                }
            }
            makeHeading = !isAllHeading

            guard shouldChangeText(in: lines, replacementString: nil) else { return }
            storage.beginEditing()
            for lineText in lineTexts {
                RichTextBridge.setHeading(
                    makeHeading,
                    in: lineText,
                    of: storage,
                    colors: themeColors,
                    typography: typography
                )
            }
            storage.endEditing()
            didChangeText()
        }

        // Text typed next matches the line's new style.
        if makeHeading {
            typingStyles.insert(.heading)
            typingStyles.remove(.code)
        } else {
            typingStyles.remove(.heading)
        }
        typingAttributes = RichTextBridge.attributes(
            for: typingStyles,
            link: typingLink,
            colors: themeColors,
            typography: typography
        )
    }

    /// True when the caret sits on a line with no text.
    private var caretIsOnEmptyLine: Bool {
        guard let text = textStorage?.mutableString else { return true }
        let caret = selectedRange().location
        let lineStart = text.paragraphRange(for: NSRange(location: min(caret, text.length), length: 0)).location
        guard lineStart < text.length else { return true }
        return CharacterSet.newlines.contains(UnicodeScalar(text.character(at: lineStart)) ?? " ")
    }

    // MARK: - NSTextStorageDelegate

    public func textStorage(
        _ textStorage: NSTextStorage,
        didProcessEditing editedMask: NSTextStorageEditActions,
        range editedRange: NSRange,
        changeInLength delta: Int
    ) {
        RichTextBridge.removeHeadingFromLineBreaks(
            in: textStorage,
            range: editedRange,
            colors: themeColors,
            typography: typography
        )
        RichTextBridge.fitParagraphSpacing(in: textStorage, range: editedRange, typography: typography)
    }

    public func promptForLink() {
        let range = selectedRange()
        guard let storage = textStorage else { return }

        let existingLink: String
        if range.length > 0 {
            existingLink = RichTextBridge.extractLink(from: storage.attributes(at: range.location, effectiveRange: nil)) ?? ""
        } else {
            existingLink = RichTextBridge.extractLink(from: typingAttributes) ?? ""
        }

        let alert = NSAlert()
        alert.messageText = existingLink.isEmpty ? "Add Link" : "Edit Link"
        alert.informativeText = "Enter a URL for the selected text. Leave blank to remove the link."
        alert.addButton(withTitle: "Apply")
        alert.addButton(withTitle: "Cancel")

        let input = NSTextField(frame: NSRect(x: 0, y: 0, width: 280, height: 24))
        input.placeholderString = "https://example.com"
        input.stringValue = existingLink
        alert.accessoryView = input
        alert.window.initialFirstResponder = input

        guard alert.runModal() == .alertFirstButtonReturn else { return }
        var rawURL = input.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        if !rawURL.isEmpty && !rawURL.contains("://") {
            rawURL = "https://" + rawURL
        }
        let finalLink: String? = rawURL.isEmpty ? nil : rawURL

        if range.length == 0 {
            if let finalLink {
                let inserted = RichTextBridge.attributedString(
                    from: RichTextDocument(
                        plainText: finalLink,
                        spans: [FormatSpan(location: 0, length: finalLink.utf16.count, styles: [], link: finalLink)]
                    ),
                    colors: themeColors,
                    typography: typography
                )
                if shouldChangeText(in: range, replacementString: finalLink) {
                    storage.replaceCharacters(in: range, with: inserted)
                    didChangeText()
                }
            }
            return
        }

        guard shouldChangeText(in: range, replacementString: nil) else { return }
        var updates: [(NSRange, TextStyleFlags)] = []
        storage.enumerateAttributes(in: range, options: []) { attrs, subRange, _ in
            updates.append((subRange, RichTextBridge.extractStyles(from: attrs)))
        }

        storage.beginEditing()
        for (subRange, styles) in updates {
            let newAttrs = RichTextBridge.attributes(
                for: styles,
                link: finalLink,
                colors: themeColors,
                typography: typography
            )
            storage.setAttributes(newAttrs, range: subRange)
        }
        storage.endEditing()
        didChangeText()
    }

    // MARK: - Copy (Plum's Styles for Notes, Colorless Rich Text for Other Apps)

    public override var writablePasteboardTypes: [NSPasteboard.PasteboardType] {
        [.plumRichText] + super.writablePasteboardTypes
    }

    /// Copy, Cut, and dragging text out all write the selection through here, one format at a time.
    public override func writeSelection(to pboard: NSPasteboard, type: NSPasteboard.PasteboardType) -> Bool {
        guard let storage = textStorage else { return super.writeSelection(to: pboard, type: type) }

        // A selection can be several separate ranges, which are copied as lines.
        let selection = NSMutableAttributedString()
        for range in selectedRanges.map(\.rangeValue) {
            if selection.length > 0 {
                selection.append(NSAttributedString(string: "\n"))
            }
            selection.append(storage.attributedSubstring(from: range))
        }
        guard let data = Self.clipboardData(for: type, text: selection) else {
            return super.writeSelection(to: pboard, type: type)
        }
        return pboard.setData(data, forType: type)
    }

    /// The name AppKit still uses for RTF when it asks a text view to write its selection.
    private static let legacyRTF = NSPasteboard.PasteboardType("NeXT Rich Text Format v1.0 pasteboard type")

    /// `text` in one of the two formats Plum writes itself, or nil for a format AppKit writes.
    private static func clipboardData(for type: NSPasteboard.PasteboardType, text: NSAttributedString) -> Data? {
        switch type {
        case .plumRichText:
            return try? JSONEncoder().encode(RichTextBridge.document(from: text))
        case .rtf, legacyRTF:
            // Other apps get the text's styles without the note's colors: the tint belongs to
            // the note, and its ink is chosen for the note's background, not theirs.
            let portable = NSMutableAttributedString(attributedString: text)
            let all = NSRange(location: 0, length: portable.length)
            portable.removeAttribute(.foregroundColor, range: all)
            portable.removeAttribute(.backgroundColor, range: all)
            return portable.rtf(from: all, documentAttributes: [.documentType: NSAttributedString.DocumentType.rtf])
        default:
            return nil
        }
    }

    /// Copies the whole note to the clipboard, as Select All then Copy would, and leaves the
    /// selection where it is.
    public func copyNote() {
        guard let storage = textStorage, storage.length > 0 else { return }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(storage.string, forType: .string)
        for type in [NSPasteboard.PasteboardType.plumRichText, .rtf] {
            if let data = Self.clipboardData(for: type, text: storage) {
                pasteboard.setData(data, forType: type)
            }
        }
    }

    /// Deletes everything in the note as one undoable edit.
    public func clearNote() {
        guard let storage = textStorage, storage.length > 0 else { return }
        let fullRange = NSRange(location: 0, length: storage.length)
        guard shouldChangeText(in: fullRange, replacementString: "") else { return }
        storage.replaceCharacters(in: fullRange, with: "")
        setSelectedRange(NSRange(location: 0, length: 0))
        typingAttributes = RichTextBridge.attributes(
            for: [],
            colors: themeColors,
            typography: typography
        )
        didChangeText()
        undoManager?.setActionName("Clear Note")
    }

    // MARK: - Smart Paste (Exact Styles From a Note, Bold/Italic/Links From Other Apps)

    public override func paste(_ sender: Any?) {
        let pb = NSPasteboard.general
        if let data = pb.data(forType: .plumRichText),
           let document = try? JSONDecoder().decode(RichTextDocument.self, from: data) {
            insert(document)
            return
        }
        if let rtfData = pb.data(forType: .rtf),
           let rawAttr = NSAttributedString(rtf: rtfData, documentAttributes: nil) {
            insert(RichTextBridge.document(from: rawAttr))
            return
        }
        if let htmlData = pb.data(forType: .html),
           let rawAttr = NSAttributedString(html: htmlData, options: [
               .characterEncoding: String.Encoding.utf8.rawValue
           ], documentAttributes: nil) {
            insert(RichTextBridge.document(from: rawAttr))
            return
        }
        pasteAsPlainText(sender)
    }

    public override func pasteAsPlainText(_ sender: Any?) {
        guard let plain = NSPasteboard.general.string(forType: .string) else { return }
        insert(RichTextDocument(plainText: plain))
    }

    /// Replaces the selection with `document`, in this note's colors and the current typography.
    private func insert(_ document: RichTextDocument) {
        let pasted = RichTextBridge.attributedString(
            from: document,
            colors: themeColors,
            typography: typography
        )
        let range = selectedRange()
        guard let storage = textStorage, shouldChangeText(in: range, replacementString: document.plainText) else { return }
        matchHeadings(of: pasted, toLinesAround: range)
        storage.replaceCharacters(in: range, with: pasted)
        setSelectedRange(NSRange(location: range.location + pasted.length, length: 0))
        didChangeText()
    }

    /// A heading is a style of a whole line, so where `pasted` joins a line that already holds
    /// text, it takes that line's style: a heading dropped into a sentence becomes body text,
    /// and text dropped into a heading becomes part of it. Pasted lines that stand alone keep
    /// their own. `range` is the text about to be replaced.
    private func matchHeadings(of pasted: NSMutableAttributedString, toLinesAround range: NSRange) {
        guard let storage = textStorage, pasted.length > 0 else { return }
        let text = storage.mutableString

        func isHeading(at location: Int) -> Bool {
            RichTextBridge.extractStyles(from: storage.attributes(at: location, effectiveRange: nil)).contains(.heading)
        }
        func setHeading(_ isHeading: Bool, in line: NSRange) {
            RichTextBridge.setHeading(isHeading, in: line, of: pasted, colors: themeColors, typography: typography)
        }

        // The text that stays on the paste's first line before it, and on its last line after it.
        let lineStart = text.paragraphRange(for: NSRange(location: range.location, length: 0)).location
        let end = NSMaxRange(range)
        let hasTextBefore = range.location > lineStart
        let hasTextAfter = end < text.length
            && text.rangeOfCharacter(from: .newlines, options: .anchored, range: NSRange(location: end, length: 1)).location == NSNotFound

        let pastedText = pasted.mutableString
        func lineText(at location: Int) -> NSRange {
            var start = 0
            var contentsEnd = 0
            pastedText.getParagraphStart(&start, end: nil, contentsEnd: &contentsEnd, for: NSRange(location: location, length: 0))
            return NSRange(location: start, length: contentsEnd - start)
        }
        let firstLine = lineText(at: 0)
        // Empty when the paste ends with a line break, which leaves nothing to join what follows.
        let lastLine = lineText(at: pastedText.length)

        if hasTextBefore {
            setHeading(isHeading(at: range.location - 1), in: firstLine)
        }
        if hasTextAfter, !(hasTextBefore && lastLine == firstLine) {
            setHeading(isHeading(at: end), in: lastLine)
        }
    }

    // MARK: - Smart Lists & Return Reset

    public override func insertText(_ insertString: Any, replacementRange: NSRange) {
        if smartListsEnabled, let str = insertString as? String, str == " ", let storage = textStorage {
            let sel = selectedRange()
            if sel.length == 0 {
                let nsText = storage.string as NSString
                let lineRange = nsText.lineRange(for: NSRange(location: sel.location, length: 0))
                let prefixLen = sel.location - lineRange.location
                if prefixLen > 0 {
                    let prefix = nsText.substring(with: NSRange(location: lineRange.location, length: prefixLen))
                    let trimmed = prefix.trimmingCharacters(in: CharacterSet(charactersIn: " \t"))
                    if trimmed == "-" || trimmed == "*" {
                        let indent = String(prefix.prefix(while: { $0 == " " || $0 == "\t" }))
                        let replaceRange = NSRange(location: lineRange.location, length: prefixLen)
                        let replacement = indent + "• "
                        if shouldChangeText(in: replaceRange, replacementString: replacement) {
                            let attrs = RichTextBridge.attributes(
                                for: [],
                                colors: themeColors,
                                typography: typography
                            )
                            storage.replaceCharacters(in: replaceRange, with: NSAttributedString(string: replacement, attributes: attrs))
                            setSelectedRange(NSRange(location: replaceRange.location + replacement.utf16.count, length: 0))
                            didChangeText()
                            return
                        }
                    }
                }
            }
        }
        dropLinkLookFromTypingAttributes()
        super.insertText(insertString, replacementRange: replacementRange)
    }

    /// AppKit ends a link at its last character, but text typed there would still take the
    /// link's color and underline from the typing attributes. This returns them to the plain
    /// look of the styles being typed.
    private func dropLinkLookFromTypingAttributes() {
        let attrs = typingAttributes
        let styles = RichTextBridge.extractStyles(from: attrs)
        guard RichTextBridge.extractLink(from: attrs) == nil,
              attrs[.underlineStyle] != nil,
              !styles.contains(.underline) else { return }
        typingAttributes = RichTextBridge.attributes(for: styles, colors: themeColors, typography: typography)
    }

    public override func insertNewline(_ sender: Any?) {
        if smartListsEnabled, insertNewlineInListItem(sender) { return }

        // A heading does not carry over to a new line: after Return at the end of a heading,
        // typing continues as body text. Return in the middle or at the start of a heading
        // leaves the caret on heading text, which keeps its style.
        let currentStyles = RichTextBridge.extractStyles(from: typingAttributes)
        super.insertNewline(sender)
        if currentStyles.contains(.heading), caretIsOnEmptyLine {
            typingAttributes = RichTextBridge.attributes(
                for: [],
                colors: themeColors,
                typography: typography
            )
        }
    }

    /// Return in a list item, a line that starts with "• " or a number such as "1. ": starts the
    /// next item, or ends the list when the item has no text. Returns false, having done nothing,
    /// when the caret is not in the text of a list item.
    private func insertNewlineInListItem(_ sender: Any?) -> Bool {
        guard let storage = textStorage else { return false }
        let sel = selectedRange()
        guard sel.length == 0 else { return false }

        let nsText = storage.string as NSString
        let lineRange = nsText.lineRange(for: NSRange(location: sel.location, length: 0))
        let lineText = nsText.substring(with: lineRange).trimmingCharacters(in: .newlines)
        guard let prefix = ListItemPrefix(line: lineText) else { return false }

        // With the caret before or inside the marker, Return is an ordinary line break.
        let prefixLength = prefix.text.utf16.count
        guard sel.location - lineRange.location >= prefixLength else { return false }

        let body = (lineText as NSString).substring(from: prefixLength).trimmingCharacters(in: .whitespaces)
        if body.isEmpty {
            // An empty item ends the list: remove its marker and stay on the line.
            let clearRange = NSRange(location: lineRange.location, length: sel.location - lineRange.location)
            if shouldChangeText(in: clearRange, replacementString: "") {
                storage.replaceCharacters(in: clearRange, with: "")
                setSelectedRange(NSRange(location: clearRange.location, length: 0))
                didChangeText()
            }
            return true
        }

        let next = prefix.next
        super.insertNewline(sender)
        typingAttributes = RichTextBridge.attributes(
            for: [],
            colors: themeColors,
            typography: typography
        )
        super.insertText(next.text, replacementRange: NSRange(location: NSNotFound, length: 0))
        if case .number(let number) = next.marker {
            renumberListItems(belowLineAt: selectedRange().location, indent: next.indent, startingAt: number)
        }
        return true
    }

    /// After an item numbered `number` is inserted, the items below it that carried on from that
    /// number each move up by one, so the list does not repeat a number. Items that were not in
    /// sequence are left as written.
    private func renumberListItems(belowLineAt location: Int, indent: String, startingAt number: Int) {
        guard let storage = textStorage else { return }
        let nsText = storage.string as NSString
        var ranges: [NSRange] = []
        var replacements: [String] = []
        var expected = number
        var lineStart = NSMaxRange(nsText.lineRange(for: NSRange(location: location, length: 0)))

        while lineStart < nsText.length {
            let lineRange = nsText.lineRange(for: NSRange(location: lineStart, length: 0))
            let item = ListItemPrefix(line: nsText.substring(with: lineRange))
            guard let item, item.indent == indent, item.marker == .number(expected) else { break }
            ranges.append(NSRange(location: lineRange.location + indent.utf16.count, length: "\(expected)".utf16.count))
            replacements.append("\(expected + 1)")
            expected += 1
            lineStart = NSMaxRange(lineRange)
        }

        guard !ranges.isEmpty,
              shouldChangeText(inRanges: ranges.map { NSValue(range: $0) }, replacementStrings: replacements)
        else { return }
        // Last item first, so the ranges above an edit still point at their digits.
        for (range, replacement) in zip(ranges, replacements).reversed() {
            storage.replaceCharacters(in: range, with: replacement)
        }
        didChangeText()
    }

    // MARK: - Keyboard Shortcuts

    /// Esc. A text view's own response is to offer word completions.
    public override func cancelOperation(_ sender: Any?) {
        // While an input method is composing, Esc belongs to the composition.
        guard escapeHidesWindow, !hasMarkedText() else {
            super.cancelOperation(sender)
            return
        }
        commandDelegate?.plumTextViewDidRequestHideWindow(self)
    }

    public override func performKeyEquivalent(with event: NSEvent) -> Bool {
        // 1. Check user-configurable editor & navigation shortcuts first
        if let action = shortcutResolver?(event) {
            switch action {
            case .previousNote:
                commandDelegate?.plumTextViewDidRequestSelectPreviousSlot(self)
            case .nextNote:
                commandDelegate?.plumTextViewDidRequestSelectNextSlot(self)
            case .bold:
                toggleStyleFlag(.bold)
            case .italic:
                toggleStyleFlag(.italic)
            case .underline:
                toggleStyleFlag(.underline)
            case .heading:
                toggleStyleFlag(.heading)
            case .strikethrough:
                toggleStyleFlag(.strikethrough)
            case .inlineCode:
                toggleStyleFlag(.code)
            case .insertLink:
                promptForLink()
            case .pastePlainText:
                pasteAsPlainText(nil)
            case .firstEmptyNote:
                commandDelegate?.plumTextViewDidRequestSelectFirstEmptySlot(self)
            case .copyNote:
                copyNote()
            case .clearNote:
                clearNote()
            default:
                if let idx = action.noteSlotIndex {
                    commandDelegate?.plumTextView(self, didRequestSelectSlot: idx)
                }
            }
            return true
        }

        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let key = event.charactersIgnoringModifiers?.lowercased() ?? ""

        // 2. Built-in convenience navigation & window controls
        if event.keyCode == 48 && flags.contains(.control) {
            if flags.contains(.shift) {
                commandDelegate?.plumTextViewDidRequestSelectPreviousSlot(self)
            } else {
                commandDelegate?.plumTextViewDidRequestSelectNextSlot(self)
            }
            return true
        }

        if flags == [.command, .shift], key == "f" {
            commandDelegate?.plumTextViewDidRequestToggleFloating(self)
            return true
        }

        if flags == [.command, .option], key == "1" {
            toggleStyleFlag(.heading)
            return true
        }

        if flags == .command {
            switch key {
            case ",":
                commandDelegate?.plumTextViewDidRequestOpenSettings(self)
                return true
            case "w":
                commandDelegate?.plumTextViewDidRequestHideWindow(self)
                return true
            default:
                break
            }
        }

        return super.performKeyEquivalent(with: event)
    }

    // Standard menu responder actions so Edit / Format menu items also route cleanly.
    @objc public func toggleBoldAction(_ sender: Any?) { toggleStyleFlag(.bold) }
    @objc public func toggleItalicAction(_ sender: Any?) { toggleStyleFlag(.italic) }
    @objc public func toggleUnderlineAction(_ sender: Any?) { toggleStyleFlag(.underline) }
    @objc public func toggleStrikethroughAction(_ sender: Any?) { toggleStyleFlag(.strikethrough) }
    @objc public func toggleHeadingAction(_ sender: Any?) { toggleStyleFlag(.heading) }
    @objc public func toggleCodeAction(_ sender: Any?) { toggleStyleFlag(.code) }
    @objc public func insertLinkAction(_ sender: Any?) { promptForLink() }
}
