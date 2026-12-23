import AppKit
import Foundation
import PipCore

/// Crisp custom-drawn dot button representing one of Pip's 7 fixed notes.
/// Visually communicates three unmistakable states against the darker accent header:
/// - Selected: full bright dot with crisp outer halo ring
/// - Has Content (inactive): solid colored dot with a subtle crisp rim
/// - Empty (inactive): clean translucent hollow ring
private final class PipDotButton: NSView {
    let slotIndex: Int
    var onSelect: ((Int) -> Void)?

    var isSelectedSlot: Bool = false {
        didSet { needsDisplay = true }
    }
    var hasContent: Bool = false {
        didSet { needsDisplay = true }
    }
    var dotColor: NSColor = .white {
        didSet { needsDisplay = true }
    }
    var headerForeground: NSColor = .white {
        didSet { needsDisplay = true }
    }

    private var isHovered = false {
        didSet { needsDisplay = true }
    }
    private var trackingAreaRef: NSTrackingArea?

    init(slotIndex: Int) {
        self.slotIndex = slotIndex
        super.init(frame: NSRect(x: 0, y: 0, width: 24, height: 24))
        wantsLayer = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var intrinsicContentSize: NSSize {
        NSSize(width: 24, height: 24)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingAreaRef {
            removeTrackingArea(existing)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingAreaRef = area
    }

    override func mouseEntered(with event: NSEvent) {
        isHovered = true
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
    }

    override func mouseDown(with event: NSEvent) {
        // Trigger on mouseDown for zero-latency, instantaneous note switching.
        onSelect?(slotIndex)
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        ctx.saveGState()
        ctx.setAllowsAntialiasing(true)
        ctx.setShouldAntialias(true)

        let center = CGPoint(x: bounds.midX, y: bounds.midY)
        let hoverBoost: CGFloat = isHovered ? 1.0 : 0.0

        if isSelectedSlot {
            // Outer crisp halo ring
            let ringRadius: CGFloat = 8.25 + hoverBoost * 0.4
            let ringRect = CGRect(
                x: center.x - ringRadius,
                y: center.y - ringRadius,
                width: ringRadius * 2,
                height: ringRadius * 2
            )
            ctx.setStrokeColor(headerForeground.withAlphaComponent(0.95).cgColor)
            ctx.setLineWidth(1.8)
            ctx.strokeEllipse(in: ringRect)

            // Vibrant active fill inside
            let fillRadius: CGFloat = 5.4 + hoverBoost * 0.3
            let fillRect = CGRect(
                x: center.x - fillRadius,
                y: center.y - fillRadius,
                width: fillRadius * 2,
                height: fillRadius * 2
            )
            ctx.setFillColor(headerForeground.cgColor)
            ctx.fillEllipse(in: fillRect)
        } else if hasContent {
            // Populated inactive note: vivid signature swatch dot with soft rim
            let radius: CGFloat = 6.1 + hoverBoost * 0.8
            let dotRect = CGRect(
                x: center.x - radius,
                y: center.y - radius,
                width: radius * 2,
                height: radius * 2
            )
            ctx.setFillColor(dotColor.cgColor)
            ctx.fillEllipse(in: dotRect)

            ctx.setStrokeColor(headerForeground.withAlphaComponent(isHovered ? 0.78 : 0.42).cgColor)
            ctx.setLineWidth(1.2)
            ctx.strokeEllipse(in: dotRect.insetBy(dx: -0.5, dy: -0.5))
        } else {
            // Empty inactive note: clean subtle ring
            let radius: CGFloat = 5.6 + hoverBoost * 0.7
            let ringRect = CGRect(
                x: center.x - radius,
                y: center.y - radius,
                width: radius * 2,
                height: radius * 2
            )
            ctx.setStrokeColor(headerForeground.withAlphaComponent(isHovered ? 0.75 : 0.38).cgColor)
            ctx.setLineWidth(1.6)
            ctx.strokeEllipse(in: ringRect)

            if isHovered {
                let hintRect = ringRect.insetBy(dx: 2.2, dy: 2.2)
                ctx.setFillColor(dotColor.withAlphaComponent(0.65).cgColor)
                ctx.fillEllipse(in: hintRect)
            }
        }

        ctx.restoreGState()
    }
}

/// Subtle translucent SF Symbol button used on the right side of the darker accent header.
private final class HeaderIconButton: NSButton {
    private var isHovered = false {
        didSet { updateVisualOpacity() }
    }
    private var trackingAreaRef: NSTrackingArea?
    var isEmphasized: Bool = false {
        didSet { updateVisualOpacity() }
    }

    init(symbolName: String, accessibilityDescription: String) {
        super.init(frame: NSRect(x: 0, y: 0, width: 26, height: 26))
        isBordered = false
        bezelStyle = .regularSquare
        imagePosition = .imageOnly
        wantsLayer = true
        layer?.cornerRadius = 6
        setSymbol(symbolName, description: accessibilityDescription)
        updateVisualOpacity()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func setSymbol(_ name: String, description: String) {
        let config = NSImage.SymbolConfiguration(pointSize: 12.5, weight: .medium)
        let img = NSImage(systemSymbolName: name, accessibilityDescription: description)?
            .withSymbolConfiguration(config)
        img?.isTemplate = true
        self.image = img
    }

    override var intrinsicContentSize: NSSize {
        NSSize(width: 26, height: 26)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingAreaRef {
            removeTrackingArea(existing)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingAreaRef = area
    }

    override func mouseEntered(with event: NSEvent) {
        isHovered = true
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
    }

    private func updateVisualOpacity() {
        alphaValue = isEmphasized ? 1.0 : (isHovered ? 0.95 : 0.62)
        if isHovered {
            layer?.backgroundColor = NSColor.white.withAlphaComponent(0.16).cgColor
        } else if isEmphasized {
            layer?.backgroundColor = NSColor.white.withAlphaComponent(0.14).cgColor
        } else {
            layer?.backgroundColor = NSColor.clear.cgColor
        }
    }
}

/// Darker accent-colored top bar with 7 centered note dots, clean right-side Pin & Settings icons,
/// no left X button, and full background drag support for moving the window.
public final class PipHeaderView: NSView {
    public static let height: CGFloat = 42

    public var onSelectSlot: ((Int) -> Void)?
    public var onToggleFloating: (() -> Void)?
    public var onOpenSettings: (() -> Void)?

    private var dotButtons: [PipDotButton] = []
    private let dotsStack = NSStackView()
    private let pinButton = HeaderIconButton(symbolName: "pin", accessibilityDescription: "Toggle Float on Top")
    private let settingsButton = HeaderIconButton(symbolName: "gearshape", accessibilityDescription: "Settings")
    private let bottomHairline = NSView()

    public override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        setupViews()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setupViews() {
        dotsStack.orientation = .horizontal
        dotsStack.alignment = .centerY
        dotsStack.spacing = 6
        dotsStack.translatesAutoresizingMaskIntoConstraints = false

        for idx in 0..<NotePalette.slotCount {
            let dot = PipDotButton(slotIndex: idx)
            dot.dotColor = NotePalette.palette(for: idx).dotSwatch.nsColor
            dot.onSelect = { [weak self] selected in
                self?.onSelectSlot?(selected)
            }
            dotButtons.append(dot)
            dotsStack.addArrangedSubview(dot)
        }

        pinButton.translatesAutoresizingMaskIntoConstraints = false
        pinButton.target = self
        pinButton.action = #selector(handlePinClicked)

        settingsButton.translatesAutoresizingMaskIntoConstraints = false
        settingsButton.target = self
        settingsButton.action = #selector(handleSettingsClicked)

        bottomHairline.wantsLayer = true
        bottomHairline.translatesAutoresizingMaskIntoConstraints = false

        addSubview(dotsStack)
        addSubview(pinButton)
        addSubview(settingsButton)
        addSubview(bottomHairline)

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: Self.height),

            dotsStack.centerXAnchor.constraint(equalTo: centerXAnchor),
            dotsStack.centerYAnchor.constraint(equalTo: centerYAnchor),

            settingsButton.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
            settingsButton.centerYAnchor.constraint(equalTo: centerYAnchor),

            pinButton.trailingAnchor.constraint(equalTo: settingsButton.leadingAnchor, constant: -4),
            pinButton.centerYAnchor.constraint(equalTo: centerYAnchor),

            bottomHairline.leadingAnchor.constraint(equalTo: leadingAnchor),
            bottomHairline.trailingAnchor.constraint(equalTo: trailingAnchor),
            bottomHairline.bottomAnchor.constraint(equalTo: bottomAnchor),
            bottomHairline.heightAnchor.constraint(equalToConstant: 1)
        ])
    }

    public func update(
        activeIndex: Int,
        notes: [NoteRecord],
        colors: NoteThemeColors,
        isFloating: Bool,
        floatingShortcutLabel: String
    ) {
        layer?.backgroundColor = colors.headerBackground.nsColor.cgColor
        bottomHairline.layer?.backgroundColor = colors.headerBorder.nsColor.withAlphaComponent(0.6).cgColor

        let fg = colors.headerForeground.nsColor
        pinButton.contentTintColor = fg
        settingsButton.contentTintColor = fg

        pinButton.setSymbol(isFloating ? "pin.fill" : "pin", description: isFloating ? "Floating on Top" : "Float on Top")
        pinButton.isEmphasized = isFloating
        pinButton.toolTip = isFloating
            ? "Floating on Top — Click or press \(floatingShortcutLabel) to unpin"
            : "Float on Top (\(floatingShortcutLabel))"
        settingsButton.toolTip = "Settings (⌘,)"

        for (idx, dot) in dotButtons.enumerated() {
            let note = idx < notes.count ? notes[idx] : NoteRecord(index: idx)
            let palette = NotePalette.palette(for: idx)
            dot.isSelectedSlot = (idx == activeIndex)
            dot.hasContent = !note.isEmpty
            dot.headerForeground = fg
            dot.dotColor = palette.dotSwatch.nsColor

            let preview = note.document.firstLinePreview(maxLength: 32)
            if preview.isEmpty {
                dot.toolTip = "\(palette.name) — ⌘\(idx + 1)"
            } else {
                dot.toolTip = "\(preview)  (⌘\(idx + 1))"
            }
        }
    }

    public override func mouseDown(with event: NSEvent) {
        // Clicking anywhere on the header background drags the standalone window smoothly.
        window?.performDrag(with: event)
    }

    @objc private func handlePinClicked() {
        onToggleFloating?()
    }

    @objc private func handleSettingsClicked() {
        onOpenSettings?()
    }
}
