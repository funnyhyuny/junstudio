// Draws the JunStudio app mark (a knob with an LED ring, from the live screen's macro knobs) and writes
// JunStudio/Resources/Assets.xcassets/AppIcon.appiconset. Run: swift scripts/make-app-icon.swift
import AppKit

func c(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: a)
}

func render(_ px: Int) -> Data {
    let s = CGFloat(px) / 1024
    let ctx = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.scaleBy(x: s, y: s)
    let center = CGPoint(x: 512, y: 512)

    // macOS icon grid: 824pt rounded square centred on a 1024 canvas, soft drop shadow.
    let tile = CGPath(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824), cornerWidth: 185, cornerHeight: 185, transform: nil)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 28, color: c(0x000000, 0.45))
    ctx.addPath(tile); ctx.setFillColor(c(0x0B0D10)); ctx.fillPath()
    ctx.restoreGState()
    ctx.saveGState()
    ctx.addPath(tile); ctx.clip()
    ctx.drawLinearGradient(CGGradient(colorsSpace: nil, colors: [c(0x1E232B), c(0x0B0D10)] as CFArray, locations: [0, 1])!,
                           start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: [])
    ctx.restoreGState()

    // LED ring: 270° sweep from lower-left, clockwise. 21 segments, first 15 lit (lavender pad → ice drone).
    let segments = 21, lit = 15, radius: CGFloat = 268, start = CGFloat.pi * 1.25, sweep = CGFloat.pi * 1.5
    let gap: CGFloat = 0.035
    for i in 0..<segments {
        let a0 = start - sweep * CGFloat(i) / CGFloat(segments) - gap
        let a1 = start - sweep * CGFloat(i + 1) / CGFloat(segments) + gap
        let t = CGFloat(i) / CGFloat(lit - 1)
        let color = i < lit
            ? CGColor(srgbRed: (167 + (184 - 167) * t) / 255, green: (139 + (225 - 139) * t) / 255, blue: (250 + (255 - 250) * t) / 255, alpha: 1)
            : c(0x2A2F38)
        ctx.saveGState()
        if i < lit { ctx.setShadow(offset: .zero, blur: 22, color: color.copy(alpha: 0.7)) }
        ctx.setStrokeColor(color); ctx.setLineWidth(46); ctx.setLineCap(.butt)
        ctx.addArc(center: center, radius: radius, startAngle: a0, endAngle: a1, clockwise: true)
        ctx.strokePath()
        ctx.restoreGState()
    }

    // Knob body with a top highlight.
    let body = CGRect(x: 512 - 178, y: 512 - 178, width: 356, height: 356)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -10), blur: 24, color: c(0x000000, 0.6))
    ctx.addEllipse(in: body); ctx.setFillColor(c(0x1C2027)); ctx.fillPath()
    ctx.restoreGState()
    ctx.saveGState()
    ctx.addEllipse(in: body); ctx.clip()
    ctx.drawLinearGradient(CGGradient(colorsSpace: nil, colors: [c(0x2C323C), c(0x15181D)] as CFArray, locations: [0, 1])!,
                           start: CGPoint(x: 512, y: 690), end: CGPoint(x: 512, y: 334), options: [])
    ctx.restoreGState()
    ctx.addEllipse(in: body.insetBy(dx: 1.5, dy: 1.5)); ctx.setStrokeColor(c(0x3A414C)); ctx.setLineWidth(3); ctx.strokePath()

    // Pointer at the lit value.
    let a = start - sweep * CGFloat(lit) / CGFloat(segments)
    let p0 = CGPoint(x: 512 + cos(a) * 60, y: 512 + sin(a) * 60), p1 = CGPoint(x: 512 + cos(a) * 140, y: 512 + sin(a) * 140)
    ctx.setStrokeColor(c(0xF2F4F7)); ctx.setLineWidth(30); ctx.setLineCap(.round)
    ctx.move(to: p0); ctx.addLine(to: p1); ctx.strokePath()

    let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
    return rep.representation(using: .png, properties: [:])!
}

let root = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : ".")
let set = root.appendingPathComponent("JunStudio/Resources/Assets.xcassets/AppIcon.appiconset")
try FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)
var images: [String] = []
for pt in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let name = "icon_\(pt)x\(pt)\(scale == 2 ? "@2x" : "").png"
        try render(pt * scale).write(to: set.appendingPathComponent(name))
        images.append(#"{"idiom":"mac","size":"\#(pt)x\#(pt)","scale":"\#(scale)x","filename":"\#(name)"}"#)
    }
}
try #"{"images":[\#(images.joined(separator: ","))],"info":{"version":1,"author":"xcode"}}"#
    .write(to: set.appendingPathComponent("Contents.json"), atomically: true, encoding: .utf8)
try #"{"info":{"version":1,"author":"xcode"}}"#
    .write(to: set.deletingLastPathComponent().appendingPathComponent("Contents.json"), atomically: true, encoding: .utf8)
print(set.path)
