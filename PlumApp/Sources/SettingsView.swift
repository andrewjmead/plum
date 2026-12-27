import AppKit
import PlumCore
import SwiftUI
import UniformTypeIdentifiers

public struct SettingsView: View {
    @ObservedObject var preferences: AppPreferences
    @ObservedObject var repository: NoteRepository
    @ObservedObject var updates: UpdateController
    @StateObject private var recorderCoordinator: ShortcutRecorderCoordinator

    @State private var feedbackMessage: String?
    @State private var isConfirmingReset = false

    public init(
        preferences: AppPreferences,
        repository: NoteRepository,
        updates: UpdateController,
        onRecordingShortcutChanged: @escaping (Bool) -> Void
    ) {
        self.preferences = preferences
        self.repository = repository
        self.updates = updates
        self._recorderCoordinator = StateObject(
            wrappedValue: ShortcutRecorderCoordinator(onRecordingStateChanged: onRecordingShortcutChanged)
        )
    }

    /// The smallest the Settings content gets, and the size its window opens at.
    static let minimumSize = CGSize(width: 480, height: 520)

    public var body: some View {
        Form {
            Section("Updates") {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        if let version = updates.availableVersion {
                            Text("Version \(version) is available")
                            Text("You have version \(updates.installedVersion)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        } else {
                            Text("Version \(updates.installedVersion)")
                            Text("Plum looks for a newer version each time its window opens")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    Button("Check for Updates…") {
                        updates.checkForUpdates()
                    }
                    .disabled(!updates.canCheckForUpdates)
                }
            }

            Section("General") {
                Toggle("Launch Plum at Login", isOn: Binding(
                    get: { preferences.launchAtLogin },
                    set: { preferences.launchAtLogin = $0 }
                ))

                Toggle(isOn: $preferences.isFloating) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Float Mode")
                        Text("Keep Plum above other windows")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Toggle(isOn: $preferences.cornerMode) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Corner Mode")
                        Text("Keep Plum in a corner of the screen. Throw the window toward another corner to move it there, or off the nearest edge to hide it")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Toggle(isOn: $preferences.escapeHidesWindow) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Esc Hides Plum")
                        Text("Press Esc while editing to hide the note window")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            Section("Global Shortcuts") {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Bring to Front / Send to Back")
                        Text("Toggle Plum from any app or Space")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    ShortcutRecorderButton(
                        combo: $preferences.toggleWindowHotkey,
                        defaultCombo: .defaultToggleWindow,
                        coordinator: recorderCoordinator
                    )
                }

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Toggle Float Mode")
                        Text("Turn Float Mode on or off from any app")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    ShortcutRecorderButton(
                        combo: $preferences.toggleFloatingHotkey,
                        defaultCombo: .defaultToggleFloating,
                        coordinator: recorderCoordinator
                    )
                }

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Rotate Clockwise")
                        Text("Move Plum to the next corner in Corner Mode")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    ShortcutRecorderButton(
                        combo: $preferences.rotateCornerClockwiseHotkey,
                        defaultCombo: nil,
                        coordinator: recorderCoordinator
                    )
                }

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Rotate Counterclockwise")
                        Text("Move Plum to the previous corner in Corner Mode")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    ShortcutRecorderButton(
                        combo: $preferences.rotateCornerCounterclockwiseHotkey,
                        defaultCombo: nil,
                        coordinator: recorderCoordinator
                    )
                }
            }

            Section("Appearance & Editor") {
                Picker("Theme", selection: $preferences.appearanceMode) {
                    ForEach(AppearanceMode.allCases) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
                .pickerStyle(.segmented)

                Picker(selection: $preferences.interfaceSize) {
                    ForEach(InterfaceSize.allCases) { size in
                        Text(size.displayName).tag(size)
                    }
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Interface Size")
                        Text("The size of the note bar and the … button")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .pickerStyle(.segmented)

                Picker("Font", selection: $preferences.fontChoice) {
                    ForEach(FontChoice.allCases) { font in
                        Text(font.displayName).tag(font)
                    }
                }

                pointSliderRow(
                    "Font Size",
                    value: $preferences.fontSize,
                    in: 12...22,
                    step: 0.5,
                    defaultValue: AppPreferences.Default.fontSize
                )

                pointSliderRow(
                    "Heading Size",
                    value: $preferences.headingFontSize,
                    in: 12...36,
                    step: 1,
                    defaultValue: AppPreferences.Default.headingFontSize
                )

                pointSliderRow(
                    "Line Spacing",
                    value: $preferences.lineSpacing,
                    in: 0...12,
                    step: 0.5,
                    defaultValue: AppPreferences.Default.lineSpacing
                )

                pointSliderRow(
                    "Paragraph Spacing",
                    value: $preferences.paragraphSpacing,
                    in: 0...12,
                    step: 0.5,
                    defaultValue: AppPreferences.Default.paragraphSpacing
                )

                pointSliderRow(
                    "Above Headings",
                    value: $preferences.headingSpacingAbove,
                    in: 0...24,
                    step: 1,
                    defaultValue: AppPreferences.Default.headingSpacingAbove
                )

                pointSliderRow(
                    "Below Headings",
                    value: $preferences.headingSpacing,
                    in: 0...24,
                    step: 1,
                    defaultValue: AppPreferences.Default.headingSpacing
                )

                Toggle(isOn: $preferences.tintHeadings) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Tint Headings")
                        Text("Show headings in each note's color")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Toggle(isOn: $preferences.tintBoldText) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Tint Bold Text")
                        Text("Show bold text in each note's color")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Toggle(isOn: $preferences.showScrollFade) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Scroll Edge Fade")
                        Text("Softly fade note text near the top and bottom edges")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Picker(selection: $preferences.virtualSpace) {
                    ForEach(VirtualSpace.allCases) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Virtual Space")
                        Text("Scroll past the end so a note's last line can reach the middle or the top of the window")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .pickerStyle(.segmented)

                Toggle(isOn: $preferences.crossfadeNotes) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Crossfade Between Notes")
                        Text("Briefly fade from one note to the next when switching")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Toggle(isOn: $preferences.swipeBetweenNotes) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Swipe Between Notes")
                        Text("Swipe sideways with two fingers on the trackpad for the next or previous note")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Toggle("Smart Lists (- or * converts to •, 1. starts a numbered list)", isOn: $preferences.smartLists)

                Toggle("Check Spelling While Typing", isOn: $preferences.checkSpelling)

                Toggle("Check Grammar While Typing", isOn: $preferences.checkGrammar)
            }

            Section("Editor & Navigation Shortcuts") {
                // Moving between notes and acting on one, then text editing, then the notes by number.
                ForEach(EditorShortcutAction.noteActions) { action in
                    editorShortcutRow(for: action)
                }

                ForEach(EditorShortcutAction.textEditingActions) { action in
                    editorShortcutRow(for: action)
                }

                ForEach(EditorShortcutAction.noteSlotActions) { action in
                    editorShortcutRow(for: action)
                }

                if preferences.hasCustomEditorShortcuts {
                    HStack {
                        Spacer()
                        Button("Reset All Editor Shortcuts") {
                            recorderCoordinator.cancelAll()
                            preferences.resetEditorShortcuts()
                        }
                        .controlSize(.small)
                    }
                }
            }

            Section("Sync & Data (macOS + iOS Ready)") {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: syncSymbolName)
                        .foregroundStyle(syncSymbolColor)
                        .font(.system(size: 16))
                        .padding(.top, 2)

                    VStack(alignment: .leading, spacing: 3) {
                        Text(repository.syncStatus.displayTitle)
                            .font(.subheadline.weight(.medium))
                        if case .localOnly(let reason) = repository.syncStatus {
                            Text(reason)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }

                    Spacer()

                    if repository.syncStatus.isCloudEnabled {
                        Button("Sync Now") {
                            repository.triggerSyncNow()
                        }
                        .controlSize(.small)
                    }
                }

                HStack(spacing: 10) {
                    Button("Export Markdown…") { exportMarkdown() }
                    Button("Export JSON Backup…") { exportJSON() }
                    Button("Import JSON…") { importJSON() }
                }

                if let feedbackMessage {
                    Text(feedbackMessage)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Section {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Reset All Settings")
                        Text("Put every setting and shortcut back to its default. Your notes are not changed")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Reset…") {
                        isConfirmingReset = true
                    }
                }
            }
        }
        .formStyle(.grouped)
        .frame(
            minWidth: Self.minimumSize.width,
            idealWidth: 500,
            minHeight: Self.minimumSize.height,
            idealHeight: 620
        )
        .preferredColorScheme(preferences.appearanceMode.colorScheme)
        .alert("Reset all settings?", isPresented: $isConfirmingReset) {
            Button("Reset", role: .destructive) {
                recorderCoordinator.cancelAll()
                preferences.resetAllSettings()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Every setting and shortcut goes back to its default. Your notes are not changed.")
        }
    }

    /// A slider for a length in points, with its value and, on its left as in the shortcut
    /// rows, a button that puts the default back. The value ends at the row's trailing edge,
    /// in line with the controls of the rows around it. The button keeps its place while
    /// hidden, so the slider does not change width under the pointer as it leaves the default.
    private func pointSliderRow(
        _ title: String,
        value: Binding<Double>,
        in range: ClosedRange<Double>,
        step: Double,
        defaultValue: Double
    ) -> some View {
        let isDefault = value.wrappedValue == defaultValue
        return HStack {
            Text(title)
                .frame(width: 124, alignment: .leading)
            ResetToDefaultButton(help: "Reset to default (\(String(format: "%.1f", defaultValue)) pt)") {
                value.wrappedValue = defaultValue
            }
            // The 24pt target would make these rows taller than the ones around them.
            .padding(.vertical, -4)
            .opacity(isDefault ? 0 : 1)
            .disabled(isDefault)
            .accessibilityHidden(isDefault)
            // Without this a slider in a form keeps half its width for a label it does not have.
            Slider(value: value, in: range, step: step)
                .labelsHidden()
            Text("\(String(format: "%.1f", value.wrappedValue)) pt")
                .font(.system(.caption, design: .monospaced))
                .foregroundStyle(.secondary)
                .frame(width: 46, alignment: .trailing)
        }
    }

    private func editorShortcutRow(for action: EditorShortcutAction) -> some View {
        HStack {
            Text(action.displayName)
            Spacer()
            ShortcutRecorderButton(
                combo: Binding(
                    get: { preferences.combo(for: action) },
                    set: { preferences.setCombo($0, for: action) }
                ),
                defaultCombo: action.defaultCombo,
                coordinator: recorderCoordinator
            )
        }
    }

    private var syncSymbolName: String {
        switch repository.syncStatus {
        case .localOnly: return "internaldrive"
        case .idle: return "icloud.fill"
        case .syncing: return "arrow.triangle.2.circlepath.icloud"
        case .error: return "exclamationmark.icloud"
        }
    }

    private var syncSymbolColor: Color {
        switch repository.syncStatus {
        case .localOnly: return .secondary
        case .idle: return .green
        case .syncing: return .accentColor
        case .error: return .orange
        }
    }

    private func exportMarkdown() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "Plum-Notes.md"
        panel.allowedContentTypes = [.plainText]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let markdown = repository.exportMarkdown()
        do {
            try markdown.write(to: url, atomically: true, encoding: .utf8)
            feedbackMessage = "Exported Markdown to \(url.lastPathComponent)."
        } catch {
            feedbackMessage = "Export failed: \(error.localizedDescription)"
        }
    }

    private func exportJSON() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "Plum-Backup.json"
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        Task {
            do {
                let data = try await repository.exportJSON()
                try data.write(to: url, options: [.atomic])
                feedbackMessage = "Saved JSON backup to \(url.lastPathComponent)."
            } catch {
                feedbackMessage = "Backup failed: \(error.localizedDescription)"
            }
        }
    }

    private func importJSON() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        Task {
            do {
                let data = try Data(contentsOf: url)
                try await repository.importJSON(data)
                feedbackMessage = "Imported notes from \(url.lastPathComponent)."
            } catch {
                feedbackMessage = "Import failed: \(error.localizedDescription)"
            }
        }
    }
}

@MainActor
public final class SettingsWindowController: NSWindowController {
    public init(
        preferences: AppPreferences,
        repository: NoteRepository,
        updates: UpdateController,
        onRecordingShortcutChanged: @escaping (Bool) -> Void
    ) {
        let contentView = SettingsView(
            preferences: preferences,
            repository: repository,
            updates: updates,
            onRecordingShortcutChanged: onRecordingShortcutChanged
        )
        let hosting = NSHostingController(rootView: contentView)
        let window = NSWindow(contentViewController: hosting)
        window.title = "Plum Settings"
        window.styleMask = [.titled, .closable, .resizable]
        // Without a size of its own the window is empty until SwiftUI sizes it, some time after
        // it is shown, and centering an empty window leaves Settings off to one side.
        window.setContentSize(SettingsView.minimumSize)
        window.minSize = NSSize(width: 480, height: 500)
        window.isReleasedWhenClosed = false
        window.appearance = preferences.appearanceMode.nsAppearance
        super.init(window: window)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    public func present() {
        guard let window else { return }
        if !window.isVisible {
            // Settings opens centered every time, on the screen being worked on, wherever it
            // was dragged to before it was closed.
            if let screen = NSScreen.main {
                window.setFrameOrigin(screen.visibleFrame.origin)
            }
            window.center()
            scrollToTop()
        }
        window.level = .floating
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    /// Settings also opens at its first section every time, however far down it was left.
    private func scrollToTop() {
        guard let scrollView = window?.contentView.flatMap(Self.firstScrollView(in:)),
              let document = scrollView.documentView else { return }
        let clipView = scrollView.contentView
        let top = document.isFlipped
            ? -clipView.contentInsets.top
            : document.frame.maxY - clipView.bounds.height + clipView.contentInsets.top
        clipView.scroll(to: NSPoint(x: clipView.bounds.minX, y: top))
        scrollView.reflectScrolledClipView(clipView)
    }

    /// The scroll view SwiftUI puts the settings form in.
    private static func firstScrollView(in view: NSView) -> NSScrollView? {
        if let scrollView = view as? NSScrollView { return scrollView }
        for subview in view.subviews {
            if let found = firstScrollView(in: subview) { return found }
        }
        return nil
    }
}
