import AppKit
import Combine
import Foundation
import PlumCore

/// Top drag strip — the sole region used to move the standalone Plum window so dragging
/// near the bottom dock or editor text never accidentally moves the window. A double-click
/// on it hides the window.
final class WindowDragStripView: NSView {
    /// Moves the window itself while corner mode is on; otherwise the system does.
    weak var cornerMode: WindowCornerMode?
    var onDoubleClick: (() -> Void)?

    override var mouseDownCanMoveWindow: Bool { true }

    override func mouseDown(with event: NSEvent) {
        if event.clickCount == 2 {
            onDoubleClick?()
        } else if let cornerMode, cornerMode.isEnabled {
            cornerMode.trackDrag(from: event)
        } else {
            window?.performDrag(with: event)
        }
    }
}

/// The window's content view. The drag strips and the bottom bar lie over the editors, and a
/// text view shows its I-beam wherever its frame reaches, whatever covers it. This view sets
/// the pointer for those layers; `PlumTextView` leaves the pointer alone while one of them is
/// under it.
private final class PlumRootView: NSView {
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(
            rect: .zero,
            options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self
        ))
    }

    override func mouseEntered(with event: NSEvent) {
        updatePointer(for: event)
    }

    override func mouseMoved(with event: NSEvent) {
        updatePointer(for: event)
    }

    private func updatePointer(for event: NSEvent) {
        let point = superview?.convert(event.locationInWindow, from: nil) ?? event.locationInWindow
        var view = hitTest(point)
        while let candidate = view, candidate !== self {
            if candidate is WindowDragStripView {
                NSCursor.openHand.set()
                return
            }
            if candidate is PlumBottomBarHostingView {
                NSCursor.arrow.set()
                return
            }
            view = candidate.superview
        }
    }
}

/// Custom NSScrollView that forwards clicks in empty overscroll / short-note space below
/// the text directly to its `PlumTextView` so clicking anywhere in the window focuses typing.
private final class PlumScrollView: NSScrollView {
    /// False while this note fades out behind the incoming one, so a click during
    /// the crossfade cannot land in an editor that is about to be hidden.
    var acceptsMouse = true

    /// With responsive scrolling, the scroll view collects a gesture's events itself once it
    /// has the first one, and can hold on to the start of the next gesture too. The window
    /// has to see where every gesture starts to tell a sideways swipe from a scroll
    /// (`NoteSwipeRecognizer`), so each scroll event goes through the window instead.
    override class var isCompatibleWithResponsiveScrolling: Bool { false }

    override func hitTest(_ point: NSPoint) -> NSView? {
        acceptsMouse ? super.hitTest(point) : nil
    }

    override func mouseDown(with event: NSEvent) {
        super.mouseDown(with: event)
        if let tv = documentView as? PlumTextView {
            window?.makeFirstResponder(tv)
            let end = (tv.textStorage?.length) ?? 0
            tv.setSelectedRange(NSRange(location: end, length: 0))
        }
    }
}

/// The note's scroll bar: a slim knob with no track behind it. It keeps that width while the
/// note scrolls and under the pointer, where the system's bar grows wide and shows its track.
private final class PlumScroller: NSScroller {
    private static let knobWidth: CGFloat = 4
    /// The gap between the knob and the window's edge.
    private static let edgeGap: CGFloat = 5

    override class var isCompatibleWithOverlayScrollers: Bool { true }

    override func drawKnobSlot(in slotRect: NSRect, highlight flag: Bool) {}

    override func drawKnob() {
        let knob = rect(for: .knob)
        let bar = NSRect(
            x: bounds.maxX - Self.edgeGap - Self.knobWidth,
            y: knob.minY,
            width: Self.knobWidth,
            height: max(Self.knobWidth, knob.height)
        )
        let isDark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        (isDark ? NSColor.white : NSColor.black).withAlphaComponent(isDark ? 0.38 : 0.30).setFill()
        NSBezierPath(roundedRect: bar, xRadius: Self.knobWidth / 2, yRadius: Self.knobWidth / 2).fill()
    }
}

/// Soft vertical gradient overlay used at the top and bottom edges of the scrolling note
/// so content fades gently under the top drag margin and behind the floating Liquid Glass dock.
public final class PlumScrollFadeView: NSView {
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

    /// Recolors the fade. A `fadeDuration` above zero blends from the color on screen,
    /// in step with the crossfade between notes.
    public func applyColor(_ baseColor: NSColor, isDark: Bool, fadeDuration: CFTimeInterval = 0) {
        let solid = baseColor.withAlphaComponent(isDark ? 0.90 : 0.92).cgColor
        let mid = baseColor.withAlphaComponent(isDark ? 0.72 : 0.78).cgColor
        let clear = baseColor.withAlphaComponent(0.0).cgColor
        let displayedColors = gradientLayer.displayedValue(forKeyPath: "colors")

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

        if fadeDuration > 0 {
            gradientLayer.fade("colors", from: displayedColors, duration: fadeDuration)
        } else {
            gradientLayer.removeFade("colors")
        }
    }
}

private extension CALayer {
    private static func fadeKey(_ keyPath: String) -> String {
        "plum.fade.\(keyPath)"
    }

    /// The value on screen now: mid-animation while one runs, otherwise the model value.
    func displayedValue(forKeyPath keyPath: String) -> Any? {
        (presentation() ?? self).value(forKeyPath: keyPath)
    }

    /// Animates `keyPath` from `from` to the layer's current model value, replacing a fade
    /// already running on that key path. Pass `displayedValue(forKeyPath:)`, read before
    /// changing the model, to continue from where an interrupted fade had reached.
    func fade(_ keyPath: String, from: Any?, duration: CFTimeInterval) {
        let animation = CABasicAnimation(keyPath: keyPath)
        animation.fromValue = from
        animation.duration = duration
        animation.timingFunction = CAMediaTimingFunction(name: .easeOut)
        add(animation, forKey: Self.fadeKey(keyPath))
    }

    func removeFade(_ keyPath: String) {
        removeAnimation(forKey: Self.fadeKey(keyPath))
    }

    func isFading(_ keyPath: String) -> Bool {
        animation(forKey: Self.fadeKey(keyPath)) != nil
    }
}

/// Reads two-finger sideways trackpad swipes out of the window's scroll events.
///
/// A swipe arrives as a scroll gesture. Its first event already shows which way the fingers
/// set off, and that decides whose gesture it is: sideways, and every event of it is taken
/// here; otherwise the scroll view under the pointer gets it all, as it would without this.
/// The gesture has to be claimed at that first event, because a scroll view that receives it
/// collects the rest of the gesture itself.
private final class NoteSwipeRecognizer {
    enum Direction {
        case next
        case previous
    }

    var isEnabled = true
    var onSwipe: ((Direction) -> Void)?

    private var isTrackingSwipe = false
    /// How far the fingers have moved in the current swipe, in points.
    private var travel = CGSize.zero
    /// One swipe switches one note, however far it travels.
    private var hasSwitched = false
    private static let switchDistance: CGFloat = 50

    /// True when the event belongs to a sideways swipe and must not reach a scroll view.
    func takes(_ event: NSEvent) -> Bool {
        guard isEnabled else {
            isTrackingSwipe = false
            return false
        }

        if event.phase.contains(.began) {
            isTrackingSwipe = abs(event.scrollingDeltaX) > abs(event.scrollingDeltaY)
            travel = .zero
            hasSwitched = false
        } else if event.phase.contains(.mayBegin) || (event.phase.isEmpty && event.momentumPhase.isEmpty) {
            // Fingers resting before a new gesture, or a mouse wheel: the swipe is over.
            isTrackingSwipe = false
        }
        guard isTrackingSwipe else { return false }

        // The glide after the fingers lift belongs to the swipe but adds nothing to it.
        guard event.momentumPhase.isEmpty else { return true }

        // Scroll deltas follow the content. Without natural scrolling that is opposite to
        // the fingers, and a swipe is read by where the fingers go.
        let towardFingers: CGFloat = event.isDirectionInvertedFromDevice ? 1 : -1
        travel.width += event.scrollingDeltaX * towardFingers
        travel.height += event.scrollingDeltaY * towardFingers

        let isSideways = abs(travel.width) > 2 * abs(travel.height)
        if !hasSwitched, isSideways, abs(travel.width) >= Self.switchDistance {
            hasSwitched = true
            // Fingers moving left pull the next note in from the right, like turning a page.
            onSwipe?(travel.width < 0 ? .next : .previous)
        }
        return true
    }
}

/// Standalone moveable & resizable panel relying on macOS system window chrome
/// (native Tahoe/Sequoia corner radius, shadow, and resize handles) with no Dock icon.
/// Window dragging is strictly restricted to the top drag strip (`isMovableByWindowBackground = false`).
public final class PlumPanel: NSPanel {
    public override var canBecomeKey: Bool { true }
    public override var canBecomeMain: Bool { true }

    /// Sees every scroll event before the view under the pointer does. Returning true keeps
    /// the event from that view.
    var takesScrollEvent: ((NSEvent) -> Bool)?

    public override func sendEvent(_ event: NSEvent) {
        if event.type == .scrollWheel, takesScrollEvent?(event) == true {
            return
        }
        super.sendEvent(event)
    }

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
        minSize = NSSize(width: PlumBottomBarMetrics.minimumWindowWidth, height: 280)
        collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]

        standardWindowButton(.closeButton)?.isHidden = true
        standardWindowButton(.miniaturizeButton)?.isHidden = true
        standardWindowButton(.zoomButton)?.isHidden = true
    }
}

/// Manages the standalone Plum window with:
/// - Native macOS behind-window vibrancy + translucent active-note wash
/// - Top drag strip (28pt) as the sole window-move handle
/// - 7 pre-warmed `PlumTextView` editors for sub-millisecond note switching
/// - Optional top & bottom scroll fades + optional Virtual Space (scroll past end)
/// - Native macOS 26 Liquid Glass bottom dock + circular "..." menu aligned at 14pt from bottom & right edges
@MainActor
public final class PlumWindowController: NSWindowController, NSWindowDelegate, PlumTextViewCommandDelegate {
    private let repository: NoteRepository
    private let preferences: AppPreferences
    /// Nil for the preview snapshot, which must not start the updater.
    private let updates: UpdateController?
    private let onOpenSettings: () -> Void

    private let rootContainer = PlumRootView()
    private let visualEffectBackdrop = NSVisualEffectView()
    private let tintWashView = NSView()
    private let editorDeckContainer = NSView()
    private let topFadeView = PlumScrollFadeView(edge: .top)
    private let bottomFadeView = PlumScrollFadeView(edge: .bottom)
    /// The same two fades along the scroller's strip on the trailing edge, placed under the
    /// editors instead of over them. The background fades without a seam, and the scroll bar,
    /// drawn above these, keeps its full strength.
    private let topFadeUnderScroller = PlumScrollFadeView(edge: .top)
    private let bottomFadeUnderScroller = PlumScrollFadeView(edge: .bottom)
    private var fadeViews: [PlumScrollFadeView] {
        [topFadeView, bottomFadeView, topFadeUnderScroller, bottomFadeUnderScroller]
    }
    private let topDragStrip = WindowDragStripView()
    private let bottomDragStrip = WindowDragStripView()

    private let noteSwipe = NoteSwipeRecognizer()
    private let cornerMode: WindowCornerMode

    private let bottomBarModel = PlumBottomBarModel()
    private lazy var bottomBarHostingView = PlumBottomBarHostingView(
        rootView: PlumLiquidGlassBottomBar(model: bottomBarModel)
    )

    private var scrollViews: [PlumScrollView] = []
    private var textViews: [PlumTextView] = []

    /// Notes edited since the repository last received their text.
    private var slotsWithUncommittedEdits: Set<Int> = []
    private var commitTask: Task<Void, Never>?

    private var cancellables: Set<AnyCancellable> = []
    private weak var previousFrontmostApp: NSRunningApplication?
    private var lastAppResignedAt: Date = .distantPast

    public init(
        repository: NoteRepository,
        preferences: AppPreferences,
        updates: UpdateController?,
        onOpenSettings: @escaping () -> Void
    ) {
        self.repository = repository
        self.preferences = preferences
        self.updates = updates
        self.onOpenSettings = onOpenSettings

        // A frame saved before the minimum width grew can be narrower than the window allows.
        var initialRect = preferences.savedWindowFrame ?? Self.defaultCenteredFrame()
        initialRect.size.width = max(initialRect.width, PlumBottomBarMetrics.minimumWindowWidth)
        let panel = PlumPanel(contentRect: initialRect)
        cornerMode = WindowCornerMode(window: panel)
        super.init(window: panel)
        cornerMode.onThrownOff = { [weak self] in self?.sendToBack() }
        for strip in [topDragStrip, bottomDragStrip] {
            strip.cornerMode = cornerMode
            strip.onDoubleClick = { [weak self] in self?.sendToBack() }
        }

        panel.delegate = self
        setupContentHierarchy(in: panel)
        bindObservers()
        applyWindowAppearance(preferences.appearanceMode)
        applyFloatingLevel(preferences.isFloating)
        updateVirtualSpace(preferences.virtualSpace)
        updateFadeVisibility(preferences.showScrollFade)
        selectNote(at: preferences.selectedNoteIndex, focusEditor: false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// Width of the trailing strip the overlay scroller draws in.
    private static let scrollerStripWidth = NSScroller.scrollerWidth(for: .regular, scrollerStyle: .overlay)

    private static func defaultCenteredFrame() -> NSRect {
        let size = NSSize(width: 468, height: 442)
        if let screen = NSScreen.main?.visibleFrame {
            let x = round(screen.midX - size.width / 2)
            let y = round(screen.midY - size.height / 2 + 40)
            return NSRect(origin: NSPoint(x: x, y: y), size: size)
        }
        return NSRect(origin: NSPoint(x: 300, y: 300), size: size)
    }

    private func setupContentHierarchy(in panel: PlumPanel) {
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

        fadeViews.forEach { $0.translatesAutoresizingMaskIntoConstraints = false }
        topDragStrip.translatesAutoresizingMaskIntoConstraints = false
        bottomDragStrip.translatesAutoresizingMaskIntoConstraints = false

        bottomBarModel.onSelectSlot = { [weak self] idx in
            self?.selectNote(at: idx, focusEditor: true)
        }
        bottomBarModel.onPresentMoreMenu = { [weak self] in
            self?.presentMoreMenu()
        }
        // A swipe wraps around at either end, as the next and previous shortcuts do.
        noteSwipe.onSwipe = { [weak self] direction in
            switch direction {
            case .next: self?.selectNextNote()
            case .previous: self?.selectPreviousNote()
            }
        }
        panel.takesScrollEvent = { [noteSwipe] event in
            noteSwipe.takes(event)
        }

        bottomBarHostingView.translatesAutoresizingMaskIntoConstraints = false
        bottomBarHostingView.wantsLayer = true
        bottomBarHostingView.layer?.backgroundColor = NSColor.clear.cgColor

        rootContainer.addSubview(visualEffectBackdrop)
        rootContainer.addSubview(tintWashView)
        rootContainer.addSubview(topFadeUnderScroller)
        rootContainer.addSubview(bottomFadeUnderScroller)
        rootContainer.addSubview(editorDeckContainer)
        rootContainer.addSubview(topFadeView)
        rootContainer.addSubview(bottomFadeView)
        rootContainer.addSubview(topDragStrip)
        rootContainer.addSubview(bottomDragStrip)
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

            // Over the editors, both fades stop short of the scroller's strip on the trailing
            // edge; their `UnderScroller` twins continue them along that strip beneath the editors.
            topFadeView.topAnchor.constraint(equalTo: rootContainer.topAnchor),
            topFadeView.leadingAnchor.constraint(equalTo: rootContainer.leadingAnchor),
            topFadeView.trailingAnchor.constraint(equalTo: rootContainer.trailingAnchor, constant: -Self.scrollerStripWidth),
            topFadeView.heightAnchor.constraint(equalToConstant: 28),

            topFadeUnderScroller.topAnchor.constraint(equalTo: topFadeView.topAnchor),
            topFadeUnderScroller.bottomAnchor.constraint(equalTo: topFadeView.bottomAnchor),
            topFadeUnderScroller.leadingAnchor.constraint(equalTo: topFadeView.trailingAnchor),
            topFadeUnderScroller.trailingAnchor.constraint(equalTo: rootContainer.trailingAnchor),

            bottomFadeUnderScroller.topAnchor.constraint(equalTo: bottomFadeView.topAnchor),
            bottomFadeUnderScroller.bottomAnchor.constraint(equalTo: bottomFadeView.bottomAnchor),
            bottomFadeUnderScroller.leadingAnchor.constraint(equalTo: bottomFadeView.trailingAnchor),
            bottomFadeUnderScroller.trailingAnchor.constraint(equalTo: rootContainer.trailingAnchor),

            // Top 28pt drag handle
            topDragStrip.topAnchor.constraint(equalTo: rootContainer.topAnchor),
            topDragStrip.leadingAnchor.constraint(equalTo: rootContainer.leadingAnchor),
            topDragStrip.trailingAnchor.constraint(equalTo: rootContainer.trailingAnchor),
            topDragStrip.heightAnchor.constraint(equalToConstant: 28),

            bottomFadeView.leadingAnchor.constraint(equalTo: rootContainer.leadingAnchor),
            bottomFadeView.trailingAnchor.constraint(equalTo: rootContainer.trailingAnchor, constant: -Self.scrollerStripWidth),
            bottomFadeView.bottomAnchor.constraint(equalTo: rootContainer.bottomAnchor),
            bottomFadeView.heightAnchor.constraint(equalToConstant: 104),

            // Bottom drag area underneath the floating dock & "..." button (empty margins drag the window,
            // while hits on the dock or "..." button are handled first by bottomBarHostingView).
            bottomDragStrip.leadingAnchor.constraint(equalTo: rootContainer.leadingAnchor),
            bottomDragStrip.trailingAnchor.constraint(equalTo: rootContainer.trailingAnchor),
            bottomDragStrip.bottomAnchor.constraint(equalTo: rootContainer.bottomAnchor),
            bottomDragStrip.heightAnchor.constraint(equalToConstant: 62),

            bottomBarHostingView.leadingAnchor.constraint(equalTo: rootContainer.leadingAnchor),
            bottomBarHostingView.trailingAnchor.constraint(equalTo: rootContainer.trailingAnchor),
            bottomBarHostingView.bottomAnchor.constraint(equalTo: rootContainer.bottomAnchor),
            bottomBarHostingView.heightAnchor.constraint(equalToConstant: 68)
        ])

        // Pre-warm all 7 note editors once at launch for zero-latency switching.
        let isDark = preferences.appearanceMode.resolvedIsDark
        let initialHeight = max(240, panel.frame.height)
        for idx in 0..<NotePalette.slotCount {
            let colors = NotePalette.palette(for: idx).colors(isDark: isDark)
            let textView = PlumTextView(
                slotIndex: idx,
                colors: colors,
                typography: preferences.typography
            )
            textView.frame = NSRect(x: 0, y: 0, width: panel.frame.width, height: initialHeight)
            textView.minimumViewportHeight = initialHeight
            textView.smartListsEnabled = preferences.smartLists
            textView.escapeHidesWindow = preferences.escapeHidesWindow
            textView.checksSpelling = preferences.checkSpelling
            textView.checksGrammar = preferences.checkGrammar
            textView.commandDelegate = self
            textView.shortcutResolver = { [weak self] event in
                self?.preferences.matchingEditorAction(for: event)
            }
            textView.loadDocument(repository.note(at: idx).document)

            let scrollView = PlumScrollView()
            scrollView.documentView = textView
            scrollView.hasVerticalScroller = true
            scrollView.verticalScroller = PlumScroller()
            scrollView.hasHorizontalScroller = false
            scrollView.autohidesScrollers = true
            scrollView.borderType = .noBorder
            scrollView.drawsBackground = false
            scrollView.backgroundColor = .clear
            scrollView.contentView.drawsBackground = false
            scrollView.automaticallyAdjustsContentInsets = false
            scrollView.contentInsets = NSEdgeInsets(top: 0, left: 0, bottom: 0, right: 0)
            // The clip view keeps insets of its own. Left automatic, macOS 26 gives it 6pt at
            // the top and bottom, which lets a note that fits the window scroll by 12pt and
            // come to rest anywhere in that range.
            scrollView.contentView.automaticallyAdjustsContentInsets = false
            scrollView.contentView.contentInsets = NSEdgeInsets(top: 0, left: 0, bottom: 0, right: 0)
            scrollView.scrollerInsets = NSEdgeInsets(top: 10, left: 0, bottom: 10, right: 0)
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
            }
            .store(in: &cancellables)

        preferences.$interfaceSize
            .sink { [weak self] size in
                self?.bottomBarModel.interfaceSize = size
            }
            .store(in: &cancellables)

        preferences.$swipeBetweenNotes
            .sink { [weak self] enabled in
                self?.noteSwipe.isEnabled = enabled
            }
            .store(in: &cancellables)

        preferences.$cornerMode
            .sink { [weak self] enabled in
                self?.cornerMode.isEnabled = enabled
            }
            .store(in: &cancellables)

        // A corner is measured from the usable screen area, which moves with the Dock, the
        // menu bar, and the display arrangement.
        NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)
            .sink { [weak self] _ in
                self?.cornerMode.settle(animated: true)
            }
            .store(in: &cancellables)

        // The notes are on screen while any part of the window can be seen: it is not hidden or
        // covered, and the display is awake. While they are, iCloud is asked for changes; as
        // they go, what was typed is uploaded.
        if let window {
            NotificationCenter.default.publisher(for: NSWindow.didChangeOcclusionStateNotification, object: window)
                .map { [weak window] _ in window?.occlusionState.contains(.visible) ?? false }
                .removeDuplicates()
                .sink { [weak self] isOnScreen in
                    guard let self else { return }
                    if isOnScreen {
                        self.repository.notesDidAppear()
                    } else {
                        self.commitUncommittedEdits()
                        Task { await self.repository.notesDidDisappear() }
                    }
                }
                .store(in: &cancellables)
        }

        preferences.$appearanceMode
            .removeDuplicates()
            .sink { [weak self] mode in
                self?.applyWindowAppearance(mode)
                self?.restyleAllEditors(appearanceModeOverride: mode)
                self?.refreshChrome(appearanceModeOverride: mode)
            }
            .store(in: &cancellables)

        preferences.typographyPublisher
            .sink { [weak self] typography in
                self?.restyleAllEditors(typographyOverride: typography)
            }
            .store(in: &cancellables)

        preferences.$smartLists
            .removeDuplicates()
            .sink { [weak self] enabled in
                self?.textViews.forEach { $0.smartListsEnabled = enabled }
            }
            .store(in: &cancellables)

        preferences.$checkSpelling
            .removeDuplicates()
            .sink { [weak self] enabled in
                self?.textViews.forEach { $0.checksSpelling = enabled }
            }
            .store(in: &cancellables)

        preferences.$checkGrammar
            .removeDuplicates()
            .sink { [weak self] enabled in
                self?.textViews.forEach { $0.checksGrammar = enabled }
            }
            .store(in: &cancellables)

        preferences.$escapeHidesWindow
            .removeDuplicates()
            .sink { [weak self] enabled in
                self?.textViews.forEach { $0.escapeHidesWindow = enabled }
            }
            .store(in: &cancellables)

        preferences.$showScrollFade
            .removeDuplicates()
            .sink { [weak self] showFade in
                self?.updateFadeVisibility(showFade)
            }
            .store(in: &cancellables)

        preferences.$virtualSpace
            .removeDuplicates()
            .sink { [weak self] mode in
                self?.updateVirtualSpace(mode)
            }
            .store(in: &cancellables)

        // Track live macOS System Appearance toggles (Control Center / Auto Light-Dark)
        DistributedNotificationCenter.default()
            .publisher(for: Notification.Name("AppleInterfaceThemeChangedNotification"))
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self, self.preferences.appearanceMode == .system else { return }
                self.applyWindowAppearance(.system)
                self.restyleAllEditors(appearanceModeOverride: .system)
                self.refreshChrome(appearanceModeOverride: .system)
            }
            .store(in: &cancellables)

        NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)
            .sink { [weak self] _ in
                self?.lastAppResignedAt = Date()
            }
            .store(in: &cancellables)
    }

    // MARK: - Scroll Fade & Virtual Space

    private func updateFadeVisibility(_ visible: Bool) {
        fadeViews.forEach { $0.isHidden = !visible }
        updateVirtualSpace(preferences.virtualSpace, fadeVisibleOverride: visible)
    }

    private func updateVirtualSpace(_ mode: VirtualSpace, fadeVisibleOverride: Bool? = nil) {
        let fadeOn = fadeVisibleOverride ?? preferences.showScrollFade
        let viewportHeight = max(240, window?.contentView?.bounds.height ?? window?.frame.height ?? 442)
        let normalBottomClearance: CGFloat = fadeOn ? 112 : 72
        let extraBottom: CGFloat
        switch mode {
        case .none: extraBottom = normalBottomClearance
        case .half: extraBottom = max(normalBottomClearance, viewportHeight / 2)
        case .full: extraBottom = max(normalBottomClearance, viewportHeight - 56)
        }
        let safeTop: CGFloat = fadeOn ? 34 : 16
        let safeBottom: CGFloat = normalBottomClearance

        for (idx, textView) in textViews.enumerated() {
            textView.safeTopInset = safeTop
            textView.safeBottomInset = safeBottom
            textView.minimumViewportHeight = viewportHeight
            textView.extraBottomPadding = extraBottom
            textView.updateDocumentHeight()

            // A smaller setting can leave a note scrolled past its new end; pull it back.
            if idx < scrollViews.count {
                let scrollView = scrollViews[idx]
                let maxY = max(0, textView.frame.height - scrollView.bounds.height)
                let currentOrigin = scrollView.contentView.bounds.origin
                if currentOrigin.y > maxY {
                    scrollView.contentView.scroll(to: NSPoint(x: currentOrigin.x, y: maxY))
                    scrollView.reflectScrolledClipView(scrollView.contentView)
                }
            }
        }
    }

    // MARK: - Window Show / Hide (Bring to Front / Send to Back)

    /// Whether the note window is on top of other apps' windows: showing, and either Plum is
    /// the active app or Float Mode holds the window above them.
    public var isOnTopPublisher: AnyPublisher<Bool, Never> {
        guard let window else { return Just(false).eraseToAnyPublisher() }
        let center = NotificationCenter.default
        let appIsActive = center.publisher(for: NSApplication.didBecomeActiveNotification).map { _ in true }
            .merge(with: center.publisher(for: NSApplication.didResignActiveNotification).map { _ in false })
            .prepend(NSApp.isActive)
        return window.publisher(for: \.isVisible)
            .combineLatest(appIsActive, preferences.$isFloating)
            .map { isVisible, isActive, isFloating in isVisible && (isActive || isFloating) }
            .removeDuplicates()
            .eraseToAnyPublisher()
    }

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
        updates?.checkQuietlyIfDue()
    }

    public func sendToBack() {
        guard let window else { return }
        commitUncommittedEdits()
        lastAppResignedAt = .distantPast
        saveWindowFrame()
        window.orderOut(nil)
        if let prev = previousFrontmostApp, !prev.isTerminated {
            prev.activate(options: [])
        }
    }

    // MARK: - Bottom-Right Native "..." Menu

    /// Laid out in the same four groups as the menu bar icon's menu (`MenuBarController`):
    /// the update when there is one, what this menu is for, the window's switches, then
    /// Settings and the way out.
    private func presentMoreMenu() {
        let menu = NSMenu(title: "Plum Actions")
        // Copy and Clear have nothing to act on in an empty note, so each item's state is set here.
        menu.autoenablesItems = false

        // Shown only once a check has found a newer version than this one.
        if let updates, let version = updates.availableVersion {
            let updateItem = NSMenuItem(
                title: "Install Update…",
                action: #selector(menuActionInstallUpdate),
                keyEquivalent: ""
            )
            updateItem.target = self
            updateItem.isEnabled = updates.canCheckForUpdates
            updateItem.image = NSImage(systemSymbolName: "arrow.down.circle", accessibilityDescription: "Install Update")
            updateItem.toolTip = "Version \(version) is available. You have version \(updates.installedVersion)."
            menu.addItem(updateItem)
            menu.addItem(.separator())
        }

        let noteHasText = activeTextView()?.isBlank == false
        menu.addItem(noteMenuItem(for: .firstEmptyNote, symbol: "plus", action: #selector(menuActionFirstEmptyNote)))
        let clearItem = noteMenuItem(for: .clearNote, symbol: "eraser", action: #selector(menuActionClearNote))
        clearItem.isEnabled = noteHasText
        menu.addItem(clearItem)
        let copyItem = noteMenuItem(for: .copyNote, symbol: "doc.on.doc", action: #selector(menuActionCopyNote))
        copyItem.isEnabled = noteHasText
        menu.addItem(copyItem)

        menu.addItem(.separator())

        let floatCombo = preferences.toggleFloatingHotkey
        let floatItem = NSMenuItem(
            title: "Float Mode",
            action: #selector(menuActionToggleFloating),
            keyEquivalent: floatCombo?.menuKeyEquivalent ?? ""
        )
        if let floatCombo {
            floatItem.keyEquivalentModifierMask = floatCombo.modifierFlags
        }
        floatItem.target = self
        floatItem.state = preferences.isFloating ? .on : .off
        floatItem.image = NSImage(
            systemSymbolName: preferences.floatModeSymbolName,
            accessibilityDescription: "Float Mode"
        )
        menu.addItem(floatItem)

        let cornerItem = NSMenuItem(
            title: "Corner Mode",
            action: #selector(menuActionToggleCornerMode),
            keyEquivalent: ""
        )
        cornerItem.target = self
        cornerItem.state = preferences.cornerMode ? .on : .off
        cornerItem.image = NSImage(
            systemSymbolName: "rectangle.inset.bottomright.filled",
            accessibilityDescription: "Corner Mode"
        )
        menu.addItem(cornerItem)

        menu.addItem(.separator())

        let settingsItem = NSMenuItem(
            title: "Settings…",
            action: #selector(menuActionOpenSettings),
            keyEquivalent: ","
        )
        settingsItem.keyEquivalentModifierMask = [.command]
        settingsItem.target = self
        settingsItem.image = NSImage(systemSymbolName: "gearshape", accessibilityDescription: "Settings")
        menu.addItem(settingsItem)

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

        let buttonDiameter = PlumBottomBarMetrics(size: preferences.interfaceSize).dockHeight
        let edgeInset = PlumBottomBarMetrics.edgeInset
        let gapAboveButton: CGFloat = 8

        let buttonRightX = rootContainer.bounds.width - edgeInset
        let buttonTopY = edgeInset + buttonDiameter

        let anchorPoint = NSPoint(
            x: max(edgeInset, buttonRightX - menuWidth),
            y: min(rootContainer.bounds.height - edgeInset, buttonTopY + gapAboveButton + menuHeight)
        )
        menu.popUp(positioning: nil, at: anchorPoint, in: rootContainer)
    }

    /// A "..." menu item for a note action, titled and keyed as the action is in Settings.
    private func noteMenuItem(for shortcut: EditorShortcutAction, symbol: String, action: Selector) -> NSMenuItem {
        let combo = preferences.combo(for: shortcut)
        let item = NSMenuItem(
            title: shortcut.displayName,
            action: action,
            keyEquivalent: combo?.menuKeyEquivalent ?? ""
        )
        if let combo {
            item.keyEquivalentModifierMask = combo.modifierFlags
        }
        item.target = self
        item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: shortcut.displayName)
        return item
    }

    @objc private func menuActionInstallUpdate() {
        updates?.checkForUpdates()
    }

    @objc private func menuActionFirstEmptyNote() {
        selectFirstEmptyNote()
    }

    @objc private func menuActionCopyNote() {
        activeTextView()?.copyNote()
    }

    @objc private func menuActionClearNote() {
        // The editor has to hold the keyboard for the clear to be on its undo stack.
        focusActiveEditor()
        activeTextView()?.clearNote()
    }

    @objc private func menuActionToggleFloating() {
        toggleFloating()
    }

    @objc private func menuActionToggleCornerMode() {
        preferences.cornerMode.toggle()
    }

    @objc private func menuActionOpenSettings() {
        onOpenSettings()
    }

    @objc private func menuActionCloseWindow() {
        sendToBack()
    }

    /// Moves the window to the next corner of its screen. Does nothing outside Corner Mode
    /// or while the window is hidden.
    public func rotateCorner(clockwise: Bool) {
        cornerMode.rotate(clockwise: clockwise)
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
        commitUncommittedEdits()
        let clamped = max(0, min(NotePalette.slotCount - 1, index))
        let previous = preferences.selectedNoteIndex
        preferences.selectedNoteIndex = clamped

        // A switch that arrives while the last one is still fading is instant, and ends that
        // fade. Scrubbing quickly across the dock would otherwise stack several half-faded
        // notes on top of each other and restart their fades at every dot.
        let now = CACurrentMediaTime()
        let lastFadeIsRunning = now - lastNoteSwitchTime < Self.crossfadeDuration
        if previous != clamped {
            lastNoteSwitchTime = now
        }

        let shouldCrossfade = preferences.crossfadeNotes
            && previous != clamped
            && window?.isVisible == true
            && !lastFadeIsRunning
        let fadeDuration = shouldCrossfade ? Self.crossfadeDuration : 0
        showEditor(at: clamped, fadeDuration: fadeDuration)
        refreshChrome(fadeDuration: fadeDuration)

        if focusEditor {
            focusActiveEditor()
        }
    }

    private static let crossfadeDuration: CFTimeInterval = 0.15
    private var lastNoteSwitchTime: CFTimeInterval = 0

    /// Shows one note's editor and hides the others, fading between them when `fadeDuration`
    /// is above zero. A fade interrupted by the next switch continues from where it had reached.
    private func showEditor(at index: Int, fadeDuration: CFTimeInterval) {
        guard fadeDuration > 0 else {
            for (idx, scrollView) in scrollViews.enumerated() {
                scrollView.layer?.removeFade("opacity")
                scrollView.alphaValue = 1
                scrollView.acceptsMouse = true
                scrollView.isHidden = (idx != index)
            }
            return
        }

        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self] in
            self?.hideFadedOutEditors()
        }
        for (idx, scrollView) in scrollViews.enumerated() {
            let isIncoming = (idx == index)
            scrollView.acceptsMouse = isIncoming
            if scrollView.isHidden && !isIncoming { continue }

            let displayedOpacity: Any? = scrollView.isHidden
                ? Float(0)
                : scrollView.layer?.displayedValue(forKeyPath: "opacity")
            scrollView.isHidden = false
            scrollView.alphaValue = isIncoming ? 1 : 0
            scrollView.layer?.fade("opacity", from: displayedOpacity, duration: fadeDuration)
        }
        CATransaction.commit()
    }

    /// Hides every editor that has finished fading out. An editor that a newer switch
    /// is still fading is left for that switch's completion.
    private func hideFadedOutEditors() {
        let active = preferences.selectedNoteIndex
        for (idx, scrollView) in scrollViews.enumerated() where idx != active && !scrollView.isHidden {
            if scrollView.layer?.isFading("opacity") == true { continue }
            scrollView.isHidden = true
            scrollView.alphaValue = 1
            scrollView.acceptsMouse = true
        }
    }

    /// Jumps to the first note with no content, or shakes the window when all seven are used.
    public func selectFirstEmptyNote() {
        commitUncommittedEdits()
        guard let firstEmpty = repository.notes.first(where: \.isEmpty) else {
            shakeWindow()
            return
        }
        selectNote(at: firstEmpty.index, focusEditor: true)
    }

    private func shakeWindow() {
        guard let window, window.isVisible else { return }
        let frame = window.frame
        let offset: CGFloat = 9

        let path = CGMutablePath()
        path.move(to: frame.origin)
        for _ in 0..<3 {
            path.addLine(to: CGPoint(x: frame.minX - offset, y: frame.minY))
            path.addLine(to: CGPoint(x: frame.minX + offset, y: frame.minY))
        }
        path.addLine(to: frame.origin)

        let shake = CAKeyframeAnimation()
        shake.path = path
        shake.duration = 0.32
        window.animations = ["frameOrigin": shake]
        window.animator().setFrameOrigin(frame.origin)
    }

    public func selectNextNote() {
        let next = (preferences.selectedNoteIndex + 1) % NotePalette.slotCount
        selectNote(at: next, focusEditor: true)
    }

    public func selectPreviousNote() {
        let prev = (preferences.selectedNoteIndex - 1 + NotePalette.slotCount) % NotePalette.slotCount
        selectNote(at: prev, focusEditor: true)
    }

    public func activeTextView() -> PlumTextView? {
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

    private func applyWindowAppearance(_ mode: AppearanceMode) {
        let targetAppearance = mode.nsAppearance
        NSApp.appearance = targetAppearance
        window?.appearance = targetAppearance
        visualEffectBackdrop.appearance = targetAppearance
        rootContainer.appearance = targetAppearance
    }

    private func restyleAllEditors(
        appearanceModeOverride: AppearanceMode? = nil,
        typographyOverride: EditorTypography? = nil
    ) {
        let mode = appearanceModeOverride ?? preferences.appearanceMode
        let isDark = mode.resolvedIsDark
        let typography = typographyOverride ?? preferences.typography

        for idx in 0..<textViews.count {
            let colors = NotePalette.palette(for: idx).colors(isDark: isDark)
            textViews[idx].applyTheme(
                colors: colors,
                typography: typography,
                restyleStorage: true
            )
        }
    }

    /// `fadeDuration` above zero blends the window tint from the color on screen,
    /// in step with the crossfade between notes.
    private func refreshChrome(
        appearanceModeOverride: AppearanceMode? = nil,
        fadeDuration: CFTimeInterval = 0
    ) {
        let idx = preferences.selectedNoteIndex
        let mode = appearanceModeOverride ?? preferences.appearanceMode
        let isDark = mode.resolvedIsDark
        let colors = NotePalette.palette(for: idx).colors(isDark: isDark)

        let washAlpha: CGFloat = isDark ? 0.84 : 0.78
        let displayedWash = tintWashView.layer?.displayedValue(forKeyPath: "backgroundColor")
        tintWashView.layer?.backgroundColor = colors.canvasBackground.nsColor.withAlphaComponent(washAlpha).cgColor
        if fadeDuration > 0 {
            tintWashView.layer?.fade("backgroundColor", from: displayedWash, duration: fadeDuration)
        } else {
            tintWashView.layer?.removeFade("backgroundColor")
        }
        fadeViews.forEach {
            $0.applyColor(colors.canvasBackground.nsColor, isDark: isDark, fadeDuration: fadeDuration)
        }

        bottomBarModel.activeIndex = idx
        bottomBarModel.notes = repository.notes
        bottomBarModel.colors = colors
        bottomBarModel.isDark = isDark
        bottomBarModel.appearanceMode = mode
    }

    // MARK: - NSWindowDelegate

    public func windowDidMove(_ notification: Notification) {
        saveWindowFrame()
    }

    public func windowDidResize(_ notification: Notification) {
        saveWindowFrame()
        updateVirtualSpace(preferences.virtualSpace)
    }

    public func windowDidEndLiveResize(_ notification: Notification) {
        // In corner mode a resize can pull the window off its corner or past the margin.
        cornerMode.settle(animated: true)
    }

    public func windowDidResignKey(_ notification: Notification) {
        // Whatever takes the keyboard next, such as Settings and its export, reads the
        // repository, so it must hold what was typed up to this moment.
        commitUncommittedEdits()
    }

    private func saveWindowFrame() {
        guard let frame = window?.frame else { return }
        preferences.savedWindowFrame = frame
    }

    // MARK: - PlumTextViewCommandDelegate

    public func plumTextViewDidChangeContent(_ textView: PlumTextView, slotIndex: Int) {
        slotsWithUncommittedEdits.insert(slotIndex)

        // The dock shows whether each note is empty, so a change in that goes through at once.
        // The note's text, which saving, syncing and the dock's tooltip need, waits for a pause
        // in typing: exporting it costs time in proportion to the note's length.
        if textView.isBlank != repository.note(at: slotIndex).isEmpty {
            commitUncommittedEdits()
        } else {
            scheduleCommit()
        }
    }

    // MARK: - Passing Edits to the Repository

    private static let commitDelayNanoseconds: UInt64 = 200_000_000

    private func scheduleCommit() {
        commitTask?.cancel()
        commitTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: Self.commitDelayNanoseconds)
            guard !Task.isCancelled else { return }
            self?.commitUncommittedEdits()
        }
    }

    /// Hands every edited note's current text to the repository now. Call this before reading
    /// notes from the repository or letting it save, so neither sees text from before the
    /// last few keystrokes.
    public func commitUncommittedEdits() {
        commitTask?.cancel()
        commitTask = nil
        guard !slotsWithUncommittedEdits.isEmpty else { return }

        for slot in slotsWithUncommittedEdits where textViews.indices.contains(slot) {
            repository.updateNote(at: slot, document: textViews[slot].exportDocument())
        }
        slotsWithUncommittedEdits.removeAll()
        refreshChrome()
    }

    public func plumTextView(_ textView: PlumTextView, didRequestSelectSlot index: Int) {
        selectNote(at: index, focusEditor: true)
    }

    public func plumTextViewDidRequestSelectNextSlot(_ textView: PlumTextView) {
        selectNextNote()
    }

    public func plumTextViewDidRequestSelectPreviousSlot(_ textView: PlumTextView) {
        selectPreviousNote()
    }

    public func plumTextViewDidRequestSelectFirstEmptySlot(_ textView: PlumTextView) {
        selectFirstEmptyNote()
    }

    public func plumTextViewDidRequestToggleFloating(_ textView: PlumTextView) {
        toggleFloating()
    }

    public func plumTextViewDidRequestOpenSettings(_ textView: PlumTextView) {
        onOpenSettings()
    }

    public func plumTextViewDidRequestHideWindow(_ textView: PlumTextView) {
        sendToBack()
    }
}
