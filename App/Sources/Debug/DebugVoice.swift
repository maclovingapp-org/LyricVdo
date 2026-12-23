#if DEBUG
import AVFoundation

/// Writes speech to a file, with the time each line starts.
@MainActor
enum DebugVoice {
    static func speak(_ lines: [String], voice: String, to url: URL) async throws -> [(text: String, start: Double)] {
        let text = lines.joined(separator: ".\n")
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice.speechVoices().first { $0.name.contains(voice) }
        let synthesizer = AVSpeechSynthesizer()
        let (stream, continuation) = AsyncStream.makeStream(of: ([Float], Double, [(Int, Int)]).self)
        synthesizer.write(utterance) { buffer in
            guard let buffer = buffer as? AVAudioPCMBuffer, buffer.frameLength > 0, let data = buffer.floatChannelData else { continuation.finish(); return }
            continuation.yield((Array(UnsafeBufferPointer(start: data[0], count: Int(buffer.frameLength))), buffer.format.sampleRate, []))
        } toMarkerCallback: { markers in
            continuation.yield(([], 0, markers.filter { $0.mark == .word }.map { ($0.textRange.location, Int($0.byteSampleOffset) / 4) }))
        }
        var samples: [Float] = [], rate = 22_050.0, marks: [(Int, Int)] = []
        for await (part, partRate, words) in stream { samples += part; if partRate > 0 { rate = partRate }; marks += words }
        guard !samples.isEmpty, let format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)) else { throw CocoaError(.fileWriteUnknown) }
        buffer.frameLength = buffer.frameCapacity
        for (index, sample) in samples.enumerated() { buffer.floatChannelData?[0][index] = sample }
        try AVAudioFile(forWriting: url, settings: format.settings).write(from: buffer)
        var offset = 0
        return lines.map { line in
            defer { offset += (line as NSString).length + 2 }
            return (line, Double(marks.first { $0.0 >= offset }?.1 ?? 0) / rate)
        }
    }
}
#endif
