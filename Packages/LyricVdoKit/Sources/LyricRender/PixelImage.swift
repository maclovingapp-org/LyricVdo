import CoreImage
import CoreVideo
import Foundation
import ImageIO
import simd

/// A bitmap in memory the GPU reads directly, so nothing is uploaded again for each frame.
final class PixelImage {
    let buffer: CVPixelBuffer
    let image: CIImage
    let width: Int, height: Int
    var bytes: Int { CVPixelBufferGetDataSize(buffer) }

    static func makeBuffer(width: Int, height: Int) -> CVPixelBuffer? {
        var buffer: CVPixelBuffer?
        let attributes: [CFString: Any] = [kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary, kCVPixelBufferMetalCompatibilityKey: true, kCVPixelBufferCGBitmapContextCompatibilityKey: true]
        CVPixelBufferCreate(nil, width, height, kCVPixelFormatType_32BGRA, attributes as CFDictionary, &buffer)
        return buffer
    }

    init?(width: Int, height: Int, draw: (CGContext) -> Void) {
        guard width > 0, height > 0, width <= 16_384, height <= 16_384, let buffer = Self.makeBuffer(width: width, height: height) else { return nil }
        CVPixelBufferLockBaseAddress(buffer, [])
        guard let base = CVPixelBufferGetBaseAddress(buffer),
              let context = CGContext(data: base, width: width, height: height, bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else {
            CVPixelBufferUnlockBaseAddress(buffer, [])
            return nil
        }
        context.clear(CGRect(x: 0, y: 0, width: width, height: height))
        draw(context)
        context.flush()
        CVPixelBufferUnlockBaseAddress(buffer, [])
        self.buffer = buffer; self.width = width; self.height = height
        // No colour matching: every bitmap is already sRGB, and blending happens on those values.
        image = CIImage(cvPixelBuffer: buffer, options: [.colorSpace: NSNull()])
    }

    /// A gradient with a little fixed noise, because plain 8-bit gradients show bands in dark colours.
    static func gradient(width: Int, height: Int, from a: SIMD3<Double>, to b: SIMD3<Double>, angle: Double) -> PixelImage? {
        PixelImage(width: width, height: height) { context in
            guard let data = context.data else { return }
            let stride = context.bytesPerRow
            let radians = angle * .pi / 180
            let (dx, dy) = (cos(radians), sin(radians))
            let half = (abs(dx) * Double(width) + abs(dy) * Double(height)) / 2
            nonisolated(unsafe) let pixels = data.assumingMemoryBound(to: UInt8.self)
            DispatchQueue.concurrentPerform(iterations: height) { row in
                let y = Double(height) / 2 - Double(row) - 0.5
                var pointer = pixels + row * stride
                var noise = UInt32(truncatingIfNeeded: row) &* 2_654_435_761 | 1
                for column in 0..<width {
                    let x = Double(column) + 0.5 - Double(width) / 2
                    let t = min(1, max(0, (x * dx + y * dy) / (2 * half) + 0.5))
                    noise ^= noise << 13; noise ^= noise >> 17; noise ^= noise << 5
                    let dither = Double(noise & 0xFFFF) / 65_536
                    let color = simd_max((a + (b - a) * t) * 255, .zero)
                    pointer[0] = UInt8(min(255, color.z + dither)); pointer[1] = UInt8(min(255, color.y + dither))
                    pointer[2] = UInt8(min(255, color.x + dither)); pointer[3] = 255
                    pointer += 4
                }
            }
        }
    }

    /// Reads a picture upright, in sRGB, no larger than needed.
    static func picture(at url: URL, maxPixel: (CGSize) -> CGFloat) -> PixelImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil), let size = pixelSize(source) else { return nil }
        let wanted = min(max(size.width, size.height), max(16, ceil(maxPixel(size))))
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
                                        kCGImageSourceThumbnailMaxPixelSize: wanted, kCGImageSourceShouldCacheImmediately: true]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        return PixelImage(width: image.width, height: image.height) { context in
            context.interpolationQuality = .high
            context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        }
    }

    static func pixelSize(_ source: CGImageSource) -> CGSize? {
        guard let info = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = info[kCGImagePropertyPixelWidth] as? CGFloat, let height = info[kCGImagePropertyPixelHeight] as? CGFloat,
              width > 0, height > 0 else { return nil }
        let turned = (info[kCGImagePropertyOrientation] as? Int ?? 1) >= 5
        return turned ? CGSize(width: height, height: width) : CGSize(width: width, height: height)
    }
}

/// Keeps recently used values and drops the oldest once they use too much memory.
struct MemoryCache<Key: Hashable, Value> {
    private var entries: [Key: (value: Value, cost: Int, used: Int)] = [:]
    private var clock = 0
    private(set) var total = 0
    let limit: Int
    init(limit: Int) { self.limit = limit }

    mutating func value(_ key: Key, cost: (Value) -> Int, make: () -> Value) -> Value {
        clock += 1
        if let entry = entries[key] { entries[key]!.used = clock; return entry.value }
        let value = make()
        let size = cost(value)
        entries[key] = (value, size, clock)
        total += size
        while total > limit, entries.count > 1, let oldest = entries.min(by: { $0.value.used < $1.value.used }) {
            total -= oldest.value.cost
            entries[oldest.key] = nil
        }
        return value
    }
    mutating func removeAll() { entries = [:]; total = 0 }
}
