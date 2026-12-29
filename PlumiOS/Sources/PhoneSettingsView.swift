import PlumCore
import SwiftUI
import UniformTypeIdentifiers

/// Settings, opened from the "..." menu. The Mac app's settings that make sense on a phone,
/// in the Mac's order: how notes look, how the editor behaves, then data.
struct PhoneSettingsView: View {
    @ObservedObject var preferences: PhonePreferences
    @ObservedObject var repository: NoteRepository
    @Environment(\.dismiss) private var dismiss

    @State private var sharedFile: SharedFile?
    @State private var isImporting = false
    @State private var isConfirmingReset = false
    @State private var feedbackMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                Section("Appearance") {
                    Picker("Appearance", selection: $preferences.appearanceMode) {
                        ForEach(AppearanceMode.allCases) { mode in
                            Text(mode.displayName).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)

                    Picker("Font", selection: $preferences.fontChoice) {
                        ForEach(FontChoice.allCases) { font in
                            Text(font.displayName).tag(font)
                        }
                    }

                    pointSliderRow("Font Size", value: $preferences.fontSize, in: 12...28, step: 0.5, defaultValue: PhonePreferences.Default.fontSize)
                    pointSliderRow("Heading Size", value: $preferences.headingFontSize, in: 12...40, step: 1, defaultValue: PhonePreferences.Default.headingFontSize)
                    pointSliderRow("Line Spacing", value: $preferences.lineSpacing, in: 0...14, step: 0.5, defaultValue: PhonePreferences.Default.lineSpacing)
                    pointSliderRow("Paragraph Spacing", value: $preferences.paragraphSpacing, in: 0...16, step: 0.5, defaultValue: PhonePreferences.Default.paragraphSpacing)
                    pointSliderRow("Above Headings", value: $preferences.headingSpacingAbove, in: 0...32, step: 1, defaultValue: PhonePreferences.Default.headingSpacingAbove)
                    pointSliderRow("Below Headings", value: $preferences.headingSpacing, in: 0...24, step: 1, defaultValue: PhonePreferences.Default.headingSpacing)

                    captionedToggle("Tint Headings", "Show headings in each note's color", isOn: $preferences.tintHeadings)
                    captionedToggle("Tint Bold Text", "Show bold text in each note's color", isOn: $preferences.tintBoldText)
                }

                Section("Editor") {
                    captionedToggle("Swipe Between Notes", "Swipe sideways on a note for the next or previous one", isOn: $preferences.swipeBetweenNotes)
                    captionedToggle("Smart Lists", "- or * becomes •, and 1. starts a numbered list", isOn: $preferences.smartLists)
                    Toggle("Check Spelling While Typing", isOn: $preferences.checkSpelling)
                }

                Section {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(repository.syncStatus.displayTitle)
                            if case .localOnly(let reason) = repository.syncStatus {
                                Text(reason)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        if repository.syncStatus.isCloudEnabled {
                            Button("Sync Now") { repository.triggerSyncNow() }
                                .buttonStyle(.borderless)
                        }
                    }
                    Button("Export Markdown…") { exportMarkdown() }
                    Button("Export JSON Backup…") { exportJSON() }
                    Button("Import JSON…") { isImporting = true }
                } header: {
                    Text("Sync & Data")
                } footer: {
                    if let feedbackMessage {
                        Text(feedbackMessage)
                    }
                }

                Section {
                    Button("Reset All Settings", role: .destructive) { isConfirmingReset = true }
                } footer: {
                    Text("Plum \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")")
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .preferredColorScheme(preferences.appearanceMode.colorScheme)
        .sheet(item: $sharedFile) { file in
            ActivityView(url: file.url)
        }
        .fileImporter(isPresented: $isImporting, allowedContentTypes: [.json]) { result in
            if case .success(let url) = result {
                importJSON(from: url)
            }
        }
        .confirmationDialog(
            "Put every setting back to its default? Your notes are not changed.",
            isPresented: $isConfirmingReset,
            titleVisibility: .visible
        ) {
            Button("Reset All Settings", role: .destructive) { preferences.resetAll() }
        }
    }

    // MARK: - Rows

    /// A slider for a length in points, with its value and, once it has been moved, an arrow
    /// that puts it back to the default.
    private func pointSliderRow(
        _ title: String,
        value: Binding<Double>,
        in range: ClosedRange<Double>,
        step: Double,
        defaultValue: Double
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                Spacer()
                if value.wrappedValue != defaultValue {
                    Button {
                        value.wrappedValue = defaultValue
                    } label: {
                        Image(systemName: "arrow.counterclockwise")
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel("Reset \(title)")
                }
                Text("\(value.wrappedValue.formatted(.number.precision(.fractionLength(0...1)))) pt")
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            Slider(value: value, in: range, step: step)
        }
    }

    private func captionedToggle(_ title: String, _ caption: String, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(caption)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: - Data

    private func exportMarkdown() {
        share(Data(repository.exportMarkdown().utf8), named: "Plum Notes.md")
    }

    private func exportJSON() {
        Task {
            do {
                share(try await repository.exportJSON(), named: "Plum Notes.json")
            } catch {
                feedbackMessage = "Export failed: \(error.localizedDescription)"
            }
        }
    }

    /// Writes `data` to a temporary file and offers it to the share sheet.
    private func share(_ data: Data, named name: String) {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        do {
            try data.write(to: url, options: .atomic)
            sharedFile = SharedFile(url: url)
        } catch {
            feedbackMessage = "Export failed: \(error.localizedDescription)"
        }
    }

    private func importJSON(from url: URL) {
        Task {
            // A file picked from Files is only readable inside its security scope.
            let isScoped = url.startAccessingSecurityScopedResource()
            defer {
                if isScoped { url.stopAccessingSecurityScopedResource() }
            }
            do {
                try await repository.importJSON(try Data(contentsOf: url))
                feedbackMessage = "Imported notes from \(url.lastPathComponent)."
            } catch {
                feedbackMessage = "Import failed: \(error.localizedDescription)"
            }
        }
    }
}

private struct SharedFile: Identifiable {
    let url: URL
    var id: URL { url }
}

/// The system share sheet.
private struct ActivityView: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [url], applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
