import AppKit
import Foundation
import PlumCore
import SwiftUI

extension PlumColor {
    public var nsColor: NSColor {
        NSColor(srgbRed: red, green: green, blue: blue, alpha: alpha)
    }

    public var swiftUIColor: Color {
        Color(.sRGB, red: red, green: green, blue: blue, opacity: alpha)
    }
}

extension NSAttributedString.Key {
    /// Custom semantic attribute marking Plum inline styles directly on the live NSTextStorage.
    public static let plumStyleFlags = NSAttributedString.Key("com.grabplum.styleFlags")
}

/// Converts between platform-neutral `RichTextDocument` and AppKit `NSAttributedString`
/// with crisp body headings and note-accent-tinted bold & link spans.
public enum RichTextBridge {
    public static func defaultParagraphStyle(isHeading: Bool = false) -> NSParagraphStyle {
        let style = NSMutableParagraphStyle()
        if isHeading {
            style.lineSpacing = 2.0
            style.paragraphSpacing = 8.0
        } else {
            style.lineSpacing = 4.2
            style.paragraphSpacing = 1.5
        }
        return style
    }

    public static func attributes(
        for styles: TextStyleFlags,
        link: String? = nil,
        colors: NoteThemeColors,
        fontChoice: FontChoice,
        fontSize: CGFloat,
        headingFontSize: CGFloat
    ) -> [NSAttributedString.Key: Any] {
        let isHeading = styles.contains(.heading)
        let isBold = styles.contains(.bold)
        let isItalic = styles.contains(.italic)
        let isCode = styles.contains(.code)

        let effectiveSize: CGFloat = isHeading ? headingFontSize : (isCode ? max(11, fontSize - 1) : fontSize)
        let weight: NSFont.Weight = isHeading ? .bold : (isBold ? .semibold : .regular)

        let font: NSFont
        if isCode {
            font = FontChoice.mono.nsFont(size: effectiveSize, weight: weight, italic: isItalic)
        } else {
            font = fontChoice.nsFont(size: effectiveSize, weight: weight, italic: isItalic)
        }

        // Headings render in crisp dark/light body ink; inline bold & links tint in the note's rich accent.
        let foreground: NSColor
        if link != nil && !(link?.isEmpty ?? true) {
            foreground = colors.linkText.nsColor
        } else if isBold && !isHeading {
            foreground = colors.accentText.nsColor
        } else {
            foreground = colors.bodyText.nsColor
        }

        var attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: foreground,
            .paragraphStyle: defaultParagraphStyle(isHeading: isHeading)
        ]

        if isHeading {
            attrs[.kern] = -0.4
        } else {
            attrs[.kern] = -0.05
        }

        if !styles.isEmpty {
            attrs[.plumStyleFlags] = styles.rawValue
        }

        if styles.contains(.underline) || (link != nil && !(link?.isEmpty ?? true)) {
            attrs[.underlineStyle] = NSUnderlineStyle.single.rawValue
        }

        if styles.contains(.strikethrough) {
            attrs[.strikethroughStyle] = NSUnderlineStyle.single.rawValue
        }

        if isCode {
            attrs[.backgroundColor] = colors.selectionTint.nsColor.withAlphaComponent(0.35)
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
        fontChoice: FontChoice,
        fontSize: CGFloat,
        headingFontSize: CGFloat
    ) -> NSMutableAttributedString {
        let baseAttrs = attributes(for: [], colors: colors, fontChoice: fontChoice, fontSize: fontSize, headingFontSize: headingFontSize)
        let result = NSMutableAttributedString(string: document.plainText, attributes: baseAttrs)
        let totalLen = result.length

        for span in document.normalized().spans {
            guard span.location >= 0, span.endLocation <= totalLen, span.length > 0 else { continue }
            let range = NSRange(location: span.location, length: span.length)
            let spanAttrs = attributes(
                for: span.styles,
                link: span.link,
                colors: colors,
                fontChoice: fontChoice,
                fontSize: fontSize,
                headingFontSize: headingFontSize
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
        fontChoice: FontChoice,
        fontSize: CGFloat,
        headingFontSize: CGFloat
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
                fontChoice: fontChoice,
                fontSize: fontSize,
                headingFontSize: headingFontSize
            )
            textStorage.setAttributes(newAttrs, range: range)
        }
        textStorage.endEditing()
    }

    /// Takes the heading style off every line break in the lines `range` touches, the live
    /// editor's side of the rule `RichTextDocument.normalized()` applies to saved notes.
    /// Pressing Return at the start of a heading line, for one, inserts a break typed as a heading.
    public static func removeHeadingFromLineBreaks(
        in textStorage: NSTextStorage,
        range: NSRange,
        colors: NoteThemeColors,
        fontChoice: FontChoice,
        fontSize: CGFloat,
        headingFontSize: CGFloat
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
                    fontChoice: fontChoice,
                    fontSize: fontSize,
                    headingFontSize: headingFontSize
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
        if let font = attrs[.font] as? NSFont {
            let traits = font.fontDescriptor.symbolicTraits
            if traits.contains(.bold) {
                flags.insert(.bold)
            }
            if traits.contains(.italic) {
                flags.insert(.italic)
            }
            if traits.contains(.monoSpace) {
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
