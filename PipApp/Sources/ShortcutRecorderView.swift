import AppKit
import Carbon.HIToolbox
import SwiftUI

/// Interactive macOS hotkey recorder control for SwiftUI Settings.
public struct ShortcutRecorderButton: View {
    @Binding var combo: KeyCombo
    let defaultCombo: KeyCombo
    let onRecordingChanged: (Bool) -> Void

    @State private var isRecording = false
    @State private var eventMonitor: Any?

    public init(
        combo: Binding<KeyCombo>,
        defaultCombo: KeyCombo,
        onRecordingChanged: @escaping (Bool) -> Void
    ) {
        self._combo = combo
        self.defaultCombo = defaultCombo
        self.onRecordingChanged = onRecordingChanged
    }

    public var body: some View {
        HStack(spacing: 6) {
            Button(action: toggleRecording) {
                Text(isRecording ? "Press shortcut…" : combo.displayString)
                    .font(.system(size: 12.5, weight: .medium, design: .rounded))
                    .foregroundStyle(isRecording ? Color.accentColor : Color.primary)
                    .frame(minWidth: 108)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(isRecording ? Color.accentColor.opacity(0.14) : Color(nsColor: .controlBackgroundColor))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .stroke(isRecording ? Color.accentColor : Color(nsColor: .separatorColor), lineWidth: 1)
                    )
            }
            .buttonStyle(.plain)

            if combo != defaultCombo {
                Button(action: {
                    stopRecording()
                    combo = defaultCombo
                }) {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help("Reset to default (\(defaultCombo.displayString))")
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
            startRecording()
        }
    }

    private func startRecording() {
        isRecording = true
        onRecordingChanged(true)

        eventMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { event in
            // Escape cancels recording without changing the shortcut.
            if event.keyCode == UInt16(kVK_Escape) {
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
    }

    private func stopRecording() {
        if let monitor = eventMonitor {
            NSEvent.removeMonitor(monitor)
            eventMonitor = nil
        }
        if isRecording {
            isRecording = false
            onRecordingChanged(false)
        }
    }

    private static func isFunctionKeyCode(_ code: UInt32) -> Bool {
        let fnCodes: Set<Int> = [
            kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6,
            kVK_F7, kVK_F8, kVK_F9, kVK_F10, kVK_F11, kVK_F12
        ]
        return fnCodes.contains(Int(code))
    }
}
