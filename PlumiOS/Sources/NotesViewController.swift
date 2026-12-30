import Combine
import PlumCore
import SwiftUI
import UIKit

/// The app's one screen: the active note filling it, the seven-dot dock and the "..." button
/// floating at the bottom, and a soft fade where text scrolls under the status bar and the dock.
/// All seven editors stay loaded, so switching notes is instant and each keeps its own caret,
/// scroll position, and undo history, as on the Mac.
final class NotesViewController: UIViewController, NoteTextViewDelegate, UIGestureRecognizerDelegate {
    private let repository: NoteRepository
    private let preferences: PhonePreferences

    private let editorDeck = UIView()
    private var editors: [NoteTextView] = []
    private let formatBar = FormatBar()
    private var formatBarHeightConstraint: NSLayoutConstraint!
    private let topFade = EdgeFadeView(edge: .top)
    private let bottomFade = EdgeFadeView(edge: .bottom)

    private let barModel = PlumBottomBarModel()
    private let barContainer = BottomBarContainerView()
    private var barBottomConstraint: NSLayoutConstraint!
    private var bottomFadeHeightConstraint: NSLayoutConstraint!
    private var swipes: [UISwipeGestureRecognizer] = []

    /// True while a note has the keyboard, on screen or a hardware one.
    private var isEditingNote = false
    /// Notes edited since they were last handed to the repository.
    private var unsavedSlots: Set<Int> = []
    private var saveTimer: Timer?
    private var cancellables: Set<AnyCancellable> = []

    private static let barMetrics = PlumBottomBarMetrics(size: .normal)
    private static let switchDuration: TimeInterval = 0.16

    private var activeIndex: Int { preferences.selectedNoteIndex }
    private var isDark: Bool { traitCollection.userInterfaceStyle == .dark }

    init(repository: NoteRepository, preferences: PhonePreferences) {
        self.repository = repository
        self.preferences = preferences
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Setup

    override func viewDidLoad() {
        super.viewDidLoad()
        overrideUserInterfaceStyle = preferences.appearanceMode.interfaceStyle
        setUpFormatBar()
        setUpEditors()
        setUpFades()
        setUpBottomBar()
        setUpSwipes()
        applyPreferences()
        bindObservers()
        Task { await repository.load() }
    }

    /// The format bar sits on the keyboard, or on the bottom safe area when the keys are a
    /// hardware keyboard's. It has no height until a note is being edited.
    private func setUpFormatBar() {
        formatBar.onAction = { [weak self] action in
            guard let self else { return }
            switch action {
            case .style(let flag): self.activeEditor.toggleStyleFlag(flag)
            case .toggleList(let kind): self.activeEditor.toggleList(kind)
            case .pickList(let kind):
                // The button makes this kind from now on.
                self.preferences.listKind = kind
                self.activeEditor.setList(kind)
            case .link: self.activeEditor.promptForLink(presenter: self)
            case .undo: self.activeEditor.undoManager?.undo()
            case .redo: self.activeEditor.undoManager?.redo()
            case .hideKeyboard: self.activeEditor.resignFirstResponder()
            }
        }
        formatBar.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(formatBar)
        formatBarHeightConstraint = formatBar.heightAnchor.constraint(equalToConstant: 0)
        NSLayoutConstraint.activate([
            formatBar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            formatBar.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            formatBar.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor),
            formatBarHeightConstraint
        ])
    }

    private func setUpEditors() {
        editorDeck.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(editorDeck)
        NSLayoutConstraint.activate([
            editorDeck.topAnchor.constraint(equalTo: view.topAnchor),
            editorDeck.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            editorDeck.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            // The notes end where the format bar and the keyboard begin, or at the bottom
            // safe area without them.
            editorDeck.bottomAnchor.constraint(equalTo: formatBar.topAnchor)
        ])

        let typography = preferences.typography
        for index in 0..<NotePalette.slotCount {
            let editor = NoteTextView(
                slotIndex: index,
                colors: NotePalette.palette(for: index).colors(isDark: isDark),
                typography: typography
            )
            editor.noteDelegate = self
            editor.loadDocument(repository.note(at: index).document)
            editor.translatesAutoresizingMaskIntoConstraints = false
            editor.isHidden = index != activeIndex
            editor.alpha = index == activeIndex ? 1 : 0

            editorDeck.addSubview(editor)
            NSLayoutConstraint.activate([
                editor.topAnchor.constraint(equalTo: editorDeck.topAnchor),
                editor.leadingAnchor.constraint(equalTo: editorDeck.leadingAnchor),
                editor.trailingAnchor.constraint(equalTo: editorDeck.trailingAnchor),
                editor.bottomAnchor.constraint(equalTo: editorDeck.bottomAnchor)
            ])
            editors.append(editor)
        }
    }

    private func setUpFades() {
        for fade in [topFade, bottomFade] {
            fade.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(fade)
        }
        bottomFadeHeightConstraint = bottomFade.heightAnchor.constraint(equalToConstant: 80)
        NSLayoutConstraint.activate([
            topFade.topAnchor.constraint(equalTo: view.topAnchor),
            topFade.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            topFade.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            topFade.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 14),

            bottomFade.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            bottomFade.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            bottomFade.bottomAnchor.constraint(equalTo: editorDeck.bottomAnchor),
            bottomFadeHeightConstraint
        ])
    }

    private func setUpBottomBar() {
        barModel.onSelectSlot = { [weak self] index in
            self?.selectNote(at: index)
        }
        barModel.moreMenuItems = { [weak self] in
            AnyView(MoreMenuItems(noteHasText: self?.activeEditor.isBlank == false) { action in
                self?.perform(action)
            })
        }

        let host = UIHostingController(rootView: PlumLiquidGlassBottomBar(model: barModel))
        // The bar is placed by the constraints below, and must not shift for the home indicator.
        host.safeAreaRegions = []
        host.view.backgroundColor = .clear
        host.view.translatesAutoresizingMaskIntoConstraints = false
        addChild(host)
        barContainer.addSubview(host.view)
        host.didMove(toParent: self)

        barContainer.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(barContainer)
        barBottomConstraint = barContainer.bottomAnchor.constraint(equalTo: formatBar.topAnchor)
        NSLayoutConstraint.activate([
            host.view.topAnchor.constraint(equalTo: barContainer.topAnchor),
            host.view.leadingAnchor.constraint(equalTo: barContainer.leadingAnchor),
            host.view.trailingAnchor.constraint(equalTo: barContainer.trailingAnchor),
            host.view.bottomAnchor.constraint(equalTo: barContainer.bottomAnchor),

            barContainer.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor),
            barContainer.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor),
            barContainer.heightAnchor.constraint(equalToConstant: Self.barMetrics.dockHeight + PlumBottomBarMetrics.edgeInset + 16),
            barBottomConstraint
        ])
    }

    private func setUpSwipes() {
        for direction in [UISwipeGestureRecognizer.Direction.left, .right] {
            let swipe = UISwipeGestureRecognizer(target: self, action: #selector(didSwipe(_:)))
            swipe.direction = direction
            swipe.delegate = self
            editorDeck.addGestureRecognizer(swipe)
            swipes.append(swipe)
        }
    }

    private func bindObservers() {
        repository.$notes
            .sink { [weak self] notes in self?.barModel.notes = notes }
            .store(in: &cancellables)

        // Notes that arrive from outside the editors: loaded from disk, imported, or synced.
        repository.externalNoteUpdateSubject
            .sink { [weak self] index in self?.reloadEditor(at: index) }
            .store(in: &cancellables)

        // What there is to undo or redo changes as a step is recorded, undone or redone, and
        // when a note that arrives from outside clears its editor's steps.
        let center = NotificationCenter.default
        center.publisher(for: .NSUndoManagerDidCloseUndoGroup)
            .merge(with: center.publisher(for: .NSUndoManagerDidUndoChange), center.publisher(for: .NSUndoManagerDidRedoChange))
            .map { _ in () }
            .merge(with: repository.externalNoteUpdateSubject.map { _ in () })
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.showFormatBarState() }
            .store(in: &cancellables)

        // A setting publishes just before it changes, so read them all on the next turn.
        preferences.objectWillChange
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.applyPreferences() }
            .store(in: &cancellables)

        NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)
            .sink { [weak self] _ in
                guard let self else { return }
                self.saveUnsavedNotes()
                self.repository.flushPendingSavesSynchronously()
                self.uploadBeforeSleeping()
            }
            .store(in: &cancellables)

        // A push for a change made on another device may not have reached a phone that was
        // asleep, so iCloud is asked what is new on coming back to the app, and again every
        // few seconds while it is open.
        NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)
            .sink { [weak self] _ in self?.repository.notesDidAppear() }
            .store(in: &cancellables)
        if UIApplication.shared.applicationState == .active {
            repository.notesDidAppear()
        }

        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (self: Self, _: UITraitCollection) in
            self.applyTheme(animated: false)
        }
    }

    // MARK: - Settings and Theme

    private func applyPreferences() {
        let style = preferences.appearanceMode.interfaceStyle
        overrideUserInterfaceStyle = style
        view.window?.overrideUserInterfaceStyle = style
        barModel.appearanceMode = preferences.appearanceMode

        for editor in editors {
            editor.smartListsEnabled = preferences.smartLists
            editor.spellCheckingType = preferences.checkSpelling ? .default : .no
        }
        swipes.forEach { $0.isEnabled = preferences.swipeBetweenNotes }
        formatBar.listKind = preferences.listKind
        applyTheme(animated: false)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        view.window?.overrideUserInterfaceStyle = preferences.appearanceMode.interfaceStyle
    }

    /// Gives every editor its note's colors and the current typography, and the screen the
    /// active note's.
    private func applyTheme(animated: Bool) {
        let typography = preferences.typography
        for (index, editor) in editors.enumerated() {
            let colors = NotePalette.palette(for: index).colors(isDark: isDark)
            if editor.themeColors != colors || editor.typography != typography {
                editor.applyTheme(colors: colors, typography: typography)
            }
        }
        applyActiveNoteColors(animated: animated)
    }

    private func applyActiveNoteColors(animated: Bool) {
        let colors = NotePalette.palette(for: activeIndex).colors(isDark: isDark)
        let canvas = colors.canvasBackground.platformColor
        let duration = animated ? Self.switchDuration : 0

        UIView.animate(withDuration: duration) {
            self.view.backgroundColor = canvas
        }
        topFade.show(canvas, duration: duration)
        bottomFade.show(canvas, duration: duration)

        barModel.colors = colors
        barModel.isDark = isDark
        barModel.activeIndex = activeIndex
        formatBar.tintColor = colors.accentText.platformColor
        showFormatBarState()
    }

    /// Lights the format bar's buttons for where the caret is in the note that is showing,
    /// and dims Undo and Redo when that note has nothing for them to do.
    private func showFormatBarState() {
        formatBar.show(activeEditor.typingStyles, list: activeEditor.selectedListKind)
        let undoManager = activeEditor.undoManager
        formatBar.showUndo(canUndo: undoManager?.canUndo ?? false, canRedo: undoManager?.canRedo ?? false)
    }

    // MARK: - Switching Notes

    private var activeEditor: NoteTextView { editors[activeIndex] }

    private func selectNote(at index: Int) {
        let target = max(0, min(NotePalette.slotCount - 1, index))
        guard target != activeIndex else { return }
        saveUnsavedNotes()

        let keyboardWasUp = activeEditor.isFirstResponder
        preferences.selectedNoteIndex = target
        let next = editors[target]
        next.isHidden = false
        if keyboardWasUp {
            next.becomeFirstResponder()
        }

        // A quick crossfade. A switch that lands before the last one finished starts from
        // wherever that one had reached.
        UIView.animate(withDuration: Self.switchDuration, delay: 0, options: [.beginFromCurrentState, .allowUserInteraction]) {
            for (slot, editor) in self.editors.enumerated() {
                editor.alpha = slot == target ? 1 : 0
            }
        } completion: { _ in
            for (slot, editor) in self.editors.enumerated() where slot != self.activeIndex {
                editor.isHidden = true
            }
        }
        applyActiveNoteColors(animated: true)
        UISelectionFeedbackGenerator().selectionChanged()
    }

    /// A swipe moves to the next or previous note and wraps around at either end.
    @objc private func didSwipe(_ swipe: UISwipeGestureRecognizer) {
        let step = swipe.direction == .left ? 1 : -1
        selectNote(at: (activeIndex + step + NotePalette.slotCount) % NotePalette.slotCount)
    }

    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
    ) -> Bool {
        true
    }

    // MARK: - The "..." Menu

    private func perform(_ action: MoreMenuItems.Action) {
        switch action {
        case .firstEmptyNote:
            saveUnsavedNotes()
            if let empty = repository.notes.first(where: \.isEmpty) {
                selectNote(at: empty.index)
            } else {
                shake()
            }
        case .clearNote:
            activeEditor.clearNote()
        case .copyNote:
            activeEditor.copyNote()
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        case .settings:
            saveUnsavedNotes()
            let settings = UIHostingController(rootView: PhoneSettingsView(preferences: preferences, repository: repository))
            present(settings, animated: true)
        }
    }

    /// All seven notes are in use: the note shakes its head, as the Mac window does.
    private func shake() {
        let shake = CAKeyframeAnimation(keyPath: "transform.translation.x")
        shake.values = [0, -9, 9, -6, 6, -3, 3, 0]
        shake.duration = 0.32
        editorDeck.layer.add(shake, forKey: "shake")
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
    }

    // MARK: - Saving

    func noteTextViewDidChangeContent(_ textView: NoteTextView) {
        unsavedSlots.insert(textView.slotIndex)
        // Saved once typing pauses, so a keystroke does not export the whole note.
        saveTimer?.invalidate()
        saveTimer = Timer.scheduledTimer(withTimeInterval: 0.4, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.saveUnsavedNotes() }
        }
    }

    func noteTextViewDidChangeTypingStyles(_ textView: NoteTextView) {
        if textView === activeEditor {
            showFormatBarState()
        }
    }

    func noteTextViewDidChangeEditing(_ textView: NoteTextView) {
        // On the next turn: when the keyboard passes from one note to another, the first has
        // let go of it before the second has it.
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            let isEditingNote = self.editors.contains { $0.isFirstResponder }
            guard isEditingNote != self.isEditingNote else { return }
            self.isEditingNote = isEditingNote
            self.positionBottomBar()
            UIView.animate(withDuration: 0.25) {
                self.view.layoutIfNeeded()
            }
        }
    }

    /// Uploads what was typed as the app leaves the screen. iOS puts the app to sleep within
    /// seconds of that, so the upload asks for the time to finish; left for later, it would
    /// wait until the app is next opened.
    private func uploadBeforeSleeping() {
        let application = UIApplication.shared
        var background = UIBackgroundTaskIdentifier.invalid
        let finish = {
            guard background != .invalid else { return }
            application.endBackgroundTask(background)
            background = .invalid
        }
        background = application.beginBackgroundTask(withName: "Upload notes", expirationHandler: finish)
        Task {
            await repository.notesDidDisappear()
            finish()
        }
    }

    private func saveUnsavedNotes() {
        saveTimer?.invalidate()
        saveTimer = nil
        for index in unsavedSlots {
            repository.updateNote(at: index, document: editors[index].exportDocument())
        }
        unsavedSlots.removeAll()
    }

    private func reloadEditor(at index: Int) {
        guard editors.indices.contains(index), !unsavedSlots.contains(index) else { return }
        let document = repository.note(at: index).document
        if editors[index].exportDocument() != document {
            editors[index].loadDocument(document)
        }
    }

    // MARK: - Keyboard and Layout

    override func viewSafeAreaInsetsDidChange() {
        super.viewSafeAreaInsetsDidChange()
        positionBottomBar()
    }

    /// While a note is being edited the format bar shows, and the dock floats a little above
    /// it. Otherwise the dock rests low on the screen, part of the way into the home
    /// indicator's margin, as a tab bar does.
    private func positionBottomBar() {
        let drop: CGFloat
        if isEditingNote {
            drop = 6
        } else {
            drop = view.safeAreaInsets.bottom > 0 ? 24 : 0
        }
        barBottomConstraint.constant = drop
        formatBarHeightConstraint.constant = isEditingNote ? FormatBar.height : 0
        formatBar.alpha = isEditingNote ? 1 : 0

        // How far the dock's top is above the bottom of the notes, plus a gap: the last line of
        // a note comes to rest there, and the caret is never left under the dock.
        let clearance = Self.barMetrics.dockHeight + PlumBottomBarMetrics.edgeInset - drop + 12
        for editor in editors {
            editor.contentInset.bottom = clearance
            editor.verticalScrollIndicatorInsets.bottom = clearance
        }
        bottomFadeHeightConstraint.constant = clearance + 22
    }
}

extension AppearanceMode {
    var interfaceStyle: UIUserInterfaceStyle {
        switch self {
        case .system: return .unspecified
        case .light: return .light
        case .dark: return .dark
        }
    }
}

/// The items of the "..." menu, in the Mac menu's order and with its symbols. The Mac's window
/// switches (Float Mode, Corner Mode, Close) have no meaning on a phone.
private struct MoreMenuItems: View {
    enum Action {
        case firstEmptyNote, clearNote, copyNote, settings
    }

    let noteHasText: Bool
    let perform: (Action) -> Void

    var body: some View {
        Section {
            Button { perform(.firstEmptyNote) } label: { Label("First Empty Note", systemImage: "plus") }
            Button { perform(.clearNote) } label: { Label("Clear Current Note", systemImage: "eraser") }
                .disabled(!noteHasText)
            Button { perform(.copyNote) } label: { Label("Copy Current Note", systemImage: "doc.on.doc") }
                .disabled(!noteHasText)
        }
        Section {
            Button { perform(.settings) } label: { Label("Settings…", systemImage: "gearshape") }
        }
    }
}

/// Holds the SwiftUI bar and lets touches outside the dock and the "..." button through to
/// the note underneath.
private final class BottomBarContainerView: UIView {
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        let metrics = PlumBottomBarMetrics(size: .normal)
        let inset = PlumBottomBarMetrics.edgeInset
        let top = bounds.height - inset - metrics.dockHeight - 4
        let dock = CGRect(
            x: (bounds.width - metrics.dockWidth) / 2 + metrics.dockOffset(inWindowOfWidth: bounds.width) - 4,
            y: top,
            width: metrics.dockWidth + 8,
            height: metrics.dockHeight + 8
        )
        let more = CGRect(
            x: bounds.width - inset - metrics.dockHeight - 4,
            y: top,
            width: metrics.dockHeight + 8,
            height: metrics.dockHeight + 8
        )
        guard dock.contains(point) || more.contains(point) else { return nil }
        return super.hitTest(point, with: event)
    }
}

/// A band in the note's color that fades to nothing, laid over the edge of the scrolling text
/// so lines dissolve as they pass under the status bar or the dock.
private final class EdgeFadeView: UIView {
    enum Edge {
        case top, bottom
    }

    private let edge: Edge

    override class var layerClass: AnyClass { CAGradientLayer.self }
    private var gradient: CAGradientLayer { layer as! CAGradientLayer }

    init(edge: Edge) {
        self.edge = edge
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        gradient.startPoint = CGPoint(x: 0.5, y: 0)
        gradient.endPoint = CGPoint(x: 0.5, y: 1)
        // The top band is nearly solid down to the bottom of the status bar, so the clock and
        // the battery stay readable over a scrolled note, and fades out just below it.
        gradient.locations = edge == .top ? [0, 0.78, 1] : [0, 0.45, 0.8]
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func show(_ color: UIColor, duration: TimeInterval) {
        let solid = color.cgColor
        let soft = color.withAlphaComponent(edge == .top ? 0.94 : 0.82).cgColor
        let clear = color.withAlphaComponent(0).cgColor
        let colors = edge == .top ? [solid, soft, clear] : [clear, soft, solid]

        if duration > 0, let current = gradient.presentation()?.colors ?? gradient.colors {
            let fade = CABasicAnimation(keyPath: "colors")
            fade.fromValue = current
            fade.toValue = colors
            fade.duration = duration
            gradient.add(fade, forKey: "colors")
        }
        gradient.colors = colors
    }
}
