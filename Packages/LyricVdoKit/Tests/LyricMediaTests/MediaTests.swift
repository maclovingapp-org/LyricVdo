import AVFoundation
import CryptoKit
import ImageIO
import LyricCore
import LyricRender
import Testing
import UniformTypeIdentifiers
@testable import LyricMedia

private func s(_ value: Double) -> MediaTime { MediaTime(seconds: value) }

/// Generated files, so no one's music is in the repository.
final class Fixture {
    let folder = FileManager.default.temporaryDirectory.appending(path: "lyricvdo-\(UUID())")
    init() throws { try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }
    deinit { try? FileManager.default.removeItem(at: folder) }

    /// Quiet tone with a short loud click every half second from 0.25 s.
    func song(seconds: Double, rate: Double = 44_100, ext: String = "wav", formatID: AudioFormatID = kAudioFormatLinearPCM) throws -> URL {
        let url = folder.appending(path: "song-\(seconds).\(ext)")
        var settings: [String: Any] = [AVFormatIDKey: formatID, AVSampleRateKey: rate, AVNumberOfChannelsKey: 2]
        if formatID == kAudioFormatLinearPCM { settings[AVLinearPCMBitDepthKey] = 16 }
        let file = try AVAudioFile(forWriting: url, settings: settings)
        let block = AVAudioFrameCount(rate)
        var written = 0
        let total = Int(seconds * rate)
        while written < total {
            let count = min(Int(block), total - written)
            let buffer = try #require(AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: block))
            buffer.frameLength = AVAudioFrameCount(count)
            for i in 0..<count {
                let t = Double(written + i) / rate
                let sinceClick = (t + 0.25).truncatingRemainder(dividingBy: 0.5)
                let value = Float(sin(t * 2 * .pi * 220) * 0.05 + (t >= 0.25 && sinceClick < 0.02 ? sin(t * 2 * .pi * 1500) * 0.8 : 0))
                buffer.floatChannelData![0][i] = value; buffer.floatChannelData![1][i] = value
            }
            try file.write(from: buffer)
            written += count
        }
        return url
    }
    func picture(_ hue: Double, name: String) throws -> URL {
        let url = folder.appending(path: name)
        let c = CGContext(data: nil, width: 1600, height: 1200, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        for i in 0..<16 {
            c.setFillColor(CGColor(srgbRed: hue, green: Double(i) / 24, blue: 1 - hue, alpha: 1)); c.fill(CGRect(x: i * 100, y: 0, width: 100, height: 1200))
        }
        let d = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(d, c.makeImage()!, nil); CGImageDestinationFinalize(d)
        return url
    }
    func project(seconds: Double) async throws -> (Project, [UUID: URL]) {
        var p = Project()
        let files = [try song(seconds: seconds), try picture(0.2, name: "a.png"), try picture(0.8, name: "b.png")]
        p.media = files.enumerated().map { MediaItem(kind: $0 == 0 ? .audio : .image, name: $1.lastPathComponent, storage: .embedded(fileName: $1.lastPathComponent)) }
        p.song = Song(mediaID: p.media[0].id, sourceDuration: try await AudioFile.inspect(files[0]).duration)
        p.background.pictures = p.media.dropFirst().map { Picture(mediaID: $0.id, duration: s(seconds / 2)) }
        let texts = ["নদীর বুকে চাঁদের আলো", "क्षितिज पर रोशनी है", "Hold the light until the morning"]
        p.lyrics = texts.enumerated().map { LyricLine(text: $1, start: s(Double($0) * seconds / 3), end: s(Double($0 + 1) * seconds / 3)) }
        return (p, Dictionary(uniqueKeysWithValues: zip(p.media.map(\.id), files)))
    }
    func digest(_ urls: some Sequence<URL>) throws -> [URL: SHA256.Digest] {
        try Dictionary(uniqueKeysWithValues: urls.map { ($0, SHA256.hash(data: try Data(contentsOf: $0))) })
    }
}

/// First moment the sound passes a level, in seconds.
func firstLoudMoment(_ url: URL, above level: Float = 0.3) async throws -> Double? {
    let asset = AVURLAsset(url: url)
    let reader = try AVAssetReader(asset: asset)
    let output = AVAssetReaderAudioMixOutput(audioTracks: try await asset.loadTracks(withMediaType: .audio), audioSettings: [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 48_000, AVNumberOfChannelsKey: 1, AVLinearPCMBitDepthKey: 32, AVLinearPCMIsFloatKey: true, AVLinearPCMIsNonInterleaved: false])
    reader.add(output); reader.startReading()
    while let sample = output.copyNextSampleBuffer() {
        let start = CMSampleBufferGetPresentationTimeStamp(sample).seconds
        let data = try CMSampleBufferGetDataBuffer(sample)!.dataBytes()
        let found = data.withUnsafeBytes { $0.bindMemory(to: Float.self).firstIndex { abs($0) > level } }
        if let found { reader.cancelReading(); return start + Double(found) / 48_000 }
    }
    return nil
}

@Suite(.serialized) struct MediaTests {
    let fixture: Fixture
    init() throws { fixture = try Fixture() }

    @Test func readsFormats() async throws {
        for (ext, id, name) in [("wav", kAudioFormatLinearPCM, "PCM"), ("aiff", kAudioFormatLinearPCM, "PCM"), ("m4a", kAudioFormatMPEG4AAC, "AAC"), ("flac", kAudioFormatFLAC, "FLAC"), ("m4a", kAudioFormatAppleLossless, "Apple Lossless")] {
            let info = try await AudioFile.inspect(fixture.song(seconds: 3, ext: ext, formatID: id))
            #expect(info.format == name && info.sampleRate == 44_100 && info.channels == 2)
            #expect(abs(info.duration.seconds - 3) < 0.06, "\(ext) \(info.duration.seconds)")
        }
        let bad = fixture.folder.appending(path: "bad.mp3")
        try Data("not audio".utf8).write(to: bad)
        await #expect(throws: MediaError.unsupportedAudio("bad.mp3")) { try await AudioFile.inspect(bad) }
    }

    /// Real MP3 files from LAME, made from the same clicks. macOS can't write MP3. The waveform, the speech reader and
    /// the exported video must agree on where a click is, as MP3 files start with a short encoder delay.
    @Test(arguments: ["clicks-cbr", "clicks-vbr"]) func mp3KeepsItsTiming(_ name: String) async throws {
        let url = try #require(Bundle.module.url(forResource: name, withExtension: "mp3", subdirectory: "Resources"))
        let info = try await AudioFile.inspect(url)
        #expect(info.format == "MP3" && info.sampleRate == 44_100 && abs(info.duration.seconds - 4) < 0.06, "\(info)")
        let wave = try await Waveform.make(from: url)
        #expect(wave.peaks(from: 0.25, to: 0.27, count: 1)[0] > 0.6 && wave.peaks(from: 0.3, to: 0.7, count: 1)[0] < 0.15)
        let file = try AVAudioFile(forReading: url)
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)))
        try file.read(into: buffer)
        let click = try #require((0..<Int(buffer.frameLength)).first { abs(buffer.floatChannelData![0][$0]) > 0.3 })
        #expect(abs(Double(click) / 44_100 - 0.25) < 0.005)
        var (p, urls) = try await fixture.project(seconds: 4)
        urls[p.media[0].id] = url
        p.song = Song(mediaID: p.media[0].id, sourceDuration: info.duration)
        let destination = fixture.folder.appending(path: "mp3.mp4")
        _ = try await VideoExporter.export(ExportRequest(project: p, mediaURLs: urls, destination: destination))
        let loud = try #require(try await firstLoudMoment(destination))
        #expect(abs(loud - 0.25) < 0.01, "\(loud)")
    }

    @Test func waveform() async throws {
        let wave = try await Waveform.make(from: fixture.song(seconds: 20))
        #expect(abs(wave.duration - 20) < 0.02)
        #expect(wave.peaks(from: 0.25, to: 0.27, count: 1)[0] > 0.7)
        #expect(wave.peaks(from: 0.3, to: 0.7, count: 1)[0] < 0.1)
        #expect(wave.peaks(from: 0, to: 20, count: 40).allSatisfy { $0 > 0.7 })
        #expect(wave.peaks(from: 25, to: 30, count: 3) == [0, 0, 0])
        #expect(Waveform(encoded: wave.encoded()) == wave)
        #expect(Waveform(encoded: Data("junk".utf8)) == nil)
    }

    @Test func waveformStopsWhenCancelled() async throws {
        let url = try fixture.song(seconds: 600)
        let task = Task { try await Waveform.make(from: url) }
        try await Task.sleep(for: .milliseconds(20))
        task.cancel()
        await #expect(throws: CancellationError.self) { try await task.value }
    }

    @Test func beats() async throws {
        let found = BeatFinder.beats(in: try await Waveform.make(from: fixture.song(seconds: 20)))
        #expect((36...41).contains(found.count))
        for beat in found.dropFirst(2).dropLast(2) {
            let off = (beat.seconds + 0.25).truncatingRemainder(dividingBy: 0.5)
            #expect(min(off, 0.5 - off) < 0.03)
        }
    }

    @Test func exportsAndKeepsTheOriginals() async throws {
        var (p, urls) = try await fixture.project(seconds: 4)
        let before = try fixture.digest(urls.values)
        p.placeSong(offset: s(1), trimStart: s(0.5))
        let destination = fixture.folder.appending(path: "out.mp4")
        try Data("old".utf8).write(to: destination)
        let report = try await VideoExporter.export(ExportRequest(project: p, mediaURLs: urls, destination: destination))
        #expect(report.width == 1920 && report.height == 1080 && report.hasAudio)
        #expect(abs(report.duration - 4.5) < 0.04 && abs(report.frameRate - 30) < 0.01)
        #expect(report.largestFrameDifference < 6, "\(report.largestFrameDifference)")
        // The click at 0.75 s in the file lands at 0.75 - 0.5 + 1 = 1.25 s in the video.
        let loud = try #require(try await firstLoudMoment(destination))
        #expect(abs(loud - 1.25) < 0.01, "\(loud)")
        #expect(try fixture.digest(urls.values) == before)
    }

    @Test func partOfAVideo() async throws {
        let (p, urls) = try await fixture.project(seconds: 6)
        let destination = fixture.folder.appending(path: "part.mp4")
        let report = try await VideoExporter.export(ExportRequest(project: p, mediaURLs: urls, destination: destination, range: s(2)..<s(3)))
        #expect(abs(report.duration - 1) < 0.04)
        let loud = try #require(try await firstLoudMoment(destination))
        #expect(abs(loud - 0.25) < 0.01, "\(loud)")
    }

    @Test func masters() async throws {
        var (p, urls) = try await fixture.project(seconds: 1)
        for codec in [ExportSettings.Codec.proRes422, .proRes422HQ, .proRes4444Overlay] {
            p.export.codec = codec
            let destination = fixture.folder.appending(path: "\(codec).mov")
            let report = try await VideoExporter.export(ExportRequest(project: p, mediaURLs: urls, destination: destination))
            #expect(report.hasAudio && report.height == 1080)
            if codec == .proRes4444Overlay {
                let image = try await AVAssetImageGenerator(asset: AVURLAsset(url: destination)).image(at: CMTime(value: 1, timescale: 2)).image
                #expect(![.none, .noneSkipFirst, .noneSkipLast].contains(image.alphaInfo))
            }
        }
    }

    @Test func cancellingLeavesTheOldFile() async throws {
        let (p, urls) = try await fixture.project(seconds: 60)
        let destination = fixture.folder.appending(path: "cancel.mp4")
        try Data("keep me".utf8).write(to: destination)
        let request = ExportRequest(project: p, mediaURLs: urls, destination: destination)
        let task = Task { try await VideoExporter.export(request) }
        try await Task.sleep(for: .milliseconds(400))
        task.cancel()
        await #expect(throws: CancellationError.self) { try await task.value }
        #expect(try String(contentsOf: destination, encoding: .utf8) == "keep me")
    }

    @Test func missingFilesStopTheExport() async throws {
        var (p, urls) = try await fixture.project(seconds: 1)
        urls[p.media[1].id] = nil
        p.export.frameRate = .fps24
        let request = ExportRequest(project: p, mediaURLs: urls, destination: fixture.folder.appending(path: "x.mp4"))
        await #expect(throws: ExportError.missingMedia(["a.png"])) { try await VideoExporter.export(request) }
    }

    /// Thirty seconds at every size and the fastest rates. Slow, so it runs only when asked for.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["LYRICVDO_LONG_EXPORT"] != nil))
    func thirtySecondExports() async throws {
        let (base, urls) = try await fixture.project(seconds: 30)
        let cases: [(Canvas, Int, FrameRate)] = [(.landscape, 1080, .fps30), (.landscape, 1080, .fps60), (.landscape, 2160, .fps24), (.landscape, 2160, .fps30), (.landscape, 2160, .fps60), (.portrait, 1080, .fps30), (.portrait, 2160, .fps30), (.portrait, 2160, .fps60), (.square, 1080, .fps25), (.landscape, 1080, .fps50)]
        for (canvas, side, rate) in cases {
            var p = base
            p.canvas = canvas; p.export.shortSide = side; p.export.frameRate = rate
            let request = ExportRequest(project: p, mediaURLs: urls, destination: fixture.folder.appending(path: "long.mp4"))
            let r = try await VideoExporter.export(request)
            #expect(r.width == request.canvas.width && r.height == request.canvas.height && r.hasAudio && abs(r.duration - 30) < 0.05)
            print("MEASURED \(r.width)x\(r.height)@\(rate.rawValue): \(r.renderSeconds.formatted(.number.precision(.fractionLength(1)))) s for 30 s, \(r.bytes / 1_000_000) MB (estimate \(request.estimatedBytes / 1_000_000)), frame difference \(r.largestFrameDifference.formatted(.number.precision(.fractionLength(2))))")
        }
    }
}
