import AppKit
import Carbon.HIToolbox
import Combine
import Foundation
import PlumCore
import ServiceManagement
import SwiftUI

public struct KeyCombo: Codable, Equatable, Hashable, Sendable {
    public var keyCode: UInt32
    public var carbonModifiers: UInt32

    public init(keyCode: UInt32, carbonModifiers: UInt32) {
        self.keyCode = keyCode
        self.carbonModifiers = carbonModifiers
    }

    /// Default Show/Hide (Front/Back) shortcut: Control + Option + Space
    public static let defaultToggleWindow = KeyCombo(
        keyCode: UInt32(kVK_Space),
        carbonModifiers: UInt32(controlKey | optionKey)
    )

    /// Default Float / Unfloat shortcut: Control + Option + F
    public static let defaultToggleFloating = KeyCombo(
        keyCode: UInt32(kVK_ANSI_F),
        carbonModifiers: UInt32(controlKey | optionKey)
    )

    public var modifierFlags: NSEvent.ModifierFlags {
        var flags: NSEvent.ModifierFlags = []
        if carbonModifiers & UInt32(cmdKey) != 0 { flags.insert(.command) }
        if carbonModifiers & UInt32(optionKey) != 0 { flags.insert(.option) }
        if carbonModifiers & UInt32(controlKey) != 0 { flags.insert(.control) }
        if carbonModifiers & UInt32(shiftKey) != 0 { flags.insert(.shift) }
        return flags
    }

    public static func carbonModifiers(from flags: NSEvent.ModifierFlags) -> UInt32 {
        var result: UInt32 = 0
        if flags.contains(.command) { result |= UInt32(cmdKey) }
        if flags.contains(.option) { result |= UInt32(optionKey) }
        if flags.contains(.control) { result |= UInt32(controlKey) }
        if flags.contains(.shift) { result |= UInt32(shiftKey) }
        return result
    }

    public func matches(_ event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection([.command, .option, .control, .shift])
        return UInt32(event.keyCode) == keyCode && Self.carbonModifiers(from: flags) == carbonModifiers
    }

    public var displayString: String {
        var parts = ""
        if carbonModifiers & UInt32(controlKey) != 0 { parts += "⌃" }
        if carbonModifiers & UInt32(optionKey) != 0 { parts += "⌥" }
        if carbonModifiers & UInt32(shiftKey) != 0 { parts += "⇧" }
        if carbonModifiers & UInt32(cmdKey) != 0 { parts += "⌘" }
        parts += Self.keyLabel(for: keyCode)
        return parts
    }

    /// Standard `NSMenuItem.keyEquivalent` string so macOS renders the shortcut cleanly on the far right.
    public var menuKeyEquivalent: String {
        switch Int(keyCode) {
        case kVK_Space: return " "
        case kVK_Return: return "\r"
        case kVK_Tab: return "\t"
        case kVK_Delete: return String(UnicodeScalar(NSBackspaceCharacter)!)
        case kVK_Escape: return "\u{1B}"
        case kVK_LeftArrow: return String(UnicodeScalar(NSLeftArrowFunctionKey)!)
        case kVK_RightArrow: return String(UnicodeScalar(NSRightArrowFunctionKey)!)
        case kVK_UpArrow: return String(UnicodeScalar(NSUpArrowFunctionKey)!)
        case kVK_DownArrow: return String(UnicodeScalar(NSDownArrowFunctionKey)!)
        case kVK_F1: return String(UnicodeScalar(NSF1FunctionKey)!)
        case kVK_F2: return String(UnicodeScalar(NSF2FunctionKey)!)
        case kVK_F3: return String(UnicodeScalar(NSF3FunctionKey)!)
        case kVK_F4: return String(UnicodeScalar(NSF4FunctionKey)!)
        case kVK_F5: return String(UnicodeScalar(NSF5FunctionKey)!)
        case kVK_F6: return String(UnicodeScalar(NSF6FunctionKey)!)
        case kVK_F7: return String(UnicodeScalar(NSF7FunctionKey)!)
        case kVK_F8: return String(UnicodeScalar(NSF8FunctionKey)!)
        case kVK_F9: return String(UnicodeScalar(NSF9FunctionKey)!)
        case kVK_F10: return String(UnicodeScalar(NSF10FunctionKey)!)
        case kVK_F11: return String(UnicodeScalar(NSF11FunctionKey)!)
        case kVK_F12: return String(UnicodeScalar(NSF12FunctionKey)!)
        default:
            let label = Self.keyLabel(for: keyCode)
            return label.count == 1 ? label.lowercased() : ""
        }
    }

    public static func keyLabel(for keyCode: UInt32) -> String {
        switch Int(keyCode) {
        case kVK_Space: return "Space"
        case kVK_Return: return "↩"
        case kVK_Tab: return "⇥"
        case kVK_Delete: return "⌫"
        case kVK_Escape: return "⎋"
        case kVK_LeftArrow: return "←"
        case kVK_RightArrow: return "→"
        case kVK_UpArrow: return "↑"
        case kVK_DownArrow: return "↓"
        case kVK_ANSI_A: return "A"
        case kVK_ANSI_B: return "B"
        case kVK_ANSI_C: return "C"
        case kVK_ANSI_D: return "D"
        case kVK_ANSI_E: return "E"
        case kVK_ANSI_F: return "F"
        case kVK_ANSI_G: return "G"
        case kVK_ANSI_H: return "H"
        case kVK_ANSI_I: return "I"
        case kVK_ANSI_J: return "J"
        case kVK_ANSI_K: return "K"
        case kVK_ANSI_L: return "L"
        case kVK_ANSI_M: return "M"
        case kVK_ANSI_N: return "N"
        case kVK_ANSI_O: return "O"
        case kVK_ANSI_P: return "P"
        case kVK_ANSI_Q: return "Q"
        case kVK_ANSI_R: return "R"
        case kVK_ANSI_S: return "S"
        case kVK_ANSI_T: return "T"
        case kVK_ANSI_U: return "U"
        case kVK_ANSI_V: return "V"
        case kVK_ANSI_W: return "W"
        case kVK_ANSI_X: return "X"
        case kVK_ANSI_Y: return "Y"
        case kVK_ANSI_Z: return "Z"
        case kVK_ANSI_0: return "0"
        case kVK_ANSI_1: return "1"
        case kVK_ANSI_2: return "2"
        case kVK_ANSI_3: return "3"
        case kVK_ANSI_4: return "4"
        case kVK_ANSI_5: return "5"
        case kVK_ANSI_6: return "6"
        case kVK_ANSI_7: return "7"
        case kVK_ANSI_8: return "8"
        case kVK_ANSI_9: return "9"
        case kVK_ANSI_Grave: return "`"
        case kVK_ANSI_Minus: return "-"
        case kVK_ANSI_Equal: return "="
        case kVK_ANSI_LeftBracket: return "["
        case kVK_ANSI_RightBracket: return "]"
        case kVK_ANSI_Backslash: return "\\"
        case kVK_ANSI_Semicolon: return ";"
        case kVK_ANSI_Quote: return "'"
        case kVK_ANSI_Comma: return ","
        case kVK_ANSI_Period: return "."
        case kVK_ANSI_Slash: return "/"
        case kVK_F1: return "F1"
        case kVK_F2: return "F2"
        case kVK_F3: return "F3"
        case kVK_F4: return "F4"
        case kVK_F5: return "F5"
        case kVK_F6: return "F6"
        case kVK_F7: return "F7"
        case kVK_F8: return "F8"
        case kVK_F9: return "F9"
        case kVK_F10: return "F10"
        case kVK_F11: return "F11"
        case kVK_F12: return "F12"
        default: return "Key\(keyCode)"
        }
    }
}

/// Every in-app navigation and formatting shortcut — all individually customizable in Settings.
public enum EditorShortcutAction: String, CaseIterable, Identifiable, Codable, Sendable {
    case previousNote
    case nextNote
    case bold
    case italic
    case underline
    case heading
    case strikethrough
    case inlineCode
    case insertLink
    case pastePlainText
    case selectNote1
    case selectNote2
    case selectNote3
    case selectNote4
    case selectNote5
    case selectNote6
    case selectNote7
    case firstEmptyNote
    case copyNote
    case clearNote

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .previousNote: return "Previous Note"
        case .nextNote: return "Next Note"
        case .bold: return "Bold"
        case .italic: return "Italic"
        case .underline: return "Underline"
        case .heading: return "Heading"
        case .strikethrough: return "Strikethrough"
        case .inlineCode: return "Inline Code"
        case .insertLink: return "Add / Edit Link"
        case .pastePlainText: return "Paste Plain Text"
        case .selectNote1: return "Note 1 (Amber)"
        case .selectNote2: return "Note 2 (Coral)"
        case .selectNote3: return "Note 3 (Tangerine)"
        case .selectNote4: return "Note 4 (Rose)"
        case .selectNote5: return "Note 5 (Indigo)"
        case .selectNote6: return "Note 6 (Sky)"
        case .selectNote7: return "Note 7 (Sage)"
        case .firstEmptyNote: return "First Empty Note"
        case .copyNote: return "Copy Current Note"
        case .clearNote: return "Clear Current Note"
        }
    }

    public var defaultCombo: KeyCombo {
        switch self {
        case .previousNote:
            return KeyCombo(keyCode: UInt32(kVK_ANSI_LeftBracket), carbonModifiers: UInt32(cmdKey | shiftKey))
        case .nextNote:
            return KeyCombo(keyCode: UInt32(kVK_ANSI_RightBracket), carbonModifiers: UInt32(cmdKey | shiftKey))
        case .bold:
            return KeyCombo(keyCode: UInt32(kVK_ANSI_B), carbonModifiers: UInt32(cmdKey))
        case .italic:
            return KeyCombo(keyCode: UInt32(kVK_ANSI_I), carbonModifiers: UInt32(cmdKey))
        case .underline:
            return KeyCombo(keyCode: UInt32(kVK_ANSI_U), carbonModifiers: UInt32(cmdKey))
        case .heading:
            return KeyCombo(keyCode: UInt32(kVK_ANSI_H), carbonModifiers: UInt32(cmdKey | shiftKey))
        case .strikethrough:
            return KeyCombo(keyCode: UInt32(kVK_ANSI_X), carbonModifiers: UInt32(cmdKey | shiftKey))
        case .inlineCode:
            return KeyCombo(keyCode: UInt32(kVK_ANSI_K), carbonModifiers: UInt32(cmdKey | shiftKey))
        case .insertLink:
            return KeyCombo(keyCode: UInt32(kVK_ANSI_K), carbonModifiers: UInt32(cmdKey))
        case .pastePlainText:
            return KeyCombo(keyCode: UInt32(kVK_ANSI_V), carbonModifiers: UInt32(cmdKey | shiftKey))
        case .selectNote1:
            return KeyCombo(keyCode: UInt32(kVK_ANSI_1), carbonModifiers: UInt32(cmdKey))
        case .selectNote2:
            return KeyCombo(keyCode: UInt32(kVK_ANSI_2), carbonModifiers: UInt32(cmdKey))
        case .selectNote3:
            return KeyCombo(keyCode: UInt32(kVK_ANSI_3), carbonModifiers: UInt32(cmdKey))
        case .selectNote4:
            return KeyCombo(keyCode: UInt32(kVK_ANSI_4), carbonModifiers: UInt32(cmdKey))
        case .selectNote5:
            return KeyCombo(keyCode: UInt32(kVK_ANSI_5), carbonModifiers: UInt32(cmdKey))
        case .selectNote6:
            return KeyCombo(keyCode: UInt32(kVK_ANSI_6), carbonModifiers: UInt32(cmdKey))
        case .selectNote7:
            return KeyCombo(keyCode: UInt32(kVK_ANSI_7), carbonModifiers: UInt32(cmdKey))
        case .firstEmptyNote:
            return KeyCombo(keyCode: UInt32(kVK_ANSI_N), carbonModifiers: UInt32(cmdKey))
        case .copyNote:
            return KeyCombo(keyCode: UInt32(kVK_ANSI_C), carbonModifiers: UInt32(cmdKey | shiftKey))
        case .clearNote:
            return KeyCombo(keyCode: UInt32(kVK_ANSI_N), carbonModifiers: UInt32(cmdKey | shiftKey))
        }
    }

    /// The three groups Settings lists the shortcuts in, in this order.
    public static let noteActions: [EditorShortcutAction] = [
        .previousNote, .nextNote, .firstEmptyNote, .clearNote, .copyNote
    ]

    public static let textEditingActions: [EditorShortcutAction] = [
        .bold, .italic, .underline,
        .heading, .strikethrough, .inlineCode,
        .insertLink, .pastePlainText
    ]

    public static let noteSlotActions: [EditorShortcutAction] = [
        .selectNote1, .selectNote2, .selectNote3, .selectNote4,
        .selectNote5, .selectNote6, .selectNote7
    ]

    public var noteSlotIndex: Int? {
        switch self {
        case .selectNote1: return 0
        case .selectNote2: return 1
        case .selectNote3: return 2
        case .selectNote4: return 3
        case .selectNote5: return 4
        case .selectNote6: return 5
        case .selectNote7: return 6
        default: return nil
        }
    }
}

public enum AppearanceMode: String, CaseIterable, Identifiable, Codable {
    case system
    case light
    case dark

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .system: return "System"
        case .light: return "Light"
        case .dark: return "Dark"
        }
    }

    public var nsAppearance: NSAppearance? {
        switch self {
        case .system: return nil
        case .light: return NSAppearance(named: .aqua)
        case .dark: return NSAppearance(named: .darkAqua)
        }
    }

    public var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }

    /// Reads the live macOS System Appearance setting directly (never stale after switching from Light/Dark to System).
    public static var isMacOSSystemDark: Bool {
        UserDefaults.standard.string(forKey: "AppleInterfaceStyle") == "Dark"
    }

    public var resolvedIsDark: Bool {
        switch self {
        case .light: return false
        case .dark: return true
        case .system: return Self.isMacOSSystemDark
        }
    }
}

/// The size of the note bar and the "..." button.
public enum InterfaceSize: String, CaseIterable, Identifiable, Codable {
    case normal
    case small

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .normal: return "Normal"
        case .small: return "Small"
        }
    }

    /// How large the bar is drawn, as a share of its normal size.
    public var scale: CGFloat {
        switch self {
        case .normal: return 1
        case .small: return 0.85
        }
    }
}

/// How far a note can scroll past its last line.
public enum VirtualSpace: String, CaseIterable, Identifiable, Codable {
    /// The last line stops just above the dock.
    case none
    /// The last line can reach the middle of the window.
    case half
    /// The last line can reach the top of the window.
    case full

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .none: return "None"
        case .half: return "Half"
        case .full: return "Full"
        }
    }
}

public enum FontChoice: String, CaseIterable, Identifiable, Codable {
    case system
    case rounded
    case mono
    case serif

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .system: return "System Sans"
        case .rounded: return "Rounded"
        case .mono: return "Monospace"
        case .serif: return "Serif"
        }
    }

    public func nsFont(size: CGFloat, weight: NSFont.Weight = .regular, italic: Bool = false) -> NSFont {
        let base: NSFont
        switch self {
        case .system:
            base = NSFont.systemFont(ofSize: size, weight: weight)
        case .rounded:
            let sys = NSFont.systemFont(ofSize: size, weight: weight)
            if let desc = sys.fontDescriptor.withDesign(.rounded),
               let font = NSFont(descriptor: desc, size: size) {
                base = font
            } else {
                base = sys
            }
        case .mono:
            base = NSFont.monospacedSystemFont(ofSize: size, weight: weight)
        case .serif:
            let sys = NSFont.systemFont(ofSize: size, weight: weight)
            if let desc = sys.fontDescriptor.withDesign(.serif),
               let font = NSFont(descriptor: desc, size: size) {
                base = font
            } else {
                base = NSFont(name: "Georgia", size: size) ?? sys
            }
        }

        guard italic else { return base }
        let italicDesc = base.fontDescriptor.withSymbolicTraits(
            base.fontDescriptor.symbolicTraits.union(.italic)
        )
        return NSFont(descriptor: italicDesc, size: size) ?? NSFontManager.shared.convert(base, toHaveTrait: .italicFontMask)
    }
}

@MainActor
public final class AppPreferences: ObservableObject {
    private enum Keys {
        static let selectedNoteIndex = "plum.selectedNoteIndex"
        static let isFloating = "plum.isFloating"
        static let cornerMode = "plum.cornerMode"
        static let appearanceMode = "plum.appearanceMode"
        static let interfaceSize = "plum.interfaceSize"
        static let fontChoice = "plum.fontChoice"
        static let fontSize = "plum.fontSize"
        static let headingFontSize = "plum.headingFontSize"
        static let lineSpacing = "plum.lineSpacing"
        static let paragraphSpacing = "plum.paragraphSpacing"
        static let headingSpacingAbove = "plum.headingSpacingAbove"
        static let headingSpacing = "plum.headingSpacing"
        static let tintHeadings = "plum.tintHeadings"
        static let tintBoldText = "plum.tintBoldText"
        /// Stored under its first name, from when bullets were the only smart list.
        static let smartLists = "plum.smartBullets"
        static let showScrollFade = "plum.showScrollFade"
        static let virtualSpace = "plum.virtualSpace"
        /// The on/off switch this setting used to be; read once to carry the choice over.
        static let virtualSpaceEnabled = "plum.virtualSpaceEnabled"
        static let crossfadeNotes = "plum.crossfadeNotes"
        static let swipeBetweenNotes = "plum.swipeBetweenNotes"
        static let escapeHidesWindow = "plum.escapeHidesWindow"
        static let checkSpelling = "plum.checkSpelling"
        static let checkGrammar = "plum.checkGrammar"
        static let toggleWindowHotkey = "plum.hotkey.toggleWindow"
        static let toggleFloatingHotkey = "plum.hotkey.toggleFloating"
        static let rotateCornerClockwiseHotkey = "plum.hotkey.rotateCornerClockwise"
        static let rotateCornerCounterclockwiseHotkey = "plum.hotkey.rotateCornerCounterclockwise"
        static let editorShortcuts = "plum.hotkey.editorShortcuts"
        static let windowFrame = "plum.windowFrame"
    }

    /// What each setting is on a new Mac, and what Reset All Settings puts it back to.
    public enum Default {
        public static let isFloating = false
        public static let cornerMode = false
        public static let appearanceMode = AppearanceMode.system
        public static let interfaceSize = InterfaceSize.normal
        public static let fontChoice = FontChoice.system
        public static let fontSize: Double = 14
        public static let headingFontSize: Double = 18
        /// The three spacings are set against the body size. With the system font, 4 pt
        /// between lines makes each line 21 pt, one and a half times the type size.
        public static let lineSpacing: Double = 4
        /// Half the body size, and a third of a line.
        public static let paragraphSpacing: Double = 7
        /// With the paragraph before it, a full line of space above a heading.
        public static let headingSpacingAbove: Double = 14
        /// Much less below, so a heading sits nearer the text it introduces than the text
        /// before it.
        public static let headingSpacing: Double = 4
        public static let tintHeadings = true
        public static let tintBoldText = false
        public static let smartLists = true
        public static let showScrollFade = true
        public static let virtualSpace = VirtualSpace.none
        public static let crossfadeNotes = true
        public static let swipeBetweenNotes = true
        public static let escapeHidesWindow = true
        public static let checkSpelling = true
        public static let checkGrammar = true
    }

    private let defaults: UserDefaults

    @Published public var selectedNoteIndex: Int {
        didSet {
            let clamped = max(0, min(NotePalette.slotCount - 1, selectedNoteIndex))
            if clamped != selectedNoteIndex {
                selectedNoteIndex = clamped
                return
            }
            defaults.set(selectedNoteIndex, forKey: Keys.selectedNoteIndex)
        }
    }

    @Published public var isFloating: Bool {
        didSet { defaults.set(isFloating, forKey: Keys.isFloating) }
    }

    /// The symbol beside Float Mode in the menus: two layers, the top one filled while it is on.
    public var floatModeSymbolName: String {
        isFloating ? "square.2.layers.3d.top.filled" : "square.2.layers.3d"
    }

    @Published public var appearanceMode: AppearanceMode {
        didSet { defaults.set(appearanceMode.rawValue, forKey: Keys.appearanceMode) }
    }

    @Published public var interfaceSize: InterfaceSize {
        didSet { defaults.set(interfaceSize.rawValue, forKey: Keys.interfaceSize) }
    }

    @Published public var fontChoice: FontChoice {
        didSet { defaults.set(fontChoice.rawValue, forKey: Keys.fontChoice) }
    }


    @Published public var fontSize: Double {
        didSet { defaults.set(fontSize, forKey: Keys.fontSize) }
    }

    /// The size of heading text, set apart from the body's `fontSize`.
    @Published public var headingFontSize: Double {
        didSet { defaults.set(headingFontSize, forKey: Keys.headingFontSize) }
    }

    /// Extra space between the lines of a body paragraph, in points.
    @Published public var lineSpacing: Double {
        didSet { defaults.set(lineSpacing, forKey: Keys.lineSpacing) }
    }

    /// Space after a body paragraph, in points.
    @Published public var paragraphSpacing: Double {
        didSet { defaults.set(paragraphSpacing, forKey: Keys.paragraphSpacing) }
    }

    /// Space before a heading that is not at the top of a note, in points.
    @Published public var headingSpacingAbove: Double {
        didSet { defaults.set(headingSpacingAbove, forKey: Keys.headingSpacingAbove) }
    }

    /// Space after a heading, in points.
    @Published public var headingSpacing: Double {
        didSet { defaults.set(headingSpacing, forKey: Keys.headingSpacing) }
    }

    /// Whether headings take the note's accent color.
    @Published public var tintHeadings: Bool {
        didSet { defaults.set(tintHeadings, forKey: Keys.tintHeadings) }
    }

    /// Whether bold text outside a heading takes the note's accent color.
    @Published public var tintBoldText: Bool {
        didSet { defaults.set(tintBoldText, forKey: Keys.tintBoldText) }
    }

    public var typography: EditorTypography {
        EditorTypography(
            fontChoice: fontChoice,
            fontSize: CGFloat(fontSize),
            headingFontSize: CGFloat(headingFontSize),
            lineSpacing: CGFloat(lineSpacing),
            paragraphSpacing: CGFloat(paragraphSpacing),
            headingSpacingAbove: CGFloat(headingSpacingAbove),
            headingSpacing: CGFloat(headingSpacing),
            tintHeadings: tintHeadings,
            tintBoldText: tintBoldText
        )
    }

    /// `typography` as it will be after each change. The value is sent from the publishers
    /// because a `@Published` property still holds its old value when it announces a change.
    public var typographyPublisher: AnyPublisher<EditorTypography, Never> {
        Publishers.CombineLatest3($fontChoice, $fontSize, $headingFontSize)
            .combineLatest(
                Publishers.CombineLatest4($lineSpacing, $paragraphSpacing, $headingSpacingAbove, $headingSpacing),
                Publishers.CombineLatest($tintHeadings, $tintBoldText)
            )
            .map { fonts, spacing, tints in
                EditorTypography(
                    fontChoice: fonts.0,
                    fontSize: CGFloat(fonts.1),
                    headingFontSize: CGFloat(fonts.2),
                    lineSpacing: CGFloat(spacing.0),
                    paragraphSpacing: CGFloat(spacing.1),
                    headingSpacingAbove: CGFloat(spacing.2),
                    headingSpacing: CGFloat(spacing.3),
                    tintHeadings: tints.0,
                    tintBoldText: tints.1
                )
            }
            .removeDuplicates()
            .eraseToAnyPublisher()
    }

    @Published public var smartLists: Bool {
        didSet { defaults.set(smartLists, forKey: Keys.smartLists) }
    }

    @Published public var showScrollFade: Bool {
        didSet { defaults.set(showScrollFade, forKey: Keys.showScrollFade) }
    }

    @Published public var virtualSpace: VirtualSpace {
        didSet { defaults.set(virtualSpace.rawValue, forKey: Keys.virtualSpace) }
    }

    @Published public var crossfadeNotes: Bool {
        didSet { defaults.set(crossfadeNotes, forKey: Keys.crossfadeNotes) }
    }

    @Published public var swipeBetweenNotes: Bool {
        didSet { defaults.set(swipeBetweenNotes, forKey: Keys.swipeBetweenNotes) }
    }

    @Published public var escapeHidesWindow: Bool {
        didSet { defaults.set(escapeHidesWindow, forKey: Keys.escapeHidesWindow) }
    }

    /// Keep the note window in a screen corner, thrown from one to another. Off by default.
    @Published public var cornerMode: Bool {
        didSet { defaults.set(cornerMode, forKey: Keys.cornerMode) }
    }

    @Published public var checkSpelling: Bool {
        didSet { defaults.set(checkSpelling, forKey: Keys.checkSpelling) }
    }

    @Published public var checkGrammar: Bool {
        didSet { defaults.set(checkGrammar, forKey: Keys.checkGrammar) }
    }

    /// The global shortcuts. Each is nil once the user has removed it.
    @Published public var toggleWindowHotkey: KeyCombo? {
        didSet {
            Self.saveCombo(
                toggleWindowHotkey,
                default: .defaultToggleWindow,
                forKey: Keys.toggleWindowHotkey,
                defaults: defaults
            )
        }
    }

    @Published public var toggleFloatingHotkey: KeyCombo? {
        didSet {
            Self.saveCombo(
                toggleFloatingHotkey,
                default: .defaultToggleFloating,
                forKey: Keys.toggleFloatingHotkey,
                defaults: defaults
            )
        }
    }

    /// Global shortcuts that move the window to the next corner in Corner Mode. They have no
    /// default: nil until the user records one.
    @Published public var rotateCornerClockwiseHotkey: KeyCombo? {
        didSet {
            Self.saveCombo(
                rotateCornerClockwiseHotkey,
                default: nil,
                forKey: Keys.rotateCornerClockwiseHotkey,
                defaults: defaults
            )
        }
    }

    @Published public var rotateCornerCounterclockwiseHotkey: KeyCombo? {
        didSet {
            Self.saveCombo(
                rotateCornerCounterclockwiseHotkey,
                default: nil,
                forKey: Keys.rotateCornerCounterclockwiseHotkey,
                defaults: defaults
            )
        }
    }

    /// The in-app shortcuts the user has changed. A nil value is a shortcut they removed.
    @Published public var editorShortcuts: [EditorShortcutAction: KeyCombo?] {
        didSet { saveEditorShortcuts() }
    }

    /// The keys for an action, or nil when the user removed its shortcut.
    public func combo(for action: EditorShortcutAction) -> KeyCombo? {
        // The lookup is nil only for an action the user has not changed; a removed shortcut
        // comes back as a stored nil and stays nil.
        editorShortcuts[action] ?? action.defaultCombo
    }

    public func setCombo(_ combo: KeyCombo?, for action: EditorShortcutAction) {
        if combo == action.defaultCombo {
            editorShortcuts.removeValue(forKey: action)
        } else {
            editorShortcuts.updateValue(combo, forKey: action)
        }
    }

    public func resetEditorShortcuts() {
        editorShortcuts.removeAll()
    }

    /// Puts every setting back to its default. Notes, the selected note, and the window's
    /// place on screen are not settings and stay as they are.
    public func resetAllSettings() {
        isFloating = Default.isFloating
        cornerMode = Default.cornerMode
        appearanceMode = Default.appearanceMode
        interfaceSize = Default.interfaceSize
        fontChoice = Default.fontChoice
        fontSize = Default.fontSize
        headingFontSize = Default.headingFontSize
        lineSpacing = Default.lineSpacing
        paragraphSpacing = Default.paragraphSpacing
        headingSpacingAbove = Default.headingSpacingAbove
        headingSpacing = Default.headingSpacing
        tintHeadings = Default.tintHeadings
        tintBoldText = Default.tintBoldText
        smartLists = Default.smartLists
        showScrollFade = Default.showScrollFade
        virtualSpace = Default.virtualSpace
        crossfadeNotes = Default.crossfadeNotes
        swipeBetweenNotes = Default.swipeBetweenNotes
        escapeHidesWindow = Default.escapeHidesWindow
        checkSpelling = Default.checkSpelling
        checkGrammar = Default.checkGrammar
        toggleWindowHotkey = .defaultToggleWindow
        toggleFloatingHotkey = .defaultToggleFloating
        rotateCornerClockwiseHotkey = nil
        rotateCornerCounterclockwiseHotkey = nil
        resetEditorShortcuts()
        if launchAtLogin {
            launchAtLogin = false
        }
    }

    public var hasCustomEditorShortcuts: Bool {
        !editorShortcuts.isEmpty
    }

    public func matchingEditorAction(for event: NSEvent) -> EditorShortcutAction? {
        for action in EditorShortcutAction.allCases {
            if combo(for: action)?.matches(event) == true {
                return action
            }
        }
        return nil
    }

    public var savedWindowFrame: NSRect? {
        get {
            guard let str = defaults.string(forKey: Keys.windowFrame) else { return nil }
            let rect = NSRectFromString(str)
            return rect.width >= 260 && rect.height >= 200 ? rect : nil
        }
        set {
            if let rect = newValue {
                defaults.set(NSStringFromRect(rect), forKey: Keys.windowFrame)
            }
        }
    }

    public var launchAtLogin: Bool {
        get {
            SMAppService.mainApp.status == .enabled
        }
        set {
            do {
                if newValue {
                    try SMAppService.mainApp.register()
                } else {
                    try SMAppService.mainApp.unregister()
                }
                objectWillChange.send()
            } catch {
                // Ignored when running outside a bundled/registered app location.
            }
        }
    }

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let storedIdx = defaults.object(forKey: Keys.selectedNoteIndex) as? Int ?? 0
        self.selectedNoteIndex = max(0, min(NotePalette.slotCount - 1, storedIdx))
        self.isFloating = Self.bool(forKey: Keys.isFloating, in: defaults) ?? Default.isFloating
        self.cornerMode = Self.bool(forKey: Keys.cornerMode, in: defaults) ?? Default.cornerMode
        self.appearanceMode = defaults.string(forKey: Keys.appearanceMode).flatMap(AppearanceMode.init(rawValue:))
            ?? Default.appearanceMode
        self.interfaceSize = defaults.string(forKey: Keys.interfaceSize).flatMap(InterfaceSize.init(rawValue:))
            ?? Default.interfaceSize
        self.fontChoice = defaults.string(forKey: Keys.fontChoice).flatMap(FontChoice.init(rawValue:))
            ?? Default.fontChoice

        let storedSize = defaults.double(forKey: Keys.fontSize)
        self.fontSize = (storedSize >= 11 && storedSize <= 26) ? storedSize : Default.fontSize

        let storedHeadingSize = defaults.double(forKey: Keys.headingFontSize)
        self.headingFontSize = (storedHeadingSize >= 11 && storedHeadingSize <= 40)
            ? storedHeadingSize
            : Default.headingFontSize

        self.lineSpacing = Self.spacing(forKey: Keys.lineSpacing, in: defaults) ?? Default.lineSpacing
        self.paragraphSpacing = Self.spacing(forKey: Keys.paragraphSpacing, in: defaults) ?? Default.paragraphSpacing
        self.headingSpacingAbove = Self.spacing(forKey: Keys.headingSpacingAbove, in: defaults)
            ?? Default.headingSpacingAbove
        self.headingSpacing = Self.spacing(forKey: Keys.headingSpacing, in: defaults) ?? Default.headingSpacing
        self.tintHeadings = Self.bool(forKey: Keys.tintHeadings, in: defaults) ?? Default.tintHeadings
        self.tintBoldText = Self.bool(forKey: Keys.tintBoldText, in: defaults) ?? Default.tintBoldText

        self.smartLists = Self.bool(forKey: Keys.smartLists, in: defaults) ?? Default.smartLists
        self.showScrollFade = Self.bool(forKey: Keys.showScrollFade, in: defaults) ?? Default.showScrollFade

        if let rawVirtualSpace = defaults.string(forKey: Keys.virtualSpace),
           let mode = VirtualSpace(rawValue: rawVirtualSpace) {
            self.virtualSpace = mode
        } else {
            // Before the Half option, this setting was an on/off switch.
            self.virtualSpace = defaults.bool(forKey: Keys.virtualSpaceEnabled) ? .full : Default.virtualSpace
        }

        self.crossfadeNotes = Self.bool(forKey: Keys.crossfadeNotes, in: defaults) ?? Default.crossfadeNotes
        self.swipeBetweenNotes = Self.bool(forKey: Keys.swipeBetweenNotes, in: defaults) ?? Default.swipeBetweenNotes
        self.escapeHidesWindow = Self.bool(forKey: Keys.escapeHidesWindow, in: defaults) ?? Default.escapeHidesWindow
        self.checkSpelling = Self.bool(forKey: Keys.checkSpelling, in: defaults) ?? Default.checkSpelling
        self.checkGrammar = Self.bool(forKey: Keys.checkGrammar, in: defaults) ?? Default.checkGrammar

        self.toggleWindowHotkey = Self.loadCombo(
            forKey: Keys.toggleWindowHotkey,
            default: .defaultToggleWindow,
            defaults: defaults
        )
        self.toggleFloatingHotkey = Self.loadCombo(
            forKey: Keys.toggleFloatingHotkey,
            default: .defaultToggleFloating,
            defaults: defaults
        )
        self.rotateCornerClockwiseHotkey = Self.loadCombo(
            forKey: Keys.rotateCornerClockwiseHotkey,
            default: nil,
            defaults: defaults
        )
        self.rotateCornerCounterclockwiseHotkey = Self.loadCombo(
            forKey: Keys.rotateCornerCounterclockwiseHotkey,
            default: nil,
            defaults: defaults
        )
        self.editorShortcuts = Self.loadEditorShortcuts(defaults: defaults)
    }

    /// A stored switch, or nil when it has never been set.
    private static func bool(forKey key: String, in defaults: UserDefaults) -> Bool? {
        defaults.object(forKey: key) == nil ? nil : defaults.bool(forKey: key)
    }

    /// A stored line, paragraph, or heading spacing within what Settings offers, or nil.
    private static func spacing(forKey key: String, in defaults: UserDefaults) -> Double? {
        guard let stored = defaults.object(forKey: key) as? Double, (0...24).contains(stored) else { return nil }
        return stored
    }

    private func saveEditorShortcuts() {
        var rawDict: [String: KeyCombo?] = [:]
        for (action, combo) in editorShortcuts {
            rawDict.updateValue(combo, forKey: action.rawValue)
        }
        if let data = try? JSONEncoder().encode(rawDict) {
            defaults.set(data, forKey: Keys.editorShortcuts)
        }
    }

    private static func loadEditorShortcuts(defaults: UserDefaults) -> [EditorShortcutAction: KeyCombo?] {
        guard let data = defaults.data(forKey: Keys.editorShortcuts),
              let rawDict = try? JSONDecoder().decode([String: KeyCombo?].self, from: data) else {
            return [:]
        }
        var result: [EditorShortcutAction: KeyCombo?] = [:]
        for (key, combo) in rawDict {
            if let action = EditorShortcutAction(rawValue: key), combo != action.defaultCombo {
                result.updateValue(combo, forKey: action)
            }
        }
        return result
    }

    /// Stores a global shortcut. Nothing is stored for the default, and an empty value records
    /// that the user removed a shortcut that has one.
    private static func saveCombo(
        _ combo: KeyCombo?,
        default defaultCombo: KeyCombo?,
        forKey key: String,
        defaults: UserDefaults
    ) {
        if combo == defaultCombo {
            defaults.removeObject(forKey: key)
        } else if let combo, let data = try? JSONEncoder().encode(combo) {
            defaults.set(data, forKey: key)
        } else {
            defaults.set(Data(), forKey: key)
        }
    }

    private static func loadCombo(
        forKey key: String,
        default defaultCombo: KeyCombo?,
        defaults: UserDefaults
    ) -> KeyCombo? {
        guard let data = defaults.data(forKey: key) else { return defaultCombo }
        return try? JSONDecoder().decode(KeyCombo.self, from: data)
    }
}
