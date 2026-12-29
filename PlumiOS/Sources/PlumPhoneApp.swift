import PlumCore
import SwiftUI

@main
struct PlumPhoneApp: App {
    @StateObject private var session = Session()

    var body: some Scene {
        WindowGroup {
            // Under the status bar, the home indicator, and the keyboard: the screen places
            // its own text and controls clear of them.
            NotesScreen(session: session)
                .ignoresSafeArea()
        }
    }
}

/// What lives as long as the app does: the notes and the settings.
@MainActor
final class Session: ObservableObject {
    let preferences = PhonePreferences()
    /// Notes are kept on the phone for now. iCloud sync needs the app signed for Plum's iCloud
    /// container, and asking for the container without that stops the app.
    let repository = NoteRepository(enableCloudSync: false)
}

private struct NotesScreen: UIViewControllerRepresentable {
    let session: Session

    func makeUIViewController(context: Context) -> NotesViewController {
        NotesViewController(repository: session.repository, preferences: session.preferences)
    }

    func updateUIViewController(_ controller: NotesViewController, context: Context) {}
}
