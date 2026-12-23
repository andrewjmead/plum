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
    @Published public var floatingShortcutLabel: String = ""

    public var onSelectSlot: ((Int) -> Void)?
    public var onToggleFloating: (() -> Void)?
    public var onOpenSettings: (() -> Void)?
    public var onCloseWindow: (() -> Void)?
}

/// Native macOS 26 Liquid Glass bottom overlay containing:
/// - Centered 40pt floating Liquid Glass dot dock (`GlassEffectContainer` + `.glassEffect`)
///   with an interactive draggable Liquid Glass lens that lifts, expands, and glides across
///   the 7 dots while scrubbing — switching notes live like iOS/macOS 26 Liquid Glass controls
/// - Aligned 40x40 bottom-right circular Liquid Glass "..." menu (Float on Top, Settings, Close)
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
                dockView(useNativeGlass: true)

                HStack {
                    Spacer(minLength: 0)
                    moreMenuControl(useNativeGlass: true)
                }
            }
        }
    }

    // MARK: - macOS 14–15 Material Fallback

    private var legacyMaterialLayout: some View {
        ZStack {
            dockView(useNativeGlass: false)

            HStack {
                Spacer(minLength: 0)
                moreMenuControl(useNativeGlass: false)
            }
        }
    }

    // MARK: - 7-Dot Interactive Dock + Draggable Liquid Glass Lens

    @ViewBuilder
    private func dockView(useNativeGlass: Bool) -> some View {
        let lensX = currentLensCenterX

        ZStack(alignment: .leading) {
            // 1. Real Liquid Glass outer dock capsule
            if #available(macOS 26.0, *), useNativeGlass {
                Color.clear
                    .frame(width: dockWidth, height: dockHeight)
                    .glassEffect(.regular, in: .capsule)
            } else {
                Capsule()
                    .fill(.ultraThinMaterial)
                    .overlay(Capsule().strokeBorder(.white.opacity(model.isDark ? 0.14 : 0.65), lineWidth: 0.75))
                    .frame(width: dockWidth, height: dockHeight)
            }

            // 2. Resting selection pill inside the glass dock (fades out as the clear glass lens lifts)
            if !isDraggingLens {
                Capsule()
                    .fill(model.isDark ? Color.white.opacity(0.18) : Color.white.opacity(0.66))
                    .overlay(
                        Capsule()
                            .strokeBorder(
                                model.isDark ? Color.white.opacity(0.24) : Color.white.opacity(0.90),
                                lineWidth: 0.75
                            )
                    )
                    .frame(width: segmentWidth, height: segmentHeight)
                    .position(x: lensX, y: dockHeight / 2)
                    .allowsHitTesting(false)
            }

            // 3. Seven flat dot targets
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

            // 4. Lifted interactive clear Liquid Glass lens while scrubbing across dots (unclipped!)
            if isDraggingLens {
                draggableGlassLens(width: 46, height: 38, useNativeGlass: useNativeGlass)
                    .position(x: lensX, y: dockHeight / 2)
                    .allowsHitTesting(false)
                    .transition(.scale(scale: 0.86).combined(with: .opacity))
            }
        }
        .frame(width: dockWidth, height: dockHeight)
        .contentShape(Capsule())
        .gesture(
            DragGesture(minimumDistance: 0, coordinateSpace: .local)
                .onChanged { value in
                    let locationX = value.location.x
                    if !isDraggingLens {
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
    private func draggableGlassLens(width: CGFloat, height: CGFloat, useNativeGlass: Bool) -> some View {
        if #available(macOS 26.0, *), useNativeGlass {
            Color.clear
                .frame(width: width, height: height)
                .glassEffect(.clear.interactive(), in: .capsule)
        } else {
            Capsule()
                .fill(.ultraThinMaterial)
                .overlay(
                    Capsule()
                        .strokeBorder(Color.white.opacity(model.isDark ? 0.30 : 0.85), lineWidth: 1)
                )
                .frame(width: width, height: height)
        }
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

    // MARK: - Bottom-Right Circular Liquid Glass "..." Menu

    @ViewBuilder
    private func moreMenuControl(useNativeGlass: Bool) -> some View {
        let baseMenu = Menu {
            Toggle(isOn: Binding(
                get: { model.isFloating },
                set: { _ in model.onToggleFloating?() }
            )) {
                Label(
                    model.floatingShortcutLabel.isEmpty
                        ? "Float on Top"
                        : "Float on Top (\(model.floatingShortcutLabel))",
                    systemImage: model.isFloating ? "pin.fill" : "pin"
                )
            }

            Button {
                model.onOpenSettings?()
            } label: {
                Label("Settings…", systemImage: "gearshape")
            }

            Divider()

            Button {
                model.onCloseWindow?()
            } label: {
                Label("Close", systemImage: "xmark")
            }
        } label: {
            ZStack(alignment: .topTrailing) {
                Image(systemName: "ellipsis")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(model.colors.glassIconTint.swiftUIColor)
                    .frame(width: dockHeight, height: dockHeight)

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
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .frame(width: dockHeight, height: dockHeight)
        .help(model.isFloating ? "Pin, Settings, Close (Floating)" : "Pin, Settings, Close")

        if #available(macOS 26.0, *), useNativeGlass {
            baseMenu
                .glassEffect(.regular.interactive(), in: .circle)
        } else {
            baseMenu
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
