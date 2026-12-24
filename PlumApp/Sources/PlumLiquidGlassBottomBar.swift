import AppKit
import Combine
import Foundation
import PlumCore
import SwiftUI

/// Observable bridge feeding live note/theme state into the SwiftUI Liquid Glass bottom bar.
@MainActor
public final class PlumBottomBarModel: ObservableObject {
    @Published public var activeIndex: Int = 0
    @Published public var notes: [NoteRecord] = NoteRecord.defaultCollection()
    @Published public var colors: NoteThemeColors = NotePalette.palette(for: 0).light
    @Published public var isDark: Bool = false
    @Published public var appearanceMode: AppearanceMode = .system
    @Published public var interfaceSize: InterfaceSize = .normal

    public var onSelectSlot: ((Int) -> Void)?
    public var onPresentMoreMenu: (() -> Void)?
}

/// Native macOS 26 Liquid Glass bottom overlay containing:
/// - Centered floating Liquid Glass dot dock, 40pt tall at the Normal interface size (`GlassEffectContainer` + `.glassEffect(.regular, in: .capsule)`)
/// - Persistent active-note tinted selection pill sitting BEHIND the 7 dots so every dot stays 100% visible
///   at rest and while scrubbing across notes, smoothly gliding and snapping to the released slot
/// - Strict dot semantics: filled circle ONLY for notes with content; hollow ring for empty notes (even when active)
/// - Aligned bottom-right full-circle clickable Liquid Glass "..." button, as tall as the dock, opening a native macOS `NSMenu`
public struct PlumLiquidGlassBottomBar: View {
    @ObservedObject var model: PlumBottomBarModel

    @State private var isDraggingPill: Bool = false
    @State private var hoveredIndex: Int? = nil

    private var metrics: PlumBottomBarMetrics { PlumBottomBarMetrics(size: model.interfaceSize) }
    private var segmentWidth: CGFloat { metrics.segmentWidth }
    private var segmentHeight: CGFloat { metrics.segmentHeight }
    private var dockPadding: CGFloat { metrics.dockPadding }
    private var dockHeight: CGFloat { metrics.dockHeight }
    private var dockWidth: CGFloat { metrics.dockWidth }
    private var dotDiameter: CGFloat { metrics.scaled(11) }

    private func centerX(for index: Int) -> CGFloat {
        dockPadding + (CGFloat(index) + 0.5) * segmentWidth
    }

    private var activeDotColor: Color {
        NotePalette.palette(for: model.activeIndex).dotSwatch.swiftUIColor
    }

    public var body: some View {
        GeometryReader { proxy in
            // The dock sits in the middle of the window until the "..." button would close
            // in on it, then moves left to keep its distance.
            let dockOffset = metrics.dockOffset(inWindowOfWidth: proxy.size.width)
            ZStack(alignment: .bottom) {
                if #available(macOS 26.0, *) {
                    modernLiquidGlassLayout(dockOffset: dockOffset)
                } else {
                    legacyMaterialLayout(dockOffset: dockOffset)
                }
            }
            .padding(.bottom, PlumBottomBarMetrics.edgeInset)
            .padding(.horizontal, PlumBottomBarMetrics.edgeInset)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        }
        .preferredColorScheme(model.appearanceMode.colorScheme)
    }

    // MARK: - Native macOS 26 Liquid Glass

    @available(macOS 26.0, *)
    private func modernLiquidGlassLayout(dockOffset: CGFloat) -> some View {
        GlassEffectContainer(spacing: PlumBottomBarMetrics.edgeInset) {
            ZStack {
                dockInteractiveContent
                    .glassEffect(.regular, in: .capsule)
                    .offset(x: dockOffset)

                HStack {
                    Spacer(minLength: 0)
                    moreMenuButton(useNativeGlass: true)
                }
            }
        }
    }

    // MARK: - macOS 14–15 Material Fallback

    private func legacyMaterialLayout(dockOffset: CGFloat) -> some View {
        ZStack {
            dockInteractiveContent
                .background(.ultraThinMaterial, in: Capsule())
                .overlay(Capsule().strokeBorder(.white.opacity(model.isDark ? 0.14 : 0.65), lineWidth: 0.75))
                .offset(x: dockOffset)

            HStack {
                Spacer(minLength: 0)
                moreMenuButton(useNativeGlass: false)
            }
        }
    }

    // MARK: - 7-Dot Interactive Dock (Selection Pill Behind Dots, Never Covering Them)

    private var dockInteractiveContent: some View {
        let pillWidth: CGFloat = isDraggingPill ? metrics.scaled(38) : segmentWidth
        let pillHeight: CGFloat = isDraggingPill ? metrics.scaled(34) : segmentHeight
        let fillOpacity: Double = model.isDark
            ? (isDraggingPill ? 0.34 : 0.26)
            : (isDraggingPill ? 0.28 : 0.20)
        let borderOpacity: Double = model.isDark
            ? (isDraggingPill ? 0.80 : 0.65)
            : (isDraggingPill ? 0.72 : 0.52)

        return ZStack(alignment: .leading) {
            // Single persistent selection pill sitting BEHIND the 7 dots — never inserted/removed.
            // It always rests on a dot: while scrubbing it snaps to the dot nearest the pointer,
            // quickly enough to keep up with a fast drag.
            selectionPill(fillOpacity: fillOpacity, borderOpacity: borderOpacity)
                .frame(width: pillWidth, height: pillHeight)
                .position(x: centerX(for: model.activeIndex), y: dockHeight / 2)
                .allowsHitTesting(false)
                .animation(isDraggingPill ? Self.snapSpring : Self.settleSpring, value: model.activeIndex)

            // Seven flat colored dot indicators rendered crisp ON TOP of the selection pill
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
                    if movedEnough && !isDraggingPill {
                        withAnimation(.interactiveSpring(response: 0.20, dampingFraction: 0.80)) {
                            isDraggingPill = true
                        }
                    }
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
                    withAnimation(.interactiveSpring(response: 0.24, dampingFraction: 0.82)) {
                        isDraggingPill = false
                    }
                }
        )
        .animation(Self.settleSpring, value: model.activeIndex)
    }

    private static let settleSpring = Animation.interactiveSpring(response: 0.24, dampingFraction: 0.82)
    private static let snapSpring = Animation.interactiveSpring(response: 0.12, dampingFraction: 0.80)

    /// The handle that marks the active note: a lens of Liquid Glass in the note's color on
    /// macOS 26, a tinted capsule before that.
    @ViewBuilder
    private func selectionPill(fillOpacity: Double, borderOpacity: Double) -> some View {
        if #available(macOS 26.0, *) {
            // Glass set inside the dock's own glass draws only its tint, so the rim light,
            // the sheen across the top, and the colored glow that make it read as a bead of
            // glass are drawn here.
            let rimLight = Color.white.opacity(model.isDark ? 0.45 : 0.95)
            let sheen = Color.white.opacity(model.isDark ? 0.16 : 0.42)
            Color.clear
                .glassEffect(.regular.tint(activeDotColor.opacity(fillOpacity)), in: .capsule)
                .overlay(
                    Capsule(style: .circular)
                        .fill(LinearGradient(colors: [sheen, .clear], startPoint: .top, endPoint: .center))
                        .padding(1.5)
                )
                .overlay(
                    Capsule(style: .circular)
                        .strokeBorder(
                            LinearGradient(
                                colors: [rimLight, activeDotColor.opacity(borderOpacity * 0.6)],
                                startPoint: .top,
                                endPoint: .bottom
                            ),
                            lineWidth: 1
                        )
                )
                .shadow(
                    color: activeDotColor.opacity(isDraggingPill ? 0.38 : 0.22),
                    radius: isDraggingPill ? 5 : 2.5,
                    y: isDraggingPill ? 1.5 : 0.75
                )
        } else {
            Capsule(style: .circular)
                .fill(activeDotColor.opacity(fillOpacity))
                .overlay(
                    Capsule(style: .circular)
                        .strokeBorder(activeDotColor.opacity(borderOpacity), lineWidth: 1.25)
                )
                .shadow(
                    color: activeDotColor.opacity(isDraggingPill ? 0.28 : 0.12),
                    radius: isDraggingPill ? 5 : 2,
                    y: isDraggingPill ? 1.5 : 0.5
                )
        }
    }

    @ViewBuilder
    private func dotSegmentView(for idx: Int) -> some View {
        let note = idx < model.notes.count ? model.notes[idx] : NoteRecord(index: idx)
        let palette = NotePalette.palette(for: idx)
        let isActive = (idx == model.activeIndex)
        let hasContent = !note.isEmpty
        let isHovered = (hoveredIndex == idx) && !isActive && !isDraggingPill

        ZStack {
            if isHovered {
                Capsule()
                    .fill(model.isDark ? Color.white.opacity(0.08) : Color.black.opacity(0.05))
            }

            // Filled dot is strictly reserved for notes with content;
            // empty notes ALWAYS stay hollow rings even when selected.
            if hasContent {
                Circle()
                    .fill(palette.dotSwatch.swiftUIColor)
                    .frame(width: dotDiameter, height: dotDiameter)
                    .scaleEffect(isActive ? (isDraggingPill ? 1.18 : 1.08) : 1.0)
            } else {
                Circle()
                    .strokeBorder(
                        palette.dotSwatch.swiftUIColor.opacity(isActive ? 1.0 : (isHovered ? 0.95 : 0.82)),
                        lineWidth: (isActive ? 2.1 : 1.75) * metrics.scale
                    )
                    .frame(width: dotDiameter, height: dotDiameter)
                    .scaleEffect(isActive ? (isDraggingPill ? 1.18 : 1.08) : 1.0)
            }
        }
    }

    // MARK: - Full-Circle Clickable Liquid Glass "..." Button

    @ViewBuilder
    private func moreMenuButton(useNativeGlass: Bool) -> some View {
        let button = Button {
            model.onPresentMoreMenu?()
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: metrics.scaled(15), weight: .semibold))
                .foregroundStyle(model.colors.glassIconTint.swiftUIColor)
                .frame(width: dockHeight, height: dockHeight)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .frame(width: dockHeight, height: dockHeight)
        .contentShape(Circle())
        .help("Float Window, Settings, Close")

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

/// Where the bottom bar's two pieces sit and how large they are at an interface size, for
/// the SwiftUI view and the AppKit code around it.
public struct PlumBottomBarMetrics {
    /// The bar's distance from the window's bottom and side edges. The same at every size.
    public static let edgeInset: CGFloat = 14
    /// The least space kept between the dock and the "..." button.
    public static let dockToButtonGap: CGFloat = edgeInset

    public let scale: CGFloat

    public init(size: InterfaceSize) {
        scale = size.scale
    }

    /// A Normal-size length at this size, on a half-point so it stays sharp on a Retina display.
    public func scaled(_ length: CGFloat) -> CGFloat {
        (length * scale * 2).rounded() / 2
    }

    /// One note's slot in the dock.
    public var segmentWidth: CGFloat { scaled(34) }
    public var segmentHeight: CGFloat { scaled(32) }
    /// The space around the slots inside the dock.
    public var dockPadding: CGFloat { (dockHeight - segmentHeight) / 2 }
    /// Also the diameter of the "..." button.
    public var dockHeight: CGFloat { scaled(40) }
    public var dockWidth: CGFloat { CGFloat(NotePalette.slotCount) * segmentWidth + dockPadding * 2 }

    /// The narrowest window in which the dock can sit in the middle and still keep its gap
    /// from the "..." button.
    public var centeredDockMinimumWidth: CGFloat {
        dockWidth + 2 * (Self.dockToButtonGap + dockHeight + Self.edgeInset)
    }

    /// The narrowest window: at the Normal size, the dock has moved left until it is as far
    /// from the window's left edge as the "..." button is from the right one. The Small size
    /// keeps the same limit and has room to spare.
    public static let minimumWindowWidth: CGFloat = {
        let normal = PlumBottomBarMetrics(size: .normal)
        return edgeInset + normal.dockWidth + dockToButtonGap + normal.dockHeight + edgeInset
    }()

    /// How far the dock sits from the middle of a window this wide: zero while there is room
    /// to center it, negative (leftward) below that, so the "..." button never comes closer
    /// than `dockToButtonGap`.
    public func dockOffset(inWindowOfWidth width: CGFloat) -> CGFloat {
        min(0, (width - centeredDockMinimumWidth) / 2)
    }
}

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
