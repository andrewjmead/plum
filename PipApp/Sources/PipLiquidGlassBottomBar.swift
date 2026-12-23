import AppKit
import Combine
import Foundation
import PipCore
import SwiftUI

/// Observable bridge feeding live note/theme state into the SwiftUI Liquid Glass bottom bar.
@MainActor
public final class PipBottomBarModel: ObservableObject {
    @Published public var activeIndex: Int = 0
    @Published public var notes: [NoteRecord] = NoteRecord.defaultCollection()
    @Published public var colors: NoteThemeColors = NotePalette.palette(for: 0).light
    @Published public var isDark: Bool = false
    @Published public var isFloating: Bool = false

    public var onSelectSlot: ((Int) -> Void)?
    public var onPresentMoreMenu: (() -> Void)?
}

/// Native macOS 26 Liquid Glass bottom overlay containing:
/// - Centered 40pt floating Liquid Glass dot dock (`GlassEffectContainer` + `.glassEffect(.regular, in: .capsule)`
///   applied directly around the 7 flat dots so the glass sits behind the dots, never over them)
/// - Interactive draggable Liquid Glass lens that lifts, expands, and glides across the 7 dots while scrubbing
/// - Aligned 40x40 bottom-right full-circle clickable Liquid Glass "..." button opening a native macOS `NSMenu`
public struct PipLiquidGlassBottomBar: View {
    @ObservedObject var model: PipBottomBarModel

    private let segmentWidth: CGFloat = 34
    private let segmentHeight: CGFloat = 32
    private let dockPadding: CGFloat = 4
    private let dockHeight: CGFloat = 40
    private let dotDiameter: CGFloat = 11

    @State private var dragCenterX: CGFloat? = nil
    @State private var isDraggingLens: Bool = false
    @State private var hoveredIndex: Int? = nil

    private var dockWidth: CGFloat {
        CGFloat(NotePalette.slotCount) * segmentWidth + dockPadding * 2
    }

    private func centerX(for index: Int) -> CGFloat {
        dockPadding + (CGFloat(index) + 0.5) * segmentWidth
    }

    private var currentLensCenterX: CGFloat {
        if let dragX = dragCenterX {
            let minX = centerX(for: 0) - 4
            let maxX = centerX(for: NotePalette.slotCount - 1) + 4
            return min(max(dragX, minX), maxX)
        }
        return centerX(for: model.activeIndex)
    }

    public var body: some View {
        ZStack(alignment: .bottom) {
            if #available(macOS 26.0, *) {
                modernLiquidGlassLayout
            } else {
                legacyMaterialLayout
            }
        }
        .padding(.bottom, 14)
        .padding(.horizontal, 14)
        .frame(maxWidth: .infinity, alignment: .bottom)
    }

    // MARK: - Native macOS 26 Liquid Glass

    @available(macOS 26.0, *)
    private var modernLiquidGlassLayout: some View {
        GlassEffectContainer(spacing: 14) {
            ZStack {
                dockInteractiveContent
                    .glassEffect(.regular, in: .capsule)
                    .overlay {
                        if isDraggingLens {
                            Color.clear
                                .frame(width: 46, height: 38)
                                .glassEffect(.clear.interactive(), in: .capsule)
                                .position(x: currentLensCenterX, y: dockHeight / 2)
                                .allowsHitTesting(false)
                                .transition(.scale(scale: 0.88).combined(with: .opacity))
                        }
                    }

                HStack {
                    Spacer(minLength: 0)
                    moreMenuButton(useNativeGlass: true)
                }
            }
        }
    }

    // MARK: - macOS 14–15 Material Fallback

    private var legacyMaterialLayout: some View {
        ZStack {
            dockInteractiveContent
                .background(.ultraThinMaterial, in: Capsule())
                .overlay(Capsule().strokeBorder(.white.opacity(model.isDark ? 0.14 : 0.65), lineWidth: 0.75))
                .overlay {
                    if isDraggingLens {
                        Capsule()
                            .fill(.ultraThinMaterial)
                            .overlay(
                                Capsule()
                                    .strokeBorder(Color.white.opacity(model.isDark ? 0.30 : 0.85), lineWidth: 1)
                            )
                            .frame(width: 46, height: 38)
                            .position(x: currentLensCenterX, y: dockHeight / 2)
                            .allowsHitTesting(false)
                    }
                }

            HStack {
                Spacer(minLength: 0)
                moreMenuButton(useNativeGlass: false)
            }
        }
    }

    // MARK: - 7-Dot Interactive Dock Content (Rendered ON TOP of Liquid Glass)

    private var dockInteractiveContent: some View {
        ZStack(alignment: .leading) {
            // Subtle resting selection pill inside the glass dock (fades out while the clear lens lifts)
            if !isDraggingLens {
                Capsule()
                    .fill(model.isDark ? Color.white.opacity(0.16) : Color.white.opacity(0.56))
                    .frame(width: segmentWidth, height: segmentHeight)
                    .position(x: currentLensCenterX, y: dockHeight / 2)
                    .allowsHitTesting(false)
            }

            // Seven flat colored dot indicators
            HStack(spacing: 0) {
                ForEach(0..<NotePalette.slotCount, id: \.self) { idx in
                    dotSegmentView(for: idx)
                        .frame(width: segmentWidth, height: segmentHeight)
                        .contentShape(Rectangle())
                        .onHover { hovering in
                            hoveredIndex = hovering ? idx : (hoveredIndex == idx ? nil : hoveredIndex)
                        }
                        .help(tooltip(for: idx))
                }
            }
            .padding(dockPadding)
        }
        .frame(width: dockWidth, height: dockHeight)
        .contentShape(Capsule())
        .gesture(
            DragGesture(minimumDistance: 0, coordinateSpace: .local)
                .onChanged { value in
                    let locationX = value.location.x
                    let movedEnough = abs(value.translation.width) > 3 || abs(value.translation.height) > 3
                    if movedEnough && !isDraggingLens {
                        withAnimation(.interactiveSpring(response: 0.22, dampingFraction: 0.76)) {
                            isDraggingLens = true
                        }
                    }
                    dragCenterX = locationX
                    let targetIndex = slotIndex(forLocalX: locationX)
                    if targetIndex != model.activeIndex {
                        model.onSelectSlot?(targetIndex)
                    }
                }
                .onEnded { value in
                    let targetIndex = slotIndex(forLocalX: value.location.x)
                    if targetIndex != model.activeIndex {
                        model.onSelectSlot?(targetIndex)
                    }
                    withAnimation(.interactiveSpring(response: 0.26, dampingFraction: 0.78)) {
                        isDraggingLens = false
                        dragCenterX = nil
                    }
                }
        )
        .animation(.interactiveSpring(response: 0.24, dampingFraction: 0.80), value: model.activeIndex)
    }

    @ViewBuilder
    private func dotSegmentView(for idx: Int) -> some View {
        let note = idx < model.notes.count ? model.notes[idx] : NoteRecord(index: idx)
        let palette = NotePalette.palette(for: idx)
        let isActive = (idx == model.activeIndex)
        let hasContent = !note.isEmpty
        let isHovered = (hoveredIndex == idx) && !isActive && !isDraggingLens

        ZStack {
            if isHovered {
                Capsule()
                    .fill(model.isDark ? Color.white.opacity(0.08) : Color.black.opacity(0.05))
            }

            if isActive || hasContent {
                Circle()
                    .fill(palette.dotSwatch.swiftUIColor)
                    .frame(width: dotDiameter, height: dotDiameter)
                    .scaleEffect(isDraggingLens && isActive ? 1.15 : 1.0)
            } else {
                Circle()
                    .strokeBorder(
                        palette.dotSwatch.swiftUIColor.opacity(isHovered ? 1.0 : 0.85),
                        lineWidth: 1.75
                    )
                    .frame(width: dotDiameter, height: dotDiameter)
            }
        }
    }

    // MARK: - Full-Circle 40x40 Clickable Liquid Glass "..." Button

    @ViewBuilder
    private func moreMenuButton(useNativeGlass: Bool) -> some View {
        let button = Button {
            model.onPresentMoreMenu?()
        } label: {
            ZStack(alignment: .topTrailing) {
                Color.clear
                Image(systemName: "ellipsis")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(model.colors.glassIconTint.swiftUIColor)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                if model.isFloating {
                    Circle()
                        .fill(model.colors.caretColor.swiftUIColor)
                        .frame(width: 5, height: 5)
                        .padding(.top, 7)
                        .padding(.trailing, 7)
                }
            }
            .frame(width: dockHeight, height: dockHeight)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .frame(width: dockHeight, height: dockHeight)
        .contentShape(Circle())
        .help(model.isFloating ? "Pin, Settings, Close (Floating)" : "Pin, Settings, Close")

        if #available(macOS 26.0, *), useNativeGlass {
            button
                .glassEffect(.regular.interactive(), in: .circle)
        } else {
            button
                .background(.ultraThinMaterial, in: Circle())
                .overlay(Circle().strokeBorder(.white.opacity(model.isDark ? 0.14 : 0.65), lineWidth: 0.75))
        }
    }

    private func slotIndex(forLocalX x: CGFloat) -> Int {
        let raw = Int(floor((x - dockPadding) / segmentWidth))
        return max(0, min(NotePalette.slotCount - 1, raw))
    }

    private func tooltip(for idx: Int) -> String {
        let note = idx < model.notes.count ? model.notes[idx] : NoteRecord(index: idx)
        let palette = NotePalette.palette(for: idx)
        let preview = note.document.firstLinePreview(maxLength: 32)
        if preview.isEmpty {
            return "\(palette.name) — ⌘\(idx + 1)"
        }
        return "\(preview)  (⌘\(idx + 1))"
    }
}

/// Transparent NSHostingView wrapper that lets clicks outside the dock and "..." circle
/// pass straight through to the underlying text editor (and never drags the window).
public final class PipBottomBarHostingView: NSHostingView<PipLiquidGlassBottomBar> {
    public override var mouseDownCanMoveWindow: Bool { false }

    public override func hitTest(_ point: NSPoint) -> NSView? {
        let local = convert(point, from: superview)
        guard bounds.contains(local) else { return nil }

        let dockWidth: CGFloat = 246
        let dockHeight: CGFloat = 40
        let bottomInset: CGFloat = 14
        let trailingInset: CGFloat = 14

        let dockRect = NSRect(
            x: (bounds.width - dockWidth) / 2.0 - 4,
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
