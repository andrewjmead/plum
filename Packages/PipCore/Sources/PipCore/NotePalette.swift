import Foundation

public struct PipColor: Codable, Equatable, Hashable, Sendable {
    public let red: Double
    public let green: Double
    public let blue: Double
    public let alpha: Double

    public init(red: Double, green: Double, blue: Double, alpha: Double = 1.0) {
        self.red = red
        self.green = green
        self.blue = blue
        self.alpha = alpha
    }

    public init(hex: UInt32, alpha: Double = 1.0) {
        self.red = Double((hex >> 16) & 0xFF) / 255.0
        self.green = Double((hex >> 8) & 0xFF) / 255.0
        self.blue = Double(hex & 0xFF) / 255.0
        self.alpha = alpha
    }
}

public struct NoteThemeColors: Equatable, Sendable {
    public let headerBackground: PipColor
    public let headerBorder: PipColor
    public let headerForeground: PipColor
    public let canvasBackground: PipColor
    public let bodyText: PipColor
    public let accentText: PipColor
    public let linkText: PipColor
    public let selectionTint: PipColor
    public let dotColor: PipColor

    public init(
        headerBackground: PipColor,
        headerBorder: PipColor,
        headerForeground: PipColor,
        canvasBackground: PipColor,
        bodyText: PipColor,
        accentText: PipColor,
        linkText: PipColor,
        selectionTint: PipColor,
        dotColor: PipColor
    ) {
        self.headerBackground = headerBackground
        self.headerBorder = headerBorder
        self.headerForeground = headerForeground
        self.canvasBackground = canvasBackground
        self.bodyText = bodyText
        self.accentText = accentText
        self.linkText = linkText
        self.selectionTint = selectionTint
        self.dotColor = dotColor
    }
}

public struct NotePalette: Identifiable, Equatable, Sendable {
    public static let slotCount = 7

    public let index: Int
    public let name: String
    public let dotSwatch: PipColor
    public let light: NoteThemeColors
    public let dark: NoteThemeColors

    public var id: Int { index }

    public func colors(isDark: Bool) -> NoteThemeColors {
        isDark ? dark : light
    }

    public static func palette(for index: Int) -> NotePalette {
        let clamped = max(0, min(all.count - 1, index))
        return all[clamped]
    }

    /// Seven curated, cohesive color palettes where the header uses a rich darker accent
    /// and the canvas stays clean, soft, and comfortable for long reading/writing.
    public static let all: [NotePalette] = [
        // 1. Amber / Gold
        NotePalette(
            index: 0,
            name: "Amber",
            dotSwatch: PipColor(hex: 0xF2B93B),
            light: NoteThemeColors(
                headerBackground: PipColor(hex: 0xAD7816),
                headerBorder: PipColor(hex: 0x946510),
                headerForeground: PipColor(hex: 0xFFFDF8),
                canvasBackground: PipColor(hex: 0xFCF9F0),
                bodyText: PipColor(hex: 0x1F1E1A),
                accentText: PipColor(hex: 0x8C5D08),
                linkText: PipColor(hex: 0x9A6605),
                selectionTint: PipColor(hex: 0xE8B949, alpha: 0.28),
                dotColor: PipColor(hex: 0xF5C249)
            ),
            dark: NoteThemeColors(
                headerBackground: PipColor(hex: 0x5C400D),
                headerBorder: PipColor(hex: 0x453009),
                headerForeground: PipColor(hex: 0xFAF3E3),
                canvasBackground: PipColor(hex: 0x1C1A15),
                bodyText: PipColor(hex: 0xECEAE4),
                accentText: PipColor(hex: 0xF0BE59),
                linkText: PipColor(hex: 0xF5CB71),
                selectionTint: PipColor(hex: 0xE6B349, alpha: 0.30),
                dotColor: PipColor(hex: 0xF5C249)
            )
        ),
        // 2. Coral / Terracotta
        NotePalette(
            index: 1,
            name: "Coral",
            dotSwatch: PipColor(hex: 0xF06A54),
            light: NoteThemeColors(
                headerBackground: PipColor(hex: 0xB34937),
                headerBorder: PipColor(hex: 0x993B2C),
                headerForeground: PipColor(hex: 0xFFFBF9),
                canvasBackground: PipColor(hex: 0xFDF6F4),
                bodyText: PipColor(hex: 0x211C1B),
                accentText: PipColor(hex: 0x963626),
                linkText: PipColor(hex: 0xA83D2B),
                selectionTint: PipColor(hex: 0xEB725E, alpha: 0.25),
                dotColor: PipColor(hex: 0xF2735E)
            ),
            dark: NoteThemeColors(
                headerBackground: PipColor(hex: 0x5E261E),
                headerBorder: PipColor(hex: 0x471B15),
                headerForeground: PipColor(hex: 0xFCECE9),
                canvasBackground: PipColor(hex: 0x1E1817),
                bodyText: PipColor(hex: 0xEFE9E7),
                accentText: PipColor(hex: 0xF28B79),
                linkText: PipColor(hex: 0xF7A091),
                selectionTint: PipColor(hex: 0xEB725E, alpha: 0.30),
                dotColor: PipColor(hex: 0xF2735E)
            )
        ),
        // 3. Berry / Rose
        NotePalette(
            index: 2,
            name: "Berry",
            dotSwatch: PipColor(hex: 0xDE6298),
            light: NoteThemeColors(
                headerBackground: PipColor(hex: 0x993C66),
                headerBorder: PipColor(hex: 0x802E53),
                headerForeground: PipColor(hex: 0xFFF9FC),
                canvasBackground: PipColor(hex: 0xFCF5F8),
                bodyText: PipColor(hex: 0x211B1E),
                accentText: PipColor(hex: 0x802A51),
                linkText: PipColor(hex: 0x94325F),
                selectionTint: PipColor(hex: 0xDF6D9E, alpha: 0.25),
                dotColor: PipColor(hex: 0xE670A3)
            ),
            dark: NoteThemeColors(
                headerBackground: PipColor(hex: 0x542038),
                headerBorder: PipColor(hex: 0x3E1629),
                headerForeground: PipColor(hex: 0xFAEBF2),
                canvasBackground: PipColor(hex: 0x1D171A),
                bodyText: PipColor(hex: 0xEFE9EC),
                accentText: PipColor(hex: 0xEB8CB5),
                linkText: PipColor(hex: 0xF2A2C5),
                selectionTint: PipColor(hex: 0xDF6D9E, alpha: 0.30),
                dotColor: PipColor(hex: 0xE670A3)
            )
        ),
        // 4. Indigo / Slate Violet
        NotePalette(
            index: 3,
            name: "Indigo",
            dotSwatch: PipColor(hex: 0x8B84E8),
            light: NoteThemeColors(
                headerBackground: PipColor(hex: 0x54509B),
                headerBorder: PipColor(hex: 0x433F82),
                headerForeground: PipColor(hex: 0xFAF9FF),
                canvasBackground: PipColor(hex: 0xF6F6FC),
                bodyText: PipColor(hex: 0x1C1C22),
                accentText: PipColor(hex: 0x433E87),
                linkText: PipColor(hex: 0x504BA0),
                selectionTint: PipColor(hex: 0x8881E0, alpha: 0.25),
                dotColor: PipColor(hex: 0x9690EB)
            ),
            dark: NoteThemeColors(
                headerBackground: PipColor(hex: 0x2F2C59),
                headerBorder: PipColor(hex: 0x222042),
                headerForeground: PipColor(hex: 0xECEBFA),
                canvasBackground: PipColor(hex: 0x18181F),
                bodyText: PipColor(hex: 0xEAEAF0),
                accentText: PipColor(hex: 0xA9A4F2),
                linkText: PipColor(hex: 0xBCB8F7),
                selectionTint: PipColor(hex: 0x8881E0, alpha: 0.32),
                dotColor: PipColor(hex: 0x9690EB)
            )
        ),
        // 5. Ocean / Cerulean
        NotePalette(
            index: 4,
            name: "Ocean",
            dotSwatch: PipColor(hex: 0x55A8E0),
            light: NoteThemeColors(
                headerBackground: PipColor(hex: 0x2A6B96),
                headerBorder: PipColor(hex: 0x20577C),
                headerForeground: PipColor(hex: 0xF7FBFF),
                canvasBackground: PipColor(hex: 0xF3F8FC),
                bodyText: PipColor(hex: 0x1A1E22),
                accentText: PipColor(hex: 0x1F567A),
                linkText: PipColor(hex: 0x246794),
                selectionTint: PipColor(hex: 0x55A6DB, alpha: 0.25),
                dotColor: PipColor(hex: 0x62B1E6)
            ),
            dark: NoteThemeColors(
                headerBackground: PipColor(hex: 0x193D57),
                headerBorder: PipColor(hex: 0x112C40),
                headerForeground: PipColor(hex: 0xE8F3FA),
                canvasBackground: PipColor(hex: 0x161B1F),
                bodyText: PipColor(hex: 0xE8EDF0),
                accentText: PipColor(hex: 0x7BC0ED),
                linkText: PipColor(hex: 0x94CEF2),
                selectionTint: PipColor(hex: 0x55A6DB, alpha: 0.30),
                dotColor: PipColor(hex: 0x62B1E6)
            )
        ),
        // 6. Teal / Pine
        NotePalette(
            index: 5,
            name: "Teal",
            dotSwatch: PipColor(hex: 0x45BDAF),
            light: NoteThemeColors(
                headerBackground: PipColor(hex: 0x23756F),
                headerBorder: PipColor(hex: 0x1A5E59),
                headerForeground: PipColor(hex: 0xF7FCFB),
                canvasBackground: PipColor(hex: 0xF2FAF9),
                bodyText: PipColor(hex: 0x19201F),
                accentText: PipColor(hex: 0x175E59),
                linkText: PipColor(hex: 0x1C706A),
                selectionTint: PipColor(hex: 0x4AB8AC, alpha: 0.25),
                dotColor: PipColor(hex: 0x52C7B9)
            ),
            dark: NoteThemeColors(
                headerBackground: PipColor(hex: 0x164542),
                headerBorder: PipColor(hex: 0x0F3330),
                headerForeground: PipColor(hex: 0xE6F7F5),
                canvasBackground: PipColor(hex: 0x151C1B),
                bodyText: PipColor(hex: 0xE7EFEE),
                accentText: PipColor(hex: 0x6BD1C5),
                linkText: PipColor(hex: 0x85DDD3),
                selectionTint: PipColor(hex: 0x4AB8AC, alpha: 0.30),
                dotColor: PipColor(hex: 0x52C7B9)
            )
        ),
        // 7. Sage / Moss (matching the classic green note 7 aesthetic)
        NotePalette(
            index: 6,
            name: "Sage",
            dotSwatch: PipColor(hex: 0x7BC43F),
            light: NoteThemeColors(
                headerBackground: PipColor(hex: 0x557330),
                headerBorder: PipColor(hex: 0x445E24),
                headerForeground: PipColor(hex: 0xFAFDF6),
                canvasBackground: PipColor(hex: 0xF7FAF0),
                bodyText: PipColor(hex: 0x1C1F18),
                accentText: PipColor(hex: 0x4B6628),
                linkText: PipColor(hex: 0x55752B),
                selectionTint: PipColor(hex: 0x7FC242, alpha: 0.26),
                dotColor: PipColor(hex: 0x85CC47)
            ),
            dark: NoteThemeColors(
                headerBackground: PipColor(hex: 0x33471C),
                headerBorder: PipColor(hex: 0x253613),
                headerForeground: PipColor(hex: 0xEEF7E4),
                canvasBackground: PipColor(hex: 0x181C15),
                bodyText: PipColor(hex: 0xEAEFE5),
                accentText: PipColor(hex: 0xA2D66B),
                linkText: PipColor(hex: 0xB6E386),
                selectionTint: PipColor(hex: 0x7FC242, alpha: 0.30),
                dotColor: PipColor(hex: 0x85CC47)
            )
        )
    ]
}
