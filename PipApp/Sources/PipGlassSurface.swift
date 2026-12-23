import AppKit
import Foundation
import PipCore

/// Reusable native macOS Liquid Glass pill/circle surface.
/// Uses Apple's native `NSGlassEffectView` when built with the macOS 26 SDK on macOS 26 Tahoe,
/// and a crafted translucent `NSVisualEffectView` + specular rim + tinted elevation shadow on macOS 14–15.
public final class PipGlassSurface: NSView {
    public let contentContainer = NSView()

    private let shadowHost = NSView()
    private let clipHost = NSView()
    private var glassBackingView: NSView?
    private let sheenOverlay = GlassRimOverlayView()
    private var cornerRadiusValue: CGFloat

    private var currentIsDark = false
    private var currentColors: NoteThemeColors = NotePalette.palette(for: 0).light

    public init(cornerRadius: CGFloat) {
        self.cornerRadiusValue = cornerRadius
        super.init(frame: .zero)
        wantsLayer = true
        setupLayers()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setupLayers() {
        shadowHost.wantsLayer = true
        shadowHost.translatesAutoresizingMaskIntoConstraints = false

        clipHost.wantsLayer = true
        clipHost.layer?.cornerRadius = cornerRadiusValue
        clipHost.layer?.cornerCurve = .continuous
        clipHost.layer?.masksToBounds = true
        clipHost.translatesAutoresizingMaskIntoConstraints = false

        contentContainer.wantsLayer = true
        contentContainer.translatesAutoresizingMaskIntoConstraints = false

        sheenOverlay.cornerRadiusValue = cornerRadiusValue
        sheenOverlay.translatesAutoresizingMaskIntoConstraints = false

        addSubview(shadowHost)
        shadowHost.addSubview(clipHost)

        #if compiler(>=6.2)
        if #available(macOS 26.0, *) {
            let glass = NSGlassEffectView()
            glass.cornerRadius = cornerRadiusValue
            glass.translatesAutoresizingMaskIntoConstraints = false
            clipHost.addSubview(glass)
            NSLayoutConstraint.activate([
                glass.topAnchor.constraint(equalTo: clipHost.topAnchor),
                glass.leadingAnchor.constraint(equalTo: clipHost.leadingAnchor),
                glass.trailingAnchor.constraint(equalTo: clipHost.trailingAnchor),
                glass.bottomAnchor.constraint(equalTo: clipHost.bottomAnchor)
            ])
            glassBackingView = glass
        } else {
            installVisualEffectFallback()
        }
        #else
        installVisualEffectFallback()
        #endif

        clipHost.addSubview(sheenOverlay)
        clipHost.addSubview(contentContainer)

        NSLayoutConstraint.activate([
            shadowHost.topAnchor.constraint(equalTo: topAnchor),
            shadowHost.leadingAnchor.constraint(equalTo: leadingAnchor),
            shadowHost.trailingAnchor.constraint(equalTo: trailingAnchor),
            shadowHost.bottomAnchor.constraint(equalTo: bottomAnchor),

            clipHost.topAnchor.constraint(equalTo: shadowHost.topAnchor),
            clipHost.leadingAnchor.constraint(equalTo: shadowHost.leadingAnchor),
            clipHost.trailingAnchor.constraint(equalTo: shadowHost.trailingAnchor),
            clipHost.bottomAnchor.constraint(equalTo: shadowHost.bottomAnchor),

            sheenOverlay.topAnchor.constraint(equalTo: clipHost.topAnchor),
            sheenOverlay.leadingAnchor.constraint(equalTo: clipHost.leadingAnchor),
            sheenOverlay.trailingAnchor.constraint(equalTo: clipHost.trailingAnchor),
            sheenOverlay.bottomAnchor.constraint(equalTo: clipHost.bottomAnchor),

            contentContainer.topAnchor.constraint(equalTo: clipHost.topAnchor),
            contentContainer.leadingAnchor.constraint(equalTo: clipHost.leadingAnchor),
            contentContainer.trailingAnchor.constraint(equalTo: clipHost.trailingAnchor),
            contentContainer.bottomAnchor.constraint(equalTo: clipHost.bottomAnchor)
        ])
    }

    private func installVisualEffectFallback() {
        let effectView = NSVisualEffectView()
        effectView.material = .hudWindow
        effectView.blendingMode = .withinWindow
        effectView.state = .active
        effectView.alphaValue = 0.55
        effectView.translatesAutoresizingMaskIntoConstraints = false
        clipHost.addSubview(effectView)
        NSLayoutConstraint.activate([
            effectView.topAnchor.constraint(equalTo: clipHost.topAnchor),
            effectView.leadingAnchor.constraint(equalTo: clipHost.leadingAnchor),
            effectView.trailingAnchor.constraint(equalTo: clipHost.trailingAnchor),
            effectView.bottomAnchor.constraint(equalTo: clipHost.bottomAnchor)
        ])
        glassBackingView = effectView
    }

    public func applyTheme(colors: NoteThemeColors, isDark: Bool, elevated: Bool = true) {
        currentColors = colors
        currentIsDark = isDark

        #if compiler(>=6.2)
        if #available(macOS 26.0, *), let glass = glassBackingView as? NSGlassEffectView {
            glass.tintColor = isDark
                ? colors.canvasBackground.nsColor.withAlphaComponent(0.28)
                : colors.canvasBackground.nsColor.blended(withFraction: 0.65, of: .white)?.withAlphaComponent(0.42)
        }
        #endif

        sheenOverlay.applyTheme(colors: colors, isDark: isDark)

        // Soft tinted floating elevation shadow
        shadowHost.layer?.masksToBounds = false
        shadowHost.layer?.shadowColor = colors.glassShadowTint.nsColor.cgColor
        shadowHost.layer?.shadowOpacity = isDark ? 0.45 : (elevated ? 0.24 : 0.18)
        shadowHost.layer?.shadowRadius = elevated ? 10 : 7
        shadowHost.layer?.shadowOffset = CGSize(width: 0, height: elevated ? -4 : -3)
        updateShadowPath()
    }

    public override func layout() {
        super.layout()
        let radius = min(cornerRadiusValue, min(bounds.width, bounds.height) / 2)
        clipHost.layer?.cornerRadius = radius
        sheenOverlay.cornerRadiusValue = radius
        updateShadowPath()
    }

    private func updateShadowPath() {
        guard bounds.width > 0, bounds.height > 0 else { return }
        let radius = min(cornerRadiusValue, min(bounds.width, bounds.height) / 2)
        shadowHost.layer?.shadowPath = CGPath(
            roundedRect: bounds,
            cornerWidth: radius,
            cornerHeight: radius,
            transform: nil
        )
    }
}

/// Draws the subtle frosted wash, top specular highlight, and crisp outer hairline of a Liquid Glass pill.
private final class GlassRimOverlayView: NSView {
    var cornerRadiusValue: CGFloat = 20 {
        didSet { needsDisplay = true }
    }
    private var colors: NoteThemeColors = NotePalette.palette(for: 0).light
    private var isDark = false

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }

    func applyTheme(colors: NoteThemeColors, isDark: Bool) {
        self.colors = colors
        self.isDark = isDark
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext, bounds.width > 1, bounds.height > 1 else { return }
        ctx.saveGState()
        ctx.setAllowsAntialiasing(true)

        let radius = min(cornerRadiusValue, min(bounds.width, bounds.height) / 2)
        let outerRect = bounds.insetBy(dx: 0.25, dy: 0.25)
        let outerPath = CGPath(roundedRect: outerRect, cornerWidth: radius, cornerHeight: radius, transform: nil)

        // Note-harmonized frosted glass tint fill
        if isDark {
            let darkGlass = colors.canvasBackground.nsColor.blended(withFraction: 0.16, of: .white) ?? NSColor(white: 1, alpha: 0.12)
            ctx.setFillColor(darkGlass.withAlphaComponent(0.72).cgColor)
        } else {
            let lightGlass = colors.canvasBackground.nsColor.blended(withFraction: 0.58, of: .white) ?? NSColor.white
            ctx.setFillColor(lightGlass.withAlphaComponent(0.76).cgColor)
        }
        ctx.addPath(outerPath)
        ctx.fillPath()

        // Inner luminous white rim
        let innerRect = bounds.insetBy(dx: 0.75, dy: 0.75)
        let innerRadius = max(0, radius - 0.5)
        let innerPath = CGPath(roundedRect: innerRect, cornerWidth: innerRadius, cornerHeight: innerRadius, transform: nil)
        ctx.setStrokeColor(NSColor.white.withAlphaComponent(isDark ? 0.16 : 0.85).cgColor)
        ctx.setLineWidth(1.0)
        ctx.addPath(innerPath)
        ctx.strokePath()

        // Subtle outer hairline border tinted gently to the note
        ctx.setStrokeColor(
            isDark
                ? NSColor.black.withAlphaComponent(0.35).cgColor
                : colors.glassShadowTint.nsColor.withAlphaComponent(0.14).cgColor
        )
        ctx.setLineWidth(0.75)
        ctx.addPath(outerPath)
        ctx.strokePath()

        ctx.restoreGState()
    }
}

/// Soft vertical gradient overlay used at the top and bottom edges of the scrolling note
/// so content fades gracefully under the top drag margin and behind the floating bottom dock.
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
        let mid = baseColor.withAlphaComponent(isDark ? 0.74 : 0.80).cgColor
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
