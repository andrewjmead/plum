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
    public let caretColor: PipColor
    public let glassIconTint: PipColor
    public let glassShadowTint: PipColor

    public init(
        headerBackground: PipColor,
        headerBorder: PipColor,
        headerForeground: PipColor,
        canvasBackground: PipColor,
        bodyText: PipColor,
        accentText: PipColor,
        linkText: PipColor,
        selectionTint: PipColor,
        dotColor: PipColor,
        caretColor: PipColor,
        glassIconTint: PipColor,
        glassShadowTint: PipColor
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

    /// Seven curated Liquid Glass note palettes (Amber, Coral, Tangerine, Rose, Indigo, Sky, Sage)
    /// with luminous translucent canvas tints, crisp body ink, rich accent bold text, and harmonized glass tones.
    public static let all: [NotePalette] = [
        // 1. Amber
        NotePalette(
            index: 0,
            name: "Amber",
            dotSwatch: PipColor(hex: 0xEBB526),
            light: NoteThemeColors(
                headerBackground: PipColor(hex: 0xAD7816),
                headerBorder: PipColor(hex: 0x946510),
                headerForeground: PipColor(hex: 0xFFFDF8),
                canvasBackground: PipColor(hex: 0xFFFAE8),
                bodyText: PipColor(hex: 0x2E2A1F),
                accentText: PipColor(hex: 0x9A7008),
                linkText: PipColor(hex: 0x9A7008),
                selectionTint: PipColor(hex: 0xEBB526, alpha: 0.28),
                dotColor: PipColor(hex: 0xEBB526),
                caretColor: PipColor(hex: 0xE0AA12),
                glassIconTint: PipColor(hex: 0x6E5A22),
                glassShadowTint: PipColor(hex: 0x785A0A)
            ),
            dark: NoteThemeColors(
                headerBackground: PipColor(hex: 0x5C400D),
                headerBorder: PipColor(hex: 0x453009),
                headerForeground: PipColor(hex: 0xFAF3E3),
                canvasBackground: PipColor(hex: 0x1D1A13),
                bodyText: PipColor(hex: 0xF0ECE2),
                accentText: PipColor(hex: 0xF2C249),
                linkText: PipColor(hex: 0xF5CE6B),
                selectionTint: PipColor(hex: 0xEBB526, alpha: 0.30),
                dotColor: PipColor(hex: 0xEBB526),
                caretColor: PipColor(hex: 0xF2C249),
                glassIconTint: PipColor(hex: 0xE2CFA0),
                glassShadowTint: PipColor(hex: 0x000000)
            )
        ),
        // 2. Coral
        NotePalette(
            index: 1,
            name: "Coral",
            dotSwatch: PipColor(hex: 0xE5574A),
            light: NoteThemeColors(
                headerBackground: PipColor(hex: 0xB34937),
                headerBorder: PipColor(hex: 0x993B2C),
                headerForeground: PipColor(hex: 0xFFFBF9),
                canvasBackground: PipColor(hex: 0xFFF3F1),
                bodyText: PipColor(hex: 0x2D2221),
                accentText: PipColor(hex: 0xB53A2E),
                linkText: PipColor(hex: 0xB53A2E),
                selectionTint: PipColor(hex: 0xE5574A, alpha: 0.24),
                dotColor: PipColor(hex: 0xE5574A),
                caretColor: PipColor(hex: 0xE5574A),
                glassIconTint: PipColor(hex: 0x753B36),
                glassShadowTint: PipColor(hex: 0x78251C)
            ),
            dark: NoteThemeColors(
                headerBackground: PipColor(hex: 0x5E261E),
                headerBorder: PipColor(hex: 0x471B15),
                headerForeground: PipColor(hex: 0xFCECE9),
                canvasBackground: PipColor(hex: 0x1E1716),
                bodyText: PipColor(hex: 0xF1E9E8),
                accentText: PipColor(hex: 0xF58478),
                linkText: PipColor(hex: 0xF89D93),
                selectionTint: PipColor(hex: 0xE5574A, alpha: 0.30),
                dotColor: PipColor(hex: 0xE5574A),
                caretColor: PipColor(hex: 0xF58478),
                glassIconTint: PipColor(hex: 0xE6B9B4),
                glassShadowTint: PipColor(hex: 0x000000)
            )
        ),
        // 3. Tangerine
        NotePalette(
            index: 2,
            name: "Tangerine",
            dotSwatch: PipColor(hex: 0xEF8A3A),
            light: NoteThemeColors(
                headerBackground: PipColor(hex: 0xB85F19),
                headerBorder: PipColor(hex: 0x9C4E12),
                headerForeground: PipColor(hex: 0xFFFBF6),
                canvasBackground: PipColor(hex: 0xFFF6EC),
                bodyText: PipColor(hex: 0x2E261E),
                accentText: PipColor(hex: 0xB35A12),
                linkText: PipColor(hex: 0xB35A12),
                selectionTint: PipColor(hex: 0xEF8A3A, alpha: 0.26),
                dotColor: PipColor(hex: 0xEF8A3A),
                caretColor: PipColor(hex: 0xEB832E),
                glassIconTint: PipColor(hex: 0x754C29),
                glassShadowTint: PipColor(hex: 0x7A4212)
            ),
            dark: NoteThemeColors(
                headerBackground: PipColor(hex: 0x5E3210),
                headerBorder: PipColor(hex: 0x47250B),
                headerForeground: PipColor(hex: 0xFCEEE0),
                canvasBackground: PipColor(hex: 0x1E1914),
                bodyText: PipColor(hex: 0xF0EAE4),
                accentText: PipColor(hex: 0xF7A763),
                linkText: PipColor(hex: 0xFABB82),
                selectionTint: PipColor(hex: 0xEF8A3A, alpha: 0.30),
                dotColor: PipColor(hex: 0xEF8A3A),
                caretColor: PipColor(hex: 0xF7A763),
                glassIconTint: PipColor(hex: 0xE6C6A8),
                glassShadowTint: PipColor(hex: 0x000000)
            )
        ),
        // 4. Rose
        NotePalette(
            index: 3,
            name: "Rose",
            dotSwatch: PipColor(hex: 0xD76AA4),
            light: NoteThemeColors(
                headerBackground: PipColor(hex: 0x993C6E),
                headerBorder: PipColor(hex: 0x802E5A),
                headerForeground: PipColor(hex: 0xFFF9FC),
                canvasBackground: PipColor(hex: 0xFEF3F8),
                bodyText: PipColor(hex: 0x2D2127),
                accentText: PipColor(hex: 0xA33672),
                linkText: PipColor(hex: 0xA33672),
                selectionTint: PipColor(hex: 0xD76AA4, alpha: 0.24),
                dotColor: PipColor(hex: 0xD76AA4),
                caretColor: PipColor(hex: 0xD76AA4),
                glassIconTint: PipColor(hex: 0x703957),
                glassShadowTint: PipColor(hex: 0x70224C)
            ),
            dark: NoteThemeColors(
                headerBackground: PipColor(hex: 0x54203C),
                headerBorder: PipColor(hex: 0x3E162B),
                headerForeground: PipColor(hex: 0xFAEBF3),
                canvasBackground: PipColor(hex: 0x1D171B),
                bodyText: PipColor(hex: 0xF0E8ED),
                accentText: PipColor(hex: 0xED8EC0),
                linkText: PipColor(hex: 0xF4A6CF),
                selectionTint: PipColor(hex: 0xD76AA4, alpha: 0.30),
                dotColor: PipColor(hex: 0xD76AA4),
                caretColor: PipColor(hex: 0xED8EC0),
                glassIconTint: PipColor(hex: 0xE2B8CF),
                glassShadowTint: PipColor(hex: 0x000000)
            )
        ),
        // 5. Indigo
        NotePalette(
            index: 4,
            name: "Indigo",
            dotSwatch: PipColor(hex: 0x8B72D4),
            light: NoteThemeColors(
                headerBackground: PipColor(hex: 0x59459E),
                headerBorder: PipColor(hex: 0x473682),
                headerForeground: PipColor(hex: 0xFAF9FF),
                canvasBackground: PipColor(hex: 0xF6F3FE),
                bodyText: PipColor(hex: 0x24212F),
                accentText: PipColor(hex: 0x5E47AD),
                linkText: PipColor(hex: 0x5E47AD),
                selectionTint: PipColor(hex: 0x8B72D4, alpha: 0.24),
                dotColor: PipColor(hex: 0x8B72D4),
                caretColor: PipColor(hex: 0x8B72D4),
                glassIconTint: PipColor(hex: 0x4D4175),
                glassShadowTint: PipColor(hex: 0x3C2C73)
            ),
            dark: NoteThemeColors(
                headerBackground: PipColor(hex: 0x33275C),
                headerBorder: PipColor(hex: 0x251C45),
                headerForeground: PipColor(hex: 0xEEEAFA),
                canvasBackground: PipColor(hex: 0x18171F),
                bodyText: PipColor(hex: 0xEBE9F2),
                accentText: PipColor(hex: 0xB19BF0),
                linkText: PipColor(hex: 0xC4B2F5),
                selectionTint: PipColor(hex: 0x8B72D4, alpha: 0.32),
                dotColor: PipColor(hex: 0x8B72D4),
                caretColor: PipColor(hex: 0xB19BF0),
                glassIconTint: PipColor(hex: 0xC7BBE8),
                glassShadowTint: PipColor(hex: 0x000000)
            )
        ),
        // 6. Sky
        NotePalette(
            index: 5,
            name: "Sky",
            dotSwatch: PipColor(hex: 0x4B98DE),
            light: NoteThemeColors(
                headerBackground: PipColor(hex: 0x266BA6),
                headerBorder: PipColor(hex: 0x1D5687),
                headerForeground: PipColor(hex: 0xF7FBFF),
                canvasBackground: PipColor(hex: 0xF1F7FE),
                bodyText: PipColor(hex: 0x1F2730),
                accentText: PipColor(hex: 0x2268A6),
                linkText: PipColor(hex: 0x2268A6),
                selectionTint: PipColor(hex: 0x4B98DE, alpha: 0.24),
                dotColor: PipColor(hex: 0x4B98DE),
                caretColor: PipColor(hex: 0x4B98DE),
                glassIconTint: PipColor(hex: 0x325373),
                glassShadowTint: PipColor(hex: 0x1B466E)
            ),
            dark: NoteThemeColors(
                headerBackground: PipColor(hex: 0x183E61),
                headerBorder: PipColor(hex: 0x102D47),
                headerForeground: PipColor(hex: 0xE8F3FC),
                canvasBackground: PipColor(hex: 0x151A20),
                bodyText: PipColor(hex: 0xE8EEF4),
                accentText: PipColor(hex: 0x7ABCF5),
                linkText: PipColor(hex: 0x95CCF8),
                selectionTint: PipColor(hex: 0x4B98DE, alpha: 0.30),
                dotColor: PipColor(hex: 0x4B98DE),
                caretColor: PipColor(hex: 0x7ABCF5),
                glassIconTint: PipColor(hex: 0xB2CEE8),
                glassShadowTint: PipColor(hex: 0x000000)
            )
        ),
        // 7. Sage
        NotePalette(
            index: 6,
            name: "Sage",
            dotSwatch: PipColor(hex: 0x5AA94B),
            light: NoteThemeColors(
                headerBackground: PipColor(hex: 0x3D7A32),
                headerBorder: PipColor(hex: 0x306326),
                headerForeground: PipColor(hex: 0xF7FCF5),
                canvasBackground: PipColor(hex: 0xF3FAF0),
                bodyText: PipColor(hex: 0x212B1E),
                accentText: PipColor(hex: 0x3B7D2E),
                linkText: PipColor(hex: 0x3B7D2E),
                selectionTint: PipColor(hex: 0x5AA94B, alpha: 0.25),
                dotColor: PipColor(hex: 0x5AA94B),
                caretColor: PipColor(hex: 0x5AA94B),
                glassIconTint: PipColor(hex: 0x3D6136),
                glassShadowTint: PipColor(hex: 0x26521E)
            ),
            dark: NoteThemeColors(
                headerBackground: PipColor(hex: 0x244A1E),
                headerBorder: PipColor(hex: 0x1A3815),
                headerForeground: PipColor(hex: 0xEBF7E8),
                canvasBackground: PipColor(hex: 0x161B15),
                bodyText: PipColor(hex: 0xE9F0E7),
                accentText: PipColor(hex: 0x8AD67B),
                linkText: PipColor(hex: 0xA3E396),
                selectionTint: PipColor(hex: 0x5AA94B, alpha: 0.30),
                dotColor: PipColor(hex: 0x5AA94B),
                caretColor: PipColor(hex: 0x8AD67B),
                glassIconTint: PipColor(hex: 0xB8D9B1),
                glassShadowTint: PipColor(hex: 0x000000)
            )
        )
    ]
}
