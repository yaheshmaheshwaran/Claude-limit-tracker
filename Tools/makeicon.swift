#!/usr/bin/env swift
// Draws Pacer's app icon ("Graphite": a glass orb with a coral pulse line on a dark tile)
// and writes every size the asset catalog needs, plus the landing page copy.
//
// Usage, from the repository root:
//   swift Tools/makeicon.swift
//
// Geometry is in a 1024-point canvas with the origin at the top left, matching the
// approved design (tile 100…924, orb centred at 512,494 with radius 236).

import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let S: CGFloat = 1024

func rgb(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: a)
}

func gradient(_ stops: [(CGFloat, CGColor)]) -> CGGradient {
    CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
               colors: stops.map(\.1) as CFArray, locations: stops.map(\.0))!
}

/// macOS-style continuous-corner tile: a superellipse-like rounded square.
func tilePath(inset: CGFloat = 0) -> CGPath {
    let rect = CGRect(x: 100 + inset, y: 100 + inset, width: 824 - 2 * inset, height: 824 - 2 * inset)
    let path = CGMutablePath()
    let n: CGFloat = 5       // superellipse exponent; close to Apple's icon shape
    let a = rect.width / 2, b = rect.height / 2
    let cx = rect.midX, cy = rect.midY
    let steps = 720
    for i in 0...steps {
        let t = CGFloat(i) / CGFloat(steps) * 2 * .pi
        let c = cos(t), s = sin(t)
        let x = cx + a * (c < 0 ? -1 : 1) * pow(abs(c), 2 / n)
        let y = cy + b * (s < 0 ? -1 : 1) * pow(abs(s), 2 / n)
        if i == 0 { path.move(to: CGPoint(x: x, y: y)) } else { path.addLine(to: CGPoint(x: x, y: y)) }
    }
    path.closeSubpath()
    return path
}

func pulsePath() -> CGPath {
    let p = CGMutablePath()
    p.move(to: CGPoint(x: 188, y: 566))
    p.addLine(to: CGPoint(x: 318, y: 566))
    p.addCurve(to: CGPoint(x: 424, y: 478), control1: CGPoint(x: 366, y: 566), control2: CGPoint(x: 380, y: 478))
    p.addCurve(to: CGPoint(x: 522, y: 648), control1: CGPoint(x: 468, y: 478), control2: CGPoint(x: 476, y: 648))
    p.addCurve(to: CGPoint(x: 632, y: 338), control1: CGPoint(x: 570, y: 648), control2: CGPoint(x: 582, y: 338))
    p.addCurve(to: CGPoint(x: 736, y: 566), control1: CGPoint(x: 680, y: 338), control2: CGPoint(x: 690, y: 566))
    p.addLine(to: CGPoint(x: 836, y: 566))
    return p
}

func circle(_ cx: CGFloat, _ cy: CGFloat, _ r: CGFloat) -> CGRect {
    CGRect(x: cx - r, y: cy - r, width: 2 * r, height: 2 * r)
}

func radial(_ ctx: CGContext, _ stops: [(CGFloat, CGColor)], at c: CGPoint, radius: CGFloat) {
    ctx.drawRadialGradient(gradient(stops), startCenter: c, startRadius: 0, endCenter: c, endRadius: radius,
                           options: [.drawsAfterEndLocation])
}

func drawIcon(_ ctx: CGContext, pixelScale k: CGFloat) {
    // Top-left origin, like the design.
    ctx.translateBy(x: 0, y: S)
    ctx.scaleBy(x: 1, y: -1)

    let tile = tilePath()

    // Drop shadow under the tile. Shadow offset and blur are in pixels, not canvas points.
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -14 * k), blur: 34 * k, color: rgb(0x000000, 0.38))
    ctx.addPath(tile)
    ctx.setFillColor(rgb(0x1E1B18))
    ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(tile)
    ctx.clip()

    // Graphite ground, then a coral glow (bottom left) and a sand glow (top right).
    ctx.drawLinearGradient(gradient([(0, rgb(0x342E28)), (1, rgb(0x110F0E))]),
                           start: CGPoint(x: 100, y: 100), end: CGPoint(x: 100 + 0.4 * 824, y: 924),
                           options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    radial(ctx, [(0, rgb(0xE2855C, 0.75)), (1, rgb(0xE2855C, 0))], at: CGPoint(x: 100 + 0.18 * 824, y: 100 + 0.86 * 824), radius: 0.6 * 824)
    radial(ctx, [(0, rgb(0xDDBF93, 0.55)), (1, rgb(0xDDBF93, 0))], at: CGPoint(x: 100 + 0.86 * 824, y: 100 + 0.14 * 824), radius: 0.5 * 824)

    // Glass orb body.
    ctx.saveGState()
    ctx.addEllipse(in: circle(512, 494, 236))
    ctx.clip()
    radial(ctx, [(0, rgb(0xFFFFFF, 0.42)), (0.4, rgb(0xFFFFFF, 0.12)), (0.78, rgb(0xFFFFFF, 0.04)), (1, rgb(0xFFFFFF, 0.30))],
           at: CGPoint(x: 512 - 236 + 0.36 * 472, y: 494 - 236 + 0.30 * 472), radius: 0.8 * 472)
    ctx.restoreGState()

    // Rim: split blue and coral edges, then the white edge.
    ctx.setLineWidth(7)
    ctx.setStrokeColor(rgb(0x86A6FF, 0.40)); ctx.strokeEllipse(in: circle(518, 500, 231))
    ctx.setStrokeColor(rgb(0xFFB59E, 0.50)); ctx.strokeEllipse(in: circle(506, 488, 231))
    ctx.setLineWidth(5)
    ctx.setStrokeColor(rgb(0xFFFFFF, 0.55)); ctx.strokeEllipse(in: circle(512, 494, 236))

    // Specular highlight.
    ctx.saveGState()
    ctx.translateBy(x: 420, y: 360)
    ctx.rotate(by: -32 * .pi / 180)
    ctx.setFillColor(rgb(0xFFFFFF, 0.16))
    ctx.fillEllipse(in: CGRect(x: -120, y: -58, width: 240, height: 116))
    ctx.restoreGState()

    // Pulse line, coral to sand.
    ctx.saveGState()
    ctx.addPath(pulsePath().copy(strokingWithWidth: 28, lineCap: .round, lineJoin: .round, miterLimit: 10))
    ctx.clip()
    ctx.drawLinearGradient(gradient([(0, rgb(0xC15F3C)), (0.55, rgb(0xE2855C)), (1, rgb(0xF2D6AE))]),
                           start: CGPoint(x: 188, y: 0), end: CGPoint(x: 836, y: 0), options: [])
    ctx.restoreGState()

    // Peak dot with a coral glow.
    radial(ctx, [(0, rgb(0xE2855C, 0.7)), (1, rgb(0xE2855C, 0))], at: CGPoint(x: 632, y: 338), radius: 90)
    ctx.setFillColor(rgb(0xFAF8F2))
    ctx.fillEllipse(in: circle(632, 338, 34))

    ctx.restoreGState()

    // Faint light on the tile's edge.
    ctx.addPath(tilePath(inset: 2))
    ctx.setLineWidth(4)
    ctx.setStrokeColor(rgb(0xFFFFFF, 0.12))
    ctx.strokePath()
}

func render(size: Int) -> CGImage {
    let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.interpolationQuality = .high
    ctx.setShouldAntialias(true)
    ctx.scaleBy(x: CGFloat(size) / S, y: CGFloat(size) / S)
    drawIcon(ctx, pixelScale: CGFloat(size) / S)
    return ctx.makeImage()!
}

func write(_ image: CGImage, to path: String) {
    let url = URL(fileURLWithPath: path)
    let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, image, nil)
    guard CGImageDestinationFinalize(dest) else { fatalError("Could not write \(path)") }
}

let catalog = "App/Resources/Assets.xcassets/AppIcon.appiconset"
guard FileManager.default.fileExists(atPath: catalog) else {
    fatalError("Run this from the repository root (\(catalog) not found).")
}

// Each size is drawn directly from the vector design, so small sizes stay sharp.
let files: [(String, Int)] = [
    ("icon_16x16.png", 16), ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32), ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128), ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256), ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512), ("icon_512x512@2x.png", 1024),
]
for (name, size) in files {
    write(render(size: size), to: "\(catalog)/\(name)")
    print("wrote \(catalog)/\(name) (\(size)px)")
}
write(render(size: 256), to: "docs/assets/icon.png")
print("wrote docs/assets/icon.png (256px)")
