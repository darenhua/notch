import AppKit

let destination = URL(fileURLWithPath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)

func color(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: r / 255, green: g / 255, blue: b / 255, alpha: a)
}
func render(_ dimension: Int) -> Data {
    let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: dimension, pixelsHigh: dimension, bitsPerSample: 8, samplesPerPixel: 4,
        hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    let context = NSGraphicsContext(bitmapImageRep: bitmap)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = context
    let s = CGFloat(dimension) / 1024
    let cg = context.cgContext
    cg.scaleBy(x: s, y: s)
    let frame = CGRect(x: 100, y: 100, width: 824, height: 824)
    let plate = NSBezierPath(roundedRect: frame, xRadius: 189, yRadius: 189)
    cg.saveGState()
    cg.setShadow(offset: CGSize(width: 0, height: -14 * s), blur: 28 * s, color: color(0, 0, 0, 0.38).cgColor)
    color(19, 24, 39).setFill()
    plate.fill()
    cg.restoreGState()
    NSGradient(colors: [color(43, 48, 71), color(14, 17, 27), color(18, 21, 35)])!.draw(in: plate, angle: -66)
    cg.saveGState()
    plate.addClip()
    for (point, tint) in [
        (CGPoint(x: 280, y: 885), color(62, 120, 242, 0.52)), (CGPoint(x: 770, y: 145), color(128, 84, 239, 0.6)),
        (CGPoint(x: 108, y: 365), color(80, 228, 203, 0.31)),
    ] {
        let colors = [tint.cgColor, tint.withAlphaComponent(0).cgColor]
        let g = CGGradient(
            colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: [0, 1])!
        cg.drawRadialGradient(g, startCenter: point, startRadius: 0, endCenter: point, endRadius: 418, options: [])
    }
    cg.restoreGState()
    color(227, 243, 255, 0.20).setStroke()
    plate.lineWidth = 5
    plate.stroke()
    let c = CGPoint(x: 512, y: 512)
    let ring = NSBezierPath()
    ring.appendArc(withCenter: c, radius: 249, startAngle: 43, endAngle: 317, clockwise: false)
    ring.lineCapStyle = .round
    ring.lineWidth = 101
    cg.saveGState()
    cg.setShadow(offset: .zero, blur: 54 * s, color: color(97, 142, 255, 0.66).cgColor)
    color(116, 156, 246).setStroke()
    ring.stroke()
    cg.restoreGState()
    cg.saveGState()
    cg.addPath(ring.cgPath)
    cg.setLineWidth(101)
    cg.setLineCap(.round)
    cg.replacePathWithStrokedPath()
    cg.clip()
    let gradient = NSGradient(colors: [color(107, 247, 217), color(130, 174, 255), color(191, 150, 255)])!
    gradient.draw(
        from: CGPoint(x: 350, y: 826), to: CGPoint(x: 613, y: 193),
        options: [.drawsBeforeStartingLocation, .drawsAfterEndingLocation])
    cg.restoreGState()
    cg.setShadow(offset: .zero, blur: 25 * s, color: color(199, 232, 255, 0.5).cgColor)
    NSColor.white.setFill()
    NSBezierPath(ovalIn: NSRect(x: 442, y: 442, width: 140, height: 140)).fill()
    NSGraphicsContext.restoreGraphicsState()
    return bitmap.representation(using: .png, properties: [:])!
}
for n in [16, 32, 128, 256, 512] {
    for s in 1...2 {
        let file = "icon_\(n)x\(n)\(s==1 ? "":"@2x").png"
        try render(n * s).write(to: destination.appendingPathComponent(file))
    }
}
