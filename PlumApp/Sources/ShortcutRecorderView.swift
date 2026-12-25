import AppKit
import Carbon.HIToolbox
import SwiftUI

/// Coordinates active recording state across all shortcut recorders in Settings so:
/// - Starting a new recorder automatically cancels any previous recorder
/// - Global hotkeys stay suspended whenever *any* recorder is active and resume cleanly once none are
@MainActor
public final class ShortcutRecorderCoordinator: ObservableObject {
    @Published public var activeRecorderID: UUID? {
        didSet {
            onRecordingStateChanged?(activeRecorderID != nil)
        }
    }

    public var onRecordingStateChanged: ((Bool) -> Void)?

    public init(onRecordingStateChanged: ((Bool) -> Void)? = nil) {
        self.onRecordingStateChanged = onRecordingStateChanged
    }

    public func beginRecording(id: UUID) {
        activeRecorderID = id
    }

    public func endRecording(id: UUID) {
        if activeRecorderID == id {
            activeRecorderID = nil
        }
    }

    public func cancelAll() {
        activeRecorderID = nil
    }
}

/// The round refresh-arrow button that puts a setting back to its default: a 24×24 target
/// with a matching circular focus ring.
public struct ResetToDefaultButton: View {
    let help: String
    let action: () -> Void

    @State private var isHovered = false
    @FocusState private var isFocused: Bool

    public init(help: String, action: @escaping () -> Void) {
        self.help = help
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            Image(systemName: "arrow.counterclockwise")
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(isHovered ? Color.primary : Color.secondary)
                .frame(width: 24, height: 24)
                .background(
                    Circle()
                        .fill(isHovered ? Color.primary.opacity(0.08) : Color.clear)
                )
                .overlay(
                    Circle()
                        .strokeBorder(Color.accentColor.opacity(0.75), lineWidth: isFocused ? 2.5 : 0)
                )
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .focused($isFocused)
        .onHover { hovering in
            isHovered = hovering
        }
        .help(help)
    }
}

/// Interactive macOS hotkey recorder control with:
/// - Reset button placed to the LEFT of the input so all shortcut fields stay strictly right-aligned
/// - Properly sized circular 24×24 reset target with matching circular focus ring
/// - Matching continuous rounded focus ring around the shortcut field (never a square focus box)
/// - Automatic cancel when clicking elsewhere, switching focus, leaving the window, or pressing Escape/Tab
public struct ShortcutRecorderButton: View {
    /// Nil when the action has no shortcut.
    @Binding var combo: KeyCombo?
    let defaultCombo: KeyCombo?
    @ObservedObject var coordinator: ShortcutRecorderCoordinator

    @State private var recorderID = UUID()
    @State private var isHovered = false
    @State private var keyMonitor: Any?
    @State private var mouseMonitor: Any?
    @State private var notificationTokens: [NSObjectProtocol] = []

    @FocusState private var isRecorderFocused: Bool

    private var isRecording: Bool {
        coordinator.activeRecorderID == recorderID
    }

    public init(
        combo: Binding<KeyCombo>,
        defaultCombo: KeyCombo,
        coordinator: ShortcutRecorderCoordinator
    ) {
        self._combo = Binding(
            get: { combo.wrappedValue },
            set: { combo.wrappedValue = $0 ?? defaultCombo }
        )
        self.defaultCombo = defaultCombo
        self.coordinator = coordinator
    }

    /// A recorder for an action that has no shortcut until the user records one.
    public init(combo: Binding<KeyCombo?>, coordinator: ShortcutRecorderCoordinator) {
        self._combo = combo
        self.defaultCombo = nil
        self.coordinator = coordinator
    }

    public var body: some View {
        HStack(spacing: 6) {
            if combo != defaultCombo {
                let help = defaultCombo.map { "Reset to default (\($0.displayString))" } ?? "Remove shortcut"
                ResetToDefaultButton(help: help) {
                    stopRecording()
                    combo = defaultCombo
                }
            }

            Button(action: toggleRecording) {
                Text(isRecording ? "Press shortcut…" : combo?.displayString ?? "Record Shortcut")
                    .font(.system(size: 12.5, weight: .medium, design: .rounded))
                    .foregroundStyle(isRecording ? Color.accentColor : combo == nil ? Color.secondary : Color.primary)
                    .frame(minWidth: 112)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(isRecording ? Color.accentColor.opacity(0.14) : Color(nsColor: .controlBackgroundColor))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .strokeBorder(
                                isRecording ? Color.accentColor : Color(nsColor: .separatorColor),
                                lineWidth: 1
                            )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .stroke(
                                Color.accentColor.opacity((isRecorderFocused || isRecording) ? 0.60 : 0),
                                lineWidth: 2.5
                            )
                            .padding(-1)
                    )
                    .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            }
            .buttonStyle(.plain)
            .focusEffectDisabled()
            .focused($isRecorderFocused)
            .onHover { hovering in
                isHovered = hovering
            }
        }
        .onChange(of: coordinator.activeRecorderID) { _, newValue in
            if newValue != recorderID {
                teardownMonitors()
            }
        }
        .onChange(of: isRecorderFocused) { _, focused in
            if !focused && isRecording {
                stopRecording()
            }
        }
        .onDisappear {
            stopRecording()
        }
    }

    private func toggleRecording() {
        if isRecording {
            stopRecording()
        } else {
            isRecorderFocused = true
            startRecording()
        }
    }

    private func startRecording() {
        coordinator.beginRecording(id: recorderID)
        teardownMonitors()

        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { event in
            // Escape or bare Tab cancels recording and returns to the existing shortcut cleanly.
            if event.keyCode == UInt16(kVK_Escape) || (event.keyCode == UInt16(kVK_Tab) && event.modifierFlags.intersection([.command, .option, .control]).isEmpty) {
                stopRecording()
                return nil
            }

            let flags = event.modifierFlags.intersection([.command, .option, .control, .shift])
            let carbonMods = KeyCombo.carbonModifiers(from: flags)
            let isFunctionKey = Self.isFunctionKeyCode(UInt32(event.keyCode))

            // Require at least one modifier key (unless it's a function key F1–F12).
            guard carbonMods != 0 || isFunctionKey else {
                NSSound.beep()
                return nil
            }

            combo = KeyCombo(keyCode: UInt32(event.keyCode), carbonModifiers: carbonMods)
            stopRecording()
            return nil
        }

        // Clicking anywhere outside this recorder button immediately cancels recording
        // while letting the click pass through naturally to whatever the user clicked.
        mouseMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { event in
            if !isHovered {
                stopRecording()
            }
            return event
        }

        // Leaving the Settings window or switching to another app immediately cancels recording.
        let nc = NotificationCenter.default
        let resignApp = nc.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { _ in
            Task { @MainActor in
                stopRecording()
            }
        }
        let resignKey = nc.addObserver(forName: NSWindow.didResignKeyNotification, object: nil, queue: .main) { _ in
            Task { @MainActor in
                stopRecording()
            }
        }
        notificationTokens = [resignApp, resignKey]
    }

    private func stopRecording() {
        teardownMonitors()
        coordinator.endRecording(id: recorderID)
    }

    private func teardownMonitors() {
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
            self.keyMonitor = nil
        }
        if let mouseMonitor {
            NSEvent.removeMonitor(mouseMonitor)
            self.mouseMonitor = nil
        }
        for token in notificationTokens {
            NotificationCenter.default.removeObserver(token)
        }
        notificationTokens.removeAll()
    }

    private static func isFunctionKeyCode(_ code: UInt32) -> Bool {
        let fnCodes: Set<Int> = [
            kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6,
            kVK_F7, kVK_F8, kVK_F9, kVK_F10, kVK_F11, kVK_F12
        ]
        return fnCodes.contains(Int(code))
    }
}
