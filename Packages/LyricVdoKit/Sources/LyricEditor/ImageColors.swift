import CoreGraphics
import Foundation
import ImageIO
import LyricCore

/// Reads colours out of pictures, for palettes and for checking that lyrics can be read.
public enum ImageColors {
    /// The colours that cover most of a picture, most common first, with near repeats left out.
    public static func palette(of url: URL, count: Int = 6) -> [RGBA] {
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 96]
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return [] }
        var groups: [Int: (sum: SIMD3<Double>, count: Int)] = [:]
        for pixel in pixels(of: image, in: nil) {
            let key = Int(pixel.x * 7.99) << 6 | Int(pixel.y * 7.99) << 3 | Int(pixel.z * 7.99)
            let old = groups[key] ?? (.zero, 0)
            groups[key] = (old.sum + pixel, old.count + 1)
        }
        var result: [SIMD3<Double>] = []
        for group in groups.values.sorted(by: { $0.count > $1.count }) {
            let color = group.sum / Double(group.count)
            if result.allSatisfy({ let gap = $0 - color; return (gap * gap).sum() > 0.035 }) { result.append(color) }
            if result.count == count { break }
        }
        return result.map { RGBA(red: $0.x, green: $0.y, blue: $0.z) }
    }

    /// The average colour in part of an image. The area runs from 0 to 1 from the top left.
    static func average(of image: CGImage, in area: CGRect) -> RGBA? {
        let values = pixels(of: image, in: area)
        guard !values.isEmpty else { return nil }
        let mean = values.reduce(.zero, +) / Double(values.count)
        return RGBA(red: mean.x, green: mean.y, blue: mean.z)
    }

    private static func pixels(of image: CGImage, in area: CGRect?) -> [SIMD3<Double>] {
        let width = image.width, height = image.height
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return [] }
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        guard let data = context.data?.assumingMemoryBound(to: UInt8.self) else { return [] }
        let unit = (area ?? CGRect(x: 0, y: 0, width: 1, height: 1)).intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
        guard !unit.isNull else { return [] }
        var result: [SIMD3<Double>] = []
        for y in Int(unit.minY * Double(height))..<Int(unit.maxY * Double(height)) {
            for x in Int(unit.minX * Double(width))..<Int(unit.maxX * Double(width)) {
                let i = (y * width + x) * 4
                result.append(SIMD3(Double(data[i]), Double(data[i + 1]), Double(data[i + 2])) / 255)
            }
        }
        return result
    }
}
