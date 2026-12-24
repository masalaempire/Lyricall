import AppKit

// Match the two icon centers in dmg.py on standard and Retina displays.
let size = NSSize(width: 560, height: 250)
let artwork = NSImage(size: size)
for scale in [1, 2] {
    let pixels = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width) * scale,
        pixelsHigh: Int(size.height) * scale, bitsPerSample: 8, samplesPerPixel: 4,
        hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    pixels.size = size
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: pixels)
    NSColor.clear.setFill()
    NSRect(origin: .zero, size: size).fill()
    let path = NSBezierPath()
    let y = size.height - 108
    path.move(to: .init(x: 249, y: y))
    path.line(to: .init(x: 311, y: y))
    path.move(to: .init(x: 294, y: y + 17))
    path.line(to: .init(x: 311, y: y))
    path.line(to: .init(x: 294, y: y - 17))
    path.lineWidth = 5.5
    path.lineCapStyle = .round
    path.lineJoinStyle = .round
    NSColor(srgbRed: 0.36, green: 0.57, blue: 0.47, alpha: 1).setStroke()
    path.stroke()
    NSGraphicsContext.restoreGraphicsState()
    artwork.addRepresentation(pixels)
}
try artwork.tiffRepresentation!.write(to: URL(fileURLWithPath: ".build/installer.tiff"))
