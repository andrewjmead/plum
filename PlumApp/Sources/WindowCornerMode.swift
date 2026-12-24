import AppKit

/// Corner mode keeps the note window resting in a corner of the screen, as macOS's Picture in
/// Picture window does. Dragging a strip and letting go sends the window to the corner it was
/// thrown toward, or to the nearest one when it is dropped at rest.
///
/// macOS has no public way to give a window this behaviour, so this class follows the mouse
/// itself. That is also what keeps the system's edge tiling out of the drag, and it is the only
/// way to know how fast the window was moving when it was let go.
@MainActor
final class WindowCornerMode {
    /// The gap kept from the usable screen area, half of what macOS's Picture in Picture
    /// window keeps.
    private static let margin: CGFloat = 10
    /// How far a throw carries: the window is aimed at where its centre would be after this
    /// many seconds at the speed it was released with.
    private static let throwSeconds = 0.15
    /// Stiffness of the glide, in radians per second. At 14 the window settles in about 0.6 s.
    private static let stiffness = 14.0
    /// Mouse movement older than this, in seconds before release, does not count toward the
    /// throw, so a window held still and then dropped is not thrown.
    private static let throwWindow = 0.08

    private weak var window: NSWindow?
    private var glideTimer: Timer?

    var isEnabled = false {
        didSet {
            guard isEnabled != oldValue, let window else { return }
            // The system must not move the window in this mode: a title bar drag would skip
            // the throw and could start edge tiling.
            window.isMovable = !isEnabled
            if isEnabled {
                settle(animated: window.isVisible)
            } else {
                stopGlide()
            }
        }
    }

    init(window: NSWindow) {
        self.window = window
    }

    /// Takes over a mouse-down on a drag strip: moves the window with the mouse until the
    /// button is released, then glides to a corner. Returns when the button is released.
    func trackDrag(from mouseDown: NSEvent) {
        guard let window else { return }
        stopGlide()

        let mouseStart = NSEvent.mouseLocation
        let originStart = window.frame.origin
        var samples = [(time: mouseDown.timestamp, mouse: mouseStart)]
        var releasedAt = mouseDown.timestamp

        while let event = window.nextEvent(matching: [.leftMouseDragged, .leftMouseUp]) {
            if event.type == .leftMouseUp {
                releasedAt = event.timestamp
                break
            }
            let mouse = NSEvent.mouseLocation
            window.setFrameOrigin(NSPoint(
                x: originStart.x + mouse.x - mouseStart.x,
                y: originStart.y + mouse.y - mouseStart.y
            ))
            samples.append((event.timestamp, mouse))
        }

        let recent = samples.filter { releasedAt - $0.time < Self.throwWindow }
        var velocity = CGVector.zero
        if let first = recent.first, let last = recent.last, last.time - first.time > 0.01 {
            let seconds = last.time - first.time
            velocity = CGVector(dx: (last.mouse.x - first.mouse.x) / seconds, dy: (last.mouse.y - first.mouse.y) / seconds)
        }
        glide(throwVelocity: velocity)
    }

    /// Returns the window to its corner, for when its size or the screen has changed.
    func settle(animated: Bool) {
        guard isEnabled, let window else { return }
        if animated {
            glide(throwVelocity: .zero)
        } else if let origin = restingOrigin(aimedAt: NSPoint(x: window.frame.midX, y: window.frame.midY)) {
            stopGlide()
            window.setFrameOrigin(origin)
        }
    }

    /// Where the window rests when its centre is headed for `aim`: the nearest corner of the
    /// screen that holds that point, clear of the menu bar and Dock.
    private func restingOrigin(aimedAt aim: NSPoint) -> NSPoint? {
        guard let window else { return nil }
        let screen = NSScreen.screens.first { $0.frame.contains(aim) } ?? window.screen ?? NSScreen.main
        guard let area = screen?.visibleFrame.insetBy(dx: Self.margin, dy: Self.margin) else { return nil }
        return NSPoint(
            x: aim.x < area.midX ? area.minX : area.maxX - window.frame.width,
            y: aim.y < area.midY ? area.minY : area.maxY - window.frame.height
        )
    }

    /// Glides to the corner the window is heading for. The motion is a critically damped
    /// spring that starts at the throw's speed, so the release carries into the glide and the
    /// window never overshoots its corner.
    private func glide(throwVelocity velocity: CGVector) {
        guard let window else { return }
        stopGlide()

        let aim = NSPoint(
            x: window.frame.midX + velocity.dx * Self.throwSeconds,
            y: window.frame.midY + velocity.dy * Self.throwSeconds
        )
        guard let target = restingOrigin(aimedAt: aim) else { return }

        // Position relative to the target is (offset + rate * t) * e^(-stiffness * t).
        let offset = CGVector(dx: window.frame.minX - target.x, dy: window.frame.minY - target.y)
        let rate = CGVector(dx: velocity.dx + Self.stiffness * offset.dx, dy: velocity.dy + Self.stiffness * offset.dy)
        let began = ProcessInfo.processInfo.systemUptime

        let timer = Timer(timeInterval: 1.0 / 120.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, let window = self.window else { return }
                let t = ProcessInfo.processInfo.systemUptime - began
                let decay = exp(-Self.stiffness * t)
                let dx = (offset.dx + rate.dx * t) * decay
                let dy = (offset.dy + rate.dy * t) * decay
                if abs(dx) < 0.5, abs(dy) < 0.5 {
                    window.setFrameOrigin(target)
                    self.stopGlide()
                } else {
                    window.setFrameOrigin(NSPoint(x: (target.x + dx).rounded(), y: (target.y + dy).rounded()))
                }
            }
        }
        // Common modes, so the glide keeps running while a menu or another drag is tracking.
        RunLoop.main.add(timer, forMode: .common)
        glideTimer = timer
    }

    private func stopGlide() {
        glideTimer?.invalidate()
        glideTimer = nil
    }
}
