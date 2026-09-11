// Renders Tiler's app icon (three tiles on a rounded square) into an .iconset folder.
// Usage: swift Scripts/make-icon.swift <output.iconset>
import AppKit

let output = URL(fileURLWithPath: CommandLine.arguments.dropFirst().first ?? "AppIcon.iconset")
try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)

func render(pixels: Int) -> Data {
    let size = CGFloat(pixels)
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8,
        samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
        bytesPerRow: 0, bitsPerPixel: 0
    )!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

    // macOS icon grid: the shape sits inside ~80% of the canvas.
    let inset = size * 0.1
    let body = NSRect(x: inset, y: inset, width: size - inset * 2, height: size - inset * 2)
    let radius = body.width * 0.225
    let shadow = NSShadow()
    shadow.shadowBlurRadius = size * 0.02
    shadow.shadowOffset = NSSize(width: 0, height: -size * 0.01)
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.3)
    shadow.set()
    let path = NSBezierPath(roundedRect: body, xRadius: radius, yRadius: radius)
    NSGradient(colors: [
        NSColor(calibratedRed: 0.36, green: 0.55, blue: 1.0, alpha: 1),
        NSColor(calibratedRed: 0.20, green: 0.33, blue: 0.86, alpha: 1),
    ])!.draw(in: path, angle: -90)
    NSShadow().set()

    let pad = body.width * 0.17, gap = body.width * 0.06, tileRadius = body.width * 0.06
    let inner = body.insetBy(dx: pad, dy: pad)
    let leftWidth = (inner.width - gap) * 0.46
    let rightWidth = inner.width - gap - leftWidth
    let halfHeight = (inner.height - gap) / 2
    let tiles: [(NSRect, CGFloat)] = [
        (NSRect(x: inner.minX, y: inner.minY, width: leftWidth, height: inner.height), 1.0),
        (NSRect(x: inner.minX + leftWidth + gap, y: inner.minY + halfHeight + gap, width: rightWidth, height: halfHeight), 0.88),
        (NSRect(x: inner.minX + leftWidth + gap, y: inner.minY, width: rightWidth, height: halfHeight), 0.64),
    ]
    for (rect, alpha) in tiles {
        NSColor.white.withAlphaComponent(alpha).setFill()
        NSBezierPath(roundedRect: rect, xRadius: tileRadius, yRadius: tileRadius).fill()
    }
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let name = scale == 1 ? "icon_\(points)x\(points).png" : "icon_\(points)x\(points)@2x.png"
        try render(pixels: points * scale).write(to: output.appendingPathComponent(name))
    }
}
print("Wrote \(output.path)")
