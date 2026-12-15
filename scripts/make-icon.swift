// Renders the app icon at every size macOS wants and writes Resources/AppIcon.icns.
// Usage: swift scripts/make-icon.swift   (run from the repo root)
import AppKit

func render(_ px: Int) -> Data {
    let s = CGFloat(px)
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let ctx = NSGraphicsContext.current!.cgContext

    // macOS icon grid: 824/1024 body with a soft shadow.
    let inset = s * 100 / 1024
    let body = CGRect(x: inset, y: inset, width: s - 2 * inset, height: s - 2 * inset)
    let radius = body.width * 0.225
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -s * 0.012), blur: s * 0.03,
                  color: CGColor(gray: 0, alpha: 0.35))
    ctx.addPath(CGPath(roundedRect: body, cornerWidth: radius, cornerHeight: radius, transform: nil))
    ctx.setFillColor(CGColor(red: 0.13, green: 0.12, blue: 0.15, alpha: 1))
    ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(CGPath(roundedRect: body, cornerWidth: radius, cornerHeight: radius, transform: nil))
    ctx.clip()
    let bg = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [
        CGColor(red: 0.24, green: 0.20, blue: 0.30, alpha: 1),
        CGColor(red: 0.10, green: 0.09, blue: 0.12, alpha: 1)] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(bg, start: CGPoint(x: body.minX, y: body.maxY), end: CGPoint(x: body.maxX, y: body.minY), options: [])

    // Notched wheel.
    let c = CGPoint(x: body.midX, y: body.midY - body.height * 0.02)
    let r = body.width * 0.3
    let path = CGMutablePath()
    path.addRect(body)
    let n = 16, nr = r * 0.1
    for i in 0..<n {
        let a = CGFloat(i) / CGFloat(n) * 2 * .pi + 0.1
        path.addEllipse(in: CGRect(x: c.x + cos(a) * r - nr, y: c.y + sin(a) * r - nr, width: 2 * nr, height: 2 * nr))
    }
    for i in 0..<5 {
        let a = CGFloat(i) / 5 * 2 * .pi + 0.3
        let wr = r * 0.2
        path.addEllipse(in: CGRect(x: c.x + cos(a) * r * 0.55 - wr, y: c.y + sin(a) * r * 0.55 - wr, width: 2 * wr, height: 2 * wr))
    }
    ctx.saveGState()
    ctx.addEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r))
    ctx.clip()
    ctx.addPath(path)
    ctx.clip(using: .evenOdd)
    let mint = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [
        CGColor(red: 0.55, green: 0.97, blue: 0.80, alpha: 1),
        CGColor(red: 0.25, green: 0.70, blue: 0.58, alpha: 1)] as CFArray, locations: [0, 1])!
    ctx.drawRadialGradient(mint, startCenter: CGPoint(x: c.x - r * 0.4, y: c.y + r * 0.4), startRadius: 0,
                           endCenter: c, endRadius: r * 1.3, options: [.drawsAfterEndLocation])
    ctx.restoreGState()

    // Hub, marker, and the coral pawl.
    ctx.setFillColor(CGColor(red: 0.13, green: 0.12, blue: 0.15, alpha: 1))
    ctx.fillEllipse(in: CGRect(x: c.x - r * 0.16, y: c.y - r * 0.16, width: r * 0.32, height: r * 0.32))
    ctx.setFillColor(CGColor(red: 1, green: 0.83, blue: 0.42, alpha: 1))
    let ma = CGFloat.pi * 0.62
    ctx.fillEllipse(in: CGRect(x: c.x + cos(ma) * r * 0.78 - r * 0.07, y: c.y + sin(ma) * r * 0.78 - r * 0.07,
                               width: r * 0.14, height: r * 0.14))
    ctx.beginPath()
    let top = c.y + r
    ctx.move(to: CGPoint(x: c.x - r * 0.13, y: top + r * 0.3))
    ctx.addLine(to: CGPoint(x: c.x + r * 0.13, y: top + r * 0.3))
    ctx.addLine(to: CGPoint(x: c.x, y: top - r * 0.06))
    ctx.closePath()
    ctx.setFillColor(CGColor(red: 1, green: 0.47, blue: 0.40, alpha: 1))
    ctx.fillPath()
    ctx.restoreGState()

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

let fm = FileManager.default
let tmp = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("fidgetpad.iconset")
try? fm.removeItem(at: tmp)
try! fm.createDirectory(at: tmp, withIntermediateDirectories: true)
for base in [16, 32, 128, 256, 512] {
    try! render(base).write(to: tmp.appendingPathComponent("icon_\(base)x\(base).png"))
    try! render(base * 2).write(to: tmp.appendingPathComponent("icon_\(base)x\(base)@2x.png"))
}
try! render(256).write(to: URL(fileURLWithPath: "assets/icon.png"))
let p = Process()
p.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
p.arguments = ["-c", "icns", tmp.path, "-o", "Resources/AppIcon.icns"]
try! p.run()
p.waitUntilExit()
print(p.terminationStatus == 0 ? "wrote Resources/AppIcon.icns and assets/icon.png" : "iconutil failed")
