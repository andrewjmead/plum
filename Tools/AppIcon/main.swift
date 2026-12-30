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
    tile.move(to: CGPoint(x: 142, y: 0))
    var turn = CGAffineTransform.identity
    for _ in 0..<4 {
        tile.addLine(to: CGPoint(x: 282, y: 0), transform: turn)
        tile.addCurve(to: CGPoint(x: 387, y: 22), control1: CGPoint(x: 332, y: 0), control2: CGPoint(x: 360, y: 1.5), transform: turn)
        tile.addQuadCurve(to: CGPoint(x: 409.3, y: 48.3), control: CGPoint(x: 400, y: 32), transform: turn)
        tile.addCurve(to: CGPoint(x: 424, y: 142), control1: CGPoint(x: 423.5, y: 74), control2: CGPoint(x: 424, y: 103), transform: turn)
        turn = turn.translatedBy(x: 424, y: 0).rotated(by: .pi / 2)
    }
    tile.closeSubpath()
}

// One outline for all three panes, including the cutout inside the bowl.
let letter = CGMutablePath()
letter.move(to: CGPoint(x: 107, y: 94))
letter.addQuadCurve(to: CGPoint(x: 139, y: 62), control: CGPoint(x: 107, y: 62))
letter.addLine(to: CGPoint(x: 217, y: 62))
letter.addCurve(to: CGPoint(x: 322, y: 160), control1: CGPoint(x: 281, y: 62), control2: CGPoint(x: 322, y: 101))
letter.addCurve(to: CGPoint(x: 217, y: 259), control1: CGPoint(x: 322, y: 219), control2: CGPoint(x: 281, y: 259))
letter.addLine(to: CGPoint(x: 169, y: 259))
letter.addArc(center: CGPoint(x: 138, y: 318), radius: 31, startAngle: 0, endAngle: .pi, clockwise: false)
letter.closeSubpath()
letter.move(to: CGPoint(x: 169, y: 116))
letter.addLine(to: CGPoint(x: 169, y: 205))
letter.addLine(to: CGPoint(x: 215, y: 205))
letter.addCurve(to: CGPoint(x: 261, y: 160), control1: CGPoint(x: 244, y: 205), control2: CGPoint(x: 261, y: 188))
letter.addCurve(to: CGPoint(x: 215, y: 116), control1: CGPoint(x: 261, y: 133), control2: CGPoint(x: 244, y: 116))
letter.closeSubpath()

extension CGContext {
    // Draw in unit coordinates so the gradient follows the proportions of its path.
    func shade(_ path: CGPath, from: CGFloat = 0, to: CGFloat, stops: [(CGFloat, CGColor)], rim: Bool = false) {
        saveGState()
        addPath(path)
        if rim {
            setLineWidth(1.6)
            replacePathWithStrokedPath()
        }
        clip(using: .evenOdd)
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
        for (y, tint) in [(12, color(0x3C092B, 0.15)), (2, color(0x330623, 0.15))] {
            context.saveGState()
            context.shadow(y: CGFloat(y), blur: CGFloat(y * 2), tint: tint)
            context.setFillColor(color(0x873573))
            context.addPath(tile)
            context.fillPath()
            context.restoreGState()
        }
    }
    context.shade(tile, from: 0.32, to: 0.68, stops: [(0, color(0xA44786)), (1, color(0x702662))])

    // Cast a single shadow from the assembled monogram, not between panes.
    context.translateBy(x: 22.65, y: 21.65)
    context.scaleBy(x: 0.9, y: 0.9)
    context.shadow(y: 10, blur: 18, tint: color(0x230721, 0.5))
    context.beginTransparencyLayer(auxiliaryInfo: nil)
    let rim: [(CGFloat, CGColor)] = [(0, color(0xFFFFFF, 0.9)), (0.52, color(0xFFFFFF, 0.1)), (1, color(0xFFF2FF, 0.65))]
    context.translateBy(x: 24, y: 22)
    context.shade(letter, to: 0.45, stops: [
        (0, color(0x7A2990, 0.87)), (0.54, color(0xA56BF8, 0.87)), (0.85, color(0x7639BB, 0.87)), (1, color(0xCC9DFF, 0.87))
    ])
    context.shade(letter, to: 0.3, stops: rim, rim: true)
    context.translateBy(x: -12, y: -11)
    context.shade(letter, to: 0.8, stops: [
        (0, color(0xFFA9DE, 0.88)), (0.45, color(0xFF7BC8, 0.88)), (0.8, color(0xBC50AB, 0.88)), (1, color(0xFFB8EF, 0.88))
    ])
    context.shade(letter, to: 0.3, stops: rim, rim: true)
    context.translateBy(x: -12, y: -11)
    context.shade(letter, from: 0.2, to: 0.7, stops: [
        (0, color(0xFFFDFA)), (0.4, color(0xFFF5FD, 0.96)), (1, color(0xF4CEF9, 0.83))
    ])
    context.shade(letter, to: 0.3, stops: rim, rim: true)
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
