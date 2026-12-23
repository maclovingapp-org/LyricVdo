import AVFoundation
import Foundation
@testable import LyricCore
import LyricMedia
import Testing

/// Measures Apple's speech models and our matching on generated speech, whose word times are known, with and without
/// music under it. Needs the models and voices, so it only runs with LYRICVDO_SPEECH=1. Speech is easier than singing.
@Suite(.enabled(if: ProcessInfo.processInfo.environment["LYRICVDO_SPEECH"] == "1"), .serialized)
struct SpeechBenchmark {
    struct Sample: Sendable { var name, language, voice: String; var lines: [String] }
    static let samples = [
        Sample(name: "Bengali", language: "bn_IN", voice: "Piya", lines: ["আজ সকালে আকাশে মেঘ জমেছে", "নদীর ধারে আমি একা বসে আছি", "তোমার কথা মনে পড়ে বারবার", "চলো আমরা বাড়ি ফিরে যাই", "বৃষ্টি এলে জানালা খুলে দিও", "স্বপ্নের ভেতর তোমায় খুঁজি"]),
        Sample(name: "Hindi", language: "hi_IN", voice: "Lekha", lines: ["आज सुबह आसमान में बादल छाए हैं", "नदी के किनारे मैं अकेला बैठा हूँ", "तुम्हारी बात बार बार याद आती है", "चलो हम घर वापस चलते हैं", "बारिश आए तो खिड़की खोल देना", "सपनों में तुमको ढूँढता हूँ"]),
        Sample(name: "English", language: "en_US", voice: "Samantha", lines: ["This morning clouds are gathering in the sky", "I am sitting alone beside the river", "I keep remembering what you said", "Come on let us go back home", "Open the window when the rain arrives", "I look for you inside my dreams"]),
        Sample(name: "Hindi and English", language: "mul_IN", voice: "Lekha", lines: ["आज सुबह आसमान में बादल छाए हैं", "Come on let us go back home", "चलो हम घर वापस चलते हैं", "I look for you inside my dreams"]),
    ]

    @Test(arguments: samples) func measure(_ sample: Sample) async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "speech-\(UUID())")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let provider = AppleSpeechProvider()
        let language = try #require(await provider.languages().first { $0.id == sample.language })
        try await provider.prepare(language) { _ in }
        let (speech, rate, reference) = try await Self.speak(sample)
        let lines = sample.lines.map { LyricLine(text: $0) }
        #expect(reference.count == lines.reduce(0) { $0 + $1.words.count })
        // Music as loud as the voice is 0 dB.
        for music in [nil, -12.0, -6, 0] as [Double?] {
            let url = folder.appending(path: "\(music ?? -99).caf")
            try Self.write(speech, rate: rate, music: music, to: url)
            let began = ContinuousClock.now
            let heard = try await provider.listen(to: url, language: language) { _ in }
            let suggestions = try LyricAligner.suggestions(for: lines, heard: heard)
            let took = ContinuousClock.now - began
            var errors: [Double] = []
            var starts: [Double] = []
            var index = 0
            for line in lines {
                if let suggestion = suggestions.first(where: { $0.lineID == line.id }) {
                    for (offset, word) in suggestion.words.enumerated() { errors.append(abs(word.start.seconds - reference[index + offset])) }
                    starts.append(abs(suggestion.start.seconds - reference[index]))
                }
                index += line.words.count
            }
            errors.sort()
            let median = errors.isEmpty ? -1 : errors[errors.count / 2] * 1000
            let close = errors.count { $0 <= 0.15 }
            print("SPEECH \(sample.name) | music \(music.map { "\(Int($0)) dB" } ?? "none") | heard \(heard.count)/\(reference.count) | lines \(suggestions.count)/\(lines.count), to check \(suggestions.count(where: \.needsReview)) | word median \(Int(median)) ms, within 150 ms \(close)/\(reference.count) | worst line start \(Int((starts.max() ?? -1) * 1000)) ms | \(took)")
            // What a draft of the lyrics would get wrong, apart from the timing above.
            let said = sample.lines.flatMap { line in LyricLine(text: line).words.map { word in String(line.utf16.dropFirst(word.lower).prefix(word.upper - word.lower)) ?? "" } }
            let wrote = heard.map(\.text).joined(separator: " ").split(whereSeparator: \.isWhitespace).map(String.init).filter { !SoundKey($0).letters.isEmpty }
            let spelling = Self.wrongWords(said, wrote) { SoundKey($0).letters == SoundKey($1).letters }
            let sound = Self.wrongWords(said, wrote) { SoundKey($0).similarity(to: SoundKey($1)) >= 0.75 }
            print("DRAFT \(sample.name) | music \(music.map { "\(Int($0)) dB" } ?? "none") | wrong by sound \(sound)/\(said.count)\(sample.language == "en_US" ? ", by spelling \(spelling)/\(said.count)" : "") | \(wrote.joined(separator: " "))")
            if music == nil { #expect(suggestions.count == lines.count); #expect(median < 150) }
        }
    }

    /// Words changed, missed or added: the top half of a word error rate.
    private static func wrongWords(_ said: [String], _ wrote: [String], same: (String, String) -> Bool) -> Int {
        var row = Array(0...wrote.count)
        for i in said.indices {
            var diagonal = row[0]
            row[0] = i + 1
            for j in wrote.indices {
                let above = row[j + 1]
                row[j + 1] = min(above + 1, row[j] + 1, diagonal + (same(said[i], wrote[j]) ? 0 : 1))
                diagonal = above
            }
        }
        return row[wrote.count]
    }

    @MainActor private static func speak(_ sample: Sample) async throws -> ([Float], Double, [Double]) {
        let text = sample.lines.joined(separator: ".\n")
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = try #require(AVSpeechSynthesisVoice.speechVoices().first { $0.name.contains(sample.voice) })
        let synthesizer = AVSpeechSynthesizer()
        let (stream, continuation) = AsyncStream.makeStream(of: ([Float], Double, Int, [(Int, Int)]).self)
        synthesizer.write(utterance) { buffer in
            guard let buffer = buffer as? AVAudioPCMBuffer else { return }
            guard buffer.frameLength > 0, let data = buffer.floatChannelData else { continuation.finish(); return }
            continuation.yield((Array(UnsafeBufferPointer(start: data[0], count: Int(buffer.frameLength))), buffer.format.sampleRate, 4, []))
        } toMarkerCallback: { markers in
            continuation.yield(([], 0, 0, markers.filter { $0.mark == .word }.map { ($0.textRange.location, Int($0.byteSampleOffset) / 4) }))
        }
        var samples: [Float] = [], rate = 0.0, marks: [(Int, Int)] = []
        for await (part, partRate, _, words) in stream { samples += part; if partRate > 0 { rate = partRate }; marks += words }
        // The voice may speak two words as one mark (“I am”), so give every word the time of the mark it falls in.
        var reference: [Double] = []
        for word in WordTokenizer.words(in: text) {
            let mark = marks.last { $0.0 <= word.lower }
            reference.append(Double(mark?.1 ?? 0) / rate)
        }
        return (samples, rate, reference)
    }

    /// A busy chord pattern with a kick, written as stereo at 48 kHz like a real song file.
    private static func write(_ voice: [Float], rate: Double, music: Double?, to url: URL) throws {
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 2))
        let count = Int(Double(voice.count) / rate * 48_000)
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(count)))
        buffer.frameLength = AVAudioFrameCount(count)
        var band = [Float](repeating: 0, count: count)
        let chords: [[Double]] = [[220, 277.2, 329.6], [196, 246.9, 293.7], [174.6, 220, 261.6], [164.8, 207.7, 246.9]]
        for index in 0..<count {
            let time = Double(index) / 48_000
            let beat = time.truncatingRemainder(dividingBy: 0.5)
            var value = sin(2 * .pi * 55 * beat) * exp(-beat * 18) * 2
            for note in chords[Int(time / 2) % 4] { for harmonic in 1...5 { value += sin(2 * .pi * note * Double(harmonic) * time) / Double(harmonic) * 0.3 } }
            band[index] = Float(value)
        }
        func level(_ samples: [Float]) -> Double { (samples.reduce(0.0) { $0 + Double($1 * $1) } / Double(max(1, samples.count))).squareRoot() }
        let gain = music.map { Float(level(voice) / level(band) * pow(10, $0 / 20)) } ?? 0
        for index in 0..<count {
            let position = Double(index) / 48_000 * rate
            let low = min(voice.count - 1, Int(position))
            let sample = voice[low] + (voice[min(voice.count - 1, low + 1)] - voice[low]) * Float(position - Double(low))
            for channel in 0..<2 { buffer.floatChannelData?[channel][index] = (sample + band[index] * gain) * 0.5 }
        }
        let file = try AVAudioFile(forWriting: url, settings: format.settings)
        try file.write(from: buffer)
    }
}
