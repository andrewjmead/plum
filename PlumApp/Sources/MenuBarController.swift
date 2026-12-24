import AppKit
import Foundation

/// Manages the menu-bar-only NSStatusItem (no Dock icon).
/// - Left-click (mouseDown): toggles Plum window immediately (bring to front / send to back)
/// - Right-click / Control-click: shows a menu of the window's switches, Settings, and Quit, with
///   Install Update… at the top once a newer version has been found
@MainActor
public final class MenuBarController: NSObject {
    private let statusItem: NSStatusItem
    private let preferences: AppPreferences
    private let updates: UpdateController?

    public var onToggleWindow: (() -> Void)?
    public var onToggleFloating: (() -> Void)?
    public var onOpenSettings: (() -> Void)?
    public var onQuit: (() -> Void)?

    public init(preferences: AppPreferences, updates: UpdateController?) {
        self.preferences = preferences
        self.updates = updates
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

    /// Laid out in the same four groups as the window's "..." menu, with the same symbols:
    /// the update when there is one, what this menu is for, the window's switches, then
    /// Settings and the way out.
    private func buildContextMenu() -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false

        // Shown only once a check has found a newer version than this one.
        if let updates, let version = updates.availableVersion {
            let updateItem = menuItem("Install Update…", symbol: "arrow.down.circle", action: #selector(menuInstallUpdate))
            updateItem.isEnabled = updates.canCheckForUpdates
            updateItem.toolTip = "Version \(version) is available. You have version \(updates.installedVersion)."
            menu.addItem(updateItem)
            menu.addItem(.separator())
        }

        menu.addItem(menuItem(
            "Toggle Plum",
            symbol: "macwindow",
            action: #selector(menuToggleWindow),
            combo: preferences.toggleWindowHotkey
        ))

        menu.addItem(.separator())

        let floatItem = menuItem(
            "Float Window",
            symbol: preferences.isFloating ? "pin.fill" : "pin",
            action: #selector(menuToggleFloating),
            combo: preferences.toggleFloatingHotkey
        )
        floatItem.state = preferences.isFloating ? .on : .off
        menu.addItem(floatItem)

        let cornerItem = menuItem(
            "Corner Mode",
            symbol: "rectangle.inset.bottomright.filled",
            action: #selector(menuToggleCornerMode)
        )
        cornerItem.state = preferences.cornerMode ? .on : .off
        menu.addItem(cornerItem)

        menu.addItem(.separator())

        let settingsItem = menuItem("Settings…", symbol: "gearshape", action: #selector(menuOpenSettings))
        settingsItem.keyEquivalent = ","
        settingsItem.keyEquivalentModifierMask = [.command]
        menu.addItem(settingsItem)

        let quitItem = menuItem("Quit Plum", symbol: "power", action: #selector(menuQuit))
        quitItem.keyEquivalent = "q"
        quitItem.keyEquivalentModifierMask = [.command]
        menu.addItem(quitItem)

        return menu
    }

    private func menuItem(_ title: String, symbol: String, action: Selector, combo: KeyCombo? = nil) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: combo?.menuKeyEquivalent ?? "")
        if let combo {
            item.keyEquivalentModifierMask = combo.modifierFlags
        }
        item.target = self
        item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: title)
        return item
    }

    @objc private func menuInstallUpdate() { updates?.checkForUpdates() }
    @objc private func menuToggleWindow() { onToggleWindow?() }
    @objc private func menuToggleFloating() { onToggleFloating?() }
    @objc private func menuToggleCornerMode() { preferences.cornerMode.toggle() }
    @objc private func menuOpenSettings() { onOpenSettings?() }
    @objc private func menuQuit() { onQuit?() }

    /// A solid note card with two lines of text cut out of it, drawn on a 16pt grid so its
    /// edges land on whole pixels, inside the 18pt menu bar image.
    private static func makeMenuBarIcon() -> NSImage {
        let size = NSSize(width: 18, height: 18)
        let image = NSImage(size: size, flipped: true) { _ in
            let card = NSBezierPath(roundedRect: NSRect(x: 2, y: 2, width: 14, height: 14), xRadius: 3, yRadius: 3)
            // The longer first line and the shorter second one, left as holes by the even-odd fill.
            card.append(NSBezierPath(roundedRect: NSRect(x: 5, y: 6, width: 8, height: 2), xRadius: 1, yRadius: 1))
            card.append(NSBezierPath(roundedRect: NSRect(x: 5, y: 10, width: 5, height: 2), xRadius: 1, yRadius: 1))
            card.windingRule = .evenOdd
            NSColor.labelColor.setFill()
            card.fill()
            return true
        }
        image.isTemplate = true
        return image
    }
}
