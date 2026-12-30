import Combine
import Foundation
import PlumCore

/// The iPhone app's settings, saved in UserDefaults.
@MainActor
final class PhonePreferences: ObservableObject {
    /// What each setting is on a new iPhone, and what Reset All Settings puts it back to.
    enum Default {
        static let appearanceMode = AppearanceMode.system
        static let fontChoice = FontChoice.system
        /// iOS sets body text at 17 pt, where the Mac app starts at 14. The heading size and the
        /// spacings below keep the proportions the Mac defaults have to their body size.
        static let fontSize: Double = 17
        static let headingFontSize: Double = 22
        static let lineSpacing: Double = 5
        static let paragraphSpacing: Double = 8
        static let headingSpacingAbove: Double = 17
        static let headingSpacing: Double = 5
        static let tintHeadings = true
        static let tintBoldText = false
        static let smartLists = true
        static let swipeBetweenNotes = true
        static let checkSpelling = true
        static let listKind = ListKind.numbered
    }

    private enum Keys {
        static let selectedNoteIndex = "plum.selectedNoteIndex"
        static let appearanceMode = "plum.appearanceMode"
        static let fontChoice = "plum.fontChoice"
        static let fontSize = "plum.fontSize"
        static let headingFontSize = "plum.headingFontSize"
        static let lineSpacing = "plum.lineSpacing"
        static let paragraphSpacing = "plum.paragraphSpacing"
        static let headingSpacingAbove = "plum.headingSpacingAbove"
        static let headingSpacing = "plum.headingSpacing"
        static let tintHeadings = "plum.tintHeadings"
        static let tintBoldText = "plum.tintBoldText"
        static let smartLists = "plum.smartLists"
        static let swipeBetweenNotes = "plum.swipeBetweenNotes"
        static let checkSpelling = "plum.checkSpelling"
        static let listKind = "plum.listKind"
    }

    private let defaults: UserDefaults

    @Published var selectedNoteIndex: Int { didSet { defaults.set(selectedNoteIndex, forKey: Keys.selectedNoteIndex) } }
    @Published var appearanceMode: AppearanceMode { didSet { defaults.set(appearanceMode.rawValue, forKey: Keys.appearanceMode) } }
    @Published var fontChoice: FontChoice { didSet { defaults.set(fontChoice.rawValue, forKey: Keys.fontChoice) } }
    @Published var fontSize: Double { didSet { defaults.set(fontSize, forKey: Keys.fontSize) } }
    @Published var headingFontSize: Double { didSet { defaults.set(headingFontSize, forKey: Keys.headingFontSize) } }
    @Published var lineSpacing: Double { didSet { defaults.set(lineSpacing, forKey: Keys.lineSpacing) } }
    @Published var paragraphSpacing: Double { didSet { defaults.set(paragraphSpacing, forKey: Keys.paragraphSpacing) } }
    @Published var headingSpacingAbove: Double { didSet { defaults.set(headingSpacingAbove, forKey: Keys.headingSpacingAbove) } }
    @Published var headingSpacing: Double { didSet { defaults.set(headingSpacing, forKey: Keys.headingSpacing) } }
    @Published var tintHeadings: Bool { didSet { defaults.set(tintHeadings, forKey: Keys.tintHeadings) } }
    @Published var tintBoldText: Bool { didSet { defaults.set(tintBoldText, forKey: Keys.tintBoldText) } }
    @Published var smartLists: Bool { didSet { defaults.set(smartLists, forKey: Keys.smartLists) } }
    @Published var swipeBetweenNotes: Bool { didSet { defaults.set(swipeBetweenNotes, forKey: Keys.swipeBetweenNotes) } }
    @Published var checkSpelling: Bool { didSet { defaults.set(checkSpelling, forKey: Keys.checkSpelling) } }
    /// The kind of list the format bar's list button makes, which is the kind last picked there.
    @Published var listKind: ListKind { didSet { defaults.set(listKind.rawValue, forKey: Keys.listKind) } }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        func number(_ key: String) -> Double? { (defaults.object(forKey: key) as? NSNumber)?.doubleValue }
        func flag(_ key: String) -> Bool? { (defaults.object(forKey: key) as? NSNumber)?.boolValue }

        let savedIndex = defaults.integer(forKey: Keys.selectedNoteIndex)
        selectedNoteIndex = max(0, min(NotePalette.slotCount - 1, savedIndex))
        appearanceMode = defaults.string(forKey: Keys.appearanceMode).flatMap(AppearanceMode.init(rawValue:)) ?? Default.appearanceMode
        fontChoice = defaults.string(forKey: Keys.fontChoice).flatMap(FontChoice.init(rawValue:)) ?? Default.fontChoice
        fontSize = number(Keys.fontSize) ?? Default.fontSize
        headingFontSize = number(Keys.headingFontSize) ?? Default.headingFontSize
        lineSpacing = number(Keys.lineSpacing) ?? Default.lineSpacing
        paragraphSpacing = number(Keys.paragraphSpacing) ?? Default.paragraphSpacing
        headingSpacingAbove = number(Keys.headingSpacingAbove) ?? Default.headingSpacingAbove
        headingSpacing = number(Keys.headingSpacing) ?? Default.headingSpacing
        tintHeadings = flag(Keys.tintHeadings) ?? Default.tintHeadings
        tintBoldText = flag(Keys.tintBoldText) ?? Default.tintBoldText
        smartLists = flag(Keys.smartLists) ?? Default.smartLists
        swipeBetweenNotes = flag(Keys.swipeBetweenNotes) ?? Default.swipeBetweenNotes
        checkSpelling = flag(Keys.checkSpelling) ?? Default.checkSpelling
        listKind = defaults.string(forKey: Keys.listKind).flatMap(ListKind.init(rawValue:)) ?? Default.listKind
    }

    var typography: EditorTypography {
        EditorTypography(
            fontChoice: fontChoice,
            fontSize: fontSize,
            headingFontSize: headingFontSize,
            lineSpacing: lineSpacing,
            paragraphSpacing: paragraphSpacing,
            headingSpacingAbove: headingSpacingAbove,
            headingSpacing: headingSpacing,
            tintHeadings: tintHeadings,
            tintBoldText: tintBoldText
        )
    }

    /// Puts every setting back to its default. Notes, and which note is showing, are not settings.
    func resetAll() {
        appearanceMode = Default.appearanceMode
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
        swipeBetweenNotes = Default.swipeBetweenNotes
        checkSpelling = Default.checkSpelling
        listKind = Default.listKind
    }
}
