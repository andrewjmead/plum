import AppKit
import Foundation
import PlumCore

/// Manages the menu-bar-only NSStatusItem (no Dock icon).
/// - Left-click (mouseDown): toggles Plum window immediately (bring to front / send to back)
/// - Right-click / Control-click: shows quick actions menu with standard right-aligned macOS shortcuts
@MainActor
public final class MenuBarController: NSObject {
    private let statusItem: NSStatusItem
    private let repository: NoteRepository
    private let preferences: AppPreferences

    public var onToggleWindow: (() -> Void)?
    public var onToggleFloating: (() -> Void)?
    public var onSelectNote: ((Int) -> Void)?
    public var onOpenSettings: (() -> Void)?
    public var onQuit: (() -> Void)?

    public init(repository: NoteRepository, preferences: AppPreferences) {
        self.repository = repository
        self.preferences = preferences
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        super.init()
        configureButton()
    }

    private func configureButton() {
        guard let button = statusItem.button else { return }
        button.image = Self.makeMenuBarIcon()
        button.imagePosition = .imageOnly
        button.toolTip = "Plum — Click to toggle, right-click for menu"
        button.target = self
        button.action = #selector(handleStatusButtonClick(_:))
        // Fire left-click on mouseDown so macOS does not resign key-window focus before toggling.
        button.sendAction(on: [.leftMouseDown, .rightMouseUp])
    }

    @objc private func handleStatusButtonClick(_ sender: NSStatusBarButton) {
        guard let event = NSApp.currentEvent else {
            onToggleWindow?()
            return
        }

        let isRightClick = event.type == .rightMouseUp
            || (event.type == .leftMouseDown && event.modifierFlags.contains(.control))

        if isRightClick {
            let menu = buildContextMenu()
            statusItem.menu = menu
            statusItem.button?.performClick(nil)
            statusItem.menu = nil
        } else {
            onToggleWindow?()
        }
    }

    private func buildContextMenu() -> NSMenu {
        let menu = NSMenu()

        let toggleCombo = preferences.toggleWindowHotkey
        let toggleItem = NSMenuItem(
            title: "Show / Hide Plum",
            action: #selector(menuToggleWindow),
            keyEquivalent: toggleCombo.menuKeyEquivalent
        )
        toggleItem.keyEquivalentModifierMask = toggleCombo.modifierFlags
        toggleItem.target = self
        menu.addItem(toggleItem)

        let floatCombo = preferences.toggleFloatingHotkey
        let floatItem = NSMenuItem(
            title: "Float Window",
            action: #selector(menuToggleFloating),
            keyEquivalent: floatCombo.menuKeyEquivalent
        )
        floatItem.keyEquivalentModifierMask = floatCombo.modifierFlags
        floatItem.target = self
        floatItem.state = preferences.isFloating ? .on : .off
        menu.addItem(floatItem)

        menu.addItem(.separator())

        for idx in 0..<NotePalette.slotCount {
            let note = repository.note(at: idx)
            let palette = note.palette
            let preview = note.document.firstLinePreview(maxLength: 28)
            let title = preview.isEmpty ? "\(idx + 1). \(palette.name)" : "\(idx + 1). \(preview)"

            let slotCombo = preferences.combo(for: EditorShortcutAction.noteSlotActions[idx])
            let item = NSMenuItem(
                title: title,
                action: #selector(menuSelectNote(_:)),
                keyEquivalent: slotCombo.menuKeyEquivalent
            )
            item.keyEquivalentModifierMask = slotCombo.modifierFlags
            item.tag = idx
            item.target = self
            item.state = (idx == preferences.selectedNoteIndex) ? .on : .off
            item.image = Self.makeSwatchDot(color: palette.dotSwatch.nsColor, filled: !note.isEmpty)
            menu.addItem(item)
        }

        menu.addItem(.separator())

        let settingsItem = NSMenuItem(title: "Settings…", action: #selector(menuOpenSettings), keyEquivalent: ",")
        settingsItem.keyEquivalentModifierMask = [.command]
        settingsItem.target = self
        menu.addItem(settingsItem)

        let quitItem = NSMenuItem(title: "Quit Plum", action: #selector(menuQuit), keyEquivalent: "q")
        quitItem.keyEquivalentModifierMask = [.command]
        quitItem.target = self
        menu.addItem(quitItem)

        return menu
    }

    @objc private func menuToggleWindow() { onToggleWindow?() }
    @objc private func menuToggleFloating() { onToggleFloating?() }
    @objc private func menuSelectNote(_ sender: NSMenuItem) { onSelectNote?(sender.tag) }
    @objc private func menuOpenSettings() { onOpenSettings?() }
    @objc private func menuQuit() { onQuit?() }

    private static func makeMenuBarIcon() -> NSImage {
        let size = NSSize(width: 18, height: 18)
        let image = NSImage(size: size, flipped: false) { rect in
            let cardRect = rect.insetBy(dx: 2.2, dy: 2.7)
            let path = NSBezierPath(roundedRect: cardRect, xRadius: 3.2, yRadius: 3.2)
            path.lineWidth = 1.4
            NSColor.labelColor.setStroke()
            path.stroke()

            let barRect = NSRect(x: cardRect.minX + 0.6, y: cardRect.maxY - 4.2, width: cardRect.width - 1.2, height: 3.6)
            let barPath = NSBezierPath(roundedRect: barRect, xRadius: 1.5, yRadius: 1.5)
            NSColor.labelColor.setFill()
            barPath.fill()

            let line1 = NSRect(x: cardRect.minX + 2.8, y: cardRect.minY + 5.6, width: cardRect.width - 5.6, height: 1.2)
            let line2 = NSRect(x: cardRect.minX + 2.8, y: cardRect.minY + 2.9, width: cardRect.width - 8.2, height: 1.2)
            NSBezierPath(roundedRect: line1, xRadius: 0.6, yRadius: 0.6).fill()
            NSBezierPath(roundedRect: line2, xRadius: 0.6, yRadius: 0.6).fill()
            return true
        }
        image.isTemplate = true
        return image
    }

    private static func makeSwatchDot(color: NSColor, filled: Bool) -> NSImage {
        let size = NSSize(width: 11, height: 11)
        let img = NSImage(size: size, flipped: false) { rect in
            let circle = rect.insetBy(dx: 1.5, dy: 1.5)
            let path = NSBezierPath(ovalIn: circle)
            if filled {
                color.setFill()
                path.fill()
            } else {
                color.withAlphaComponent(0.7).setStroke()
                path.lineWidth = 1.5
                path.stroke()
            }
            return true
        }
        img.isTemplate = false
        return img
    }
}
