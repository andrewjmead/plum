import Foundation

public struct RGBColor: Codable, Equatable, Hashable, Sendable {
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
    public let headerBackground: RGBColor
    public let headerBorder: RGBColor
    public let headerForeground: RGBColor
    public let canvasBackground: RGBColor
    public let bodyText: RGBColor
    public let accentText: RGBColor
    public let linkText: RGBColor
    public let selectionTint: RGBColor
    public let dotColor: RGBColor

    public init(
        headerBackground: RGBColor,
        headerBorder: RGBColor,
        headerForeground: RGBColor,
        canvasBackground: RGBColor,
        bodyText: RGBColor,
        accentText: RGBColor,
        linkText: RGBColor,
        selectionTint: RGBColor,
        dotColor: RGBColor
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
    public let dotSwatch: RGBColor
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
            dotSwatch: RGBColor(hex: 0xF2B93B),
            light: NoteThemeColors(
                headerBackground: RGBColor(hex: 0xAD7816),
                headerBorder: RGBColor(hex: 0x946510),
                headerForeground: RGBColor(hex: 0xFFFDF8),
                canvasBackground: RGBColor(hex: 0xFCF9F0),
                bodyText: RGBColor(hex: 0x1F1E1A),
                accentText: RGBColor(hex: 0x8C5D08),
                linkText: RGBColor(hex: 0x9A6605),
                selectionTint: RGBColor(hex: 0xE8B949, alpha: 0.28),
                dotColor: RGBColor(hex: 0xF5C249)
            ),
            dark: NoteThemeColors(
                headerBackground: RGBColor(hex: 0x5C400D),
                headerBorder: RGBColor(hex: 0x453009),
                headerForeground: RGBColor(hex: 0xFAF3E3),
                canvasBackground: RGBColor(hex: 0x1C1A15),
                bodyText: RGBColor(hex: 0xECEAE4),
                accentText: RGBColor(hex: 0xF0BE59),
                linkText: RGBColor(hex: 0xF5CB71),
                selectionTint: RGBColor(hex: 0xE6B349, alpha: 0.30),
                dotColor: RGBColor(hex: 0xF5C249)
            )
        ),
        // 2. Coral / Terracotta
        NotePalette(
            index: 1,
            name: "Coral",
            dotSwatch: RGBColor(hex: 0xF06A54),
            light: NoteThemeColors(
                headerBackground: RGBColor(hex: 0xB34937),
                headerBorder: RGBColor(hex: 0x993B2C),
                headerForeground: RGBColor(hex: 0xFFFBF9),
                canvasBackground: RGBColor(hex: 0xFDF6F4),
                bodyText: RGBColor(hex: 0x211C1B),
                accentText: RGBColor(hex: 0x963626),
                linkText: RGBColor(hex: 0xA83D2B),
                selectionTint: RGBColor(hex: 0xEB725E, alpha: 0.25),
                dotColor: RGBColor(hex: 0xF2735E)
            ),
            dark: NoteThemeColors(
                headerBackground: RGBColor(hex: 0x5E261E),
                headerBorder: RGBColor(hex: 0x471B15),
                headerForeground: RGBColor(hex: 0xFCECE9),
                canvasBackground: RGBColor(hex: 0x1E1817),
                bodyText: RGBColor(hex: 0xEFE9E7),
                accentText: RGBColor(hex: 0xF28B79),
                linkText: RGBColor(hex: 0xF7A091),
                selectionTint: RGBColor(hex: 0xEB725E, alpha: 0.30),
                dotColor: RGBColor(hex: 0xF2735E)
            )
        ),
        // 3. Berry / Rose
        NotePalette(
            index: 2,
            name: "Berry",
            dotSwatch: RGBColor(hex: 0xDE6298),
            light: NoteThemeColors(
                headerBackground: RGBColor(hex: 0x993C66),
                headerBorder: RGBColor(hex: 0x802E53),
                headerForeground: RGBColor(hex: 0xFFF9FC),
                canvasBackground: RGBColor(hex: 0xFCF5F8),
                bodyText: RGBColor(hex: 0x211B1E),
                accentText: RGBColor(hex: 0x802A51),
                linkText: RGBColor(hex: 0x94325F),
                selectionTint: RGBColor(hex: 0xDF6D9E, alpha: 0.25),
                dotColor: RGBColor(hex: 0xE670A3)
            ),
            dark: NoteThemeColors(
                headerBackground: RGBColor(hex: 0x542038),
                headerBorder: RGBColor(hex: 0x3E1629),
                headerForeground: RGBColor(hex: 0xFAEBF2),
                canvasBackground: RGBColor(hex: 0x1D171A),
                bodyText: RGBColor(hex: 0xEFE9EC),
                accentText: RGBColor(hex: 0xEB8CB5),
                linkText: RGBColor(hex: 0xF2A2C5),
                selectionTint: RGBColor(hex: 0xDF6D9E, alpha: 0.30),
                dotColor: RGBColor(hex: 0xE670A3)
            )
        ),
        // 4. Indigo / Slate Violet
        NotePalette(
            index: 3,
            name: "Indigo",
            dotSwatch: RGBColor(hex: 0x8B84E8),
            light: NoteThemeColors(
                headerBackground: RGBColor(hex: 0x54509B),
                headerBorder: RGBColor(hex: 0x433F82),
                headerForeground: RGBColor(hex: 0xFAF9FF),
                canvasBackground: RGBColor(hex: 0xF6F6FC),
                bodyText: RGBColor(hex: 0x1C1C22),
                accentText: RGBColor(hex: 0x433E87),
                linkText: RGBColor(hex: 0x504BA0),
                selectionTint: RGBColor(hex: 0x8881E0, alpha: 0.25),
                dotColor: RGBColor(hex: 0x9690EB)
            ),
            dark: NoteThemeColors(
                headerBackground: RGBColor(hex: 0x2F2C59),
                headerBorder: RGBColor(hex: 0x222042),
                headerForeground: RGBColor(hex: 0xECEBFA),
                canvasBackground: RGBColor(hex: 0x18181F),
                bodyText: RGBColor(hex: 0xEAEAF0),
                accentText: RGBColor(hex: 0xA9A4F2),
                linkText: RGBColor(hex: 0xBCB8F7),
                selectionTint: RGBColor(hex: 0x8881E0, alpha: 0.32),
                dotColor: RGBColor(hex: 0x9690EB)
            )
        ),
        // 5. Ocean / Cerulean
        NotePalette(
            index: 4,
            name: "Ocean",
            dotSwatch: RGBColor(hex: 0x55A8E0),
            light: NoteThemeColors(
                headerBackground: RGBColor(hex: 0x2A6B96),
                headerBorder: RGBColor(hex: 0x20577C),
                headerForeground: RGBColor(hex: 0xF7FBFF),
                canvasBackground: RGBColor(hex: 0xF3F8FC),
                bodyText: RGBColor(hex: 0x1A1E22),
                accentText: RGBColor(hex: 0x1F567A),
                linkText: RGBColor(hex: 0x246794),
                selectionTint: RGBColor(hex: 0x55A6DB, alpha: 0.25),
                dotColor: RGBColor(hex: 0x62B1E6)
            ),
            dark: NoteThemeColors(
                headerBackground: RGBColor(hex: 0x193D57),
                headerBorder: RGBColor(hex: 0x112C40),
                headerForeground: RGBColor(hex: 0xE8F3FA),
                canvasBackground: RGBColor(hex: 0x161B1F),
                bodyText: RGBColor(hex: 0xE8EDF0),
                accentText: RGBColor(hex: 0x7BC0ED),
                linkText: RGBColor(hex: 0x94CEF2),
                selectionTint: RGBColor(hex: 0x55A6DB, alpha: 0.30),
                dotColor: RGBColor(hex: 0x62B1E6)
            )
        ),
        // 6. Teal / Pine
        NotePalette(
            index: 5,
            name: "Teal",
            dotSwatch: RGBColor(hex: 0x45BDAF),
            light: NoteThemeColors(
                headerBackground: RGBColor(hex: 0x23756F),
                headerBorder: RGBColor(hex: 0x1A5E59),
                headerForeground: RGBColor(hex: 0xF7FCFB),
                canvasBackground: RGBColor(hex: 0xF2FAF9),
                bodyText: RGBColor(hex: 0x19201F),
                accentText: RGBColor(hex: 0x175E59),
                linkText: RGBColor(hex: 0x1C706A),
                selectionTint: RGBColor(hex: 0x4AB8AC, alpha: 0.25),
                dotColor: RGBColor(hex: 0x52C7B9)
            ),
            dark: NoteThemeColors(
                headerBackground: RGBColor(hex: 0x164542),
                headerBorder: RGBColor(hex: 0x0F3330),
                headerForeground: RGBColor(hex: 0xE6F7F5),
                canvasBackground: RGBColor(hex: 0x151C1B),
                bodyText: RGBColor(hex: 0xE7EFEE),
                accentText: RGBColor(hex: 0x6BD1C5),
                linkText: RGBColor(hex: 0x85DDD3),
                selectionTint: RGBColor(hex: 0x4AB8AC, alpha: 0.30),
                dotColor: RGBColor(hex: 0x52C7B9)
            )
        ),
        // 7. Sage / Moss (matching the classic green note 7 aesthetic)
        NotePalette(
            index: 6,
            name: "Sage",
            dotSwatch: RGBColor(hex: 0x7BC43F),
            light: NoteThemeColors(
                headerBackground: RGBColor(hex: 0x557330),
                headerBorder: RGBColor(hex: 0x445E24),
                headerForeground: RGBColor(hex: 0xFAFDF6),
                canvasBackground: RGBColor(hex: 0xF7FAF0),
                bodyText: RGBColor(hex: 0x1C1F18),
                accentText: RGBColor(hex: 0x4B6628),
                linkText: RGBColor(hex: 0x55752B),
                selectionTint: RGBColor(hex: 0x7FC242, alpha: 0.26),
                dotColor: RGBColor(hex: 0x85CC47)
            ),
            dark: NoteThemeColors(
                headerBackground: RGBColor(hex: 0x33471C),
                headerBorder: RGBColor(hex: 0x253613),
                headerForeground: RGBColor(hex: 0xEEF7E4),
                canvasBackground: RGBColor(hex: 0x181C15),
                bodyText: RGBColor(hex: 0xEAEFE5),
                accentText: RGBColor(hex: 0xA2D66B),
                linkText: RGBColor(hex: 0xB6E386),
                selectionTint: RGBColor(hex: 0x7FC242, alpha: 0.30),
                dotColor: RGBColor(hex: 0x85CC47)
            )
        )
    ]
}
