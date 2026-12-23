import CoreVideo
import IOSurface
import LyricCore
import LyricRender

/// Draws preview frames away from the main thread, with the same renderer as export.
actor PreviewWorker {
    struct Frame: @unchecked Sendable { let surface: IOSurfaceRef; let buffer: CVPixelBuffer }
    private let renderer: FrameRenderer
    private var buffers: [CVPixelBuffer] = []
    private var next = 0

    init(renderer: FrameRenderer) { self.renderer = renderer }

    func frame(_ project: Project, at time: MediaTime, width: Int, height: Int) -> Frame? {
        if buffers.first.map({ CVPixelBufferGetWidth($0) != width || CVPixelBufferGetHeight($0) != height }) ?? true {
            // Three, so the one on screen and the one about to be are never drawn into.
            buffers = (0..<3).compactMap { _ in Self.buffer(width: width, height: height) }
            next = 0
        }
        guard !buffers.isEmpty else { return nil }
        let buffer = buffers[next]
        next = (next + 1) % buffers.count
        renderer.render(project, at: time, into: buffer)
        return CVPixelBufferGetIOSurface(buffer).map { Frame(surface: $0.takeUnretainedValue(), buffer: buffer) }
    }

    private static func buffer(width: Int, height: Int) -> CVPixelBuffer? {
        var buffer: CVPixelBuffer?
        let options = [kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary, kCVPixelBufferMetalCompatibilityKey: true] as CFDictionary
        CVPixelBufferCreate(nil, width, height, kCVPixelFormatType_32BGRA, options, &buffer)
        if let buffer, let surface = CVPixelBufferGetIOSurface(buffer)?.takeUnretainedValue(),
           let space = CGColorSpace(name: CGColorSpace.sRGB)?.copyPropertyList() {
            IOSurfaceSetValue(surface, kIOSurfaceColorSpace, space)
        }
        return buffer
    }
}
