import AppKit
import Combine
import Foundation
import PipCore

/// Top drag strip — the sole region used to move the standalone Pip window so dragging
/// near the bottom dock or editor text never accidentally moves the window.
private final class WindowDragStripView: NSView {
    override var mouseDownCanMoveWindow: Bool { true }

    override func mouseDown(with event: NSEvent) {
        window?.performDrag(with: event)
    }
}

/// Soft vertical gradient overlay used at the top and bottom edges of the scrolling note
/// so content fades gently under the top drag margin and behind the floating Liquid Glass dock.
public final class PipScrollFadeView: NSView {
    public enum Edge {
        case top
        case bottom
    }

    private let edge: Edge
    private let gradientLayer = CAGradientLayer()

    public init(edge: Edge) {
        self.edge = edge
        super.init(frame: .zero)
        wantsLayer = true
        layer?.addSublayer(gradientLayer)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    public override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }

    public override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        gradientLayer.frame = bounds
        CATransaction.commit()
    }

    public func applyColor(_ baseColor: NSColor, isDark: Bool) {
        let solid = baseColor.withAlphaComponent(isDark ? 0.90 : 0.92).cgColor
        let mid = baseColor.withAlphaComponent(isDark ? 0.72 : 0.78).cgColor
        let clear = baseColor.withAlphaComponent(0.0).cgColor

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        switch edge {
        case .top:
            gradientLayer.colors = [clear, solid]
            gradientLayer.locations = [0.0, 0.72]
            gradientLayer.startPoint = CGPoint(x: 0.5, y: 0.0)
            gradientLayer.endPoint = CGPoint(x: 0.5, y: 1.0)
        case .bottom:
            gradientLayer.colors = [solid, mid, clear]
            gradientLayer.locations = [0.0, 0.38, 1.0]
            gradientLayer.startPoint = CGPoint(x: 0.5, y: 0.0)
            gradientLayer.endPoint = CGPoint(x: 0.5, y: 1.0)
        }
        CATransaction.commit()
    }
}

/// Standalone moveable & resizable panel relying on macOS system window chrome
/// (native Tahoe/Sequoia corner radius, shadow, and resize handles) with no Dock icon.
/// Window dragging is strictly restricted to the top drag strip (`isMovableByWindowBackground = false`).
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
        minSize = NSSize(width: 340, height: 280)
        collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]

        standardWindowButton(.closeButton)?.isHidden = true
        standardWindowButton(.miniaturizeButton)?.isHidden = true
        standardWindowButton(.zoomButton)?.isHidden = true
    }
}

/// Manages the standalone Pip window with:
/// - Native macOS behind-window vibrancy + translucent active-note wash (letting macOS own window corner radii)
/// - Top drag strip (28pt) as the sole window-move handle
/// - 7 pre-warmed `PipTextView` editors for sub-millisecond note switching
/// - Soft top & bottom scroll fades
/// - Native macOS 26 Liquid Glass bottom dock (with interactive draggable selection lens) + circular "..." menu
@MainActor
public final class PipWindowController: NSWindowController, NSWindowDelegate, PipTextViewCommandDelegate {
    private let repository: NoteRepository
    private let preferences: AppPreferences
    private let onOpenSettings: () -> Void

    private let rootContainer = NSView()
    private let visualEffectBackdrop = NSVisualEffectView()
    private let tintWashView = NSView()
    private let editorDeckContainer = NSView()
    private let topFadeView = PipScrollFadeView(edge: .top)
    private let bottomFadeView = PipScrollFadeView(edge: .bottom)
    private let topDragStrip = WindowDragStripView()

    private let bottomBarModel = PipBottomBarModel()
    private lazy var bottomBarHostingView = PipBottomBarHostingView(
        rootView: PipLiquidGlassBottomBar(model: bottomBarModel)
    )

    private var scrollViews: [NSScrollView] = []
    private var textViews: [PipTextView] = []

    private var cancellables: Set<AnyCancellable> = []
    private var appearanceObservation: NSKeyValueObservation?
    private weak var previousFrontmostApp: NSRunningApplication?
    private var lastAppResignedAt: Date = .distantPast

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
        let size = NSSize(width: 468, height: 442)
        if let screen = NSScreen.main?.visibleFrame {
            let x = round(screen.midX - size.width / 2)
            let y = round(screen.midY - size.height / 2 + 40)
            return NSRect(origin: NSPoint(x: x, y: y), size: size)
        }
        return NSRect(origin: NSPoint(x: 300, y: 300), size: size)
    }

    private func setupContentHierarchy(in panel: PipPanel) {
        rootContainer.wantsLayer = true
        rootContainer.translatesAutoresizingMaskIntoConstraints = false

        visualEffectBackdrop.material = .hudWindow
        visualEffectBackdrop.blendingMode = .behindWindow
        visualEffectBackdrop.state = .active
        visualEffectBackdrop.translatesAutoresizingMaskIntoConstraints = false

        tintWashView.wantsLayer = true
        tintWashView.translatesAutoresizingMaskIntoConstraints = false

        editorDeckContainer.wantsLayer = true
        editorDeckContainer.translatesAutoresizingMaskIntoConstraints = false

        topFadeView.translatesAutoresizingMaskIntoConstraints = false
        bottomFadeView.translatesAutoresizingMaskIntoConstraints = false
        topDragStrip.translatesAutoresizingMaskIntoConstraints = false

        bottomBarModel.onSelectSlot = { [weak self] idx in
            self?.selectNote(at: idx, focusEditor: true)
        }
        bottomBarModel.onPresentMoreMenu = { [weak self] in
            self?.presentMoreMenu()
        }

        bottomBarHostingView.translatesAutoresizingMaskIntoConstraints = false
        bottomBarHostingView.wantsLayer = true
        bottomBarHostingView.layer?.backgroundColor = NSColor.clear.cgColor

        rootContainer.addSubview(visualEffectBackdrop)
        rootContainer.addSubview(tintWashView)
        rootContainer.addSubview(editorDeckContainer)
        rootContainer.addSubview(topFadeView)
        rootContainer.addSubview(bottomFadeView)
        rootContainer.addSubview(topDragStrip)
        rootContainer.addSubview(bottomBarHostingView)

        panel.contentView = rootContainer

        NSLayoutConstraint.activate([
            visualEffectBackdrop.topAnchor.constraint(equalTo: rootContainer.topAnchor),
            visualEffectBackdrop.leadingAnchor.constraint(equalTo: rootContainer.leadingAnchor),
            visualEffectBackdrop.trailingAnchor.constraint(equalTo: rootContainer.trailingAnchor),
            visualEffectBackdrop.bottomAnchor.constraint(equalTo: rootContainer.bottomAnchor),

            tintWashView.topAnchor.constraint(equalTo: rootContainer.topAnchor),
            tintWashView.leadingAnchor.constraint(equalTo: rootContainer.leadingAnchor),
            tintWashView.trailingAnchor.constraint(equalTo: rootContainer.trailingAnchor),
            tintWashView.bottomAnchor.constraint(equalTo: rootContainer.bottomAnchor),

            editorDeckContainer.topAnchor.constraint(equalTo: rootContainer.topAnchor),
            editorDeckContainer.leadingAnchor.constraint(equalTo: rootContainer.leadingAnchor),
            editorDeckContainer.trailingAnchor.constraint(equalTo: rootContainer.trailingAnchor),
            editorDeckContainer.bottomAnchor.constraint(equalTo: rootContainer.bottomAnchor),

            topFadeView.topAnchor.constraint(equalTo: rootContainer.topAnchor),
            topFadeView.leadingAnchor.constraint(equalTo: rootContainer.leadingAnchor),
            topFadeView.trailingAnchor.constraint(equalTo: rootContainer.trailingAnchor),
            topFadeView.heightAnchor.constraint(equalToConstant: 28),

            // Top 28pt drag handle — the only region that moves the window.
            topDragStrip.topAnchor.constraint(equalTo: rootContainer.topAnchor),
            topDragStrip.leadingAnchor.constraint(equalTo: rootContainer.leadingAnchor),
            topDragStrip.trailingAnchor.constraint(equalTo: rootContainer.trailingAnchor),
            topDragStrip.heightAnchor.constraint(equalToConstant: 28),

            bottomFadeView.leadingAnchor.constraint(equalTo: rootContainer.leadingAnchor),
            bottomFadeView.trailingAnchor.constraint(equalTo: rootContainer.trailingAnchor),
            bottomFadeView.bottomAnchor.constraint(equalTo: rootContainer.bottomAnchor),
            bottomFadeView.heightAnchor.constraint(equalToConstant: 104),

            bottomBarHostingView.leadingAnchor.constraint(equalTo: rootContainer.leadingAnchor),
            bottomBarHostingView.trailingAnchor.constraint(equalTo: rootContainer.trailingAnchor),
            bottomBarHostingView.bottomAnchor.constraint(equalTo: rootContainer.bottomAnchor),
            bottomBarHostingView.heightAnchor.constraint(equalToConstant: 72)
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
            textView.frame = NSRect(x: 0, y: 0, width: panel.frame.width, height: panel.frame.height)
            textView.smartBulletsEnabled = preferences.smartBullets
            textView.commandDelegate = self
            textView.loadDocument(repository.note(at: idx).document)

            let scrollView = NSScrollView()
            scrollView.documentView = textView
            scrollView.hasVerticalScroller = true
            scrollView.hasHorizontalScroller = false
            scrollView.autohidesScrollers = true
            scrollView.borderType = .noBorder
            scrollView.drawsBackground = false
            scrollView.backgroundColor = .clear
            scrollView.contentView.drawsBackground = false
            scrollView.automaticallyAdjustsContentInsets = false
            scrollView.contentInsets = NSEdgeInsets(top: 0, left: 0, bottom: 72, right: 0)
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
        repository.externalNoteUpdateSubject
            .sink { [weak self] idx in
                guard let self, (0..<self.textViews.count).contains(idx) else { return }
                let doc = self.repository.note(at: idx).document
                self.textViews[idx].loadDocument(doc)
                self.refreshChrome()
            }
            .store(in: &cancellables)

        preferences.$isFloating
            .removeDuplicates()
            .sink { [weak self] floating in
                self?.applyFloatingLevel(floating)
                self?.refreshChrome()
            }
            .store(in: &cancellables)

        preferences.$appearanceMode
            .removeDuplicates()
            .sink { [weak self] _ in
                self?.applyWindowAppearance()
                self?.restyleAllEditors()
                self?.refreshChrome()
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
                self?.refreshChrome()
            }
            .store(in: &cancellables)

        appearanceObservation = NSApp.observe(\.effectiveAppearance, options: [.new]) { [weak self] _, _ in
            DispatchQueue.main.async {
                guard let self else { return }
                self.restyleAllEditors()
                self.refreshChrome()
            }
        }

        NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)
            .sink { [weak self] _ in
                self?.lastAppResignedAt = Date()
            }
            .store(in: &cancellables)
    }

    // MARK: - Window Show / Hide (Bring to Front / Send to Back)

    public var isWindowVisibleAndFrontmost: Bool {
        guard let window else { return false }
        let recentlyActive = Date().timeIntervalSince(lastAppResignedAt) < 0.25
        return window.isVisible && (NSApp.isActive || recentlyActive)
    }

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
        lastAppResignedAt = .distantPast
        saveWindowFrame()
        window.orderOut(nil)
        if let prev = previousFrontmostApp, !prev.isTerminated {
            prev.activate(options: [])
        }
    }

    // MARK: - Bottom-Right Native "..." Menu

    private func presentMoreMenu() {
        let menu = NSMenu(title: "Pip Actions")

        let floatCombo = preferences.toggleFloatingHotkey
        let floatItem = NSMenuItem(
            title: "Float on Top",
            action: #selector(menuActionToggleFloating),
            keyEquivalent: floatCombo.menuKeyEquivalent
        )
        floatItem.keyEquivalentModifierMask = floatCombo.modifierFlags
        floatItem.target = self
        floatItem.state = preferences.isFloating ? .on : .off
        floatItem.image = NSImage(
            systemSymbolName: preferences.isFloating ? "pin.fill" : "pin",
            accessibilityDescription: "Float on Top"
        )
        menu.addItem(floatItem)

        let settingsItem = NSMenuItem(
            title: "Settings…",
            action: #selector(menuActionOpenSettings),
            keyEquivalent: ","
        )
        settingsItem.keyEquivalentModifierMask = [.command]
        settingsItem.target = self
        settingsItem.image = NSImage(systemSymbolName: "gearshape", accessibilityDescription: "Settings")
        menu.addItem(settingsItem)

        menu.addItem(.separator())

        let closeItem = NSMenuItem(
            title: "Close",
            action: #selector(menuActionCloseWindow),
            keyEquivalent: "w"
        )
        closeItem.keyEquivalentModifierMask = [.command]
        closeItem.target = self
        closeItem.image = NSImage(systemSymbolName: "xmark", accessibilityDescription: "Close")
        menu.addItem(closeItem)

        // Measure the menu so its bottom-right aligns flush with the top-right of the "..." button
        // (+ 8pt vertical gap), keeping the button 100% visible and the menu inside the window.
        menu.update()
        let measured = menu.size
        let menuWidth = measured.width > 0 ? measured.width : 196
        let menuHeight = measured.height > 0 ? measured.height : 108

        let buttonDiameter: CGFloat = 40
        let edgeInset: CGFloat = 14
        let gapAboveButton: CGFloat = 8

        let buttonRightX = rootContainer.bounds.width - edgeInset
        let buttonTopY = edgeInset + buttonDiameter

        // NSMenu.popUp(positioning: nil, at:in:) places the menu's TOP-LEFT corner at `anchorPoint`
        // in a non-flipped view, so adding menuHeight lifts the menu's bottom edge to `buttonTopY + gapAboveButton`.
        let anchorPoint = NSPoint(
            x: max(edgeInset, buttonRightX - menuWidth),
            y: min(rootContainer.bounds.height - edgeInset, buttonTopY + gapAboveButton + menuHeight)
        )
        menu.popUp(positioning: nil, at: anchorPoint, in: rootContainer)
    }

    @objc private func menuActionToggleFloating() {
        toggleFloating()
    }

    @objc private func menuActionOpenSettings() {
        onOpenSettings()
    }

    @objc private func menuActionCloseWindow() {
        sendToBack()
    }

    // MARK: - Floating Toggle

    public func toggleFloating() {
        preferences.isFloating.toggle()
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

        refreshChrome()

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

    public var snapshotContentView: NSView {
        rootContainer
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
        }
    }

    private func refreshChrome() {
        let idx = preferences.selectedNoteIndex
        let isDark = resolvedIsDarkMode()
        let colors = NotePalette.palette(for: idx).colors(isDark: isDark)

        let washAlpha: CGFloat = isDark ? 0.84 : 0.78
        tintWashView.layer?.backgroundColor = colors.canvasBackground.nsColor.withAlphaComponent(washAlpha).cgColor
        topFadeView.applyColor(colors.canvasBackground.nsColor, isDark: isDark)
        bottomFadeView.applyColor(colors.canvasBackground.nsColor, isDark: isDark)

        bottomBarModel.activeIndex = idx
        bottomBarModel.notes = repository.notes
        bottomBarModel.colors = colors
        bottomBarModel.isDark = isDark
        bottomBarModel.isFloating = preferences.isFloating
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
            refreshChrome()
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
