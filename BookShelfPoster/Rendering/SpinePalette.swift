import UIKit

/// The colours a generated spine is drawn in.
struct SpinePalette {
    var background: UIColor
    var foreground: UIColor

    /// Cloth colours for books with no cover art.
    private static let cloth: [UInt32] = [
        0x7a2e2e, 0x2e4a6b, 0x3d5a3a, 0x5a3d6b, 0x8a6a2a, 0x2f2f35, 0xa34a2a, 0x285a5a,
    ]

    static func fallback(key: String) -> SpinePalette {
        let hex = cloth[Int(StableRandom.hash(key) % UInt64(cloth.count))]
        return SpinePalette(background: UIColor(hex: hex), foreground: UIColor(hex: 0xf0e8d7))
    }

    /// Spine colour from the cover's left edge, where a wraparound jacket
    /// meets the spine; lettering from the most vivid contrasting colour.
    static func extract(from cover: CGImage) -> SpinePalette? {
        let width = 40, height = 60
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        guard let context = CGContext(
            data: &pixels, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        context.draw(cover, in: CGRect(x: 0, y: 0, width: width, height: height))

        func pixel(_ x: Int, _ y: Int) -> SIMD3<Double> {
            let i = (y * width + x) * 4
            return SIMD3(Double(pixels[i]), Double(pixels[i + 1]), Double(pixels[i + 2])) / 255
        }
        func luminance(_ c: SIMD3<Double>) -> Double { 0.299 * c.x + 0.587 * c.y + 0.114 * c.z }

        var edge = SIMD3<Double>(repeating: 0)
        for y in 0..<height { for x in 0..<3 { edge += pixel(x, y) } }
        let background = edge / Double(height * 3)

        var best: SIMD3<Double>?
        var bestScore = 0.0
        for y in stride(from: 0, to: height, by: 2) {
            for x in stride(from: 4, to: width, by: 2) {
                let colour = pixel(x, y)
                let contrast = abs(luminance(colour) - luminance(background))
                let score = contrast * (0.4 + colour.max() - colour.min())
                if score > bestScore {
                    bestScore = score
                    best = colour
                }
            }
        }

        let foreground: SIMD3<Double>
        if let best, abs(luminance(best) - luminance(background)) > 0.4 {
            foreground = best
        } else {
            foreground = luminance(background) > 0.55 ? SIMD3(0.12, 0.10, 0.09) : SIMD3(0.96, 0.93, 0.88)
        }
        return SpinePalette(background: UIColor(background), foreground: UIColor(foreground))
    }
}

extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xff) / 255, green: CGFloat((hex >> 8) & 0xff) / 255,
                  blue: CGFloat(hex & 0xff) / 255, alpha: 1)
    }

    fileprivate convenience init(_ rgb: SIMD3<Double>) {
        self.init(red: rgb.x, green: rgb.y, blue: rgb.z, alpha: 1)
    }
}
