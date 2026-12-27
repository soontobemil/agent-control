import AppKit
import Foundation

// Draw at each backing resolution, including an optically simplified menu-size variant.
let folder = URL(fileURLWithPath: CommandLine.arguments[1])
func ink(_ hex: Int, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(
        srgbRed: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255,
        blue: CGFloat(hex & 255) / 255, alpha: alpha)
}
func rect(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, _ radius: CGFloat) -> NSBezierPath {
    NSBezierPath(
        roundedRect: NSRect(x: x, y: y, width: width, height: height), xRadius: radius, yRadius: radius)
}
func gradient(_ path: NSBezierPath, _ colors: [Int], _ angle: CGFloat = 90) {
    NSGradient(colors: colors.map { ink($0) })!.draw(in: path, angle: angle)
}
func outline(_ path: NSBezierPath, _ width: CGFloat, _ color: NSColor) {
    path.lineWidth = width
    color.setStroke()
    path.stroke()
}
func paint(_ size: Int) {
    let small = size < 48
    let tile = rect(86, 86, 852, 852, 198)
    gradient(tile, [0xb5bac1, 0xe0e4e8, 0xf5f6f7, 0xfdfefe])
    outline(tile, 5, ink(0x878c95, 0.42))
    // A stack of terminal windows. Keep the silhouette clear down to 16 points.
    if !small {
        ink(0x354353).setFill()
        rect(315, 737, 394, 51, 25).fill()
    }
    ink(0x526375).setFill()
    rect(239, small ? 690 : 656, 546, small ? 62 : 52, 26).fill()
    let shell = rect(177, small ? 246 : 218, 670, 406, 87)
    gradient(shell, [0x10151d, 0x26313a], 76)
    let chevron = NSBezierPath()
    chevron.lineCapStyle = .round
    chevron.lineJoinStyle = .round
    let base: CGFloat = small ? 446 : 424
    chevron.move(to: NSPoint(x: 327, y: base + 93))
    chevron.line(to: NSPoint(x: 428, y: base))
    chevron.line(to: NSPoint(x: 327, y: base - 93))
    outline(chevron, small ? 72 : 63, ink(0xf9fbff))
    ink(0x64e6a3).setFill()
    rect(493, base - 123, 210, small ? 69 : 60, 24).fill()
}
for side in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let size = side * scale
        let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        let ctx = NSGraphicsContext(bitmapImageRep: rep)!
        NSGraphicsContext.current = ctx
        ctx.cgContext.scaleBy(x: CGFloat(size) / 1024, y: CGFloat(size) / 1024)
        paint(size)
        NSGraphicsContext.restoreGraphicsState()
        let name = "icon_\(side)x\(side)" + (scale == 2 ? "@2x" : "") + ".png"
        try rep.representation(using: .png, properties: [:])!.write(to: folder.appendingPathComponent(name))
    }
}
