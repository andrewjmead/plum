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
    @Published public var appearanceMode: AppearanceMode = .system
    @Published public var isFloating: Bool = false

    public var onSelectSlot: ((Int) -> Void)?
    public var onPresentMoreMenu: (() -> Void)?
}

/// Native macOS 26 Liquid Glass bottom overlay containing:
/// - Centered 40pt floating Liquid Glass dot dock (`GlassEffectContainer` + `.glassEffect(.regular, in: .capsule)`)
/// - Persistent active-note tinted selection pill sitting BEHIND the 7 dots so every dot stays 100% visible
///   at rest and while scrubbing across notes, smoothly gliding and snapping to the released slot
/// - Strict dot semantics: filled circle ONLY for notes with content; hollow ring for empty notes (even when active)
/// - Aligned 40x40 bottom-right full-circle clickable Liquid Glass "..." button opening a native macOS `NSMenu`
public struct PipLiquidGlassBottomBar: View {
    @ObservedObject var model: PipBottomBarModel

    private let segmentWidth: CGFloat = 34
    private let segmentHeight: CGFloat = 32
    private let dockPadding: CGFloat = 4
    private let dockHeight: CGFloat = 40
    private let dotDiameter: CGFloat = 11

    @State private var dragCenterX: CGFloat? = nil
    @State private var isDraggingPill: Bool = false
    @State private var hoveredIndex: Int? = nil

    private var dockWidth: CGFloat {
        CGFloat(NotePalette.slotCount) * segmentWidth + dockPadding * 2
    }

    private func centerX(for index: Int) -> CGFloat {
        dockPadding + (CGFloat(index) + 0.5) * segmentWidth
    }

    private var currentPillCenterX: CGFloat {
        if let dragX = dragCenterX {
            let minX = centerX(for: 0)
            let maxX = centerX(for: NotePalette.slotCount - 1)
            return min(max(dragX, minX), maxX)
        }
        return centerX(for: model.activeIndex)
    }

    private var activeDotColor: Color {
        NotePalette.palette(for: model.activeIndex).dotSwatch.swiftUIColor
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
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        .preferredColorScheme(model.appearanceMode.colorScheme)
    }

    // MARK: - Native macOS 26 Liquid Glass

    @available(macOS 26.0, *)
    private var modernLiquidGlassLayout: some View {
        GlassEffectContainer(spacing: 14) {
            ZStack {
                dockInteractiveContent
                    .glassEffect(.regular, in: .capsule)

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

            HStack {
                Spacer(minLength: 0)
                moreMenuButton(useNativeGlass: false)
            }
        }
    }

    // MARK: - 7-Dot Interactive Dock (Selection Pill Behind Dots, Never Covering Them)

    private var dockInteractiveContent: some View {
        let pillWidth: CGFloat = isDraggingPill ? 38 : segmentWidth
        let pillHeight: CGFloat = isDraggingPill ? 34 : segmentHeight
        let fillOpacity: Double = model.isDark
            ? (isDraggingPill ? 0.34 : 0.26)
            : (isDraggingPill ? 0.28 : 0.20)
        let borderOpacity: Double = model.isDark
            ? (isDraggingPill ? 0.80 : 0.65)
            : (isDraggingPill ? 0.72 : 0.52)

        return ZStack(alignment: .leading) {
            // Single persistent selection pill sitting BEHIND the 7 dots — never inserted/removed,
            // so it smoothly glides with drag and settles cleanly right onto the released slot.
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
                .frame(width: pillWidth, height: pillHeight)
                .position(x: currentPillCenterX, y: dockHeight / 2)
                .allowsHitTesting(false)
                // While scrubbing, the pill and its tint follow the pointer with no animation:
                // a spring restarted at every slot crossing leaves both trailing behind it.
                // Keyboard and click switches still glide.
                .animation(isDraggingPill ? nil : Self.settleSpring, value: model.activeIndex)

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
                    if isDraggingPill || movedEnough {
                        dragCenterX = locationX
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
                        dragCenterX = nil
                    }
                }
        )
        .animation(Self.settleSpring, value: model.activeIndex)
    }

    private static let settleSpring = Animation.interactiveSpring(response: 0.24, dampingFraction: 0.82)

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
                        lineWidth: isActive ? 2.1 : 1.75
                    )
                    .frame(width: dotDiameter, height: dotDiameter)
                    .scaleEffect(isActive ? (isDraggingPill ? 1.18 : 1.08) : 1.0)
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
