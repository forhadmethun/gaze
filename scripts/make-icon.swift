// Generates the Gaze app icon. Usage: swift scripts/make-icon.swift App/Resources/Assets.xcassets/AppIcon.appiconset
import AppKit
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

let outDir = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "."
let space = CGColorSpace(name: CGColorSpace.sRGB)!
func rgb(_ r: Double, _ g: Double, _ b: Double, _ a: Double = 1) -> CGColor {
    CGColor(colorSpace: space, components: [r, g, b, a])!
}

/// Superellipse (n = 4.6) approximates the macOS squircle.
func squircle(_ rect: CGRect) -> CGPath {
    let p = CGMutablePath()
    let n = 4.6, steps = 360
    for i in 0...steps {
        let t = Double(i) / Double(steps) * 2 * .pi
        let c = cos(t), s = sin(t)
        let x = rect.midX + rect.width / 2 * (c < 0 ? -1 : 1) * pow(abs(c), 2 / n)
        let y = rect.midY + rect.height / 2 * (s < 0 ? -1 : 1) * pow(abs(s), 2 / n)
        i == 0 ? p.move(to: CGPoint(x: x, y: y)) : p.addLine(to: CGPoint(x: x, y: y))
    }
    p.closeSubpath()
    return p
}

/// Draws the icon on a 1024 pt canvas; the caller scales the context.
func draw(_ ctx: CGContext) {
    let body = CGRect(x: 100, y: 100, width: 824, height: 824)
    let shape = squircle(body)

    // Soft drop shadow under the body.
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -14), blur: 28, color: rgb(0, 0, 0, 0.35))
    ctx.addPath(shape); ctx.setFillColor(rgb(0.1, 0.12, 0.4)); ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(shape); ctx.clip()
    // Deep indigo (top-left) to teal (bottom-right).
    let grad = CGGradient(colorsSpace: space, colors: [rgb(0.17, 0.11, 0.48), rgb(0.07, 0.42, 0.55), rgb(0.08, 0.62, 0.62)] as CFArray, locations: [0, 0.6, 1])!
    ctx.drawLinearGradient(grad, start: CGPoint(x: body.minX, y: body.maxY), end: CGPoint(x: body.maxX, y: body.minY), options: [])
    // Gentle top sheen.
    let sheen = CGGradient(colorsSpace: space, colors: [rgb(1, 1, 1, 0.16), rgb(1, 1, 1, 0)] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(sheen, start: CGPoint(x: 512, y: body.maxY), end: CGPoint(x: 512, y: 512), options: [])

    let c = CGPoint(x: 512, y: 512)
    // Iris ring: white, with a faint glow.
    ctx.saveGState()
    ctx.setShadow(offset: .zero, blur: 40, color: rgb(0.6, 1, 0.9, 0.45))
    ctx.setStrokeColor(rgb(1, 1, 1, 0.97)); ctx.setLineWidth(70)
    ctx.addArc(center: c, radius: 215, startAngle: 0, endAngle: .pi * 2, clockwise: false)
    ctx.strokePath()
    ctx.restoreGState()
    // Pupil: mint radial gradient.
    ctx.saveGState()
    ctx.addArc(center: c, radius: 108, startAngle: 0, endAngle: .pi * 2, clockwise: false); ctx.clip()
    let pupil = CGGradient(colorsSpace: space, colors: [rgb(0.80, 1, 0.92), rgb(0.40, 0.93, 0.74)] as CFArray, locations: [0, 1])!
    ctx.drawRadialGradient(pupil, startCenter: CGPoint(x: 482, y: 545), startRadius: 4, endCenter: c, endRadius: 108, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    ctx.restoreGState()
    // Small soft highlight on the pupil.
    ctx.saveGState()
    ctx.addEllipse(in: CGRect(x: 440, y: 530, width: 52, height: 40)); ctx.clip()
    let hl = CGGradient(colorsSpace: space, colors: [rgb(1, 1, 1, 0.95), rgb(1, 1, 1, 0.0)] as CFArray, locations: [0, 1])!
    ctx.drawRadialGradient(hl, startCenter: CGPoint(x: 466, y: 550), startRadius: 0, endCenter: CGPoint(x: 466, y: 550), endRadius: 28, options: [])
    ctx.restoreGState()
    ctx.restoreGState()

    // Hairline rim.
    ctx.addPath(shape); ctx.setStrokeColor(rgb(1, 1, 1, 0.18)); ctx.setLineWidth(2); ctx.strokePath()
}

func render(pixels: Int) -> CGImage {
    let ctx = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.interpolationQuality = .high
    ctx.scaleBy(x: CGFloat(pixels) / 1024, y: CGFloat(pixels) / 1024)
    draw(ctx)
    return ctx.makeImage()!
}

let sizes: [(pt: Int, scale: Int)] = [(16, 1), (16, 2), (32, 1), (32, 2), (128, 1), (128, 2), (256, 1), (256, 2), (512, 1), (512, 2)]
var images: [String] = []
for (pt, scale) in sizes {
    let name = "icon_\(pt)x\(pt)" + (scale == 2 ? "@2x" : "") + ".png"
    let url = URL(fileURLWithPath: outDir).appendingPathComponent(name)
    let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, render(pixels: pt * scale), nil)
    guard CGImageDestinationFinalize(dest) else { fatalError("write failed: \(name)") }
    images.append("    { \"filename\" : \"\(name)\", \"idiom\" : \"mac\", \"scale\" : \"\(scale)x\", \"size\" : \"\(pt)x\(pt)\" }")
}
let json = "{\n  \"images\" : [\n" + images.joined(separator: ",\n") + "\n  ],\n  \"info\" : { \"author\" : \"xcode\", \"version\" : 1 }\n}\n"
try json.write(toFile: outDir + "/Contents.json", atomically: true, encoding: .utf8)
