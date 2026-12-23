import AppKit
import PipCore
import SwiftUI
import UniformTypeIdentifiers

public struct SettingsView: View {
    @ObservedObject var preferences: AppPreferences
    @ObservedObject var repository: NoteRepository
    let onRecordingShortcutChanged: (Bool) -> Void

    @State private var feedbackMessage: String?

    public var body: some View {
        Form {
            Section("Global Shortcuts") {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Bring to Front / Send to Back")
                        Text("Toggle Pip from any app or Space")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    ShortcutRecorderButton(
                        combo: $preferences.toggleWindowHotkey,
                        defaultCombo: .defaultToggleWindow,
                        onRecordingChanged: onRecordingShortcutChanged
                    )
                }

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Toggle Float on Top")
                        Text("Pin or unpin Pip above other windows (also ⌘⇧F)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    ShortcutRecorderButton(
                        combo: $preferences.toggleFloatingHotkey,
                        defaultCombo: .defaultToggleFloating,
                        onRecordingChanged: onRecordingShortcutChanged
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

                Picker("Font", selection: $preferences.fontChoice) {
                    ForEach(FontChoice.allCases) { font in
                        Text(font.displayName).tag(font)
                    }
                }

                HStack {
                    Text("Font Size")
                    Slider(value: $preferences.fontSize, in: 12...22, step: 0.5)
                    Text("\(String(format: "%.1f", preferences.fontSize)) pt")
                        .font(.system(.caption, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .frame(width: 46, alignment: .trailing)
                }

                Toggle("Smart Bullet Lists (- or * converts to •)", isOn: $preferences.smartBullets)
            }

            Section("General") {
                Toggle("Launch Pip at Login", isOn: Binding(
                    get: { preferences.launchAtLogin },
                    set: { preferences.launchAtLogin = $0 }
                ))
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

            Section("Keyboard Reference") {
                VStack(alignment: .leading, spacing: 4) {
                    shortcutHintRow("Switch Notes 1–7", "⌘1 – ⌘7")
                    shortcutHintRow("Previous / Next Note", "⌘⇧[  /  ⌘⇧]")
                    shortcutHintRow("Bold (Accent Tinted) / Italic / Underline", "⌘B  /  ⌘I  /  ⌘U")
                    shortcutHintRow("Heading / Strikethrough / Code", "⌘⇧H  /  ⌘⇧X  /  ⌘⇧K")
                    shortcutHintRow("Insert or Edit Link", "⌘K")
                    shortcutHintRow("Paste Plain Text", "⌘⇧V")
                }
                .font(.caption)
            }
        }
        .formStyle(.grouped)
        .frame(width: 470, height: 540)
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

    private func shortcutHintRow(_ label: String, _ keys: String) -> some View {
        HStack {
            Text(label)
                .foregroundStyle(.secondary)
            Spacer()
            Text(keys)
                .font(.system(.caption, design: .monospaced))
                .foregroundStyle(.primary)
        }
    }

    private func exportMarkdown() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "Pip-Notes.md"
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
        panel.nameFieldStringValue = "Pip-Backup.json"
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
        onRecordingShortcutChanged: @escaping (Bool) -> Void
    ) {
        let contentView = SettingsView(
            preferences: preferences,
            repository: repository,
            onRecordingShortcutChanged: onRecordingShortcutChanged
        )
        let hosting = NSHostingController(rootView: contentView)
        let window = NSWindow(contentViewController: hosting)
        window.title = "Pip Settings"
        window.styleMask = [.titled, .closable]
        window.isReleasedWhenClosed = false
        window.center()
        super.init(window: window)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    public func present() {
        guard let window else { return }
        window.level = .floating
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
}
