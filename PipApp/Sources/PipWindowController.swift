import AppKit
import Combine
import Foundation
import PipCore

/// Standalone moveable & resizable panel with clean rounded corners, native shadow,
/// no dock icon, no traffic light buttons, and no footer.
public final class PipPanel: NSPanel {
    public override var canBecomeKey: Bool { true }
    public override var canBecomeMain: Bool { true }

    public init(contentRect: NSRect) {
        super.init(
            contentRect: contentRect,
            styleMask: [.titled, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )

        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        isMovableByWindowBackground = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        minSize = NSSize(width: 300, height: 240)
        collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]

        standardWindowButton(.closeButton)?.isHidden = true
        standardWindowButton(.miniaturizeButton)?.isHidden = true
        standardWindowButton(.zoomButton)?.isHidden = true
    }
}

/// Manages the standalone Pip window and its 7 pre-warmed `PipTextView` editors
/// so switching between notes happens instantaneously (<1ms) with preserved scroll, cursor, and undo history.
@MainActor
public final class PipWindowController: NSWindowController, NSWindowDelegate, PipTextViewCommandDelegate {
    private let repository: NoteRepository
    private let preferences: AppPreferences
    private let onOpenSettings: () -> Void

    private let rootContainer = NSView()
    private let headerView = PipHeaderView()
    private let editorDeckContainer = NSView()

    private var scrollViews: [NSScrollView] = []
    private var textViews: [PipTextView] = []

    private var cancellables: Set<AnyCancellable> = []
    private var appearanceObservation: NSKeyValueObservation?
    private weak var previousFrontmostApp: NSRunningApplication?

    public init(
        repository: NoteRepository,
        preferences: AppPreferences,
        onOpenSettings: @escaping () -> Void
    ) {
        self.repository = repository
        self.preferences = preferences
        self.onOpenSettings = onOpenSettings

        let initialRect = preferences.savedWindowFrame ?? Self.defaultCenteredFrame()
        let panel = PipPanel(contentRect: initialRect)
        super.init(window: panel)

        panel.delegate = self
        setupContentHierarchy(in: panel)
        bindObservers()
        applyWindowAppearance()
        applyFloatingLevel(preferences.isFloating)
        selectNote(at: preferences.selectedNoteIndex, focusEditor: false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private static func defaultCenteredFrame() -> NSRect {
        let size = NSSize(width: 440, height: 420)
        if let screen = NSScreen.main?.visibleFrame {
            let x = round(screen.midX - size.width / 2)
            let y = round(screen.midY - size.height / 2 + 40)
            return NSRect(origin: NSPoint(x: x, y: y), size: size)
        }
        return NSRect(origin: NSPoint(x: 300, y: 300), size: size)
    }

    private func setupContentHierarchy(in panel: PipPanel) {
        rootContainer.wantsLayer = true
        rootContainer.layer?.cornerRadius = 12
        rootContainer.layer?.masksToBounds = true
        rootContainer.translatesAutoresizingMaskIntoConstraints = false

        headerView.translatesAutoresizingMaskIntoConstraints = false
        headerView.onSelectSlot = { [weak self] idx in
            self?.selectNote(at: idx, focusEditor: true)
        }
        headerView.onToggleFloating = { [weak self] in
            self?.toggleFloating()
        }
        headerView.onOpenSettings = { [weak self] in
            self?.onOpenSettings()
        }

        editorDeckContainer.wantsLayer = true
        editorDeckContainer.translatesAutoresizingMaskIntoConstraints = false

        rootContainer.addSubview(headerView)
        rootContainer.addSubview(editorDeckContainer)

        panel.contentView = rootContainer

        NSLayoutConstraint.activate([
            headerView.topAnchor.constraint(equalTo: rootContainer.topAnchor),
            headerView.leadingAnchor.constraint(equalTo: rootContainer.leadingAnchor),
            headerView.trailingAnchor.constraint(equalTo: rootContainer.trailingAnchor),

            editorDeckContainer.topAnchor.constraint(equalTo: headerView.bottomAnchor),
            editorDeckContainer.leadingAnchor.constraint(equalTo: rootContainer.leadingAnchor),
            editorDeckContainer.trailingAnchor.constraint(equalTo: rootContainer.trailingAnchor),
            editorDeckContainer.bottomAnchor.constraint(equalTo: rootContainer.bottomAnchor)
        ])

        // Pre-warm all 7 note editors once at launch for zero-latency switching.
        let isDark = resolvedIsDarkMode()
        for idx in 0..<NotePalette.slotCount {
            let colors = NotePalette.palette(for: idx).colors(isDark: isDark)
            let textView = PipTextView(
                slotIndex: idx,
                colors: colors,
                fontChoice: preferences.fontChoice,
                fontSize: CGFloat(preferences.fontSize)
            )
            textView.smartBulletsEnabled = preferences.smartBullets
            textView.commandDelegate = self

            let scrollView = NSScrollView()
            scrollView.documentView = textView
            scrollView.hasVerticalScroller = true
            scrollView.hasHorizontalScroller = false
            scrollView.autohidesScrollers = true
            scrollView.borderType = .noBorder
            scrollView.drawsBackground = true
            scrollView.backgroundColor = colors.canvasBackground.nsColor
            scrollView.scrollerStyle = .overlay
            scrollView.translatesAutoresizingMaskIntoConstraints = false
            scrollView.isHidden = (idx != preferences.selectedNoteIndex)

            editorDeckContainer.addSubview(scrollView)
            NSLayoutConstraint.activate([
                scrollView.topAnchor.constraint(equalTo: editorDeckContainer.topAnchor),
                scrollView.leadingAnchor.constraint(equalTo: editorDeckContainer.leadingAnchor),
                scrollView.trailingAnchor.constraint(equalTo: editorDeckContainer.trailingAnchor),
                scrollView.bottomAnchor.constraint(equalTo: editorDeckContainer.bottomAnchor)
            ])

            scrollViews.append(scrollView)
            textViews.append(textView)
        }
    }

    private func bindObservers() {
        // External updates (initial load, iCloud sync, or JSON import)
        repository.externalNoteUpdateSubject
            .receive(on: DispatchQueue.main)
            .sink { [weak self] idx in
                guard let self, (0..<self.textViews.count).contains(idx) else { return }
                let doc = self.repository.note(at: idx).document
                self.textViews[idx].loadDocument(doc)
                self.refreshHeader()
            }
            .store(in: &cancellables)

        preferences.$isFloating
            .removeDuplicates()
            .sink { [weak self] floating in
                self?.applyFloatingLevel(floating)
                self?.refreshHeader()
            }
            .store(in: &cancellables)

        preferences.$appearanceMode
            .removeDuplicates()
            .sink { [weak self] _ in
                self?.applyWindowAppearance()
                self?.restyleAllEditors()
                self?.refreshHeader()
            }
            .store(in: &cancellables)

        Publishers.CombineLatest(preferences.$fontChoice, preferences.$fontSize)
            .sink { [weak self] _, _ in
                self?.restyleAllEditors()
            }
            .store(in: &cancellables)

        preferences.$smartBullets
            .removeDuplicates()
            .sink { [weak self] enabled in
                self?.textViews.forEach { $0.smartBulletsEnabled = enabled }
            }
            .store(in: &cancellables)

        preferences.$toggleFloatingHotkey
            .removeDuplicates()
            .sink { [weak self] _ in
                self?.refreshHeader()
            }
            .store(in: &cancellables)

        // Track macOS system Light/Dark switches dynamically.
        appearanceObservation = NSApp.observe(\.effectiveAppearance, options: [.new]) { [weak self] _, _ in
            DispatchQueue.main.async {
                guard let self else { return }
                self.restyleAllEditors()
                self.refreshHeader()
            }
        }
    }

    // MARK: - Window Show / Hide (Bring to Front / Send to Back)

    public var isWindowVisibleAndFrontmost: Bool {
        guard let window else { return false }
        return window.isVisible && NSApp.isActive && window.isKeyWindow
    }

    /// Single toggle action: brings Pip to front & focuses the active note if hidden or behind another app;
    /// sends Pip to the back (hiding it and returning focus to the prior app) if already frontmost.
    public func toggleFrontAndBack() {
        if isWindowVisibleAndFrontmost {
            sendToBack()
        } else {
            bringToFront()
        }
    }

    public func bringToFront() {
        guard let window else { return }
        if !NSApp.isActive {
            let currentFront = NSWorkspace.shared.frontmostApplication
            if currentFront?.bundleIdentifier != Bundle.main.bundleIdentifier {
                previousFrontmostApp = currentFront
            }
        }
        window.orderFrontRegardless()
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        focusActiveEditor()
    }

    public func sendToBack() {
        guard let window else { return }
        saveWindowFrame()
        window.orderOut(nil)
        if let prev = previousFrontmostApp, !prev.isTerminated {
            prev.activate(options: [])
        }
    }

    // MARK: - Floating Toggle

    public func toggleFloating() {
        preferences.isFloating.toggle()
        // If floating was turned on while hidden, surface the window immediately so the user sees it.
        if preferences.isFloating, let window, !window.isVisible {
            bringToFront()
        }
    }

    private func applyFloatingLevel(_ floating: Bool) {
        window?.level = floating ? .floating : .normal
    }

    // MARK: - Instant Note Switching

    public func selectNote(at index: Int, focusEditor: Bool = true) {
        let clamped = max(0, min(NotePalette.slotCount - 1, index))
        let previous = preferences.selectedNoteIndex
        preferences.selectedNoteIndex = clamped

        if previous != clamped, (0..<scrollViews.count).contains(previous) {
            scrollViews[previous].isHidden = true
        }
        for (idx, sv) in scrollViews.enumerated() {
            sv.isHidden = (idx != clamped)
        }

        let colors = NotePalette.palette(for: clamped).colors(isDark: resolvedIsDarkMode())
        rootContainer.layer?.backgroundColor = colors.canvasBackground.nsColor.cgColor
        refreshHeader()

        if focusEditor {
            focusActiveEditor()
        }
    }

    public func selectNextNote() {
        let next = (preferences.selectedNoteIndex + 1) % NotePalette.slotCount
        selectNote(at: next, focusEditor: true)
    }

    public func selectPreviousNote() {
        let prev = (preferences.selectedNoteIndex - 1 + NotePalette.slotCount) % NotePalette.slotCount
        selectNote(at: prev, focusEditor: true)
    }

    public func activeTextView() -> PipTextView? {
        let idx = preferences.selectedNoteIndex
        guard (0..<textViews.count).contains(idx) else { return nil }
        return textViews[idx]
    }

    private func focusActiveEditor() {
        guard let tv = activeTextView() else { return }
        window?.makeFirstResponder(tv)
    }

    // MARK: - Appearance & Theming

    private func resolvedIsDarkMode() -> Bool {
        switch preferences.appearanceMode {
        case .light:
            return false
        case .dark:
            return true
        case .system:
            let effective = window?.effectiveAppearance ?? NSApp.effectiveAppearance
            return effective.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        }
    }

    private func applyWindowAppearance() {
        window?.appearance = preferences.appearanceMode.nsAppearance
    }

    private func restyleAllEditors() {
        let isDark = resolvedIsDarkMode()
        let fontChoice = preferences.fontChoice
        let fontSize = CGFloat(preferences.fontSize)

        for idx in 0..<textViews.count {
            let colors = NotePalette.palette(for: idx).colors(isDark: isDark)
            textViews[idx].applyTheme(colors: colors, fontChoice: fontChoice, fontSize: fontSize, restyleStorage: true)
            scrollViews[idx].backgroundColor = colors.canvasBackground.nsColor
        }

        let activeColors = NotePalette.palette(for: preferences.selectedNoteIndex).colors(isDark: isDark)
        rootContainer.layer?.backgroundColor = activeColors.canvasBackground.nsColor.cgColor
    }

    private func refreshHeader() {
        let idx = preferences.selectedNoteIndex
        let colors = NotePalette.palette(for: idx).colors(isDark: resolvedIsDarkMode())
        headerView.update(
            activeIndex: idx,
            notes: repository.notes,
            colors: colors,
            isFloating: preferences.isFloating,
            floatingShortcutLabel: preferences.toggleFloatingHotkey.displayString
        )
    }

    // MARK: - NSWindowDelegate

    public func windowDidMove(_ notification: Notification) {
        saveWindowFrame()
    }

    public func windowDidResize(_ notification: Notification) {
        saveWindowFrame()
    }

    private func saveWindowFrame() {
        guard let frame = window?.frame else { return }
        preferences.savedWindowFrame = frame
    }

    // MARK: - PipTextViewCommandDelegate

    public func pipTextViewDidChangeContent(_ textView: PipTextView, slotIndex: Int) {
        let doc = textView.exportDocument()
        let wasEmpty = repository.note(at: slotIndex).isEmpty
        repository.updateNote(at: slotIndex, document: doc)
        let isNowEmpty = doc.isEmpty
        if wasEmpty != isNowEmpty || !isNowEmpty {
            refreshHeader()
        }
    }

    public func pipTextView(_ textView: PipTextView, didRequestSelectSlot index: Int) {
        selectNote(at: index, focusEditor: true)
    }

    public func pipTextViewDidRequestSelectNextSlot(_ textView: PipTextView) {
        selectNextNote()
    }

    public func pipTextViewDidRequestSelectPreviousSlot(_ textView: PipTextView) {
        selectPreviousNote()
    }

    public func pipTextViewDidRequestToggleFloating(_ textView: PipTextView) {
        toggleFloating()
    }

    public func pipTextViewDidRequestOpenSettings(_ textView: PipTextView) {
        onOpenSettings()
    }

    public func pipTextViewDidRequestHideWindow(_ textView: PipTextView) {
        sendToBack()
    }
}
