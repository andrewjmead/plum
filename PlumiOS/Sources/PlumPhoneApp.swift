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
    let repository = NoteRepository()
}

private struct NotesScreen: UIViewControllerRepresentable {
    let session: Session

    func makeUIViewController(context: Context) -> NotesViewController {
        NotesViewController(repository: session.repository, preferences: session.preferences)
    }

    func updateUIViewController(_ controller: NotesViewController, context: Context) {}
}
