import Carbon.HIToolbox
import Foundation

/// Lightweight Carbon global hotkey manager (works across all macOS apps & Spaces
/// without requiring Accessibility permissions).
@MainActor
public final class GlobalHotKeyManager {
    public enum Action: UInt32, CaseIterable {
        case toggleWindow = 1
        case toggleFloating = 2
        case rotateCornerClockwise = 3
        case rotateCornerCounterclockwise = 4
    }

    private static let signature: OSType = 0x504C554D // 'PLUM'

    private var eventHandlerRef: EventHandlerRef?
    private var hotKeyRefs: [Action: EventHotKeyRef] = [:]
    private var registeredCombos: [Action: KeyCombo] = [:]
    private var isSuspended = false

    public var onAction: ((Action) -> Void)?

    public init() {
        installEventHandler()
    }

    deinit {
        for (_, ref) in hotKeyRefs {
            UnregisterEventHotKey(ref)
        }
        if let handler = eventHandlerRef {
            RemoveEventHandler(handler)
        }
    }

    /// Sets the shortcut for an action. Passing nil leaves the action without one.
    public func register(combo: KeyCombo?, for action: Action) {
        registeredCombos[action] = combo
        guard !isSuspended else { return }
        if let combo {
            applyRegistration(combo: combo, for: action)
        } else if let existing = hotKeyRefs.removeValue(forKey: action) {
            UnregisterEventHotKey(existing)
        }
    }

    /// Temporarily pauses global hotkeys (e.g., while recording a new shortcut in Settings).
    public func setSuspended(_ suspended: Bool) {
        guard isSuspended != suspended else { return }
        isSuspended = suspended
        if suspended {
            unregisterAll()
        } else {
            for (action, combo) in registeredCombos {
                applyRegistration(combo: combo, for: action)
            }
        }
    }

    private func unregisterAll() {
        for (_, ref) in hotKeyRefs {
            UnregisterEventHotKey(ref)
        }
        hotKeyRefs.removeAll()
    }

    private func applyRegistration(combo: KeyCombo, for action: Action) {
        if let existing = hotKeyRefs[action] {
            UnregisterEventHotKey(existing)
            hotKeyRefs[action] = nil
        }

        let hotKeyID = EventHotKeyID(signature: Self.signature, id: action.rawValue)
        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(
            combo.keyCode,
            combo.carbonModifiers,
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &ref
        )
        if status == noErr, let ref {
            hotKeyRefs[action] = ref
        }
    }

    private func installEventHandler() {
        var eventSpec = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )

        let selfPtr = Unmanaged.passUnretained(self).toOpaque()
        InstallEventHandler(
            GetApplicationEventTarget(),
            { _, eventRef, userData -> OSStatus in
                guard let userData, let eventRef else { return noErr }
                var hotKeyID = EventHotKeyID()
                let status = GetEventParameter(
                    eventRef,
                    EventParamName(kEventParamDirectObject),
                    EventParamType(typeEventHotKeyID),
                    nil,
                    MemoryLayout<EventHotKeyID>.size,
                    nil,
                    &hotKeyID
                )
                guard status == noErr, hotKeyID.signature == GlobalHotKeyManager.signature else {
                    return noErr
                }
                let manager = Unmanaged<GlobalHotKeyManager>.fromOpaque(userData).takeUnretainedValue()
                if let action = Action(rawValue: hotKeyID.id) {
                    DispatchQueue.main.async {
                        manager.onAction?(action)
                    }
                }
                return noErr
            },
            1,
            &eventSpec,
            selfPtr,
            &eventHandlerRef
        )
    }
}
