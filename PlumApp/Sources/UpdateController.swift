import AppKit
import Combine
import Sparkle

/// Plum's updates, through Sparkle. The feed (`SUFeedURL` in Info.plist) is the `appcast.xml`
/// attached to the newest GitHub release, which the build workflow signs with the EdDSA key
/// whose public half is `SUPublicEDKey`.
///
/// Sparkle's own scheduled checks are off (`SUEnableAutomaticChecks`), because they cannot run
/// more often than hourly and they open a window when they find something. Plum asks instead
/// each time its window opens, without showing anything, and offers what it finds in the
/// "..." menu.
@MainActor
public final class UpdateController: NSObject, ObservableObject {
    /// Checks nobody asked for are at least this far apart.
    private static let quietCheckInterval: TimeInterval = 5 * 60

    /// The newer version the last check found, if it found one. Plum's version is a single
    /// number that counts up.
    @Published public private(set) var availableVersion: String?
    /// False while Sparkle is already checking, downloading, or installing.
    @Published public private(set) var canCheckForUpdates = false

    public let installedVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"

    private var sparkle: SPUStandardUpdaterController!
    private var lastQuietCheck: Date?
    private var cancellables: Set<AnyCancellable> = []

    public override init() {
        super.init()
        sparkle = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: self, userDriverDelegate: nil)
        sparkle.updater.publisher(for: \.canCheckForUpdates)
            .receive(on: DispatchQueue.main)
            .assign(to: &$canCheckForUpdates)

        // Sparkle opens its windows at the normal level, which is behind the note window
        // while Float Window is on. They float instead, as the Settings window does.
        NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)
            .compactMap { $0.object as? NSWindow }
            .filter { window in
                guard let controller = window.windowController else { return false }
                return Bundle(for: type(of: controller)) == Bundle(for: SPUUpdater.self)
            }
            .sink { $0.level = .floating }
            .store(in: &cancellables)
    }

    /// Looks for a newer build without showing anything, unless it last looked under five
    /// minutes ago. The answer arrives in `availableVersion`.
    public func checkQuietlyIfDue() {
        let updater = sparkle.updater
        guard updater.canCheckForUpdates else { return }
        if let lastQuietCheck, Date().timeIntervalSince(lastQuietCheck) < Self.quietCheckInterval {
            return
        }
        lastQuietCheck = Date()
        updater.checkForUpdateInformation()
    }

    /// Checks right away in Sparkle's own window, which offers the newer build with its notes
    /// and installs it, or says that Plum is up to date.
    public func checkForUpdates() {
        sparkle.checkForUpdates(nil)
    }
}

extension UpdateController: SPUUpdaterDelegate {
    public nonisolated func updater(_ updater: SPUUpdater, didFindValidUpdate item: SUAppcastItem) {
        let version = item.versionString
        Task { @MainActor in self.availableVersion = version }
    }

    /// Also called for a build the user chose to skip in Sparkle's window. A check that fails,
    /// such as one made offline, does not end up here, so a build found earlier stays offered.
    public nonisolated func updaterDidNotFindUpdate(_ updater: SPUUpdater, error: Error) {
        Task { @MainActor in self.availableVersion = nil }
    }
}
