import Accelerate
import AVFoundation
import LyricCore

/// Peaks of a song at several resolutions. An hour of audio takes about 2 MB, never the decoded sound itself.
public struct Waveform: Equatable, Sendable {
    /// Peaks per second at the finest level.
    public static let finestRate = 200.0
    private static let sampleRate = 48_000.0
    private static let reduction = 4

    /// `levels[0]` is the finest. Each holds the loudest absolute sample in its slice, 0 to 255.
    public private(set) var levels: [[UInt8]]
    /// Average loudness at the finest level, for finding beats.
    public private(set) var loudness: [UInt8]

    init(peaks: [UInt8], loudness: [UInt8]) {
        self.loudness = loudness
        levels = [peaks]
        while let last = levels.last, last.count > 512 {
            levels.append(stride(from: 0, to: last.count, by: Self.reduction).map { start in
                last[start..<min(last.count, start + Self.reduction)].max() ?? 0
            })
        }
    }

    public var duration: Double { Double(levels[0].count) / Self.finestRate }

    /// Loudest sample in each of `count` equal slices between two source times, 0 to 1. Outside the song is 0.
    public func peaks(from start: Double, to end: Double, count: Int) -> [Float] {
        guard count > 0, end > start else { return [] }
        let step = (end - start) / Double(count)
        var level = 0
        var rate = Self.finestRate
        // Coarse peaks spill past a slice's edges, so keep at least eight per slice.
        while level + 1 < levels.count, step * rate / Double(Self.reduction) >= 8 { level += 1; rate /= Double(Self.reduction) }
        let data = levels[level]
        return (0..<count).map { index in
            let low = Int(((start + Double(index) * step) * rate).rounded(.down))
            let high = max(low + 1, Int(((start + Double(index + 1) * step) * rate).rounded(.up)))
            guard high > 0, low < data.count else { return 0 }
            return Float(data[max(0, low)..<min(data.count, high)].max() ?? 0) / 255
        }
    }

    /// Reads a song in small pieces. Stops promptly when the task is cancelled.
    @concurrent
    public static func make(from url: URL, progress: @escaping @Sendable (Double) -> Void = { _ in }) async throws -> Waveform {
        let asset = SongComposition.asset(url)
        let name = url.lastPathComponent
        guard let track = try await asset.loadTracks(withMediaType: .audio).first else { throw MediaError.noAudioTrack(name) }
        let total = try await track.load(.timeRange).duration.seconds
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: sampleRate, AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 32, AVLinearPCMIsFloatKey: true, AVLinearPCMIsNonInterleaved: false, AVLinearPCMIsBigEndianKey: false,
        ])
        output.alwaysCopiesSampleData = false
        reader.add(output)
        guard reader.startReading() else { throw MediaError.decodingFailed(name) }

        let slice = Int(sampleRate / finestRate)
        var peaks: [UInt8] = [], loudness: [UInt8] = []
        // The length is only what the file claims, so reserve no more than a few hours' worth.
        if total.isFinite, total > 0 { peaks.reserveCapacity(Int(min(total, 14_400) * finestRate) + 1) }
        var pending: [Float] = []
        func measure(_ samples: ArraySlice<Float>) {
            samples.withUnsafeBufferPointer { buffer in
                peaks.append(UInt8(min(1, vDSP.maximumMagnitude(buffer)) * 255))
                loudness.append(UInt8(min(1, vDSP.rootMeanSquare(buffer)) * 255))
            }
        }
        var reported = 0.0
        while let sample = output.copyNextSampleBuffer() {
            if Task.isCancelled { reader.cancelReading(); throw CancellationError() }
            guard let block = CMSampleBufferGetDataBuffer(sample) else { continue }
            let count = CMBlockBufferGetDataLength(block) / MemoryLayout<Float>.size
            let chunk = [Float](unsafeUninitializedCapacity: count) { buffer, filled in
                guard let base = buffer.baseAddress else { return }
                CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: count * MemoryLayout<Float>.size, destination: base)
                filled = count
            }
            pending += chunk
            var used = 0
            while pending.count - used >= slice { measure(pending[used..<(used + slice)]); used += slice }
            pending.removeFirst(used)
            let done = min(1, Double(peaks.count) / finestRate / max(0.001, total))
            if done - reported >= 0.02 { reported = done; progress(done) }
        }
        guard reader.status == .completed else { throw MediaError.decodingFailed(name) }
        if !pending.isEmpty { measure(pending[...]) }
        guard !peaks.isEmpty else { throw MediaError.decodingFailed(name) }
        return Waveform(peaks: peaks, loudness: loudness)
    }

    // MARK: Cache file

    private static let signature = Data("LVWF0001".utf8)
    public func encoded() -> Data { Self.signature + Data(levels[0]) + Data(loudness) }
    public init?(encoded data: Data) {
        let header = Self.signature.count
        guard data.prefix(header) == Self.signature, data.count > header, (data.count - header).isMultiple(of: 2) else { return nil }
        let body = [UInt8](data.dropFirst(header))
        self.init(peaks: Array(body[..<(body.count / 2)]), loudness: Array(body[(body.count / 2)...]))
    }
}

/// Finds a steady beat from loudness. The result is a guide the person can edit, never lyric timing.
public enum BeatFinder {
    /// Beat times in the song file, or empty when no steady pulse stands out.
    public static func beats(in waveform: Waveform) -> [MediaTime] {
        let rate = Waveform.finestRate
        let level = waveform.loudness.map { log(1 + Float($0)) }
        guard level.count > Int(rate * 4) else { return [] }
        // A beat is a sudden rise over the last few slices.
        var onset = [Float](repeating: 0, count: level.count)
        for i in 4..<level.count { onset[i] = max(0, level[i] - (level[i - 2] + level[i - 3] + level[i - 4]) / 3) }
        let mean = vDSP.mean(onset)
        guard mean > 0.001 else { return [] }
        let centred = onset.map { $0 - mean }
        let energy = vDSP.sumOfSquares(centred)

        func match(_ lag: Int) -> Float { vDSP.dot(centred[..<(centred.count - lag)], centred[lag...]) / energy }
        // 70 to 180 beats a minute, leaning towards 120 when two speeds fit equally.
        let lags = Int(rate * 60 / 180)...Int(rate * 60 / 70)
        let best = lags.map { lag -> (lag: Int, score: Float, raw: Float) in
            let raw = match(lag)
            let octaves = log2(Float(rate) * 60 / Float(lag) / 120)
            return (lag, raw * exp(-0.5 * octaves * octaves / 0.5), raw)
        }.max { $0.score < $1.score }
        guard let best, best.raw > 0.15 else { return [] }

        // Follow the pulse, correcting a little at each beat so slow drift doesn't add up.
        let period = Double(best.lag)
        let phase = (0..<best.lag).max { a, b in
            func sum(_ p: Int) -> Float { stride(from: p, to: min(onset.count, best.lag * 24), by: best.lag).reduce(0) { $0 + onset[$1] } }
            return sum(a) < sum(b)
        } ?? 0
        var position = Double(phase)
        var result: [MediaTime] = []
        let reach = max(1, best.lag / 12)
        while Int(position) < onset.count {
            let centre = Int(position.rounded())
            let window = max(0, centre - reach)...min(onset.count - 1, max(0, centre + reach))
            let peak = window.max { onset[$0] < onset[$1] } ?? centre
            let found = onset[peak] > mean * 2 ? Double(peak) : position
            result.append(MediaTime(seconds: found / rate))
            position = found * 0.5 + position * 0.5 + period
        }
        return result
    }
}
