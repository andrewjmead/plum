import AppKit
import SwiftUI

/// Transparent NSHostingView wrapper that lets clicks outside the dock and "..." circle
/// pass straight through to the underlying text editor (and never drags the window).
public final class PlumBottomBarHostingView: NSHostingView<PlumLiquidGlassBottomBar> {
    public override var mouseDownCanMoveWindow: Bool { false }

    public override func hitTest(_ point: NSPoint) -> NSView? {
        let local = convert(point, from: superview)
        guard bounds.contains(local) else { return nil }

        let metrics = PlumBottomBarMetrics(size: rootView.model.interfaceSize)
        let dockWidth = metrics.dockWidth
        let dockHeight = metrics.dockHeight
        let bottomInset = PlumBottomBarMetrics.edgeInset
        let trailingInset = PlumBottomBarMetrics.edgeInset

        let dockRect = NSRect(
            x: (bounds.width - dockWidth) / 2.0 + metrics.dockOffset(inWindowOfWidth: bounds.width) - 4,
            y: bottomInset - 4,
            width: dockWidth + 8,
            height: dockHeight + 8
        )
        let moreRect = NSRect(
            x: bounds.width - trailingInset - dockHeight - 4,
            y: bottomInset - 4,
            width: dockHeight + 8,
            height: dockHeight + 8
        )

        if dockRect.contains(local) || moreRect.contains(local) {
            return super.hitTest(point)
        }
        return nil
    }
}
