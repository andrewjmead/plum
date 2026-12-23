import AppKit
import Combine
import Foundation
import PipCore

@MainActor
public final class AppDelegate: NSObject, NSApplicationDelegate {
    private let preferences = AppPreferences()
    private let repository = NoteRepository()
    private let hotKeyManager = GlobalHotKeyManager()

    private var windowController: PipWindowController?
    private var menuBarController: MenuBarController?
    private var settingsWindowController: SettingsWindowController?
    private var cancellables: Set<AnyCancellable> = []

    public func applicationDidFinishLaunching(_ notification: Notification) {
        // Strictly menu-bar only — no Dock icon.
        NSApp.setActivationPolicy(.accessory)
        installMainMenu()

        let wc = PipWindowController(
            repository: repository,
            preferences: preferences,
            onOpenSettings: { [weak self] in
                self?.openSettings()
            }
        )
        self.windowController = wc

        let mb = MenuBarController(repository: repository, preferences: preferences)
        mb.onToggleWindow = { [weak self] in
            self?.windowController?.toggleFrontAndBack()
        }
        mb.onToggleFloating = { [weak self] in
            self?.windowController?.toggleFloating()
        }
        mb.onSelectNote = { [weak self] idx in
            self?.windowController?.selectNote(at: idx, focusEditor: true)
            self?.windowController?.bringToFront()
        }
        mb.onOpenSettings = { [weak self] in
            self?.openSettings()
        }
        mb.onQuit = {
            NSApp.terminate(nil)
        }
        self.menuBarController = mb

        setupGlobalHotKeys()

        Task {
            await repository.load()
            wc.bringToFront()
        }
    }

    public func applicationWillTerminate(_ notification: Notification) {
        repository.flushPendingSavesSynchronously()
    }

    private func setupGlobalHotKeys() {
        hotKeyManager.onAction = { [weak self] action in
            guard let self else { return }
            switch action {
            case .toggleWindow:
                self.windowController?.toggleFrontAndBack()
            case .toggleFloating:
                self.windowController?.toggleFloating()
            }
        }

        hotKeyManager.register(combo: preferences.toggleWindowHotkey, for: .toggleWindow)
        hotKeyManager.register(combo: preferences.toggleFloatingHotkey, for: .toggleFloating)

        preferences.$toggleWindowHotkey
            .dropFirst()
            .removeDuplicates()
            .sink { [weak self] combo in
                self?.hotKeyManager.register(combo: combo, for: .toggleWindow)
            }
            .store(in: &cancellables)

        preferences.$toggleFloatingHotkey
            .dropFirst()
            .removeDuplicates()
            .sink { [weak self] combo in
                self?.hotKeyManager.register(combo: combo, for: .toggleFloating)
            }
            .store(in: &cancellables)
    }

    private func openSettings() {
        if settingsWindowController == nil {
            settingsWindowController = SettingsWindowController(
                preferences: preferences,
                repository: repository,
                onRecordingShortcutChanged: { [weak self] isRecording in
                    self?.hotKeyManager.setSuspended(isRecording)
                }
            )
        }
        settingsWindowController?.present()
    }

    /// Installs standard App / Edit / Format menus so Cmd+C/V/X/Z/A/B/I/U/K/,/Q
    /// route seamlessly through the macOS responder chain even for an accessory app.
    private func installMainMenu() {
        let mainMenu = NSMenu()

        let appMenuItem = NSMenuItem()
        let appMenu = NSMenu(title: "Pip")
        appMenu.addItem(withTitle: "Settings…", action: #selector(menuOpenSettings), keyEquivalent: ",")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Hide Pip", action: #selector(menuHidePip), keyEquivalent: "w")
        appMenu.addItem(withTitle: "Quit Pip", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appMenuItem.submenu = appMenu
        mainMenu.addItem(appMenuItem)

        let editMenuItem = NSMenuItem()
        let editMenu = NSMenu(title: "Edit")
        editMenu.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        let redoItem = NSMenuItem(title: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        redoItem.keyEquivalentModifierMask = [.command, .shift]
        editMenu.addItem(redoItem)
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        let pastePlain = NSMenuItem(title: "Paste and Match Style", action: #selector(NSTextView.pasteAsPlainText(_:)), keyEquivalent: "V")
        pastePlain.keyEquivalentModifierMask = [.command, .shift]
        editMenu.addItem(pastePlain)
        editMenu.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editMenuItem.submenu = editMenu
        mainMenu.addItem(editMenuItem)

        let formatMenuItem = NSMenuItem()
        let formatMenu = NSMenu(title: "Format")
        formatMenu.addItem(withTitle: "Bold", action: #selector(PipTextView.toggleBoldAction(_:)), keyEquivalent: "b")
        formatMenu.addItem(withTitle: "Italic", action: #selector(PipTextView.toggleItalicAction(_:)), keyEquivalent: "i")
        formatMenu.addItem(withTitle: "Underline", action: #selector(PipTextView.toggleUnderlineAction(_:)), keyEquivalent: "u")
        let strikeItem = NSMenuItem(title: "Strikethrough", action: #selector(PipTextView.toggleStrikethroughAction(_:)), keyEquivalent: "X")
        strikeItem.keyEquivalentModifierMask = [.command, .shift]
        formatMenu.addItem(strikeItem)
        let headingItem = NSMenuItem(title: "Heading", action: #selector(PipTextView.toggleHeadingAction(_:)), keyEquivalent: "H")
        headingItem.keyEquivalentModifierMask = [.command, .shift]
        formatMenu.addItem(headingItem)
        let codeItem = NSMenuItem(title: "Inline Code", action: #selector(PipTextView.toggleCodeAction(_:)), keyEquivalent: "K")
        codeItem.keyEquivalentModifierMask = [.command, .shift]
        formatMenu.addItem(codeItem)
        formatMenu.addItem(.separator())
        formatMenu.addItem(withTitle: "Add / Edit Link…", action: #selector(PipTextView.insertLinkAction(_:)), keyEquivalent: "k")
        formatMenuItem.submenu = formatMenu
        mainMenu.addItem(formatMenuItem)

        NSApp.mainMenu = mainMenu
    }

    @objc private func menuOpenSettings() {
        openSettings()
    }

    @objc private func menuHidePip() {
        windowController?.sendToBack()
    }
}
