import AVFoundation
import CoreVideo
import LyricCore
import LyricRender

public enum ExportError: LocalizedError, Equatable {
    case missingMedia([String]), notEnoughSpace(needed: Int64), encoder(String), verification(String)
    public var errorDescription: String? {
        switch self {
        case .missingMedia(let names): "Some files are missing: \(names.formatted())."
        case .notEnoughSpace: "There isn’t enough free space for this video."
        case .encoder: "The video could not be encoded."
        case .verification: "The finished video did not pass its check, so it was not saved."
        }
    }
    public var recoverySuggestion: String? {
        switch self {
        case .missingMedia: "Relink the missing files, then export again."
        case .notEnoughSpace(let needed): "About \(needed.formatted(.byteCount(style: .file))) is needed. Free up space or choose another disk."
        case .encoder(let detail): "Try a lower resolution or another format. Details: \(detail)"
        case .verification(let detail): "Export again. If it keeps happening, try another format. Details: \(detail)"
        }
    }
}

public struct ExportRequest: Sendable {
    public var project: Project
    public var mediaURLs: [UUID: URL]
    public var destination: URL
    /// Part of the video to render, or nil for all of it.
    public var range: Range<MediaTime>?
    public init(project: Project, mediaURLs: [UUID: URL], destination: URL, range: Range<MediaTime>? = nil) {
        self.project = project; self.mediaURLs = mediaURLs; self.destination = destination; self.range = range
    }
    public var canvas: Canvas { project.canvas.scaled(shortSide: project.export.shortSide) }
    var frames: Range<Int> {
        let rate = project.export.frameRate
        let all = rate.frameCount(for: project.duration)
        guard let range else { return 0..<all }
        let first = min(all - 1, max(0, rate.nearestFrame(to: range.lowerBound)))
        return first..<max(first + 1, min(all, rate.nearestFrame(to: range.upperBound)))
    }
    public var duration: MediaTime { project.export.frameRate.time(ofFrame: frames.count) }
    public var estimatedBytes: Int64 { project.export.estimatedBytes(for: canvas, duration: duration) }
}

/// Facts read back from a finished file.
public struct ExportReport: Equatable, Sendable {
    public var width, height: Int
    public var frameRate: Double
    public var duration: Double
    public var hasAudio: Bool
    public var bytes: Int64
    public var renderSeconds: Double
    /// Largest average difference between a decoded frame and the same frame drawn again, 0 to 255.
    public var largestFrameDifference: Double
}

public enum VideoExporter {
    /// Renders to a temporary file, checks it, then moves it into place. The destination is never half written.
    @concurrent
    public static func export(_ request: ExportRequest, progress: @escaping @Sendable (Double) -> Void = { _ in }) async throws -> ExportReport {
        try checkMedia(request)
        let fileManager = FileManager.default
        let folder = try fileManager.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: request.destination, create: true)
        defer { try? fileManager.removeItem(at: folder) }
        let needed = request.estimatedBytes + request.estimatedBytes / 5
        if let free = try? folder.resourceValues(forKeys: [.volumeAvailableCapacityKey]).volumeAvailableCapacity, Int64(free) < needed {
            throw ExportError.notEnoughSpace(needed: needed)
        }
        let temporary = folder.appending(path: "video.\(request.project.export.fileExtension)")
        let clock = ContinuousClock()
        let start = clock.now
        let renderer = FrameRenderer()
        renderer.setMedia(request.mediaURLs)
        try await write(request, to: temporary, renderer: renderer, progress: progress)
        let elapsed = start.duration(to: clock.now) / .seconds(1)
        let report = try await verify(temporary, request, renderer: renderer, renderSeconds: elapsed)
        try Task.checkCancellation()
        if fileManager.fileExists(atPath: request.destination.path(percentEncoded: false)) {
            _ = try fileManager.replaceItemAt(request.destination, withItemAt: temporary)
        } else { try fileManager.moveItem(at: temporary, to: request.destination) }
        progress(1)
        return report
    }

    private static func checkMedia(_ request: ExportRequest) throws {
        let project = request.project
        var used = Set(project.background.pictures.map(\.mediaID))
        if project.export.includesAudio, let song = project.song { used.insert(song.mediaID) }
        if project.export.codec == .proRes4444Overlay { used.formIntersection([project.song?.mediaID].compactMap(\.self)) }
        let missing = project.media.filter { item in
            used.contains(item.id) && !(request.mediaURLs[item.id].map { FileManager.default.isReadableFile(atPath: $0.path(percentEncoded: false)) } ?? false)
        }
        if !missing.isEmpty { throw ExportError.missingMedia(missing.map(\.name)) }
    }

    private static func videoSettings(_ request: ExportRequest) -> [String: Any] {
        let settings = request.project.export
        let canvas = request.canvas
        let codec: AVVideoCodecType = switch settings.codec {
        case .h264: .h264
        case .proRes422: .proRes422
        case .proRes422HQ: .proRes422HQ
        case .proRes4444Overlay: .proRes4444
        }
        var result: [String: Any] = [
            AVVideoCodecKey: codec, AVVideoWidthKey: canvas.width, AVVideoHeightKey: canvas.height,
            AVVideoColorPropertiesKey: [AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
                                        AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
                                        AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2],
        ]
        if settings.codec == .h264 {
            result[AVVideoCompressionPropertiesKey] = [
                AVVideoAverageBitRateKey: Int(settings.videoBitRate(for: canvas)),
                AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel,
                AVVideoExpectedSourceFrameRateKey: settings.frameRate.rawValue,
                AVVideoMaxKeyFrameIntervalKey: settings.frameRate.rawValue * 2,
            ] as [String: Any]
        }
        return result
    }

    private static func write(_ request: ExportRequest, to url: URL, renderer: FrameRenderer, progress: @escaping @Sendable (Double) -> Void) async throws {
        let settings = request.project.export
        let canvas = request.canvas
        // AVFoundation's writer and inputs are used by one task each, so sharing the references is safe.
        nonisolated(unsafe) let writer = try AVAssetWriter(outputURL: url, fileType: settings.isProRes ? .mov : .mp4)
        writer.shouldOptimizeForNetworkUse = !settings.isProRes
        nonisolated(unsafe) let video = AVAssetWriterInput(mediaType: .video, outputSettings: videoSettings(request))
        video.expectsMediaDataInRealTime = false
        video.mediaTimeScale = 600
        nonisolated(unsafe) let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: video, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: canvas.width, kCVPixelBufferHeightKey as String: canvas.height,
            kCVPixelBufferMetalCompatibilityKey as String: true, kCVPixelBufferIOSurfacePropertiesKey as String: [:] as [String: Any],
        ])
        guard writer.canAdd(video) else { throw ExportError.encoder("\(canvas.width) × \(canvas.height) is not supported") }
        writer.add(video)

        let frames = request.frames
        let rate = CMTimeScale(settings.frameRate.rawValue)
        let start = CMTime(value: CMTimeValue(frames.lowerBound), timescale: rate)
        let end = CMTime(value: CMTimeValue(frames.upperBound), timescale: rate)

        nonisolated(unsafe) var audio: (reader: AVAssetReader, output: AVAssetReaderOutput, input: AVAssetWriterInput)?
        if settings.includesAudio, let song = request.project.song, let source = request.mediaURLs[song.mediaID] {
            let composition = try await SongComposition.make(song: song, url: source)
            if composition.asset.duration > start {
                let reader = try AVAssetReader(asset: composition.asset)
                reader.timeRange = CMTimeRange(start: start, end: min(end, composition.asset.duration))
                let pcm: [String: Any] = [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 48_000, AVNumberOfChannelsKey: 2,
                                          AVLinearPCMBitDepthKey: 32, AVLinearPCMIsFloatKey: true, AVLinearPCMIsNonInterleaved: false, AVLinearPCMIsBigEndianKey: false]
                let output = AVAssetReaderAudioMixOutput(audioTracks: composition.asset.tracks(withMediaType: .audio), audioSettings: pcm)
                output.audioMix = composition.mix
                reader.add(output)
                let encoded: [String: Any] = settings.isProRes
                    ? [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 48_000, AVNumberOfChannelsKey: 2, AVLinearPCMBitDepthKey: 24,
                       AVLinearPCMIsFloatKey: false, AVLinearPCMIsNonInterleaved: false, AVLinearPCMIsBigEndianKey: false]
                    : [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 48_000, AVNumberOfChannelsKey: 2, AVEncoderBitRateKey: 256_000]
                let input = AVAssetWriterInput(mediaType: .audio, outputSettings: encoded)
                input.expectsMediaDataInRealTime = false
                guard writer.canAdd(input) else { throw ExportError.encoder("audio format") }
                writer.add(input)
                audio = (reader, output, input)
            }
        }

        guard writer.startWriting() else { throw ExportError.encoder(writer.error?.localizedDescription ?? "could not start") }
        writer.startSession(atSourceTime: start)

        @Sendable func waitUntilReady(_ isReady: () -> Bool) async throws {
            while !isReady() {
                try Task.checkCancellation()
                guard writer.status == .writing else { throw ExportError.encoder(writer.error?.localizedDescription ?? "stopped early") }
                try await Task.sleep(for: .milliseconds(1))
            }
        }
        let project = request.project
        let content: FrameRenderer.Content = settings.codec == .proRes4444Overlay ? .lyricsOnly : .full
        do {
            try await withThrowingTaskGroup(of: Void.self) { group in
                group.addTask {
                    var reported = 0
                    for frame in frames {
                        try await waitUntilReady { video.isReadyForMoreMediaData }
                        try Task.checkCancellation()
                        let appended = try autoreleasepool { () throws -> Bool in
                            var buffer: CVPixelBuffer?
                            guard let pool = adaptor.pixelBufferPool, CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer) == kCVReturnSuccess, let buffer else {
                                throw ExportError.encoder("out of memory")
                            }
                            renderer.render(project, at: settings.frameRate.time(ofFrame: frame), content: content, into: buffer)
                            CVBufferSetAttachment(buffer, kCVImageBufferColorPrimariesKey, kCVImageBufferColorPrimaries_ITU_R_709_2, .shouldPropagate)
                            CVBufferSetAttachment(buffer, kCVImageBufferTransferFunctionKey, kCVImageBufferTransferFunction_ITU_R_709_2, .shouldPropagate)
                            CVBufferSetAttachment(buffer, kCVImageBufferYCbCrMatrixKey, kCVImageBufferYCbCrMatrix_ITU_R_709_2, .shouldPropagate)
                            if content == .lyricsOnly {
                                CVBufferSetAttachment(buffer, kCVImageBufferAlphaChannelModeKey, kCVImageBufferAlphaChannelMode_PremultipliedAlpha, .shouldPropagate)
                            }
                            return adaptor.append(buffer, withPresentationTime: CMTime(value: CMTimeValue(frame), timescale: rate))
                        }
                        guard appended else { throw ExportError.encoder(writer.error?.localizedDescription ?? "a frame was refused") }
                        let done = frame - frames.lowerBound + 1
                        if done * 200 / frames.count > reported { reported = done * 200 / frames.count; progress(Double(done) / Double(frames.count) * 0.98) }
                    }
                    video.markAsFinished()
                }
                if let audio {
                    nonisolated(unsafe) let (reader, output, input) = audio
                    group.addTask {
                        guard reader.startReading() else { throw ExportError.encoder(reader.error?.localizedDescription ?? "audio could not be read") }
                        while true {
                            try await waitUntilReady { input.isReadyForMoreMediaData }
                            guard let sample = output.copyNextSampleBuffer() else { break }
                            guard input.append(sample) else { throw ExportError.encoder(writer.error?.localizedDescription ?? "audio was refused") }
                        }
                        guard reader.status == .completed else { throw ExportError.encoder(reader.error?.localizedDescription ?? "audio stopped early") }
                        input.markAsFinished()
                    }
                }
                try await group.waitForAll()
            }
            try Task.checkCancellation()
        } catch {
            audio?.reader.cancelReading()
            writer.cancelWriting()
            throw error
        }
        writer.endSession(atSourceTime: end)
        await writer.finishWriting()
        guard writer.status == .completed else { throw ExportError.encoder(writer.error?.localizedDescription ?? "could not finish") }
    }

    /// Opens the finished file and compares it with what was asked for.
    private static func verify(_ url: URL, _ request: ExportRequest, renderer: FrameRenderer, renderSeconds: Double) async throws -> ExportReport {
        let asset = AVURLAsset(url: url, options: [AVURLAssetPreferPreciseDurationAndTimingKey: true])
        guard let track = try await asset.loadTracks(withMediaType: .video).first else { throw ExportError.verification("no video track") }
        let (size, rate, range) = try await track.load(.naturalSize, .nominalFrameRate, .timeRange)
        let canvas = request.canvas
        let settings = request.project.export
        let wanted = Double(request.frames.count) / Double(settings.frameRate.rawValue)
        guard Int(size.width) == canvas.width, Int(size.height) == canvas.height else { throw ExportError.verification("size \(size)") }
        guard abs(range.duration.seconds - wanted) <= 1.5 / Double(settings.frameRate.rawValue) else { throw ExportError.verification("duration \(range.duration.seconds), expected \(wanted)") }
        guard request.frames.count < 10 || abs(Double(rate) - Double(settings.frameRate.rawValue)) < 0.1 else { throw ExportError.verification("frame rate \(rate)") }
        let hasAudio = try await !asset.loadTracks(withMediaType: .audio).isEmpty
        let songPlays = request.project.song.map { $0.offset + $0.playedDuration > settings.frameRate.time(ofFrame: request.frames.lowerBound) } ?? false
        guard hasAudio == (settings.includesAudio && songPlays) else { throw ExportError.verification(hasAudio ? "unexpected audio" : "no audio") }

        var largest = 0.0
        if settings.codec != .proRes4444Overlay {
            let generator = AVAssetImageGenerator(asset: asset)
            generator.requestedTimeToleranceBefore = .zero
            generator.requestedTimeToleranceAfter = .zero
            for share in [0.1, 0.5, 0.9] {
                let index = min(request.frames.count - 1, Int(Double(request.frames.count) * share))
                let decoded = try await generator.image(at: CMTime(value: CMTimeValue(index), timescale: CMTimeScale(settings.frameRate.rawValue))).image
                let time = settings.frameRate.time(ofFrame: request.frames.lowerBound + index)
                guard let drawn = renderer.cgImage(request.project, at: time, width: canvas.width, height: canvas.height) else { continue }
                largest = max(largest, FrameComparison.averageDifference(decoded, drawn))
            }
            guard largest < 12 else { throw ExportError.verification("picture differs by \(largest.formatted(.number.precision(.fractionLength(1))))") }
        }
        let bytes = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
        return ExportReport(width: canvas.width, height: canvas.height, frameRate: Double(rate), duration: range.duration.seconds, hasAudio: hasAudio,
                            bytes: Int64(bytes), renderSeconds: renderSeconds, largestFrameDifference: largest)
    }
}

public enum FrameComparison {
    /// Average difference per colour value after scaling both to a small size, 0 to 255. Colour profiles are ignored.
    public static func averageDifference(_ a: CGImage, _ b: CGImage) -> Double {
        let (x, y) = (bytes(a), bytes(b))
        guard !x.isEmpty else { return 255 }
        return Double(zip(x, y).reduce(0) { $0 + abs(Int($1.0) - Int($1.1)) }) / Double(x.count)
    }
    private static func bytes(_ image: CGImage) -> [UInt8] {
        let side = 256
        let space = CGColorSpace(name: CGColorSpace.sRGB)
        var result = [UInt8](repeating: 0, count: side * side * 4)
        guard let space, let plain = image.copy(colorSpace: space) else { return [] }
        result.withUnsafeMutableBytes { buffer in
            let context = CGContext(data: buffer.baseAddress, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4, space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
            context?.interpolationQuality = .medium
            context?.draw(plain, in: CGRect(x: 0, y: 0, width: side, height: side))
        }
        return result
    }
}
