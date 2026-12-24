import Foundation

/// Plum was first named Pip, with another bundle identifier, so macOS keeps Pip's settings in a
/// different preferences file. The first time Plum runs, this copies them across, so shortcuts,
/// the window's place, and every option carry over. Pip's own settings are left as they are.
enum PipSettingsAdoption {
    static let pipBundleIdentifier = "com.pipnotes.app"

    /// Call before anything reads a setting. Does nothing once Plum has settings of its own.
    static func adoptIfNeeded(into defaults: UserDefaults = .standard) {
        let hasOwnSettings = defaults.dictionaryRepresentation().keys.contains { $0.hasPrefix("plum.") }
        guard !hasOwnSettings, let pipSettings = defaults.persistentDomain(forName: pipBundleIdentifier) else { return }

        for (key, value) in pipSettings where key.hasPrefix("pip.") {
            defaults.set(value, forKey: "plum." + key.dropFirst("pip.".count))
        }
    }
}
