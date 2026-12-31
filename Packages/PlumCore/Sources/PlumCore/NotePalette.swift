import Foundation

public struct PlumColor: Codable, Equatable, Hashable, Sendable {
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
    public let headerBackground: PlumColor
    public let headerBorder: PlumColor
    public let headerForeground: PlumColor
    public let canvasBackground: PlumColor
    public let bodyText: PlumColor
    public let accentText: PlumColor
    public let linkText: PlumColor
    public let selectionTint: PlumColor
    public let dotColor: PlumColor
    public let caretColor: PlumColor
    public let glassIconTint: PlumColor
    public let glassShadowTint: PlumColor

    public init(
        headerBackground: PlumColor,
        headerBorder: PlumColor,
        headerForeground: PlumColor,
        canvasBackground: PlumColor,
        bodyText: PlumColor,
        accentText: PlumColor,
        linkText: PlumColor,
        selectionTint: PlumColor,
        dotColor: PlumColor,
        caretColor: PlumColor,
        glassIconTint: PlumColor,
        glassShadowTint: PlumColor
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
        self.caretColor = caretColor
        self.glassIconTint = glassIconTint
        self.glassShadowTint = glassShadowTint
    }
}

public struct NotePalette: Identifiable, Equatable, Sendable {
    public static let slotCount = 7

    public let index: Int
    public let name: String
    public let dotSwatch: PlumColor
    public let lightFocusHalo: PlumColor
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

    /// Colors follow slot order. Notes are stored by index, not color.
    public static let all: [NotePalette] = [
        NotePalette(
            index: 0,
            name: "Plum",
            dotSwatch: PlumColor(hex: 0x994993),
            lightFocusHalo: PlumColor(hex: 0xF0D9ED),
            light: NoteThemeColors(
                headerBackground: PlumColor(hex: 0x783574),
                headerBorder: PlumColor(hex: 0x612B5D),
                headerForeground: PlumColor(hex: 0xFFF9FF),
                canvasBackground: PlumColor(hex: 0xFBF2FA),
                bodyText: PlumColor(hex: 0x2D212C),
                accentText: PlumColor(hex: 0x853F80),
                linkText: PlumColor(hex: 0x853F80),
                selectionTint: PlumColor(hex: 0x994993, alpha: 0.24),
                dotColor: PlumColor(hex: 0x994993),
                caretColor: PlumColor(hex: 0x994993),
                glassIconTint: PlumColor(hex: 0x70396B),
                glassShadowTint: PlumColor(hex: 0x70226A)
            ),
            dark: NoteThemeColors(
                headerBackground: PlumColor(hex: 0x50204D),
                headerBorder: PlumColor(hex: 0x3E163B),
                headerForeground: PlumColor(hex: 0xFAEBF9),
                canvasBackground: PlumColor(hex: 0x1D171D),
                bodyText: PlumColor(hex: 0xF0E8EF),
                accentText: PlumColor(hex: 0xE794E0),
                linkText: PlumColor(hex: 0xF4ABEE),
                selectionTint: PlumColor(hex: 0x994993, alpha: 0.30),
                dotColor: PlumColor(hex: 0x994993),
                caretColor: PlumColor(hex: 0xE794E0),
                glassIconTint: PlumColor(hex: 0xE2B8DF),
                glassShadowTint: PlumColor(hex: 0x000000)
            )
        ),
        NotePalette(
            index: 1,
            name: "Coral",
            dotSwatch: PlumColor(hex: 0xDB595D),
            lightFocusHalo: PlumColor(hex: 0xF9D8D7),
            light: NoteThemeColors(
                headerBackground: PlumColor(hex: 0xB34937),
                headerBorder: PlumColor(hex: 0x993B2C),
                headerForeground: PlumColor(hex: 0xFFFBF9),
                canvasBackground: PlumColor(hex: 0xFFF2F1),
                bodyText: PlumColor(hex: 0x2D2221),
                accentText: PlumColor(hex: 0xB53A2E),
                linkText: PlumColor(hex: 0xB53A2E),
                selectionTint: PlumColor(hex: 0xDB595D, alpha: 0.24),
                dotColor: PlumColor(hex: 0xDB595D),
                caretColor: PlumColor(hex: 0xDB595D),
                glassIconTint: PlumColor(hex: 0x753B36),
                glassShadowTint: PlumColor(hex: 0x78251C)
            ),
            dark: NoteThemeColors(
                headerBackground: PlumColor(hex: 0x5E261E),
                headerBorder: PlumColor(hex: 0x471B15),
                headerForeground: PlumColor(hex: 0xFCECE9),
                canvasBackground: PlumColor(hex: 0x1E1716),
                bodyText: PlumColor(hex: 0xF1E9E8),
                accentText: PlumColor(hex: 0xF58478),
                linkText: PlumColor(hex: 0xF89D93),
                selectionTint: PlumColor(hex: 0xDB595D, alpha: 0.30),
                dotColor: PlumColor(hex: 0xDB595D),
                caretColor: PlumColor(hex: 0xF58478),
                glassIconTint: PlumColor(hex: 0xE6B9B4),
                glassShadowTint: PlumColor(hex: 0x000000)
            )
        ),
        NotePalette(
            index: 2,
            name: "Orange",
            dotSwatch: PlumColor(hex: 0xE58334),
            lightFocusHalo: PlumColor(hex: 0xF6DCCA),
            light: NoteThemeColors(
                headerBackground: PlumColor(hex: 0xB85F19),
                headerBorder: PlumColor(hex: 0x9C4E12),
                headerForeground: PlumColor(hex: 0xFFFBF6),
                canvasBackground: PlumColor(hex: 0xFDF3EC),
                bodyText: PlumColor(hex: 0x2E261E),
                accentText: PlumColor(hex: 0xA14C0E),
                linkText: PlumColor(hex: 0xA14C0E),
                selectionTint: PlumColor(hex: 0xE58334, alpha: 0.26),
                dotColor: PlumColor(hex: 0xE58334),
                caretColor: PlumColor(hex: 0xEB832E),
                glassIconTint: PlumColor(hex: 0x754C29),
                glassShadowTint: PlumColor(hex: 0x7A4212)
            ),
            dark: NoteThemeColors(
                headerBackground: PlumColor(hex: 0x5E3210),
                headerBorder: PlumColor(hex: 0x47250B),
                headerForeground: PlumColor(hex: 0xFCEEE0),
                canvasBackground: PlumColor(hex: 0x1E1914),
                bodyText: PlumColor(hex: 0xF0EAE4),
                accentText: PlumColor(hex: 0xF7A763),
                linkText: PlumColor(hex: 0xFABB82),
                selectionTint: PlumColor(hex: 0xE58334, alpha: 0.30),
                dotColor: PlumColor(hex: 0xE58334),
                caretColor: PlumColor(hex: 0xF7A763),
                glassIconTint: PlumColor(hex: 0xE6C6A8),
                glassShadowTint: PlumColor(hex: 0x000000)
            )
        ),
        NotePalette(
            index: 3,
            name: "Honey",
            dotSwatch: PlumColor(hex: 0xDEB122),
            lightFocusHalo: PlumColor(hex: 0xEBE1C6),
            light: NoteThemeColors(
                headerBackground: PlumColor(hex: 0xAD7816),
                headerBorder: PlumColor(hex: 0x946510),
                headerForeground: PlumColor(hex: 0xFFFDF8),
                canvasBackground: PlumColor(hex: 0xF9F5EB),
                bodyText: PlumColor(hex: 0x2E2A1F),
                accentText: PlumColor(hex: 0x886108),
                linkText: PlumColor(hex: 0x886108),
                selectionTint: PlumColor(hex: 0xDEB122, alpha: 0.28),
                dotColor: PlumColor(hex: 0xDEB122),
                caretColor: PlumColor(hex: 0xE0AA12),
                glassIconTint: PlumColor(hex: 0x6E5A22),
                glassShadowTint: PlumColor(hex: 0x785A0A)
            ),
            dark: NoteThemeColors(
                headerBackground: PlumColor(hex: 0x5C400D),
                headerBorder: PlumColor(hex: 0x453009),
                headerForeground: PlumColor(hex: 0xFAF3E3),
                canvasBackground: PlumColor(hex: 0x1D1A13),
                bodyText: PlumColor(hex: 0xF0ECE2),
                accentText: PlumColor(hex: 0xF2C249),
                linkText: PlumColor(hex: 0xF5CE6B),
                selectionTint: PlumColor(hex: 0xDEB122, alpha: 0.30),
                dotColor: PlumColor(hex: 0xDEB122),
                caretColor: PlumColor(hex: 0xF2C249),
                glassIconTint: PlumColor(hex: 0xE2CFA0),
                glassShadowTint: PlumColor(hex: 0x000000)
            )
        ),
        NotePalette(
            index: 4,
            name: "Leaf",
            dotSwatch: PlumColor(hex: 0x58A547),
            lightFocusHalo: PlumColor(hex: 0xD5E8D1),
            light: NoteThemeColors(
                headerBackground: PlumColor(hex: 0x3D7A32),
                headerBorder: PlumColor(hex: 0x306326),
                headerForeground: PlumColor(hex: 0xF7FCF5),
                canvasBackground: PlumColor(hex: 0xF0F8EF),
                bodyText: PlumColor(hex: 0x212B1E),
                accentText: PlumColor(hex: 0x34732A),
                linkText: PlumColor(hex: 0x34732A),
                selectionTint: PlumColor(hex: 0x58A547, alpha: 0.25),
                dotColor: PlumColor(hex: 0x58A547),
                caretColor: PlumColor(hex: 0x58A547),
                glassIconTint: PlumColor(hex: 0x3D6136),
                glassShadowTint: PlumColor(hex: 0x26521E)
            ),
            dark: NoteThemeColors(
                headerBackground: PlumColor(hex: 0x244A1E),
                headerBorder: PlumColor(hex: 0x1A3815),
                headerForeground: PlumColor(hex: 0xEBF7E8),
                canvasBackground: PlumColor(hex: 0x161B15),
                bodyText: PlumColor(hex: 0xE9F0E7),
                accentText: PlumColor(hex: 0x8AD67B),
                linkText: PlumColor(hex: 0xA3E396),
                selectionTint: PlumColor(hex: 0x58A547, alpha: 0.30),
                dotColor: PlumColor(hex: 0x58A547),
                caretColor: PlumColor(hex: 0x8AD67B),
                glassIconTint: PlumColor(hex: 0xB8D9B1),
                glassShadowTint: PlumColor(hex: 0x000000)
            )
        ),
        NotePalette(
            index: 5,
            name: "Sky",
            dotSwatch: PlumColor(hex: 0x3DB7F4),
            lightFocusHalo: PlumColor(hex: 0xCBE6F7),
            light: NoteThemeColors(
                headerBackground: PlumColor(hex: 0x266BA6),
                headerBorder: PlumColor(hex: 0x1D5687),
                headerForeground: PlumColor(hex: 0xF7FBFF),
                canvasBackground: PlumColor(hex: 0xEDF7FD),
                bodyText: PlumColor(hex: 0x1F2730),
                accentText: PlumColor(hex: 0x146B94),
                linkText: PlumColor(hex: 0x146B94),
                selectionTint: PlumColor(hex: 0x3DB7F4, alpha: 0.24),
                dotColor: PlumColor(hex: 0x3DB7F4),
                caretColor: PlumColor(hex: 0x3DB7F4),
                glassIconTint: PlumColor(hex: 0x325373),
                glassShadowTint: PlumColor(hex: 0x1B466E)
            ),
            dark: NoteThemeColors(
                headerBackground: PlumColor(hex: 0x183E61),
                headerBorder: PlumColor(hex: 0x102D47),
                headerForeground: PlumColor(hex: 0xE8F3FC),
                canvasBackground: PlumColor(hex: 0x141D21),
                bodyText: PlumColor(hex: 0xE8EEF4),
                accentText: PlumColor(hex: 0x75D1FF),
                linkText: PlumColor(hex: 0xA0E1FF),
                selectionTint: PlumColor(hex: 0x3DB7F4, alpha: 0.30),
                dotColor: PlumColor(hex: 0x3DB7F4),
                caretColor: PlumColor(hex: 0x75D1FF),
                glassIconTint: PlumColor(hex: 0xB2CEE8),
                glassShadowTint: PlumColor(hex: 0x000000)
            )
        ),
        NotePalette(
            index: 6,
            name: "Blue",
            dotSwatch: PlumColor(hex: 0x266EC3),
            lightFocusHalo: PlumColor(hex: 0xD1E3FA),
            light: NoteThemeColors(
                headerBackground: PlumColor(hex: 0x205DA4),
                headerBorder: PlumColor(hex: 0x194A82),
                headerForeground: PlumColor(hex: 0xF9FBFF),
                canvasBackground: PlumColor(hex: 0xEFF6FF),
                bodyText: PlumColor(hex: 0x202732),
                accentText: PlumColor(hex: 0x205DA4),
                linkText: PlumColor(hex: 0x205DA4),
                selectionTint: PlumColor(hex: 0x266EC3, alpha: 0.24),
                dotColor: PlumColor(hex: 0x266EC3),
                caretColor: PlumColor(hex: 0x266EC3),
                glassIconTint: PlumColor(hex: 0x304E75),
                glassShadowTint: PlumColor(hex: 0x1D4073)
            ),
            dark: NoteThemeColors(
                headerBackground: PlumColor(hex: 0x173B66),
                headerBorder: PlumColor(hex: 0x102B49),
                headerForeground: PlumColor(hex: 0xEAF2FA),
                canvasBackground: PlumColor(hex: 0x141923),
                bodyText: PlumColor(hex: 0xE9EDF5),
                accentText: PlumColor(hex: 0x88B9FF),
                linkText: PlumColor(hex: 0xA4CBFF),
                selectionTint: PlumColor(hex: 0x266EC3, alpha: 0.32),
                dotColor: PlumColor(hex: 0x266EC3),
                caretColor: PlumColor(hex: 0x88B9FF),
                glassIconTint: PlumColor(hex: 0xB2CBE8),
                glassShadowTint: PlumColor(hex: 0x000000)
            )
        )
    ]
}
