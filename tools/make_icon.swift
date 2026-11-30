// Generates AppIcon.icns: run `swift tools/make_icon.swift` from the project folder.
import AppKit

func render(_ px: Int) -> Data {
    let s = CGFloat(px)
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px,
                               bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let ctx = NSGraphicsContext.current!.cgContext

    // macOS icon grid: 824/1024 body with shadow margin.
    let inset = s * 100 / 1024
    let body = CGRect(x: inset, y: inset, width: s - 2 * inset, height: s - 2 * inset)
    let radius = body.width * 0.225
    let path = CGPath(roundedRect: body, cornerWidth: radius, cornerHeight: radius, transform: nil)

    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -s * 0.012), blur: s * 0.03,
                  color: NSColor.black.withAlphaComponent(0.35).cgColor)
    ctx.addPath(path); ctx.setFillColor(NSColor.black.cgColor); ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(path); ctx.clip()
    let bg = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                        colors: [NSColor(red: 0.10, green: 0.78, blue: 0.47, alpha: 1).cgColor,
                                 NSColor(red: 0.02, green: 0.45, blue: 0.55, alpha: 1).cgColor] as CFArray,
                        locations: [0, 1])!
    ctx.drawLinearGradient(bg, start: CGPoint(x: body.minX, y: body.maxY),
                           end: CGPoint(x: body.maxX, y: body.minY), options: [])
    // soft top highlight
    let hl = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                        colors: [NSColor.white.withAlphaComponent(0.25).cgColor,
                                 NSColor.white.withAlphaComponent(0).cgColor] as CFArray,
                        locations: [0, 1])!
    ctx.drawLinearGradient(hl, start: CGPoint(x: 0, y: body.maxY), end: CGPoint(x: 0, y: body.midY), options: [])
    ctx.restoreGState()

    // Battery outline
    let bw = body.width * 0.62, bh = body.width * 0.34
    let bx = body.midX - bw / 2 - body.width * 0.025, by = body.midY - bh / 2
    let line = body.width * 0.045
    let shell = CGRect(x: bx, y: by, width: bw, height: bh)
    let shellPath = CGPath(roundedRect: shell.insetBy(dx: line / 2, dy: line / 2),
                           cornerWidth: bh * 0.24, cornerHeight: bh * 0.24, transform: nil)
    ctx.setStrokeColor(NSColor.white.cgColor)
    ctx.setLineWidth(line)
    ctx.addPath(shellPath); ctx.strokePath()
    // terminal nub
    let nub = CGRect(x: shell.maxX + line * 0.6, y: shell.midY - bh * 0.17, width: line * 1.1, height: bh * 0.34)
    ctx.addPath(CGPath(roundedRect: nub, cornerWidth: line * 0.5, cornerHeight: line * 0.5, transform: nil))
    ctx.setFillColor(NSColor.white.cgColor); ctx.fillPath()
    // fill level (~75%)
    let pad = line * 1.6
    let inner = shell.insetBy(dx: pad, dy: pad)
    let level = CGRect(x: inner.minX, y: inner.minY, width: inner.width * 0.74, height: inner.height)
    ctx.addPath(CGPath(roundedRect: level, cornerWidth: inner.height * 0.18, cornerHeight: inner.height * 0.18, transform: nil))
    ctx.setFillColor(NSColor.white.withAlphaComponent(0.92).cgColor); ctx.fillPath()

    // Lightning bolt cut out of the fill
    let c = CGPoint(x: shell.midX, y: shell.midY), h = bh * 0.78, w = h * 0.55
    let bolt = CGMutablePath()
    bolt.move(to: CGPoint(x: c.x + w * 0.10, y: c.y + h / 2))
    bolt.addLine(to: CGPoint(x: c.x - w * 0.45, y: c.y - h * 0.06))
    bolt.addLine(to: CGPoint(x: c.x - w * 0.02, y: c.y - h * 0.06))
    bolt.addLine(to: CGPoint(x: c.x - w * 0.12, y: c.y - h / 2))
    bolt.addLine(to: CGPoint(x: c.x + w * 0.45, y: c.y + h * 0.08))
    bolt.addLine(to: CGPoint(x: c.x + w * 0.02, y: c.y + h * 0.08))
    bolt.closeSubpath()
    ctx.addPath(bolt)
    ctx.setFillColor(NSColor(red: 0.04, green: 0.55, blue: 0.50, alpha: 1).cgColor)
    ctx.fillPath()
    ctx.addPath(bolt)
    ctx.setStrokeColor(NSColor.white.cgColor); ctx.setLineWidth(line * 0.45); ctx.setLineJoin(.round)
    ctx.strokePath()

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

let set = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "AppIcon.iconset")
try? FileManager.default.removeItem(at: set)
try! FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)
for base in [16, 32, 128, 256, 512] {
    try! render(base).write(to: set.appendingPathComponent("icon_\(base)x\(base).png"))
    try! render(base * 2).write(to: set.appendingPathComponent("icon_\(base)x\(base)@2x.png"))
}
