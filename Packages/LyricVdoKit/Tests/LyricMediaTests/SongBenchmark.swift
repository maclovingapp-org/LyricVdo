import Foundation
import LyricCore
import LyricMedia
import Testing

/// Runs Auto Sync on real songs: LYRICVDO_SONGS=<folder>, laid out as TestSongs/README.md says. With an .lrc or .srt it
/// measures the error of each line start. Without one it can only say how many lines were found, not whether they are
/// right. The results hold lyrics, so they stay in the folder.
@Suite(.enabled(if: ProcessInfo.processInfo.environment["LYRICVDO_SONGS"] != nil), .serialized)
struct SongBenchmark {
    @Test func measure() async throws {
        let folder = URL(filePath: try #require(ProcessInfo.processInfo.environment["LYRICVDO_SONGS"]))
        let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil).sorted { $0.path < $1.path }
        let songs = files.filter { ["wav", "mp3", "m4a", "aif", "aiff", "flac"].contains($0.pathExtension.lowercased()) }
        let provider = AppleSpeechProvider()
        let available = await provider.languages()
        var measured = 0
        for song in songs {
            let base = song.deletingPathExtension()
            guard let data = try? Data(contentsOf: base.appendingPathExtension("txt")) else { print("SONG \(base.lastPathComponent) | no .txt, skipped"); continue }
            let lines = try LyricImporter.lines(from: data, format: try #require(LyricFormat(fileExtension: "txt")))
            let reference = try ["lrc", "srt"].lazy.compactMap { type -> [LyricLine]? in
                guard let data = try? Data(contentsOf: base.appendingPathExtension(type)), let format = LyricFormat(fileExtension: type) else { return nil }
                return try LyricImporter.lines(from: data, format: format)
            }.first
            let chosen = try #require(SpeechLanguage.best(for: lines, in: available))
            // The app's own choice first, then the mixed model and those for the language the file name starts with.
            let others = available.filter { $0.id != chosen.id && ($0.isMixed || $0.id.hasPrefix(base.lastPathComponent.prefix(2) + "_")) }
            for language in [chosen] + others {
                try await provider.prepare(language) { _ in }
                let began = ContinuousClock.now
                let heard = try await provider.listen(to: song, language: language) { _ in }
                let found = try LyricAligner.suggestions(for: lines, heard: heard)
                let took = ContinuousClock.now - began
                var report = "SONG \(base.lastPathComponent) | \(language.id)\(language.id == chosen.id ? " (app's choice)" : "") | heard \(heard.count) | lines \(found.count)/\(lines.count), to check \(found.count(where: \.needsReview)) | \(took)"
                if let reference, reference.count == lines.count {
                    let errors = zip(lines, reference).compactMap { line, known -> Double? in
                        guard let start = known.start, let match = found.first(where: { $0.lineID == line.id }) else { return nil }
                        return abs(match.start.seconds - start.seconds)
                    }.sorted()
                    if !errors.isEmpty { report += " | line start median \(Int(errors[errors.count / 2] * 1000)) ms, worst \(Int(errors[errors.count - 1] * 1000)) ms, within 300 ms \(errors.count { $0 <= 0.3 })/\(lines.count)" }
                } else { report += " | no reference times" }
                print(report)
                var detail: [String] = []
                for (index, line) in lines.enumerated() {
                    if let match = found.first(where: { $0.lineID == line.id }) {
                        detail.append(String(format: "%02d %7.2f %7.2f %.2f", index + 1, match.start.seconds, match.end.seconds, match.confidence) + (match.needsReview ? " check " : " ") + line.text)
                    } else { detail.append(String(format: "%02d not found ", index + 1) + line.text) }
                }
                detail.append("\nHeard")
                detail += heard.map { String(format: "%7.2f %7.2f %.2f ", $0.start.seconds, $0.end.seconds, $0.confidence) + $0.text }
                try detail.joined(separator: "\n").write(to: folder.appending(path: "\(base.lastPathComponent).\(language.id).result.txt"), atomically: true, encoding: .utf8)
                measured += 1
            }
        }
        #expect(measured > 0)
    }
}
