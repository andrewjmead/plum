import Foundation

/// The marker a list item's line starts with: "• " for a bullet, or "3. " for a numbered item.
/// Lists are plain text, so a line is a list item exactly when it starts with a marker.
public struct ListItemPrefix: Equatable, Sendable {
    public enum Marker: Equatable, Sendable {
        case bullet
        case number(Int)
    }

    /// The spaces and tabs before the marker.
    public let indent: String
    public let marker: Marker

    public init(indent: String, marker: Marker) {
        self.indent = indent
        self.marker = marker
    }

    /// Reads the marker at the start of `line`, or returns nil when the line is not a list item.
    /// A number written with a leading zero, such as "01. ", is not a marker.
    public init?(line: String) {
        let indent = String(line.prefix(while: { $0 == " " || $0 == "\t" }))
        let rest = line.dropFirst(indent.count)

        if rest.hasPrefix("• ") {
            self.init(indent: indent, marker: .bullet)
            return
        }

        let digits = rest.prefix(while: { ("0"..."9").contains($0) })
        guard
            (1...Self.maximumDigits).contains(digits.count),
            digits.count == 1 || digits.first != "0",
            rest.dropFirst(digits.count).hasPrefix(". "),
            let number = Int(digits)
        else { return nil }
        self.init(indent: indent, marker: .number(number))
    }

    /// The indent, the marker, and the space after it, as they appear at the start of the line.
    public var text: String {
        switch marker {
        case .bullet: return indent + "• "
        case .number(let number): return indent + "\(number). "
        }
    }

    /// The prefix of the item that follows this one: the same bullet, or the next number.
    public var next: ListItemPrefix {
        switch marker {
        case .bullet: return self
        case .number(let number): return ListItemPrefix(indent: indent, marker: .number(number + 1))
        }
    }

    /// Longer runs of digits are a figure in a sentence, not an item number.
    private static let maximumDigits = 6
}
