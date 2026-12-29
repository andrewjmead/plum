import AppKit

/// Corner mode keeps the note window resting in a corner of the screen, as macOS's Picture in
/// Picture window does. Dragging a strip and letting go sends the window to the corner it was
/// thrown toward, or to the nearest one when it is dropped at rest. A window thrown off the
/// screen past the corner it was resting in is hidden instead.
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
    /// How long a window thrown off the screen keeps flying and fading before it is hidden.
    private static let flyOffSeconds = 0.18

    /// Hides the window. Called when it has been thrown off the screen and has flown out of
    /// sight, back in its corner and still invisible.
    var onThrownOff: (() -> Void)?

    private weak var window: NSWindow?
    private var glideTimer: Timer?
    /// Where the glide in progress will end, so a second rotation continues from there.
    private var glideTarget: NSPoint?
    /// The window's centre where it last came to rest in a corner. Only a throw out past that
    /// corner hides the window, so a hard throw across the screen always lands in another one.
    private var restingCenter: NSPoint?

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
                restingCenter = nil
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
        // A window caught in mid-glide still belongs to the corner it last rested in.
        let home = restingCenter ?? NSPoint(x: window.frame.midX, y: window.frame.midY)
        var samples = [(time: mouseDown.timestamp, mouse: mouseStart)]
        var pushes: [(time: TimeInterval, delta: CGVector)] = []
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
            // What the mouse itself did, which goes on being reported while the pointer is held
            // back by the edge of the screen. Its y runs downward.
            pushes.append((event.timestamp, CGVector(dx: event.deltaX, dy: -event.deltaY)))
        }

        let recent = samples.filter { releasedAt - $0.time < Self.throwWindow }
        var velocity = CGVector.zero
        if let first = recent.first, let last = recent.last, last.time - first.time > 0.01 {
            let seconds = last.time - first.time
            velocity = CGVector(dx: (last.mouse.x - first.mouse.x) / seconds, dy: (last.mouse.y - first.mouse.y) / seconds)
        }

        // A throw at an edge soon has the pointer against it, where the pointer stops but the
        // hand does not. Only the hand's speed can tell that throw from a drop.
        var push = CGVector.zero
        let recentPushes = pushes.filter { releasedAt - $0.time < Self.throwWindow }
        if let first = recentPushes.first, let last = recentPushes.last, last.time - first.time > 0.01 {
            let seconds = last.time - first.time
            let moved = recentPushes.dropFirst().reduce(CGVector.zero) { CGVector(dx: $0.dx + $1.delta.dx, dy: $0.dy + $1.delta.dy) }
            push = CGVector(dx: moved.dx / seconds, dy: moved.dy / seconds)
        }
        let thrown = hypot(push.dx, push.dy) > hypot(velocity.dx, velocity.dy) ? push : velocity

        if isThrownOff(at: thrown, from: home) {
            flyOff(at: thrown, backTo: home)
        } else {
            glide(throwVelocity: velocity)
        }
    }

    /// Whether a release at `velocity` throws the window off the screen: its centre is headed
    /// past the edge of every screen, and both the window and where it is headed are still in
    /// the quarter of the screen whose corner it was resting in, `home`. A throw toward any
    /// other corner is on its way there, however fast it is.
    private func isThrownOff(at velocity: CGVector, from home: NSPoint) -> Bool {
        guard let window, velocity != .zero, let area = restingArea(holding: home) else { return false }
        let center = NSPoint(x: window.frame.midX, y: window.frame.midY)
        let aim = NSPoint(x: center.x + velocity.dx * Self.throwSeconds, y: center.y + velocity.dy * Self.throwSeconds)
        guard !NSScreen.screens.contains(where: { $0.frame.contains(aim) }),
              restingArea(holding: center) == area
        else { return false }
        return [center, aim].allSatisfy {
            ($0.x < area.midX) == (home.x < area.midX) && ($0.y < area.midY) == (home.y < area.midY)
        }
    }

    /// Lets the window fly on at `velocity`, fading out, then hides it.
    private func flyOff(at velocity: CGVector, backTo home: NSPoint) {
        guard let window else { return }
        stopGlide()
        let start = window.frame.origin
        // The corner it left from, which is where it is shown next.
        let rest = restingOrigin(aimedAt: home)
        let began = ProcessInfo.processInfo.systemUptime

        let timer = Timer(timeInterval: 1.0 / 120.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, let window = self.window else { return }
                let t = ProcessInfo.processInfo.systemUptime - began
                if t < Self.flyOffSeconds {
                    window.setFrameOrigin(NSPoint(
                        x: (start.x + velocity.dx * t).rounded(),
                        y: (start.y + velocity.dy * t).rounded()
                    ))
                    window.alphaValue = 1 - t / Self.flyOffSeconds
                } else {
                    window.alphaValue = 0
                    if let rest {
                        window.setFrameOrigin(rest)
                    }
                    self.onThrownOff?()
                    self.stopGlide()
                }
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        glideTimer = timer
    }

    /// Returns the window to its corner, for when its size or the screen has changed.
    func settle(animated: Bool) {
        guard isEnabled, let window else { return }
        if animated {
            glide(throwVelocity: .zero)
        } else if let origin = restingOrigin(aimedAt: NSPoint(x: window.frame.midX, y: window.frame.midY)) {
            stopGlide()
            window.setFrameOrigin(origin)
            restingCenter = NSPoint(x: window.frame.midX, y: window.frame.midY)
        }
    }

    /// Moves the window to the next corner around its screen, clockwise or counterclockwise
    /// as seen on screen.
    func rotate(clockwise: Bool) {
        guard isEnabled, let window, window.isVisible else { return }
        let size = window.frame.size
        // Mid-glide, the window counts as already being in the corner it is gliding to.
        let origin = glideTarget ?? window.frame.origin
        let center = NSPoint(x: origin.x + size.width / 2, y: origin.y + size.height / 2)
        guard let area = restingArea(holding: center) else { return }

        let isLeft = center.x < area.midX
        let isBottom = center.y < area.midY
        // Clockwise runs top left, top right, bottom right, bottom left: sideways from the
        // top left and bottom right corners, up or down from the other two.
        let movesSideways = clockwise ? isLeft != isBottom : isLeft == isBottom
        let endsLeft = movesSideways ? !isLeft : isLeft
        let endsBottom = movesSideways ? isBottom : !isBottom
        let target = NSPoint(
            x: endsLeft ? area.minX : area.maxX - size.width,
            y: endsBottom ? area.minY : area.maxY - size.height
        )
        glide(to: target, startingAt: .zero)
    }

    /// The part of the screen holding `point` that the window rests inside: clear of the menu
    /// bar and Dock, and a margin in from the edges.
    private func restingArea(holding point: NSPoint) -> NSRect? {
        let screen = NSScreen.screens.first { $0.frame.contains(point) } ?? window?.screen ?? NSScreen.main
        return screen?.visibleFrame.insetBy(dx: Self.margin, dy: Self.margin)
    }

    /// Where the window rests when its centre is headed for `aim`: the nearest corner of the
    /// screen that holds that point.
    private func restingOrigin(aimedAt aim: NSPoint) -> NSPoint? {
        guard let window, let area = restingArea(holding: aim) else { return nil }
        return NSPoint(
            x: aim.x < area.midX ? area.minX : area.maxX - window.frame.width,
            y: aim.y < area.midY ? area.minY : area.maxY - window.frame.height
        )
    }

    /// Glides to the corner the window is heading for when released at `velocity`.
    private func glide(throwVelocity velocity: CGVector) {
        guard let window else { return }
        let aim = NSPoint(
            x: window.frame.midX + velocity.dx * Self.throwSeconds,
            y: window.frame.midY + velocity.dy * Self.throwSeconds
        )
        guard let target = restingOrigin(aimedAt: aim) else { return }
        glide(to: target, startingAt: velocity)
    }

    /// Glides to `target`. The motion is a critically damped spring that starts at `velocity`,
    /// so a throw's release carries into the glide and the window never overshoots its corner.
    private func glide(to target: NSPoint, startingAt velocity: CGVector) {
        guard let window else { return }
        stopGlide()
        glideTarget = target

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
                    self.restingCenter = NSPoint(x: window.frame.midX, y: window.frame.midY)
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
        glideTarget = nil
        // A flight off the screen that was cut short leaves the window part faded.
        window?.alphaValue = 1
    }
}
