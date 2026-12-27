import AppKit
import Foundation

typealias Path = NSBezierPath
func ink(_ hex: Int, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(
        srgbRed: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255,
        blue: CGFloat(hex & 255) / 255, alpha: alpha)
}
func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) -> Path {
    Path(roundedRect: NSRect(x: x, y: y, width: w, height: h), xRadius: r, yRadius: r)
}
func point(_ x: CGFloat, _ y: CGFloat) -> NSPoint { NSPoint(x: x, y: y) }
func fill(_ p: Path, _ color: Int, _ opacity: CGFloat = 1) {
    ink(color, opacity).setFill()
    p.fill()
}
func gradient(_ path: Path, _ colors: [Int], _ angle: CGFloat = 90) {
    NSGradient(colors: colors.map { ink($0) })!.draw(in: path, angle: angle)
}
func line(_ p: Path, _ width: CGFloat, _ color: Int, _ opacity: CGFloat = 1) {
    p.lineWidth = width
    p.lineCapStyle = .round
    p.lineJoinStyle = .round
    ink(color, opacity).setStroke()
    p.stroke()
}
func light(_ object: Path, _ x: CGFloat, _ y: CGFloat, _ radius: CGFloat, _ color: Int, _ opacity: CGFloat) {
    let radial = NSGradient(starting: ink(color, opacity), ending: ink(color, 0))!
    NSGraphicsContext.saveGraphicsState()
    object.addClip()
    radial.draw(fromCenter: point(x, y), radius: 0, toCenter: point(x, y), radius: radius, options: [])
    NSGraphicsContext.restoreGraphicsState()
}
func shadow(_ p: Path, _ blur: CGFloat, _ offset: CGFloat, _ color: Int, _ alpha: CGFloat) {
    NSGraphicsContext.saveGraphicsState()
    let s = NSShadow()
    s.shadowColor = ink(color, alpha)
    s.shadowBlurRadius = blur * ratio
    s.shadowOffset = NSSize(width: 0, height: offset * ratio)
    s.set()
    fill(p, color)
    NSGraphicsContext.restoreGraphicsState()
}
// Continuous corners keep the silhouette consistent in the Dock and Finder.
func tile(_ d: CGFloat = 96) -> Path {
    let p = Path()
    let r: CGFloat = 512 - d
    let a = r * 0.32
    let b = r * 0.73
    p.move(to: point(0, r))
    for i in 0..<4 {
        func rotate(_ x: CGFloat, _ y: CGFloat) -> NSPoint {
            switch i {
            case 0: return point(x, y)
            case 1: return point(y, -x)
            case 2: return point(-x, -y)
            default: return point(-y, x)
            }
        }
        p.line(to: rotate(a, r))
        p.curve(
            to: rotate(r, a), controlPoint1: rotate(a + b * 0.73, r), controlPoint2: rotate(r, a + b * 0.73))
        p.line(to: rotate(r, 0))
    }
    p.close()
    p.transform(using: AffineTransform(translationByX: 512, byY: 512))
    return p
}
func panel(_ colors: [Int], _ brightness: CGFloat) {
    let base = tile()
    gradient(base, colors, 75)
    light(base, 268, 928, 638, 0xffffff, brightness)
    line(tile(99), 6, 0x141a36, 0.14)
    line(tile(105), 5, 0xffffff, 0.18)
}

// The front session is also a face. At 16px, leave room for the prompt
// by showing just one back window and dropping the bevel and glow.
func mark(_ size: Int) {
    let tiny = size < 32
    let small = size <= 48
    panel([0x050d25, 0x111c3b, 0x2d3e68], 0.13)
    if !tiny {
        let top = rect(290, 534, 444, 267, 98)
        shadow(top, 22, -7, 0x030c38, 0.25)
        gradient(top, [0x4e24d3, 0xbc81ff], 69)
        line(top, 4, 0xf5e2ff, 0.47)
    }
    let middle = rect(230, tiny ? 498 : 425, 564, 298, 115)
    shadow(middle, 28, 6, 0x0b085d, 0.4)
    gradient(middle, [0x1524cf, 0x3d91ff], 67)
    line(middle, 4, 0xe8fdff, 0.5)

    if !small {
        let bevel = rect(165, 223, 694, 413, 137)
        shadow(bevel, 40, -14, 0x00092c, 0.5)
        gradient(bevel, [0x037c98, 0x65f8fa, 0x023156])
    }
    let face = tiny ? rect(128, 194, 768, 504, 154) : rect(165, 239, 694, 402, 132)
    gradient(face, [0x00b6bd, 0x24f5c5, 0xbbfff5], 75)
    if !small {
        light(face, 315, 640, 327, 0xffffff, 0.64)
        line(face, 5, 0xf3ffff, 0.68)
    }
    let glass = tiny ? rect(192, 256, 640, 384, 110) : rect(217, 293, 590, 296, 98)
    gradient(glass, [0x050c23, 0x0b1331, 0x1c2853], 75)
    if !small {
        line(glass, 7, 0x030d35, 0.42)
        light(glass, 328, 604, 339, 0x77bfff, 0.19)
    }

    let prompt = Path()
    prompt.move(to: tiny ? point(337, 536) : point(366, 505))
    prompt.line(to: tiny ? point(426, 448) : point(434, 441))
    prompt.line(to: tiny ? point(337, 360) : point(366, 378))
    line(prompt, tiny ? 86 : small ? 72 : 61, 0x86ffe1)
    let cursor = tiny ? rect(578, 320, 110, 256, 55) : rect(small ? 566 : 570, 363, small ? 86 : 76, 156, 38)
    if !small { shadow(cursor, 26, 0, 0x09f5c8, 0.48) }
    gradient(cursor, [0x28ffc2, 0xadfff9])
}

var ratio: CGFloat = 1
func render(_ size: Int, _ name: String, _ paint: () -> Void) throws {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8, samplesPerPixel: 4,
        hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    let ctx = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.current = ctx
    ratio = CGFloat(size) / 1024
    ctx.cgContext.scaleBy(x: ratio, y: ratio)
    paint()
    NSGraphicsContext.restoreGraphicsState()
    let png = rep.converting(to: .sRGB, renderingIntent: .default)!.representation(
        using: .png, properties: [:])!
    try png.write(to: folder.appendingPathComponent(name))
}
let folder = URL(fileURLWithPath: CommandLine.arguments[1])
for side in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let size = side * scale
        let name = "icon_\(side)x\(side)" + (scale == 2 ? "@2x" : "") + ".png"
        try render(size, name) { mark(size) }
    }
}
