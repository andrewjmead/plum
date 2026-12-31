import AppKit
import Foundation
import PlumCore

/// Offscreen AppKit preview renderer invoked only when launching with `--render-preview <path>`.
/// Renders the real `PlumWindowController` hierarchy at 468×442 inside a 508×482 (`@2x`) canvas
/// for region-by-region visual verification in macOS CI.
@MainActor
public enum PlumPreviewRenderer {
    public static func renderPreview(to outputPath: String) -> Int32 {
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)

        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("plum-preview-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let defaultsSuite = "com.grabplum.preview.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: defaultsSuite) ?? .standard
        defer { UserDefaults.standard.removePersistentDomain(forName: defaultsSuite) }

        let prefs = AppPreferences(defaults: defaults)
        prefs.appearanceMode = .light
        prefs.selectedNoteIndex = 0
        prefs.fontChoice = .system
        prefs.fontSize = 14.5
        prefs.isFloating = false
        prefs.savedWindowFrame = NSRect(x: 0, y: 0, width: 468, height: 442)

        let store = LocalNoteStore(baseDirectory: tempDir)
        let repo = NoteRepository(store: store, deviceID: "preview", enableCloudSync: false, saveDebounceMilliseconds: 0)

        // Seed sample notes matching the Paraframe frame state (Notes 1, 2, 5 populated; Note 1 active).
        repo.updateNote(at: 0, document: samplePeopleDocument())
        repo.updateNote(at: 1, document: RichTextDocument(plainText: "Weekend errands"))
        repo.updateNote(at: 4, document: RichTextDocument(plainText: "Reading list"))

        let controller = PlumWindowController(
            repository: repo,
            preferences: prefs,
            updates: nil,
            onOpenSettings: {}
        )
        // Push the seeded documents into the pre-warmed editors.
        for idx in [0, 1, 4] {
            repo.externalNoteUpdateSubject.send(idx)
        }
        controller.selectNote(at: 0, focusEditor: false)

        // Let Combine / layout settle on the run loop.
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.15))

        let windowSize = NSSize(width: 468, height: 442)
        let frameSize = NSSize(width: 508, height: 482)
        let scale: CGFloat = 2.0

        let contentView = controller.snapshotContentView
        contentView.frame = NSRect(origin: .zero, size: windowSize)
        contentView.appearance = NSAppearance(named: .aqua)
        contentView.layoutSubtreeIfNeeded()
        if let tv = controller.activeTextView(), let lm = tv.layoutManager, let tc = tv.textContainer {
            lm.ensureLayout(for: tc)
        }
        contentView.displayIfNeeded()

        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: Int(frameSize.width * scale),
            pixelsHigh: Int(frameSize.height * scale),
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else {
            fputs("Failed to allocate bitmap rep\n", stderr)
            return 1
        }
        rep.size = frameSize

        guard let nsCtx = NSGraphicsContext(bitmapImageRep: rep) else {
            fputs("Failed to create graphics context\n", stderr)
            return 1
        }

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = nsCtx
        let cgCtx = nsCtx.cgContext

        // Draw soft desktop ambient gradient backdrop (508x482)
        drawAmbientWallpaper(in: cgCtx, size: frameSize)

        // Window rounded rect shadow & clipping (using macOS Tahoe toolbar-window 26pt radius for preview framing)
        let winRect = CGRect(x: 20, y: 20, width: windowSize.width, height: windowSize.height)
        let winPath = CGPath(roundedRect: winRect, cornerWidth: 26, cornerHeight: 26, transform: nil)

        let colors = NotePalette.palette(for: prefs.selectedNoteIndex).light
        cgCtx.saveGState()
        cgCtx.setShadow(
            offset: CGSize(width: 0, height: -12),
            blur: 24,
            color: colors.glassShadowTint.nsColor.withAlphaComponent(0.28).cgColor
        )
        cgCtx.setFillColor(colors.canvasBackground.nsColor.withAlphaComponent(0.78).cgColor)
        cgCtx.addPath(winPath)
        cgCtx.fillPath()
        cgCtx.restoreGState()

        // Render the actual live AppKit view hierarchy clipped to the window rect
        cgCtx.saveGState()
        cgCtx.addPath(winPath)
        cgCtx.clip()
        cgCtx.translateBy(x: winRect.origin.x, y: winRect.origin.y)

        if let viewRep = contentView.bitmapImageRepForCachingDisplay(in: contentView.bounds) {
            contentView.cacheDisplay(in: contentView.bounds, to: viewRep)
            if let cgImg = viewRep.cgImage {
                cgCtx.draw(cgImg, in: CGRect(origin: .zero, size: windowSize))
            }
        }
        cgCtx.restoreGState()

        // Outer subtle window rim
        cgCtx.setStrokeColor(NSColor.black.withAlphaComponent(0.14).cgColor)
        cgCtx.setLineWidth(0.5)
        cgCtx.addPath(winPath)
        cgCtx.strokePath()

        NSGraphicsContext.restoreGraphicsState()

        guard let pngData = rep.representation(using: .png, properties: [:]) else {
            fputs("Failed to encode PNG\n", stderr)
            return 1
        }

        let outURL = URL(fileURLWithPath: outputPath)
        do {
            try FileManager.default.createDirectory(at: outURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try pngData.write(to: outURL, options: [.atomic])
            print("Rendered 508x482 (@2x) preview to \(outputPath)")
            return 0
        } catch {
            fputs("Failed writing preview PNG: \(error)\n", stderr)
            return 1
        }
    }

    private static func drawAmbientWallpaper(in ctx: CGContext, size: NSSize) {
        let rect = CGRect(origin: .zero, size: size)
        ctx.setFillColor(NSColor(srgbRed: 244/255, green: 234/255, blue: 216/255, alpha: 1.0).cgColor)
        ctx.fill(rect)

        let cs = CGColorSpaceCreateDeviceRGB()
        let blobs: [(CGPoint, CGFloat, NSColor)] = [
            (CGPoint(x: size.width * 0.12, y: size.height * 0.82), size.width * 0.65, NSColor(srgbRed: 1.0, green: 217/255, blue: 138/255, alpha: 0.9)),
            (CGPoint(x: size.width * 0.92, y: size.height * 0.88), size.width * 0.60, NSColor(srgbRed: 1.0, green: 179/255, blue: 161/255, alpha: 0.85)),
            (CGPoint(x: size.width * 0.80, y: size.height * 0.05), size.width * 0.70, NSColor(srgbRed: 159/255, green: 195/255, blue: 1.0, alpha: 0.85)),
            (CGPoint(x: size.width * 0.08, y: size.height * 0.05), size.width * 0.60, NSColor(srgbRed: 199/255, green: 181/255, blue: 1.0, alpha: 0.85))
        ]
        for (center, radius, color) in blobs {
            let colors = [color.cgColor, color.withAlphaComponent(0).cgColor] as CFArray
            if let grad = CGGradient(colorsSpace: cs, colors: colors, locations: [0, 1]) {
                ctx.drawRadialGradient(grad, startCenter: center, startRadius: 0, endCenter: center, endRadius: radius, options: [])
            }
        }
    }

    private static func samplePeopleDocument() -> RichTextDocument {
        let lines = [
            "People",
            "Eli - Weed business from California",
            "Dennis, Emily, and Mabel",
            "Cathrine - End of the block where Jean lived.",
            "Danny and Nathan - Gay couple.",
            "Shane - PHP X Philly Magic the Gathering Company",
            "Ben - PHP X NYC Comic book app",
            "Kirtan, Avi, Nikki - Around corner on Ellsworth",
            "Eryn - Bok Fringe salon"
        ]
        let fullText = lines.joined(separator: "\n")
        let ns = fullText as NSString

        var spans: [FormatSpan] = []
        func add(_ target: String, _ styles: TextStyleFlags) {
            let r = ns.range(of: target)
            if r.location != NSNotFound {
                spans.append(FormatSpan(location: r.location, length: r.length, styles: styles))
            }
        }

        add("People", [.heading])
        for name in ["Eli", "Dennis", "Emily", "Mabel", "Cathrine", "Danny", "Nathan", "Shane", "Ben", "Kirtan", "Avi", "Nikki -", "Eryn"] {
            add(name, [.bold])
        }
        return RichTextDocument(plainText: fullText, spans: spans).normalized()
    }
}
