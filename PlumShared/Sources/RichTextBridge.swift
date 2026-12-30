import Foundation
import PlumCore
#if os(macOS)
import AppKit
#else
import UIKit
#endif

extension NSAttributedString.Key {
    /// Custom semantic attribute marking Plum inline styles directly on the live NSTextStorage.
    public static let plumStyleFlags = NSAttributedString.Key("com.grabplum.styleFlags")
}

/// How note text is set: its typeface, its sizes, the space between lines and paragraphs, and
/// which styles take the note's accent color.
public struct EditorTypography: Equatable {
    public var fontChoice: FontChoice
    public var fontSize: CGFloat
    public var headingFontSize: CGFloat
    /// Extra space between the lines of a body paragraph, in points.
    public var lineSpacing: CGFloat
    /// Space after a body paragraph, in points.
    public var paragraphSpacing: CGFloat
    /// Space before a heading that is not at the top of a note, in points.
    public var headingSpacingAbove: CGFloat
    /// Space after a heading, in points.
    public var headingSpacing: CGFloat
    /// Whether headings, and bold text outside a heading, take the note's accent color.
    public var tintHeadings: Bool
    public var tintBoldText: Bool

    public init(
        fontChoice: FontChoice,
        fontSize: CGFloat,
        headingFontSize: CGFloat,
        lineSpacing: CGFloat,
        paragraphSpacing: CGFloat,
        headingSpacingAbove: CGFloat,
        headingSpacing: CGFloat,
        tintHeadings: Bool,
        tintBoldText: Bool
    ) {
        self.fontChoice = fontChoice
        self.fontSize = fontSize
        self.headingFontSize = headingFontSize
        self.lineSpacing = lineSpacing
        self.paragraphSpacing = paragraphSpacing
        self.headingSpacingAbove = headingSpacingAbove
        self.headingSpacing = headingSpacing
        self.tintHeadings = tintHeadings
        self.tintBoldText = tintBoldText
    }
}

/// Converts between platform-neutral `RichTextDocument` and `NSAttributedString`
/// with links, and the headings and bold text Settings asks for, tinted in the note's accent.
public enum RichTextBridge {
    /// The clipboard type for text copied from a note with Plum's own styles, as a JSON
    /// `RichTextDocument`. RTF cannot say "heading" or "inline code", so a paste into a note
    /// reads this when it is there.
    public static let clipboardType = "com.grabplum.rich-text"

    /// A heading keeps its own tight line spacing, and its own space above and below it.
    /// `continuesList` is true for an item of a list that has another item after it: the two
    /// stay close, a quarter of the usual gap apart, so that the list reads as one block.
    public static func paragraphStyle(
        isHeading: Bool,
        continuesList: Bool = false,
        typography: EditorTypography
    ) -> NSParagraphStyle {
        let style = NSMutableParagraphStyle()
        if isHeading {
            style.lineSpacing = 2.0
            style.paragraphSpacingBefore = typography.headingSpacingAbove
            style.paragraphSpacing = typography.headingSpacing
        } else {
            style.lineSpacing = typography.lineSpacing
            style.paragraphSpacing = continuesList
                ? (typography.paragraphSpacing / 4).rounded()
                : typography.paragraphSpacing
        }
        return style
    }

    /// The top and bottom of the text itself on the line at `point`, in the text container's
    /// coordinates: the line without the space its paragraph style puts above, below, and
    /// between lines. A caret is drawn this tall, so that it does not reach into that space.
    /// Nil where there is no line of text, as below the last one.
    public static func textSpan(ofLineAt point: CGPoint, in textContainer: NSTextContainer) -> ClosedRange<CGFloat>? {
        guard let layoutManager = textContainer.layoutManager,
              let textStorage = layoutManager.textStorage,
              layoutManager.numberOfGlyphs > 0
        else { return nil }

        var line = NSRange()
        let glyph = layoutManager.glyphIndex(for: point, in: textContainer)
        let fragment = layoutManager.lineFragmentRect(forGlyphAt: glyph, effectiveRange: &line)
        guard fragment.minY <= point.y, point.y < fragment.maxY else { return nil }

        // The tallest font on the line sets how far the text reaches from its baseline.
        var ascent: CGFloat = 0
        var descent: CGFloat = 0
        let characters = layoutManager.characterRange(forGlyphRange: line, actualGlyphRange: nil)
        textStorage.enumerateAttribute(.font, in: characters) { value, _, _ in
            guard let font = value as? PlatformFont else { return }
            ascent = max(ascent, font.ascender)
            descent = min(descent, font.descender)
        }
        guard ascent > 0 else { return nil }

        let baseline = fragment.minY + layoutManager.location(forGlyphAt: line.location).y
        return (baseline - ascent)...(baseline - descent)
    }

    /// Sets the spacing that depends on what follows a paragraph, which the style of its own
    /// text cannot tell: an item of a list keeps close to the item after it. Covers the
    /// paragraphs `range` touches and the one before them.
    public static func fitParagraphSpacing(
        in textStorage: NSTextStorage,
        range: NSRange,
        typography: EditorTypography
    ) {
        let text = textStorage.mutableString
        guard text.length > 0 else { return }

        let location = min(range.location, text.length)
        var lines = text.paragraphRange(for: NSRange(location: location, length: min(range.length, text.length - location)))
        if lines.location > 0 {
            lines = NSUnionRange(text.paragraphRange(for: NSRange(location: lines.location - 1, length: 0)), lines)
        }

        func isListItem(at location: Int) -> Bool {
            guard location < text.length else { return false }
            let paragraph = text.paragraphRange(for: NSRange(location: location, length: 0))
            return ListItemPrefix(line: text.substring(with: paragraph)) != nil
        }

        var start = lines.location
        while start < NSMaxRange(lines) {
            let paragraph = text.paragraphRange(for: NSRange(location: start, length: 0))
            let next = NSMaxRange(paragraph)
            let isHeading = extractStyles(from: textStorage.attributes(at: start, effectiveRange: nil)).contains(.heading)
            let style = paragraphStyle(
                isHeading: isHeading,
                continuesList: !isHeading && isListItem(at: start) && isListItem(at: next),
                typography: typography
            )

            // Left alone when it already fits, so that typing does not lay the paragraph out again.
            var styled = NSRange()
            let current = textStorage.attribute(.paragraphStyle, at: start, longestEffectiveRange: &styled, in: paragraph)
            if styled != paragraph || !style.isEqual(current) {
                textStorage.addAttribute(.paragraphStyle, value: style, range: paragraph)
            }
            start = next
        }
    }

    public static func attributes(
        for styles: TextStyleFlags,
        link: String? = nil,
        colors: NoteThemeColors,
        typography: EditorTypography
    ) -> [NSAttributedString.Key: Any] {
        let isHeading = styles.contains(.heading)
        let isBold = styles.contains(.bold)
        let isItalic = styles.contains(.italic)
        let isCode = styles.contains(.code)

        let fontSize = typography.fontSize
        let effectiveSize: CGFloat = isHeading ? typography.headingFontSize : (isCode ? max(11, fontSize - 1) : fontSize)
        let weight: PlatformFont.Weight = isHeading ? .bold : (isBold ? .semibold : .regular)

        let font: PlatformFont
        if isCode {
            font = FontChoice.mono.font(size: effectiveSize, weight: weight, italic: isItalic)
        } else {
            font = typography.fontChoice.font(size: effectiveSize, weight: weight, italic: isItalic)
        }

        // A heading follows the heading setting alone, so bold inside one does not change its color.
        let isTinted = isHeading ? typography.tintHeadings : isBold && typography.tintBoldText
        let foreground: PlatformColor
        if link != nil && !(link?.isEmpty ?? true) {
            foreground = colors.linkText.platformColor
        } else if isTinted {
            foreground = colors.accentText.platformColor
        } else {
            foreground = colors.bodyText.platformColor
        }

        var attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: foreground,
            .paragraphStyle: paragraphStyle(isHeading: isHeading, typography: typography)
        ]

        if isHeading {
            attrs[.kern] = -0.4
        } else {
            attrs[.kern] = -0.05
        }

        // Always present, even when empty: text without it came from another app, and its styles
        // are then guessed from its font. Plain text in the Monospace font must not read as code.
        attrs[.plumStyleFlags] = styles.rawValue

        if styles.contains(.underline) || (link != nil && !(link?.isEmpty ?? true)) {
            attrs[.underlineStyle] = NSUnderlineStyle.single.rawValue
        }

        if styles.contains(.strikethrough) {
            attrs[.strikethroughStyle] = NSUnderlineStyle.single.rawValue
        }

        if isCode {
            attrs[.backgroundColor] = colors.selectionTint.platformColor.withAlphaComponent(0.35)
        }

        if let link, !link.isEmpty, let url = URL(string: link) {
            attrs[.link] = url
        }

        return attrs
    }

    /// Hydrates a `RichTextDocument` into a themed `NSMutableAttributedString`.
    public static func attributedString(
        from document: RichTextDocument,
        colors: NoteThemeColors,
        typography: EditorTypography
    ) -> NSMutableAttributedString {
        let baseAttrs = attributes(for: [], colors: colors, typography: typography)
        let result = NSMutableAttributedString(string: document.plainText, attributes: baseAttrs)
        let totalLen = result.length

        for span in document.normalized().spans {
            guard span.location >= 0, span.endLocation <= totalLen, span.length > 0 else { continue }
            let range = NSRange(location: span.location, length: span.length)
            let spanAttrs = attributes(
                for: span.styles,
                link: span.link,
                colors: colors,
                typography: typography
            )
            result.setAttributes(spanAttrs, range: range)
        }

        return result
    }

    /// Extracts semantic `RichTextDocument` from any `NSAttributedString` (live editor or pasted content).
    public static func document(from attributedString: NSAttributedString) -> RichTextDocument {
        let plain = attributedString.string
        let totalLen = attributedString.length
        guard totalLen > 0 else {
            return .empty
        }

        var spans: [FormatSpan] = []
        let fullRange = NSRange(location: 0, length: totalLen)

        attributedString.enumerateAttributes(in: fullRange, options: []) { attrs, range, _ in
            guard range.length > 0 else { return }
            let styles = extractStyles(from: attrs)
            let link = extractLink(from: attrs)

            if !styles.isEmpty || link != nil {
                spans.append(FormatSpan(location: range.location, length: range.length, styles: styles, link: link))
            }
        }

        return RichTextDocument(plainText: plain, spans: spans).normalized()
    }

    /// Re-applies theme colors and typography to an existing `NSTextStorage` in place
    /// without clearing undo history or scroll position.
    public static func restyleInPlace(
        textStorage: NSTextStorage,
        colors: NoteThemeColors,
        typography: EditorTypography
    ) {
        let fullRange = NSRange(location: 0, length: textStorage.length)
        guard fullRange.length > 0 else { return }

        var updates: [(NSRange, TextStyleFlags, String?)] = []
        textStorage.enumerateAttributes(in: fullRange, options: []) { attrs, range, _ in
            updates.append((range, extractStyles(from: attrs), extractLink(from: attrs)))
        }

        textStorage.beginEditing()
        for (range, styles, link) in updates {
            let newAttrs = attributes(
                for: styles,
                link: link,
                colors: colors,
                typography: typography
            )
            textStorage.setAttributes(newAttrs, range: range)
        }
        textStorage.endEditing()
    }

    /// Turns the heading style on or off for the text in `range`, leaving its other styles.
    public static func setHeading(
        _ isHeading: Bool,
        in range: NSRange,
        of text: NSMutableAttributedString,
        colors: NoteThemeColors,
        typography: EditorTypography
    ) {
        var updates: [(NSRange, TextStyleFlags, String?)] = []
        text.enumerateAttributes(in: range, options: []) { attrs, subRange, _ in
            var styles = extractStyles(from: attrs)
            guard styles.contains(.heading) != isHeading else { return }
            if isHeading {
                styles.insert(.heading)
                styles.remove(.code)
            } else {
                styles.remove(.heading)
            }
            updates.append((subRange, styles, extractLink(from: attrs)))
        }
        for (subRange, styles, link) in updates {
            text.setAttributes(
                attributes(for: styles, link: link, colors: colors, typography: typography),
                range: subRange
            )
        }
    }

    /// A heading is a style of a whole line, so where `pasted` joins a line of `storage` that
    /// already holds text, it takes that line's style: a heading dropped into a sentence becomes
    /// body text, and text dropped into a heading becomes part of it. Pasted lines that stand
    /// alone keep their own. `range` is the text about to be replaced.
    public static func matchHeadings(
        of pasted: NSMutableAttributedString,
        toLinesAround range: NSRange,
        in storage: NSTextStorage,
        colors: NoteThemeColors,
        typography: EditorTypography
    ) {
        guard pasted.length > 0 else { return }
        let text = storage.mutableString

        func isHeading(at location: Int) -> Bool {
            extractStyles(from: storage.attributes(at: location, effectiveRange: nil)).contains(.heading)
        }
        func setHeading(_ isHeading: Bool, in line: NSRange) {
            self.setHeading(isHeading, in: line, of: pasted, colors: colors, typography: typography)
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

    /// `text` as RTF for other apps: its styles without the note's colors. The tint belongs to
    /// the note, and its ink is chosen for the note's background, not theirs.
    public static func rtfWithoutColors(_ text: NSAttributedString) -> Data? {
        let portable = NSMutableAttributedString(attributedString: text)
        let all = NSRange(location: 0, length: portable.length)
        portable.removeAttribute(.foregroundColor, range: all)
        portable.removeAttribute(.backgroundColor, range: all)
        return try? portable.data(from: all, documentAttributes: [.documentType: NSAttributedString.DocumentType.rtf])
    }

    /// Takes the heading style off every line break in the lines `range` touches, the live
    /// editor's side of the rule `RichTextDocument.normalized()` applies to saved notes.
    /// Pressing Return at the start of a heading line, for one, inserts a break typed as a heading.
    public static func removeHeadingFromLineBreaks(
        in textStorage: NSTextStorage,
        range: NSRange,
        colors: NoteThemeColors,
        typography: EditorTypography
    ) {
        let text = textStorage.mutableString
        guard text.length > 0, range.location <= text.length else { return }

        let lines = text.paragraphRange(for: NSRange(location: range.location, length: min(range.length, text.length - range.location)))
        var remaining = lines
        while remaining.length > 0 {
            let lineBreak = text.rangeOfCharacter(from: .newlines, options: [], range: remaining)
            guard lineBreak.location != NSNotFound else { break }

            let attrs = textStorage.attributes(at: lineBreak.location, effectiveRange: nil)
            var styles = extractStyles(from: attrs)
            if styles.contains(.heading) {
                styles.remove(.heading)
                let plain = attributes(
                    for: styles,
                    link: extractLink(from: attrs),
                    colors: colors,
                    typography: typography
                )
                textStorage.setAttributes(plain, range: lineBreak)
            }

            let next = NSMaxRange(lineBreak)
            remaining = NSRange(location: next, length: NSMaxRange(lines) - next)
        }
    }

    public static func extractStyles(from attrs: [NSAttributedString.Key: Any]) -> TextStyleFlags {
        if let raw = attrs[.plumStyleFlags] as? UInt16 {
            return TextStyleFlags(rawValue: raw)
        }

        // Fallback inference for externally pasted rich text (Safari, Notes, Tot, etc.)
        var flags: TextStyleFlags = []
        if let font = attrs[.font] as? PlatformFont {
            let traits = font.fontDescriptor.symbolicTraits
            #if os(macOS)
            let (bold, italic, monospace) = (traits.contains(.bold), traits.contains(.italic), traits.contains(.monoSpace))
            #else
            let (bold, italic, monospace) = (traits.contains(.traitBold), traits.contains(.traitItalic), traits.contains(.traitMonoSpace))
            #endif
            if bold {
                flags.insert(.bold)
            }
            if italic {
                flags.insert(.italic)
            }
            if monospace {
                flags.insert(.code)
            }
        }
        if let underline = attrs[.underlineStyle] as? Int, underline != 0 {
            if attrs[.link] == nil {
                flags.insert(.underline)
            }
        }
        if let strike = attrs[.strikethroughStyle] as? Int, strike != 0 {
            flags.insert(.strikethrough)
        }
        return flags
    }

    public static func extractLink(from attrs: [NSAttributedString.Key: Any]) -> String? {
        if let url = attrs[.link] as? URL {
            return url.absoluteString
        }
        if let str = attrs[.link] as? String, !str.isEmpty {
            return str
        }
        return nil
    }
}
