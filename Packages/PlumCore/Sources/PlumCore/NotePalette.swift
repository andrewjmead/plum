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

    /// Seven curated Liquid Glass note palettes (Amber, Coral, Tangerine, Rose, Indigo, Sky, Sage)
    /// with luminous translucent canvas tints, crisp body ink, rich accent bold text, and harmonized glass tones.
    public static let all: [NotePalette] = [
        // 1. Amber
        NotePalette(
            index: 0,
            name: "Amber",
            dotSwatch: PlumColor(hex: 0xEBB526),
            light: NoteThemeColors(
                headerBackground: PlumColor(hex: 0xAD7816),
                headerBorder: PlumColor(hex: 0x946510),
                headerForeground: PlumColor(hex: 0xFFFDF8),
                canvasBackground: PlumColor(hex: 0xFFFAE8),
                bodyText: PlumColor(hex: 0x2E2A1F),
                accentText: PlumColor(hex: 0x9A7008),
                linkText: PlumColor(hex: 0x9A7008),
                selectionTint: PlumColor(hex: 0xEBB526, alpha: 0.28),
                dotColor: PlumColor(hex: 0xEBB526),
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
                selectionTint: PlumColor(hex: 0xEBB526, alpha: 0.30),
                dotColor: PlumColor(hex: 0xEBB526),
                caretColor: PlumColor(hex: 0xF2C249),
                glassIconTint: PlumColor(hex: 0xE2CFA0),
                glassShadowTint: PlumColor(hex: 0x000000)
            )
        ),
        // 2. Coral
        NotePalette(
            index: 1,
            name: "Coral",
            dotSwatch: PlumColor(hex: 0xE5574A),
            light: NoteThemeColors(
                headerBackground: PlumColor(hex: 0xB34937),
                headerBorder: PlumColor(hex: 0x993B2C),
                headerForeground: PlumColor(hex: 0xFFFBF9),
                canvasBackground: PlumColor(hex: 0xFFF3F1),
                bodyText: PlumColor(hex: 0x2D2221),
                accentText: PlumColor(hex: 0xB53A2E),
                linkText: PlumColor(hex: 0xB53A2E),
                selectionTint: PlumColor(hex: 0xE5574A, alpha: 0.24),
                dotColor: PlumColor(hex: 0xE5574A),
                caretColor: PlumColor(hex: 0xE5574A),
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
                selectionTint: PlumColor(hex: 0xE5574A, alpha: 0.30),
                dotColor: PlumColor(hex: 0xE5574A),
                caretColor: PlumColor(hex: 0xF58478),
                glassIconTint: PlumColor(hex: 0xE6B9B4),
                glassShadowTint: PlumColor(hex: 0x000000)
            )
        ),
        // 3. Tangerine
        NotePalette(
            index: 2,
            name: "Tangerine",
            dotSwatch: PlumColor(hex: 0xEF8A3A),
            light: NoteThemeColors(
                headerBackground: PlumColor(hex: 0xB85F19),
                headerBorder: PlumColor(hex: 0x9C4E12),
                headerForeground: PlumColor(hex: 0xFFFBF6),
                canvasBackground: PlumColor(hex: 0xFFF6EC),
                bodyText: PlumColor(hex: 0x2E261E),
                accentText: PlumColor(hex: 0xB35A12),
                linkText: PlumColor(hex: 0xB35A12),
                selectionTint: PlumColor(hex: 0xEF8A3A, alpha: 0.26),
                dotColor: PlumColor(hex: 0xEF8A3A),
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
                selectionTint: PlumColor(hex: 0xEF8A3A, alpha: 0.30),
                dotColor: PlumColor(hex: 0xEF8A3A),
                caretColor: PlumColor(hex: 0xF7A763),
                glassIconTint: PlumColor(hex: 0xE6C6A8),
                glassShadowTint: PlumColor(hex: 0x000000)
            )
        ),
        // 4. Rose
        NotePalette(
            index: 3,
            name: "Rose",
            dotSwatch: PlumColor(hex: 0xD76AA4),
            light: NoteThemeColors(
                headerBackground: PlumColor(hex: 0x993C6E),
                headerBorder: PlumColor(hex: 0x802E5A),
                headerForeground: PlumColor(hex: 0xFFF9FC),
                canvasBackground: PlumColor(hex: 0xFEF3F8),
                bodyText: PlumColor(hex: 0x2D2127),
                accentText: PlumColor(hex: 0xA33672),
                linkText: PlumColor(hex: 0xA33672),
                selectionTint: PlumColor(hex: 0xD76AA4, alpha: 0.24),
                dotColor: PlumColor(hex: 0xD76AA4),
                caretColor: PlumColor(hex: 0xD76AA4),
                glassIconTint: PlumColor(hex: 0x703957),
                glassShadowTint: PlumColor(hex: 0x70224C)
            ),
            dark: NoteThemeColors(
                headerBackground: PlumColor(hex: 0x54203C),
                headerBorder: PlumColor(hex: 0x3E162B),
                headerForeground: PlumColor(hex: 0xFAEBF3),
                canvasBackground: PlumColor(hex: 0x1D171B),
                bodyText: PlumColor(hex: 0xF0E8ED),
                accentText: PlumColor(hex: 0xED8EC0),
                linkText: PlumColor(hex: 0xF4A6CF),
                selectionTint: PlumColor(hex: 0xD76AA4, alpha: 0.30),
                dotColor: PlumColor(hex: 0xD76AA4),
                caretColor: PlumColor(hex: 0xED8EC0),
                glassIconTint: PlumColor(hex: 0xE2B8CF),
                glassShadowTint: PlumColor(hex: 0x000000)
            )
        ),
        // 5. Indigo
        NotePalette(
            index: 4,
            name: "Indigo",
            dotSwatch: PlumColor(hex: 0x8B72D4),
            light: NoteThemeColors(
                headerBackground: PlumColor(hex: 0x59459E),
                headerBorder: PlumColor(hex: 0x473682),
                headerForeground: PlumColor(hex: 0xFAF9FF),
                canvasBackground: PlumColor(hex: 0xF6F3FE),
                bodyText: PlumColor(hex: 0x24212F),
                accentText: PlumColor(hex: 0x5E47AD),
                linkText: PlumColor(hex: 0x5E47AD),
                selectionTint: PlumColor(hex: 0x8B72D4, alpha: 0.24),
                dotColor: PlumColor(hex: 0x8B72D4),
                caretColor: PlumColor(hex: 0x8B72D4),
                glassIconTint: PlumColor(hex: 0x4D4175),
                glassShadowTint: PlumColor(hex: 0x3C2C73)
            ),
            dark: NoteThemeColors(
                headerBackground: PlumColor(hex: 0x33275C),
                headerBorder: PlumColor(hex: 0x251C45),
                headerForeground: PlumColor(hex: 0xEEEAFA),
                canvasBackground: PlumColor(hex: 0x18171F),
                bodyText: PlumColor(hex: 0xEBE9F2),
                accentText: PlumColor(hex: 0xB19BF0),
                linkText: PlumColor(hex: 0xC4B2F5),
                selectionTint: PlumColor(hex: 0x8B72D4, alpha: 0.32),
                dotColor: PlumColor(hex: 0x8B72D4),
                caretColor: PlumColor(hex: 0xB19BF0),
                glassIconTint: PlumColor(hex: 0xC7BBE8),
                glassShadowTint: PlumColor(hex: 0x000000)
            )
        ),
        // 6. Sky
        NotePalette(
            index: 5,
            name: "Sky",
            dotSwatch: PlumColor(hex: 0x4B98DE),
            light: NoteThemeColors(
                headerBackground: PlumColor(hex: 0x266BA6),
                headerBorder: PlumColor(hex: 0x1D5687),
                headerForeground: PlumColor(hex: 0xF7FBFF),
                canvasBackground: PlumColor(hex: 0xF1F7FE),
                bodyText: PlumColor(hex: 0x1F2730),
                accentText: PlumColor(hex: 0x2268A6),
                linkText: PlumColor(hex: 0x2268A6),
                selectionTint: PlumColor(hex: 0x4B98DE, alpha: 0.24),
                dotColor: PlumColor(hex: 0x4B98DE),
                caretColor: PlumColor(hex: 0x4B98DE),
                glassIconTint: PlumColor(hex: 0x325373),
                glassShadowTint: PlumColor(hex: 0x1B466E)
            ),
            dark: NoteThemeColors(
                headerBackground: PlumColor(hex: 0x183E61),
                headerBorder: PlumColor(hex: 0x102D47),
                headerForeground: PlumColor(hex: 0xE8F3FC),
                canvasBackground: PlumColor(hex: 0x151A20),
                bodyText: PlumColor(hex: 0xE8EEF4),
                accentText: PlumColor(hex: 0x7ABCF5),
                linkText: PlumColor(hex: 0x95CCF8),
                selectionTint: PlumColor(hex: 0x4B98DE, alpha: 0.30),
                dotColor: PlumColor(hex: 0x4B98DE),
                caretColor: PlumColor(hex: 0x7ABCF5),
                glassIconTint: PlumColor(hex: 0xB2CEE8),
                glassShadowTint: PlumColor(hex: 0x000000)
            )
        ),
        // 7. Sage
        NotePalette(
            index: 6,
            name: "Sage",
            dotSwatch: PlumColor(hex: 0x5AA94B),
            light: NoteThemeColors(
                headerBackground: PlumColor(hex: 0x3D7A32),
                headerBorder: PlumColor(hex: 0x306326),
                headerForeground: PlumColor(hex: 0xF7FCF5),
                canvasBackground: PlumColor(hex: 0xF3FAF0),
                bodyText: PlumColor(hex: 0x212B1E),
                accentText: PlumColor(hex: 0x3B7D2E),
                linkText: PlumColor(hex: 0x3B7D2E),
                selectionTint: PlumColor(hex: 0x5AA94B, alpha: 0.25),
                dotColor: PlumColor(hex: 0x5AA94B),
                caretColor: PlumColor(hex: 0x5AA94B),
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
                selectionTint: PlumColor(hex: 0x5AA94B, alpha: 0.30),
                dotColor: PlumColor(hex: 0x5AA94B),
                caretColor: PlumColor(hex: 0x8AD67B),
                glassIconTint: PlumColor(hex: 0xB8D9B1),
                glassShadowTint: PlumColor(hex: 0x000000)
            )
        )
    ]
}
