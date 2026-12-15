import AppKit

// Draw at each target scale so the two window silhouettes stay crisp at Finder sizes.
func drawIcon(pixels: Int) -> Data {
    let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    let context = NSGraphicsContext(bitmapImageRep: bitmap)!
    NSGraphicsContext.current = context
    defer { NSGraphicsContext.restoreGraphicsState() }
    let scale = CGFloat(pixels) / 1024
    context.cgContext.scaleBy(x: scale, y: scale)
    let tile = NSBezierPath(
        roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824),
        xRadius: 186, yRadius: 186)
    let navy = NSColor(srgbRed: 0.09, green: 0.15, blue: 0.44, alpha: 1)
    let blue = NSColor(srgbRed: 0.19, green: 0.52, blue: 1, alpha: 1)
    NSGradient(starting: navy, ending: blue)!.draw(in: tile, angle: 65)
    func window(_ x: CGFloat, _ y: CGFloat, color: NSColor) {
        color.setFill()
        NSBezierPath(
            roundedRect: NSRect(x: x, y: y, width: 492, height: 392),
            xRadius: 65, yRadius: 65
        ).fill()
    }
    window(202, 390, color: NSColor(srgbRed: 0.48, green: 0.92, blue: 1, alpha: 1))
    window(304, 266, color: navy.withAlphaComponent(0.36))
    window(330, 242, color: .white)
    navy.setFill()
    for rect in [
        NSRect(x: 548, y: 328, width: 56, height: 220),
        NSRect(x: 476, y: 516, width: 200, height: 48),
        NSRect(x: 500, y: 312, width: 152, height: 48),
    ] {
        NSBezierPath(roundedRect: rect, xRadius: 12, yRadius: 12).fill()
    }
    return bitmap.representation(using: .png, properties: [:])!
}

let folder = URL(fileURLWithPath: CommandLine.arguments[1])
for size in [16, 32, 128, 256, 512] {
    for factor in 1...2 {
        let suffix = factor == 2 ? "@2x" : ""
        let file = folder.appendingPathComponent("icon_\(size)x\(size)\(suffix).png")
        try drawIcon(pixels: size * factor).write(to: file)
    }
}
