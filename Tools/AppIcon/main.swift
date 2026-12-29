// Draws Plum's app icon and writes every size the asset catalog needs.
//
//   swiftc Tools/AppIcon/main.swift Packages/PlumCore/Sources/PlumCore/NotePalette.swift -o /tmp/plum-appicon
//   /tmp/plum-appicon PlumApp/Resources/Assets.xcassets/AppIcon.appiconset
//   /tmp/plum-appicon --ios PlumiOS/Resources/Assets.xcassets/AppIcon.appiconset
//
// With --ios it writes the one 1024 px image an iOS app needs: the same drawing with the tile
// filling the whole square, because iOS rounds the corners and adds the shadow itself.
//
// The icon is Plum's seven notes as a stack of paper on a cream tile: the Sage note on top with a
// heading and three lines of text, and the other six fanned out behind it, running off the tile's
// edges. Every note colour comes from NotePalette, so the icon follows the app's palette.

import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

// MARK: - Geometry

let isForIOS = CommandLine.arguments.dropFirst().first == "--ios"

/// macOS icon grid: an 824 pt tile centred on a 1024 pt canvas, which leaves room for its shadow.
/// The iOS icon is the tile alone, square, filling the canvas.
let canvasSide: CGFloat = 1024
let tileFrame = isForIOS ? CGRect(x: 0, y: 0, width: canvasSide, height: canvasSide) : CGRect(x: 100, y: 100, width: 824, height: 824)
let tileCornerRadius: CGFloat = isForIOS ? 0 : 185

/// Everything inside the tile is laid out on a 640-unit square, then scaled to the tile.
let artSide: CGFloat = 640
let sheetFrame = CGRect(x: 100, y: 104, width: 440, height: 440)
let sheetCornerRadius: CGFloat = 60
/// The fanned sheets turn about a point below the stack, so they spread like a hand of cards.
let fanPivot = CGPoint(x: sheetFrame.midX, y: sheetFrame.minY + sheetFrame.height * 1.4)
/// Degrees for notes 1 to 6, back to front. Positive is clockwise.
let fanAngles: [CGFloat] = [-27, 27, -18, 18, -9, 9]

let headerBandHeight: CGFloat = 86
let textInset: CGFloat = 50
/// Top edge, width, and height of the heading and the three body lines, measured from the sheet.
let headingLine = (top: CGFloat(150), width: CGFloat(160), height: CGFloat(30))
let bodyLines: [(top: CGFloat, width: CGFloat)] = [(214, 264), (258, 216), (302, 242)]
let bodyLineHeight: CGFloat = 22

// MARK: - Colors

let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!

extension PlumColor {
    func mixed(withWhite amount: Double) -> PlumColor {
        PlumColor(
            red: red + (1 - red) * amount,
            green: green + (1 - green) * amount,
            blue: blue + (1 - blue) * amount,
            alpha: alpha
        )
    }

    func cgColor(alpha: Double = 1) -> CGColor {
        CGColor(colorSpace: sRGB, components: [red, green, blue, self.alpha * alpha])!
    }
}

func gray(_ white: Double, alpha: Double) -> CGColor {
    CGColor(colorSpace: sRGB, components: [white, white, white, alpha])!
}

let sage = NotePalette.all[6]
/// Paper is a note's dot colour lightened: a third of the way to white for the fanned sheets, and
/// most of the way for the top note so its heading and text stand out.
let fannedSheetColors = NotePalette.all.prefix(6).map { $0.dotSwatch.mixed(withWhite: 1.0 / 3.0) }
let topPaperColors = [sage.dotSwatch.mixed(withWhite: 0.85), sage.dotSwatch.mixed(withWhite: 0.75)]
let inkColor = sage.dotSwatch
let sageShadow = sage.light.glassShadowTint
/// The tile is neutral cream, a colour only the icon uses, so all seven note colours read against it.
let tileColors = [
    PlumColor(hex: 0xFBFAF6), PlumColor(hex: 0xF1EFE8), PlumColor(hex: 0xE6E3DA)
]

// MARK: - Drawing helpers

func roundedRect(_ rect: CGRect, radius: CGFloat) -> CGPath {
    CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
}

func capsule(x: CGFloat, y: CGFloat, width: CGFloat, height: CGFloat) -> CGPath {
    roundedRect(CGRect(x: x, y: y, width: width, height: height), radius: height / 2)
}

extension CGContext {
    /// Fills `path` with a drop shadow given in the current, y-down coordinates. Core Graphics
    /// takes shadow offsets in device pixels and ignores the transform, so this converts them.
    func fill(_ path: CGPath, color: CGColor, shadowOffset: CGSize, shadowBlur: CGFloat, shadowColor: CGColor) {
        let device = CGSize(width: shadowOffset.width, height: shadowOffset.height).applying(ctm)
        let pixelsPerUnit = sqrt(abs(ctm.a * ctm.d - ctm.b * ctm.c))
        saveGState()
        setShadow(offset: device, blur: shadowBlur * pixelsPerUnit, color: shadowColor)
        addPath(path)
        setFillColor(color)
        fillPath()
        restoreGState()
    }

    func fill(_ path: CGPath, color: CGColor) {
        addPath(path)
        setFillColor(color)
        fillPath()
    }

    /// Fills the band between `outer` and `inner`.
    func fillRing(outer: CGPath, inner: CGPath, color: CGColor) {
        addPath(outer)
        addPath(inner)
        setFillColor(color)
        fillPath(using: .evenOdd)
    }

    func fillLinearGradient(in path: CGPath, colors: [CGColor], locations: [CGFloat], from start: CGPoint, to end: CGPoint) {
        guard let gradient = CGGradient(colorsSpace: sRGB, colors: colors as CFArray, locations: locations) else { return }
        saveGState()
        addPath(path)
        clip()
        drawLinearGradient(gradient, start: start, end: end, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        restoreGState()
    }
}

// MARK: - The icon

func drawTile(in context: CGContext) {
    let tile = roundedRect(tileFrame, radius: tileCornerRadius)
    if !isForIOS {
        context.fill(
            tile, color: tileColors[0].cgColor(),
            shadowOffset: CGSize(width: 0, height: 25), shadowBlur: 60, shadowColor: gray(0, alpha: 0.3)
        )
        context.fillRing(
            outer: roundedRect(tileFrame.insetBy(dx: -2, dy: -2), radius: tileCornerRadius + 2),
            inner: tile, color: gray(0, alpha: 0.1)
        )
    }

    // The gradient runs top to bottom, leaning 10 degrees to the right.
    let lean = 10 * CGFloat.pi / 180
    let direction = CGVector(dx: sin(lean), dy: cos(lean))
    let reach = tileFrame.width * (direction.dx + direction.dy) / 2
    let center = CGPoint(x: tileFrame.midX, y: tileFrame.midY)
    context.fillLinearGradient(
        in: tile, colors: tileColors.map { $0.cgColor() }, locations: [0, 0.55, 1],
        from: CGPoint(x: center.x - direction.dx * reach, y: center.y - direction.dy * reach),
        to: CGPoint(x: center.x + direction.dx * reach, y: center.y + direction.dy * reach)
    )
    // The light along the tile's rim. An iOS icon has no rim of its own to light.
    if !isForIOS {
        context.fillRing(
            outer: tile,
            inner: roundedRect(tileFrame.insetBy(dx: 2, dy: 2), radius: tileCornerRadius - 2),
            color: gray(1, alpha: 0.7)
        )
    }
}

func drawFannedSheet(color: PlumColor, degrees: CGFloat, in context: CGContext) {
    let sheet = roundedRect(sheetFrame, radius: sheetCornerRadius)
    context.saveGState()
    context.translateBy(x: fanPivot.x, y: fanPivot.y)
    context.rotate(by: degrees * .pi / 180)
    context.translateBy(x: -fanPivot.x, y: -fanPivot.y)

    context.fill(
        sheet, color: color.cgColor(),
        shadowOffset: CGSize(width: 0, height: 6), shadowBlur: 14,
        shadowColor: CGColor(colorSpace: sRGB, components: [0.16, 0.12, 0.04, 0.14])!
    )
    context.fillRing(
        outer: roundedRect(sheetFrame.insetBy(dx: -1, dy: -1), radius: sheetCornerRadius + 1),
        inner: sheet, color: gray(0, alpha: 0.05)
    )
    // A soft light across the top of each sheet.
    context.saveGState()
    context.addPath(sheet)
    context.clip()
    let sheen = CGGradient(colorsSpace: sRGB, colors: [gray(1, alpha: 0.35), gray(1, alpha: 0)] as CFArray, locations: [0, 1])!
    context.drawLinearGradient(
        sheen,
        start: CGPoint(x: sheetFrame.midX, y: sheetFrame.minY),
        end: CGPoint(x: sheetFrame.midX, y: sheetFrame.minY + sheetFrame.height * 0.45),
        options: []
    )
    context.restoreGState()
    context.restoreGState()
}

func drawTopNote(in context: CGContext) {
    let sheet = roundedRect(sheetFrame, radius: sheetCornerRadius)
    context.fill(
        sheet, color: topPaperColors[0].cgColor(),
        shadowOffset: CGSize(width: 0, height: 12), shadowBlur: 26, shadowColor: sageShadow.cgColor(alpha: 0.22)
    )
    context.fill(
        sheet, color: topPaperColors[0].cgColor(),
        shadowOffset: CGSize(width: 0, height: 2), shadowBlur: 4, shadowColor: sageShadow.cgColor(alpha: 0.1)
    )
    context.fillRing(
        outer: roundedRect(sheetFrame.insetBy(dx: -1, dy: -1), radius: sheetCornerRadius + 1),
        inner: sheet, color: sageShadow.cgColor(alpha: 0.14)
    )
    context.fillLinearGradient(
        in: sheet, colors: topPaperColors.map { $0.cgColor() }, locations: [0, 1],
        from: CGPoint(x: sheetFrame.midX, y: sheetFrame.minY), to: CGPoint(x: sheetFrame.midX, y: sheetFrame.maxY)
    )
    context.fillRing(
        outer: sheet,
        inner: roundedRect(sheetFrame.insetBy(dx: 2, dy: 2), radius: sheetCornerRadius - 2),
        color: gray(1, alpha: 0.75)
    )

    // Header band, with a thin darker edge where it meets the paper.
    context.saveGState()
    context.addPath(sheet)
    context.clip()
    context.setFillColor(inkColor.cgColor())
    context.fill(CGRect(x: sheetFrame.minX, y: sheetFrame.minY, width: sheetFrame.width, height: headerBandHeight))
    context.setFillColor(sageShadow.cgColor(alpha: 0.25))
    context.fill(CGRect(x: sheetFrame.minX, y: sheetFrame.minY + headerBandHeight - 2, width: sheetFrame.width, height: 2))
    context.restoreGState()

    let textLeft = sheetFrame.minX + textInset
    context.fill(
        capsule(x: textLeft, y: sheetFrame.minY + headingLine.top, width: headingLine.width, height: headingLine.height),
        color: inkColor.cgColor()
    )
    for line in bodyLines {
        context.fill(
            capsule(x: textLeft, y: sheetFrame.minY + line.top, width: line.width, height: bodyLineHeight),
            color: inkColor.cgColor(alpha: 0.5)
        )
    }
}

func renderIcon(pixels: Int) -> CGImage {
    // An iOS icon may not have an alpha channel.
    let alpha: CGImageAlphaInfo = isForIOS ? .noneSkipLast : .premultipliedLast
    let context = CGContext(
        data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
        space: sRGB, bitmapInfo: alpha.rawValue
    )!
    context.interpolationQuality = .high
    // Work in the 1024 pt canvas with the origin at the top left.
    let scale = CGFloat(pixels) / canvasSide
    context.translateBy(x: 0, y: CGFloat(pixels))
    context.scaleBy(x: scale, y: -scale)

    drawTile(in: context)

    // Notes are clipped to the tile, so the fanned sheets run off its edges.
    context.addPath(roundedRect(tileFrame, radius: tileCornerRadius))
    context.clip()
    context.translateBy(x: tileFrame.minX, y: tileFrame.minY)
    context.scaleBy(x: tileFrame.width / artSide, y: tileFrame.height / artSide)
    for (color, degrees) in zip(fannedSheetColors, fanAngles) {
        drawFannedSheet(color: color, degrees: degrees, in: context)
    }
    drawTopNote(in: context)

    return context.makeImage()!
}

// MARK: - Output

func writePNG(_ image: CGImage, to url: URL) throws {
    guard let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
        throw CocoaError(.fileWriteUnknown)
    }
    CGImageDestinationAddImage(destination, image, nil)
    guard CGImageDestinationFinalize(destination) else { throw CocoaError(.fileWriteUnknown) }
}

guard CommandLine.arguments.count == (isForIOS ? 3 : 2) else {
    FileHandle.standardError.write(Data("usage: plum-appicon [--ios] <path to AppIcon.appiconset>\n".utf8))
    exit(64)
}
let iconSet = URL(fileURLWithPath: CommandLine.arguments.last!, isDirectory: true)
let outputs: [(name: String, pixels: Int)] = isForIOS
    ? [("icon_1024.png", 1024)]
    : [16, 32, 128, 256, 512].flatMap { points in [1, 2].map { ("icon_\(points)x\(points)_\($0)x.png", points * $0) } }
for output in outputs {
    let url = iconSet.appendingPathComponent(output.name)
    do {
        try writePNG(renderIcon(pixels: output.pixels), to: url)
        print("wrote \(url.lastPathComponent)")
    } catch {
        FileHandle.standardError.write(Data("could not write \(url.path): \(error.localizedDescription)\n".utf8))
        exit(1)
    }
}
