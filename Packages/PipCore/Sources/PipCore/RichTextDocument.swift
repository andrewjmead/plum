import Foundation

/// Semantic inline formatting flags stored independently of platform fonts/colors
/// so notes adapt cleanly across Light/Dark mode, font settings, macOS, and iOS.
public struct TextStyleFlags: OptionSet, Codable, Hashable, Sendable {
    public let rawValue: UInt16

    public init(rawValue: UInt16) {
        self.rawValue = rawValue
    }

    public static let bold          = TextStyleFlags(rawValue: 1 << 0)
    public static let italic        = TextStyleFlags(rawValue: 1 << 1)
    public static let underline     = TextStyleFlags(rawValue: 1 << 2)
    public static let strikethrough = TextStyleFlags(rawValue: 1 << 3)
    public static let heading       = TextStyleFlags(rawValue: 1 << 4)
    public static let code          = TextStyleFlags(rawValue: 1 << 5)
}

/// A UTF-16 range carrying semantic rich-text styling and/or a hyperlink.
public struct FormatSpan: Codable, Equatable, Hashable, Sendable {
    public var location: Int
    public var length: Int
    public var styles: TextStyleFlags
    public var link: String?

    public var endLocation: Int { location + length }

    public var isEmptyStyling: Bool {
        styles.isEmpty && (link == nil || link?.isEmpty == true)
    }

    public init(location: Int, length: Int, styles: TextStyleFlags = [], link: String? = nil) {
        self.location = location
        self.length = length
        self.styles = styles
        self.link = link
    }
}

/// Platform-neutral rich-text note payload shared between macOS and future iOS targets.
public struct RichTextDocument: Codable, Equatable, Sendable {
    public var plainText: String
    public var spans: [FormatSpan]

    public init(plainText: String = "", spans: [FormatSpan] = []) {
        self.plainText = plainText
        self.spans = spans
    }

    public static let empty = RichTextDocument(plainText: "", spans: [])

    /// True when the note holds nothing but whitespace. Stops at the first visible character,
    /// so asking costs the same for a long note as for a short one.
    public var isEmpty: Bool {
        plainText.unicodeScalars.allSatisfy(CharacterSet.whitespacesAndNewlines.contains)
    }

    public var utf16Length: Int {
        plainText.utf16.count
    }

    public func firstLinePreview(maxLength: Int = 44) -> String {
        let lines = plainText.components(separatedBy: .newlines)
        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                if trimmed.count > maxLength {
                    let endIdx = trimmed.index(trimmed.startIndex, offsetBy: maxLength)
                    return String(trimmed[..<endIdx]) + "…"
                }
                return trimmed
            }
        }
        return ""
    }

    /// Clamps spans to valid UTF-16 bounds, drops empty styles, sorts, and merges adjacent identical spans.
    public func normalized() -> RichTextDocument {
        let total = plainText.utf16.count
        guard total > 0 else {
            return RichTextDocument(plainText: plainText, spans: [])
        }

        let valid = spans.compactMap { span -> FormatSpan? in
            guard !span.isEmptyStyling, span.length > 0 else { return nil }
            let start = max(0, min(total, span.location))
            let end = max(start, min(total, span.location + span.length))
            let len = end - start
            guard len > 0 else { return nil }
            let cleanedLink = (span.link?.isEmpty == true) ? nil : span.link
            return FormatSpan(location: start, length: len, styles: span.styles, link: cleanedLink)
        }

        let sorted = Self.removingHeadingFromLineBreaks(in: valid, of: plainText).sorted { lhs, rhs in
            if lhs.location != rhs.location { return lhs.location < rhs.location }
            return lhs.length < rhs.length
        }

        var merged: [FormatSpan] = []
        merged.reserveCapacity(sorted.count)

        for span in sorted {
            if let last = merged.last,
               last.endLocation == span.location,
               last.styles == span.styles,
               last.link == span.link {
                merged[merged.count - 1].length += span.length
            } else {
                merged.append(span)
            }
        }

        return RichTextDocument(plainText: plainText, spans: merged)
    }

    /// The UTF-16 units that end a line.
    private static let lineBreakUnits: Set<UInt16> = [0x000A, 0x000D, 0x0085, 0x2028, 0x2029]

    /// Cuts every heading span so that it covers text only. A heading is a style of a line's
    /// text; a heading-styled line break left alone on an empty line would hold that line at
    /// heading height, with no text to select and un-style.
    private static func removingHeadingFromLineBreaks(in spans: [FormatSpan], of text: String) -> [FormatSpan] {
        guard spans.contains(where: { $0.styles.contains(.heading) }) else { return spans }
        let units = Array(text.utf16)

        var result: [FormatSpan] = []
        result.reserveCapacity(spans.count)
        for span in spans {
            guard span.styles.contains(.heading) else {
                result.append(span)
                continue
            }

            // Walk the span as runs of text and runs of line breaks.
            var runStart = span.location
            while runStart < span.endLocation {
                let isLineBreakRun = lineBreakUnits.contains(units[runStart])
                var runEnd = runStart + 1
                while runEnd < span.endLocation, lineBreakUnits.contains(units[runEnd]) == isLineBreakRun {
                    runEnd += 1
                }

                var run = FormatSpan(location: runStart, length: runEnd - runStart, styles: span.styles, link: span.link)
                if isLineBreakRun {
                    run.styles.remove(.heading)
                }
                if !run.isEmptyStyling {
                    result.append(run)
                }
                runStart = runEnd
            }
        }
        return result
    }

    /// Exports the rich text document as clean Markdown for backups or sharing.
    public func toMarkdown() -> String {
        let doc = normalized()
        let nsText = doc.plainText as NSString
        guard nsText.length > 0 else { return "" }

        var result = ""
        var cursor = 0

        for span in doc.spans {
            if span.location > cursor {
                result += nsText.substring(with: NSRange(location: cursor, length: span.location - cursor))
            }
            guard span.location >= cursor else { continue }
            let segment = nsText.substring(with: NSRange(location: span.location, length: span.length))
            result += wrapMarkdown(segment, styles: span.styles, link: span.link)
            cursor = span.endLocation
        }

        if cursor < nsText.length {
            result += nsText.substring(with: NSRange(location: cursor, length: nsText.length - cursor))
        }

        return result
    }

    private func wrapMarkdown(_ text: String, styles: TextStyleFlags, link: String?) -> String {
        // Preserve leading/trailing whitespace outside inline markers so Markdown stays valid.
        let leadingWS = String(text.prefix(while: { $0 == " " || $0 == "\t" }))
        let trailingWS = String(text.reversed().prefix(while: { $0 == " " || $0 == "\t" }).reversed())
        let coreStart = text.index(text.startIndex, offsetBy: leadingWS.count)
        let coreEnd = text.index(text.endIndex, offsetBy: -min(trailingWS.count, text.count - leadingWS.count))
        var core = String(text[coreStart..<coreEnd])

        guard !core.isEmpty else { return text }

        if styles.contains(.code) {
            core = "`\(core)`"
        }
        if styles.contains(.strikethrough) {
            core = "~~\(core)~~"
        }
        if styles.contains(.bold) && styles.contains(.italic) {
            core = "***\(core)***"
        } else if styles.contains(.bold) || styles.contains(.heading) {
            core = "**\(core)**"
        } else if styles.contains(.italic) {
            core = "*\(core)*"
        }
        if let link, !link.isEmpty {
            core = "[\(core)](\(link))"
        }

        return leadingWS + core + trailingWS
    }
}
