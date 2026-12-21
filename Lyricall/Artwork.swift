import AppKit
import SwiftUI
import ImageIO

struct Artwork: Sendable {
    let image: CGImage?
    let primary: Color
    let secondary: Color

    static let fallback = Artwork(image: nil, primary: Color(red: 0.48, green: 0.59, blue: 0.34),
                                 secondary: Color(red: 0.10, green: 0.29, blue: 0.20))

    static func extract(_ data: Data) -> Artwork {
        let options = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                       kCGImageSourceThumbnailMaxPixelSize: 180,
                       kCGImageSourceCreateThumbnailWithTransform: true] as CFDictionary
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options),
              let context = CGContext(data: nil, width: 12, height: 12, bitsPerComponent: 8, bytesPerRow: 48,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let pixels = context.data?.assumingMemoryBound(to: UInt8.self) else { return .fallback }
        context.interpolationQuality = .medium
        context.draw(image, in: CGRect(x: 0, y: 0, width: 12, height: 12))
        // Weight saturated midtones more than white labels and dark album borders.
        func tint(_ columns: Range<Int>) -> Color {
            var rgb = SIMD3<Double>.zero
            var total = 0.0
            for y in 0..<12 {
                for x in columns {
                    let i = (y * 12 + x) * 4
                    let pixel = SIMD3(Double(pixels[i]), Double(pixels[i + 1]), Double(pixels[i + 2])) / 255
                    let weight = 0.08 + pixel.max() - pixel.min()
                    rgb += pixel * weight
                    total += weight
                }
            }
            rgb /= total
            rgb = (rgb - rgb.min() * 0.52) * (0.63 / max(0.18, rgb.max() - rgb.min() * 0.52))
            return Color(red: rgb.x, green: rgb.y, blue: rgb.z)
        }
        return Artwork(image: image, primary: tint(0..<6), secondary: tint(6..<12))
    }
}
