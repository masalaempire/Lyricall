// Run from the project root with 'make icon'. All dimensions are in a 1024-point grid.
import AppKit

func color(_ r: Double, _ g: Double, _ b: Double, _ a: Double = 1) -> CGColor {
    CGColor(srgbRed: r, green: g, blue: b, alpha: a)
}

func icon(_ size: Int) -> Data {
    let cs = CGColorSpace(name: CGColorSpace.sRGB)!
    let c = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: size * 4,
                      space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let scale = CGFloat(size) / 1024
    c.scaleBy(x: scale, y: scale)
    let tile = CGPath(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824),
                      cornerWidth: 190, cornerHeight: 190, transform: nil)
    func gradient(_ colors: [CGColor], _ start: CGPoint, _ end: CGPoint) {
        let g = CGGradient(colorsSpace: cs, colors: colors as CFArray, locations: nil)!
        c.drawLinearGradient(g, start: start, end: end, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    }
    c.saveGState()
    c.setShadow(offset: CGSize(width: 0, height: -16 * scale), blur: 34 * scale, color: color(0,0,0,0.34))
    c.addPath(tile)
    c.fillPath()
    c.restoreGState()
    c.saveGState()
    c.addPath(tile)
    c.clip()
    gradient([color(0.63,0.98,0.5), color(0.01,0.65,0.43), color(0.01,0.23,0.26)],
             CGPoint(x: 275, y: 944), CGPoint(x: 690, y: 120))
    c.addEllipse(in: CGRect(x: -420, y: -980, width: 1880, height: 1570))
    c.clip()
    gradient([color(0.08,0.28,0.34,0.08), color(0.04,0.23,0.25,0.56)],
             CGPoint(x: 120, y: 310), CGPoint(x: 888, y: 330))
    c.restoreGState()
    c.addPath(tile)
    c.setLineWidth(6)
    c.setStrokeColor(color(1,1,1,0.32))
    c.strokePath()

    // A single speech bubble enclosing the rhythm of a sung phrase.
    let bubble = CGMutablePath()
    bubble.move(to: CGPoint(x: 358, y: 354))
    bubble.addCurve(to: CGPoint(x: 392, y: 762), control1: CGPoint(x: 148, y: 398), control2: CGPoint(x: 162, y: 762))
    bubble.addLine(to: CGPoint(x: 632, y: 762))
    bubble.addCurve(to: CGPoint(x: 632, y: 350), control1: CGPoint(x: 908, y: 762), control2: CGPoint(x: 908, y: 350))
    bubble.addLine(to: CGPoint(x: 526, y: 350))
    bubble.addLine(to: CGPoint(x: 387, y: 239))
    bubble.addQuadCurve(to: CGPoint(x: 350, y: 260), control: CGPoint(x: 345, y: 212))
    bubble.closeSubpath()
    let heights: [CGFloat] = [92, 184, 270, 152, 84]
    for (i, height) in heights.enumerated() {
        let box = CGRect(x: 482 + 96 * CGFloat(i - 2), y: 556 - height / 2, width: 60, height: height)
        bubble.addRoundedRect(in: box, cornerWidth: 30, cornerHeight: 30)
    }
    c.saveGState()
    c.setShadow(offset: CGSize(width: 0, height: -13 * scale), blur: 22 * scale, color: color(0,0.15,0.14,0.31))
    c.addPath(bubble)
    c.setFillColor(color(0.73,1,0.88))
    c.fillPath(using: .evenOdd)
    c.restoreGState()
    c.addPath(bubble)
    c.clip(using: .evenOdd)
    gradient([color(1,1,1),color(0.97,1,0.97),color(0.69,0.98,0.83)],
             CGPoint(x: 510, y: 740), CGPoint(x: 510, y: 235))
    return NSBitmapImageRep(cgImage: c.makeImage()!).representation(using: .png, properties: [:])!
}

for points in [16,32,128,256,512] {
    for scale in 1...2 {
        let filename = "icon_\(points)x\(points)" + (scale == 2 ? "@2x" : "") + ".png"
        try icon(points * scale).write(to: URL(filePath: ".build/Lyricall.iconset/" + filename))
    }
}
