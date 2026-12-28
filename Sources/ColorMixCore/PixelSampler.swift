import Foundation

/// Reads a color off a photo: the average of a small round spot, so one noisy pixel or a bit of
/// texture doesn't throw the goal off.
public enum PixelSampler {
    /// The average color of the pixels within `radius` of (`x`, `y`) in an 8-bit RGBA buffer
    /// (rows top to bottom, 4 bytes a pixel, sRGB). Averaged in linear light, the way the eye blends
    /// a fine pattern seen from a distance. Nil when the spot misses the image.
    public static func average(rgba: [UInt8], width: Int, height: Int, x: Int, y: Int, radius: Int) -> SRGB? {
        guard width > 0, height > 0, rgba.count >= width * height * 4 else { return nil }
        let r = max(radius, 0)
        let x0 = max(x - r, 0), x1 = min(x + r, width - 1)
        let y0 = max(y - r, 0), y1 = min(y + r, height - 1)
        guard x0 <= x1, y0 <= y1 else { return nil }
        var sum = (r: 0.0, g: 0.0, b: 0.0)
        var count = 0
        for py in y0...y1 {
            for px in x0...x1 {
                let dx = px - x, dy = py - y
                guard dx * dx + dy * dy <= r * r else { continue }
                let i = (py * width + px) * 4
                sum.r += linear[Int(rgba[i])]
                sum.g += linear[Int(rgba[i + 1])]
                sum.b += linear[Int(rgba[i + 2])]
                count += 1
            }
        }
        guard count > 0 else { return nil }
        let n = Double(count)
        return SRGB(r: SRGB.encode(sum.r / n), g: SRGB.encode(sum.g / n), b: SRGB.encode(sum.b / n))
    }

    private static let linear: [Double] = (0...255).map { SRGB.linearize(Double($0) / 255) }
}
