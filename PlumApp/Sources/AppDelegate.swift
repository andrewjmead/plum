import AppKit
import Combine
import Foundation
import PlumCore

@MainActor
public final class AppDelegate: NSObject, NSApplicationDelegate {
    private let preferences = AppPreferences()
    private let repository = NoteRepository()
    private let hotKeyManager = GlobalHotKeyManager()
    private let updates = UpdateController()

    private var windowController: PlumWindowController?
    private var menuBarController: MenuBarController?
    private var settingsWindowController: SettingsWindowController?
    private var cancellables: Set<AnyCancellable> = []

    public func applicationDidFinishLaunching(_ notification: Notification) {
        // Strictly menu-bar only — no Dock icon.
        NSApp.setActivationPolicy(.accessory)
        NSApp.appearance = preferences.appearanceMode.nsAppearance
        installMainMenu()

        let wc = PlumWindowController(
            repository: repository,
            preferences: preferences,
            updates: updates,
            onOpenSettings: { [weak self] in
                self?.openSettings()
            }
        )
        self.windowController = wc

        let mb = MenuBarController(preferences: preferences, updates: updates)
        mb.onToggleWindow = { [weak self] in
            self?.windowController?.toggleFrontAndBack()
        }
        mb.onToggleFloating = { [weak self] in
            self?.windowController?.toggleFloating()
        }
        mb.onOpenSettings = { [weak self] in
            self?.openSettings()
        }
        mb.onQuit = {
            NSApp.terminate(nil)
        }
        self.menuBarController = mb

        setupObservers()

        Task {
            await repository.load()
            wc.bringToFront()
        }
    }

    public func applicationWillTerminate(_ notification: Notification) {
        windowController?.commitUncommittedEdits()
        repository.flushPendingSavesSynchronously()
    }

    private func setupObservers() {
        hotKeyManager.onAction = { [weak self] action in
            guard let self else { return }
            switch action {
            case .toggleWindow:
                self.windowController?.toggleFrontAndBack()
            case .toggleFloating:
                self.windowController?.toggleFloating()
            case .rotateCornerClockwise:
                self.windowController?.rotateCorner(clockwise: true)
            case .rotateCornerCounterclockwise:
                self.windowController?.rotateCorner(clockwise: false)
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

        // The rotate shortcuts are held only while they can act: in Corner Mode with the note
        // window on top. The rest of the time their keys still reach other apps.
        let canRotateCorner = preferences.$cornerMode
            .combineLatest(windowController?.isOnTopPublisher ?? Just(false).eraseToAnyPublisher())
            .map { cornerMode, isOnTop in cornerMode && isOnTop }
            .removeDuplicates()

        preferences.$rotateCornerClockwiseHotkey
            .combineLatest(canRotateCorner)
            .sink { [weak self] combo, canRotate in
                self?.hotKeyManager.register(combo: canRotate ? combo : nil, for: .rotateCornerClockwise)
            }
            .store(in: &cancellables)

        preferences.$rotateCornerCounterclockwiseHotkey
            .combineLatest(canRotateCorner)
            .sink { [weak self] combo, canRotate in
                self?.hotKeyManager.register(combo: canRotate ? combo : nil, for: .rotateCornerCounterclockwise)
            }
            .store(in: &cancellables)

        preferences.$appearanceMode
            .removeDuplicates()
            .sink { [weak self] mode in
                NSApp.appearance = mode.nsAppearance
                self?.settingsWindowController?.window?.appearance = mode.nsAppearance
            }
            .store(in: &cancellables)

        preferences.$editorShortcuts
            .dropFirst()
            .removeDuplicates()
            .sink { [weak self] shortcuts in
                self?.installMainMenu(shortcuts: shortcuts)
            }
            .store(in: &cancellables)
    }

    private func openSettings() {
        if settingsWindowController == nil {
            settingsWindowController = SettingsWindowController(
                preferences: preferences,
                repository: repository,
                updates: updates,
                onRecordingShortcutChanged: { [weak self] isRecording in
                    self?.hotKeyManager.setSuspended(isRecording)
                }
            )
        }
        settingsWindowController?.window?.appearance = preferences.appearanceMode.nsAppearance
        settingsWindowController?.present()
    }

    /// Installs standard App / Edit / Format menus synced with the user's custom editor shortcuts.
    private func installMainMenu(shortcuts: [EditorShortcutAction: KeyCombo?]? = nil) {
        let activeShortcuts = shortcuts ?? preferences.editorShortcuts
        let mainMenu = NSMenu()

        let appMenuItem = NSMenuItem()
        let appMenu = NSMenu(title: "Plum")
        appMenu.addItem(withTitle: "Settings…", action: #selector(menuOpenSettings), keyEquivalent: ",")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Close Window", action: #selector(menuCloseWindow), keyEquivalent: "w")
        appMenu.addItem(withTitle: "Quit Plum", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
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
        editMenu.addItem(makeMenuItem(title: "Paste and Match Style", action: #selector(NSTextView.pasteAsPlainText(_:)), shortcut: .pastePlainText, map: activeShortcuts))
        editMenu.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editMenuItem.submenu = editMenu
        mainMenu.addItem(editMenuItem)

        let formatMenuItem = NSMenuItem()
        let formatMenu = NSMenu(title: "Format")
        formatMenu.addItem(makeMenuItem(title: "Bold", action: #selector(PlumTextView.toggleBoldAction(_:)), shortcut: .bold, map: activeShortcuts))
        formatMenu.addItem(makeMenuItem(title: "Italic", action: #selector(PlumTextView.toggleItalicAction(_:)), shortcut: .italic, map: activeShortcuts))
        formatMenu.addItem(makeMenuItem(title: "Underline", action: #selector(PlumTextView.toggleUnderlineAction(_:)), shortcut: .underline, map: activeShortcuts))
        formatMenu.addItem(makeMenuItem(title: "Strikethrough", action: #selector(PlumTextView.toggleStrikethroughAction(_:)), shortcut: .strikethrough, map: activeShortcuts))
        formatMenu.addItem(makeMenuItem(title: "Heading", action: #selector(PlumTextView.toggleHeadingAction(_:)), shortcut: .heading, map: activeShortcuts))
        formatMenu.addItem(makeMenuItem(title: "Inline Code", action: #selector(PlumTextView.toggleCodeAction(_:)), shortcut: .inlineCode, map: activeShortcuts))
        formatMenu.addItem(.separator())
        formatMenu.addItem(makeMenuItem(title: "Add / Edit Link…", action: #selector(PlumTextView.insertLinkAction(_:)), shortcut: .insertLink, map: activeShortcuts))
        formatMenuItem.submenu = formatMenu
        mainMenu.addItem(formatMenuItem)

        NSApp.mainMenu = mainMenu
    }

    private func makeMenuItem(
        title: String,
        action: Selector,
        shortcut: EditorShortcutAction,
        map: [EditorShortcutAction: KeyCombo?]
    ) -> NSMenuItem {
        // Nil for a shortcut the user removed: the item then has no keys.
        let combo: KeyCombo? = map[shortcut] ?? shortcut.defaultCombo
        let item = NSMenuItem(title: title, action: action, keyEquivalent: combo?.menuKeyEquivalent ?? "")
        if let combo {
            item.keyEquivalentModifierMask = combo.modifierFlags
        }
        return item
    }

    @objc private func menuOpenSettings() {
        openSettings()
    }

    /// ⌘W closes whichever window has focus: Settings closes, the note window hides.
    @objc private func menuCloseWindow() {
        if let keyWindow = NSApp.keyWindow, keyWindow !== windowController?.window {
            keyWindow.performClose(nil)
        } else {
            windowController?.sendToBack()
        }
    }
}
