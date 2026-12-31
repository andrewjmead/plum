// Draws Plum's app icon and writes every size the asset catalog needs.
//
//   swiftc Tools/AppIcon/main.swift Packages/PlumCore/Sources/PlumCore/NotePalette.swift -o /tmp/plum-appicon
//   /tmp/plum-appicon PlumApp/Resources/Assets.xcassets/AppIcon.appiconset
//   /tmp/plum-appicon --ios PlumiOS/Resources/Assets.xcassets/AppIcon.appiconset

import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let isForIOS = CommandLine.arguments.dropFirst().first == "--ios"
let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!

func color(_ hex: UInt32, _ alpha: Double = 1) -> CGColor {
    let c = PlumColor(hex: hex, alpha: alpha)
    return CGColor(colorSpace: sRGB, components: [c.red, c.green, c.blue, c.alpha])!
}

// The four identical corners ease into straight edges on a 424-unit tile.
let tile = CGMutablePath()
if isForIOS {
    tile.addRect(CGRect(x: 0, y: 0, width: 424, height: 424))
} else {
    // Inset the path by half the width of the white stroke.
    tile.move(to: CGPoint(x: 142, y: 1.5))
    var turn = CGAffineTransform.identity
    for _ in 0..<4 {
        tile.addLine(to: CGPoint(x: 282, y: 1.5), transform: turn)
        tile.addCurve(to: CGPoint(x: 386, y: 23), control1: CGPoint(x: 332, y: 1.5), control2: CGPoint(x: 359, y: 3), transform: turn)
        tile.addQuadCurve(to: CGPoint(x: 408, y: 49), control: CGPoint(x: 399, y: 33), transform: turn)
        tile.addCurve(to: CGPoint(x: 422.5, y: 142), control1: CGPoint(x: 422, y: 74), control2: CGPoint(x: 422.5, y: 103), transform: turn)
        turn = turn.translatedBy(x: 424, y: 0).rotated(by: .pi / 2)
    }
    tile.closeSubpath()
}

extension CGContext {
    // Draw in unit coordinates so the gradient follows the proportions of its path.
    func shade(_ path: CGPath, from: CGFloat, to: CGFloat, stops: [(CGFloat, CGColor)], stroke: CGFloat = 0) {
        saveGState()
        addPath(path)
        if stroke > 0 {
            setLineWidth(stroke)
            replacePathWithStrokedPath()
        }
        clip()
        let bounds = path.boundingBoxOfPath
        translateBy(x: bounds.minX, y: bounds.minY)
        scaleBy(x: bounds.width, y: bounds.height)
        let gradient = CGGradient(colorsSpace: sRGB, colors: stops.map(\.1) as CFArray, locations: stops.map(\.0))!
        drawLinearGradient(gradient, start: CGPoint(x: from, y: 0), end: CGPoint(x: to, y: 1),
                           options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        restoreGState()
    }

    func shadow(y: CGFloat, blur: CGFloat, tint: CGColor) {
        setShadow(offset: CGSize(width: 0, height: y * ctm.d), blur: blur * ctm.a, color: tint)
    }
}

func bitmap(pixels: Int) -> CGContext {
    // iOS supplies the mask and shadow and requires an opaque image.
    let alpha: CGImageAlphaInfo = isForIOS ? .noneSkipLast : .premultipliedLast
    return CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
                     space: sRGB, bitmapInfo: alpha.rawValue)!
}

func renderIcon(pixels: Int) -> CGImage {
    let context = bitmap(pixels: pixels)
    let scale = CGFloat(pixels) / (isForIOS ? 424 : 512)
    context.translateBy(x: 0, y: CGFloat(pixels))
    context.scaleBy(x: scale, y: -scale)
    if !isForIOS {
        context.translateBy(x: 44, y: 44)
        context.shadow(y: 8, blur: 20, tint: color(0x342638, 0.063))
        context.beginTransparencyLayer(auxiliaryInfo: nil)
        context.shadow(y: 1, blur: 4, tint: color(0x342638, 0.043))
        context.beginTransparencyLayer(auxiliaryInfo: nil)
    }
    context.setFillColor(color(0xFFFFFF))
    context.setStrokeColor(color(0xFFFFFF))
    context.setLineWidth(3)
    context.addPath(tile)
    context.drawPath(using: isForIOS ? .fill : .fillStroke)
    if !isForIOS {
        context.endTransparencyLayer()
        context.endTransparencyLayer()
    }

    let bounds = CGRect(x: 118, y: 122, width: 188, height: 180)
    let disc = CGPath(ellipseIn: bounds, transform: nil)
    context.shadow(y: 5, blur: 10, tint: color(0x200823, 0.28))
    context.beginTransparencyLayer(auxiliaryInfo: nil)
    let plum = NotePalette.palette(for: 0).dotSwatch
    context.setFillColor(CGColor(colorSpace: sRGB, components: [plum.red, plum.green, plum.blue, plum.alpha])!)
    context.fillEllipse(in: bounds)
    // A soft inner highlight bevels the upper left edge.
    context.saveGState()
    context.addPath(disc)
    context.clip()
    context.setShadow(offset: CGSize(width: context.ctm.a, height: 2 * context.ctm.d),
                      blur: 4.4 * scale, color: color(0xFFFFFF, 0.36))
    context.addRect(bounds.insetBy(dx: -16, dy: -16))
    context.addPath(disc)
    context.fillPath(using: .evenOdd)
    context.restoreGState()
    context.shade(disc, from: 0.28, to: 0.72, stops: [
        (0, color(0xFFFFFF, 0.88)), (0.27, color(0xFFFFFF, 0.32)), (0.55, color(0xFFFFFF, 0.07)),
        (0.85, color(0xFFE4EC, 0.36)), (1, color(0xFFFFFF, 0.7))
    ], stroke: 1.6)
    let reflection = CGPath(ellipseIn: bounds.insetBy(dx: 1, dy: 1), transform: nil)
    context.shade(reflection, from: 0.32, to: 0.68, stops: [
        (0, color(0xFFFFFF, 0.27)), (0.42, color(0xFFFFFF, 0.09)), (0.52, color(0xFFFFFF, 0)),
        (0.91, color(0xEFD9EE, 0.04)), (1, color(0xF5E2FA, 0.28))
    ])
    context.endTransparencyLayer()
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
// Downsample one master so the fine glass rims survive even at Finder's smallest size.
let master = renderIcon(pixels: 2048)
for output in outputs {
    let url = iconSet.appendingPathComponent(output.name)
    do {
        let context = bitmap(pixels: output.pixels)
        context.interpolationQuality = .high
        context.draw(master, in: CGRect(x: 0, y: 0, width: output.pixels, height: output.pixels))
        try writePNG(context.makeImage()!, to: url)
        print("wrote \(url.lastPathComponent)")
    } catch {
        FileHandle.standardError.write(Data("could not write \(url.path): \(error.localizedDescription)\n".utf8))
        exit(1)
    }
}
