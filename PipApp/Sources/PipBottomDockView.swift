import AppKit
import Foundation
import PipCore

/// Single 34x32 segment inside the 40pt floating bottom glass dock.
/// - Selected: concentric 34x32 raised Liquid Glass droplet housing a flat 11pt solid colored dot
/// - Inactive with content: flat 11pt solid colored dot
/// - Inactive empty: flat 11pt hollow ring (1.75pt stroke)
private final class PipDockSegmentView: NSView {
    static let segmentSize = NSSize(width: 34, height: 32)
    private static let dotDiameter: CGFloat = 11.0

    let slotIndex: Int
    var onSelect: ((Int) -> Void)?

    var isSelectedSlot = false { didSet { needsDisplay = true } }
    var hasContent = false { didSet { needsDisplay = true } }
    var dotColor: NSColor = .systemYellow { didSet { needsDisplay = true } }
    var shadowTint: NSColor = .black { didSet { needsDisplay = true } }
    var isDarkMode = false { didSet { needsDisplay = true } }

    private var isHovered = false { didSet { needsDisplay = true } }
    private var trackingAreaRef: NSTrackingArea?

    init(slotIndex: Int) {
        self.slotIndex = slotIndex
        super.init(frame: NSRect(origin: .zero, size: Self.segmentSize))
        wantsLayer = true
        layer?.masksToBounds = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var intrinsicContentSize: NSSize {
        Self.segmentSize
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
        onSelect?(slotIndex)
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        ctx.saveGState()
        ctx.setAllowsAntialiasing(true)
        ctx.setShouldAntialias(true)

        let pillRect = bounds.insetBy(dx: 0.5, dy: 0.5)
        let pillRadius = pillRect.height / 2.0

        if isSelectedSlot {
            drawActiveGlassDroplet(in: ctx, rect: pillRect, radius: pillRadius)
        } else if isHovered {
            let hoverPath = CGPath(roundedRect: pillRect, cornerWidth: pillRadius, cornerHeight: pillRadius, transform: nil)
            ctx.setFillColor(
                isDarkMode
                    ? NSColor.white.withAlphaComponent(0.10).cgColor
                    : NSColor.white.withAlphaComponent(0.36).cgColor
            )
            ctx.addPath(hoverPath)
            ctx.fillPath()
        }

        // Draw flat 11pt dot centered in segment
        let dotRect = CGRect(
            x: bounds.midX - Self.dotDiameter / 2.0,
            y: bounds.midY - Self.dotDiameter / 2.0,
            width: Self.dotDiameter,
            height: Self.dotDiameter
        )

        if isSelectedSlot || hasContent {
            ctx.setFillColor(dotColor.cgColor)
            ctx.fillEllipse(in: dotRect)
        } else {
            let strokeWidth: CGFloat = 1.75
            let ringRect = dotRect.insetBy(dx: strokeWidth / 2.0, dy: strokeWidth / 2.0)
            ctx.setStrokeColor(dotColor.withAlphaComponent(isHovered ? 1.0 : 0.85).cgColor)
            ctx.setLineWidth(strokeWidth)
            ctx.strokeEllipse(in: ringRect)
        }

        ctx.restoreGState()
    }

    private func drawActiveGlassDroplet(in ctx: CGContext, rect: CGRect, radius: CGFloat) {
        let path = CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)

        // Subtle droplet elevation shadow inside the dock
        ctx.saveGState()
        ctx.setShadow(
            offset: CGSize(width: 0, height: -2.0),
            blur: 5.5,
            color: shadowTint.withAlphaComponent(isDarkMode ? 0.45 : 0.24).cgColor
        )
        ctx.setFillColor(
            isDarkMode
                ? NSColor(white: 1.0, alpha: 0.16).cgColor
                : NSColor(white: 1.0, alpha: 0.82).cgColor
        )
        ctx.addPath(path)
        ctx.fillPath()
        ctx.restoreGState()

        // Radial glass sheen inside droplet
        ctx.saveGState()
        ctx.addPath(path)
        ctx.clip()

        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let colors: [CGColor] = isDarkMode
            ? [
                NSColor.white.withAlphaComponent(0.28).cgColor,
                NSColor.white.withAlphaComponent(0.12).cgColor,
                NSColor.white.withAlphaComponent(0.06).cgColor
            ]
            : [
                NSColor.white.withAlphaComponent(0.96).cgColor,
                NSColor.white.withAlphaComponent(0.55).cgColor,
                dotColor.withAlphaComponent(0.09).cgColor
            ]
        if let gradient = CGGradient(colorsSpace: colorSpace, colors: colors as CFArray, locations: [0.0, 0.58, 1.0]) {
            let center = CGPoint(x: rect.midX, y: rect.maxY - rect.height * 0.22)
            ctx.drawRadialGradient(
                gradient,
                startCenter: center,
                startRadius: 1,
                endCenter: center,
                endRadius: rect.width * 0.85,
                options: [.drawsAfterEndLocation]
            )
        }

        // Delicate specular top highlight glint
        let glintRect = CGRect(x: rect.midX - 8, y: rect.maxY - 6.0, width: 16, height: 4.5)
        ctx.setFillColor(NSColor.white.withAlphaComponent(isDarkMode ? 0.28 : 0.72).cgColor)
        ctx.fillEllipse(in: glintRect)
        ctx.restoreGState()

        // Crisp luminous inner rim + delicate outer contour
        let innerRect = rect.insetBy(dx: 0.5, dy: 0.5)
        let innerPath = CGPath(roundedRect: innerRect, cornerWidth: max(0, radius - 0.5), cornerHeight: max(0, radius - 0.5), transform: nil)
        ctx.setStrokeColor(NSColor.white.withAlphaComponent(isDarkMode ? 0.26 : 0.92).cgColor)
        ctx.setLineWidth(1.0)
        ctx.addPath(innerPath)
        ctx.strokePath()

        ctx.setStrokeColor(
            isDarkMode
                ? NSColor.black.withAlphaComponent(0.32).cgColor
                : shadowTint.withAlphaComponent(0.16).cgColor
        )
        ctx.setLineWidth(0.5)
        ctx.addPath(path)
        ctx.strokePath()
    }
}

/// Centered 40pt floating Liquid Glass dock holding Pip's 7 fixed note dots.
public final class PipDotDockView: NSView {
    public static let dockHeight: CGFloat = 40
    private static let dockPadding: CGFloat = 4

    public var onSelectSlot: ((Int) -> Void)?

    private let glass = PipGlassSurface(cornerRadius: 20)
    private let stack = NSStackView()
    private var segments: [PipDockSegmentView] = []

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
        glass.translatesAutoresizingMaskIntoConstraints = false
        addSubview(glass)

        stack.orientation = .horizontal
        stack.alignment = .centerY
        stack.spacing = 0
        stack.translatesAutoresizingMaskIntoConstraints = false
        glass.contentContainer.addSubview(stack)

        for idx in 0..<NotePalette.slotCount {
            let segment = PipDockSegmentView(slotIndex: idx)
            segment.dotColor = NotePalette.palette(for: idx).dotSwatch.nsColor
            segment.onSelect = { [weak self] selected in
                self?.onSelectSlot?(selected)
            }
            segments.append(segment)
            stack.addArrangedSubview(segment)
        }

        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: Self.dockHeight),

            glass.topAnchor.constraint(equalTo: topAnchor),
            glass.leadingAnchor.constraint(equalTo: leadingAnchor),
            glass.trailingAnchor.constraint(equalTo: trailingAnchor),
            glass.bottomAnchor.constraint(equalTo: bottomAnchor),

            stack.topAnchor.constraint(equalTo: glass.contentContainer.topAnchor, constant: Self.dockPadding),
            stack.bottomAnchor.constraint(equalTo: glass.contentContainer.bottomAnchor, constant: -Self.dockPadding),
            stack.leadingAnchor.constraint(equalTo: glass.contentContainer.leadingAnchor, constant: Self.dockPadding),
            stack.trailingAnchor.constraint(equalTo: glass.contentContainer.trailingAnchor, constant: -Self.dockPadding)
        ])
    }

    public func update(activeIndex: Int, notes: [NoteRecord], colors: NoteThemeColors, isDark: Bool) {
        glass.applyTheme(colors: colors, isDark: isDark, elevated: true)

        for (idx, segment) in segments.enumerated() {
            let note = idx < notes.count ? notes[idx] : NoteRecord(index: idx)
            let palette = NotePalette.palette(for: idx)
            segment.isSelectedSlot = (idx == activeIndex)
            segment.hasContent = !note.isEmpty
            segment.dotColor = palette.dotSwatch.nsColor
            segment.shadowTint = colors.glassShadowTint.nsColor
            segment.isDarkMode = isDark

            let preview = note.document.firstLinePreview(maxLength: 32)
            if preview.isEmpty {
                segment.toolTip = "\(palette.name) — ⌘\(idx + 1)"
            } else {
                segment.toolTip = "\(preview)  (⌘\(idx + 1))"
            }
        }
    }
}

/// Bottom-right 40x40 circular Liquid Glass "..." menu button aligned with the 40pt dock.
/// Houses Float/Pin, Settings, and Close Window in a crisp native macOS popup menu.
public final class PipMoreMenuButton: NSView {
    public static let diameter: CGFloat = 40

    public var onToggleFloating: (() -> Void)?
    public var onOpenSettings: (() -> Void)?
    public var onCloseWindow: (() -> Void)?

    private let glass = PipGlassSurface(cornerRadius: 20)
    private let iconView = NSImageView()
    private let pinIndicatorDot = NSView()

    private var isFloating = false
    private var floatingShortcutLabel = ""
    private var isHovered = false { didSet { updateHoverState() } }
    private var trackingAreaRef: NSTrackingArea?

    public override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        setupViews()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    public override var intrinsicContentSize: NSSize {
        NSSize(width: Self.diameter, height: Self.diameter)
    }

    private func setupViews() {
        glass.translatesAutoresizingMaskIntoConstraints = false
        addSubview(glass)

        let config = NSImage.SymbolConfiguration(pointSize: 15, weight: .semibold)
        let img = NSImage(systemSymbolName: "ellipsis", accessibilityDescription: "More actions")?
            .withSymbolConfiguration(config)
        img?.isTemplate = true
        iconView.image = img
        iconView.imageScaling = .scaleNone
        iconView.translatesAutoresizingMaskIntoConstraints = false

        pinIndicatorDot.wantsLayer = true
        pinIndicatorDot.layer?.cornerRadius = 2.5
        pinIndicatorDot.isHidden = true
        pinIndicatorDot.translatesAutoresizingMaskIntoConstraints = false

        glass.contentContainer.addSubview(iconView)
        glass.contentContainer.addSubview(pinIndicatorDot)

        NSLayoutConstraint.activate([
            widthAnchor.constraint(equalToConstant: Self.diameter),
            heightAnchor.constraint(equalToConstant: Self.diameter),

            glass.topAnchor.constraint(equalTo: topAnchor),
            glass.leadingAnchor.constraint(equalTo: leadingAnchor),
            glass.trailingAnchor.constraint(equalTo: trailingAnchor),
            glass.bottomAnchor.constraint(equalTo: bottomAnchor),

            iconView.centerXAnchor.constraint(equalTo: glass.contentContainer.centerXAnchor),
            iconView.centerYAnchor.constraint(equalTo: glass.contentContainer.centerYAnchor),

            pinIndicatorDot.widthAnchor.constraint(equalToConstant: 5),
            pinIndicatorDot.heightAnchor.constraint(equalToConstant: 5),
            pinIndicatorDot.topAnchor.constraint(equalTo: glass.contentContainer.topAnchor, constant: 7),
            pinIndicatorDot.trailingAnchor.constraint(equalTo: glass.contentContainer.trailingAnchor, constant: -7)
        ])

        toolTip = "Pin, Settings, Close"
    }

    public override func updateTrackingAreas() {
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

    public override func mouseEntered(with event: NSEvent) {
        isHovered = true
    }

    public override func mouseExited(with event: NSEvent) {
        isHovered = false
    }

    public override func mouseDown(with event: NSEvent) {
        showPopupMenu()
    }

    public func update(
        colors: NoteThemeColors,
        isDark: Bool,
        isFloating: Bool,
        floatingShortcutLabel: String
    ) {
        self.isFloating = isFloating
        self.floatingShortcutLabel = floatingShortcutLabel

        glass.applyTheme(colors: colors, isDark: isDark, elevated: false)
        iconView.contentTintColor = colors.glassIconTint.nsColor
        pinIndicatorDot.layer?.backgroundColor = colors.caretColor.nsColor.cgColor
        pinIndicatorDot.isHidden = !isFloating

        toolTip = isFloating
            ? "More (Floating on Top — \(floatingShortcutLabel))"
            : "Pin, Settings, Close"
    }

    private func updateHoverState() {
        iconView.alphaValue = isHovered ? 1.0 : 0.88
    }

    private func showPopupMenu() {
        let menu = NSMenu(title: "Pip Actions")

        let pinTitle = floatingShortcutLabel.isEmpty
            ? "Float on Top"
            : "Float on Top  (\(floatingShortcutLabel))"
        let pinItem = NSMenuItem(title: pinTitle, action: #selector(handleToggleFloating), keyEquivalent: "")
        pinItem.target = self
        pinItem.state = isFloating ? .on : .off
        pinItem.image = NSImage(
            systemSymbolName: isFloating ? "pin.fill" : "pin",
            accessibilityDescription: "Float on Top"
        )
        menu.addItem(pinItem)

        let settingsItem = NSMenuItem(title: "Settings…", action: #selector(handleOpenSettings), keyEquivalent: ",")
        settingsItem.target = self
        settingsItem.image = NSImage(systemSymbolName: "gearshape", accessibilityDescription: "Settings")
        menu.addItem(settingsItem)

        menu.addItem(.separator())

        let closeItem = NSMenuItem(title: "Close", action: #selector(handleCloseWindow), keyEquivalent: "w")
        closeItem.target = self
        closeItem.image = NSImage(systemSymbolName: "xmark", accessibilityDescription: "Close")
        menu.addItem(closeItem)

        // Anchor the native popup menu neatly right above the circular "..." button.
        let anchorPoint = NSPoint(x: 0, y: bounds.height + 6)
        menu.popUp(positioning: nil, at: anchorPoint, in: self)
    }

    @objc private func handleToggleFloating() {
        onToggleFloating?()
    }

    @objc private func handleOpenSettings() {
        onOpenSettings?()
    }

    @objc private func handleCloseWindow() {
        onCloseWindow?()
    }
}
