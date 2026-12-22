// Draws Mira's icon: an eye ("mira" is Spanish for "look") with a star in it (Mira is also a star).
// Run: swift tools/make-icon.swift Resources
import AppKit

let folder = URL(fileURLWithPath: CommandLine.arguments[1])
let space = CGColorSpace(name: CGColorSpace.sRGB)!
func color(_ hex: Int, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: alpha)
}
func gradient(_ colors: [CGColor]) -> CGGradient { CGGradient(colorsSpace: space, colors: colors as CFArray, locations: nil)! }

func draw(_ pixels: Int) -> CGImage {
    let c = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.scaleBy(x: CGFloat(pixels) / 1024, y: CGFloat(pixels) / 1024)
    let tile = CGPath(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824), cornerWidth: 186, cornerHeight: 186, transform: nil)

    c.saveGState()
    c.setShadow(offset: CGSize(width: 0, height: -CGFloat(pixels) * 0.01), blur: CGFloat(pixels) * 0.022, color: color(0, 0.35))
    c.addPath(tile); c.setFillColor(color(0x3B1552)); c.fillPath()
    c.restoreGState()

    c.saveGState()
    c.addPath(tile); c.clip()
    c.drawLinearGradient(gradient([color(0xFF8A6B), color(0xD8417F), color(0x4A1A6B)]),
                         start: CGPoint(x: 200, y: 924), end: CGPoint(x: 800, y: 100), options: [])
    c.restoreGState()

    // The eye: two curves meeting at the corners.
    let eye = CGMutablePath()
    eye.move(to: CGPoint(x: 196, y: 512))
    eye.addCurve(to: CGPoint(x: 828, y: 512), control1: CGPoint(x: 356, y: 772), control2: CGPoint(x: 668, y: 772))
    eye.addCurve(to: CGPoint(x: 196, y: 512), control1: CGPoint(x: 668, y: 252), control2: CGPoint(x: 356, y: 252))
    c.addPath(eye); c.setFillColor(color(0xFFF6F0)); c.fillPath()

    let center = CGPoint(x: 512, y: 512)
    c.saveGState()
    c.addEllipse(in: CGRect(x: 352, y: 352, width: 320, height: 320)); c.clip()
    c.drawRadialGradient(gradient([color(0x8A3FA8), color(0x2B0F45)]), startCenter: CGPoint(x: 512, y: 440), startRadius: 0,
                         endCenter: center, endRadius: 170, options: .drawsAfterEndLocation)
    c.restoreGState()

    // Four-pointed star.
    let star = CGMutablePath()
    let long: CGFloat = 118, waist: CGFloat = 20
    star.move(to: CGPoint(x: 512, y: 512 + long))
    for (x, y) in [(1, 0), (0, -1), (-1, 0), (0, 1)] as [(CGFloat, CGFloat)] {
        let last = star.currentPoint
        let control = CGPoint(x: 512 + ((last.x - 512) / long + x) * waist, y: 512 + ((last.y - 512) / long + y) * waist)
        star.addQuadCurve(to: CGPoint(x: 512 + x * long, y: 512 + y * long), control: control)
    }
    c.addPath(star); c.setFillColor(color(0xFFE3B8)); c.fillPath()
    return c.makeImage()!
}

let set = folder.appendingPathComponent("Mira.iconset")
try FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)
for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let name = "icon_\(size)x\(size)\(scale == 2 ? "@2x" : "").png"
        let png = NSBitmapImageRep(cgImage: draw(size * scale)).representation(using: .png, properties: [:])!
        try png.write(to: set.appendingPathComponent(name))
    }
}
