import Foundation
import Testing
@testable import LyricCore

/// What macOS really heard in generated speech, so these tests need no model.
struct LyricAlignerTests {
    private func heard(_ text: String) -> [HeardWord] {
        text.split(separator: " ").map { item in
            let parts = item.split(separator: "@")
            let numbers = parts[1].split(separator: "/").compactMap { Double($0) }
            return HeardWord(text: "\(parts[0]) ", start: MediaTime(seconds: numbers[0]), end: MediaTime(seconds: numbers[1]), confidence: numbers[2])
        }
    }
    private let bengali = "aaj@0/0.36/0.94 sokale@0.36/0.84/0.97 akase@0.84/1.38/0.95 megho@1.38/1.86/0.84 jomechhe@1.86/2.46/0.82 nodir@2.46/3.06/0.98 dhare@3.06/3.36/0.97 Ami@3.36/3.72/0.99 eca@3.72/4.08/0.96 bosey@4.08/4.5/0.99 achi@4.5/4.86/0.99 Tomar@4.86/5.4/0.99 kotha@5.4/5.82/1 mone@5.82/6.18/1 pore@6.18/6.48/0.99 barbar@6.48/6.96/0.94"
    private let bengaliLines = ["আজ সকালে আকাশে মেঘ জমেছে", "নদীর ধারে আমি একা বসে আছি", "তোমার কথা মনে পড়ে বারবার"].map { LyricLine(text: $0) }

    @Test func matchesBengaliScriptToLatinSpelling() throws {
        let words = heard(bengali)
        let result = try LyricAligner.suggestions(for: bengaliLines, heard: words)
        #expect(result.map(\.lineID) == bengaliLines.map(\.id))
        #expect(result.flatMap(\.words).map(\.start) == words.map(\.start))
        #expect(result.allSatisfy { !$0.needsReview })
    }

    @Test func matchesHindiWithAnEnglishLineHeardPoorly() throws {
        let words = heard("aaj@0/0.36/0.95 subah@0.36/0.66/0.98 aasmaan@0.66/1.2/0.94 mein@1.2/1.26/0.91 baadal@1.26/1.74/0.87 Chae@1.74/2.1/0.43 Hain.@2.1/2.4/0.46 come@2.4/2.64/0.33 on@2.64/2.88/0.47 lethas@2.88/3.48/0.24 go@3.48/3.66/0.68 back@3.66/3.96/0.87 home@3.96/4.2/0.9 chalo@4.2/4.8/0.97 hum@4.8/4.98/0.97 Ghar@4.98/5.34/0.98 vapas@5.34/5.76/0.95 Chalte@5.76/6.18/0.97 Hain.@6.18/6.54/0.43")
        let lines = ["आज सुबह आसमान में बादल छाए हैं", "Come on let us go back home", "चलो हम घर वापस चलते हैं"].map { LyricLine(text: $0) }
        let result = try LyricAligner.suggestions(for: lines, heard: words)
        #expect(result.map { $0.start.seconds } == [0, 2.4, 4.2])
        #expect(result.map(\.needsReview) == [false, true, false])
        #expect(result[1].words.count == 7)
        for suggestion in result { for (a, b) in zip(suggestion.words, suggestion.words.dropFirst()) { #expect(a.end <= b.start) } }
    }

    @Test func leavesOutLinesThatWereNotSung() throws {
        var lines = bengaliLines
        lines.insert(LyricLine(text: "Completely different words nobody sang"), at: 1)
        let result = try LyricAligner.suggestions(for: lines, heard: heard(bengali))
        #expect(result.map(\.lineID) == bengaliLines.map(\.id))
    }

    @Test func missedWordsGetTimesBetweenTheirNeighbours() throws {
        var words = heard(bengali)
        words.remove(at: 7)
        let result = try LyricAligner.suggestions(for: bengaliLines, heard: words)
        let missed = result[1].words[2]
        #expect(missed.start == words[6].end && missed.end == words[7].start)
        #expect(missed.confidence < 0.5)
    }

    @Test func applyingKeepsTextAndHandMadeTimes() throws {
        var project = Project()
        project.song = Song(mediaID: UUID(), sourceDuration: MediaTime(seconds: 10))
        project.song?.offset = MediaTime(seconds: 2)
        project.lyrics = bengaliLines
        project.lyrics[1].start = MediaTime(seconds: 4.9)
        let suggestions = try LyricAligner.suggestions(for: bengaliLines, heard: heard(bengali))
        #expect(project.apply(suggestions, replacing: false) == 2)
        #expect(project.lyrics.map { $0.start?.seconds } == [2, 4.9, 6.86])
        #expect(!project.lyrics[1].hasWordTiming)
        #expect(zip(project.lyrics, bengaliLines).allSatisfy { $0.text.utf8.elementsEqual($1.text.utf8) })
        // A hand-made time that contradicts a suggestion wins.
        project.lyrics = bengaliLines
        project.lyrics[2].start = MediaTime(seconds: 3)
        #expect(project.apply(suggestions, replacing: false) == 1)
        // Text edited since then no longer matches.
        project.lyrics = bengaliLines
        project.lyrics[0].setText("আজ বিকেলে আকাশে মেঘ জমেছে")
        #expect(project.apply(suggestions, replacing: true) == 2)
        #expect(project.lyrics[0].start == nil)
    }

    @Test func aLongSongIsMatchedQuickly() throws {
        let lines = (0..<40).flatMap { _ in bengaliLines.map { LyricLine(text: $0.text) } }
        let base = heard(bengali)
        let words = (0..<40).flatMap { verse in base.map { word in
            var word = word
            word.start += MediaTime(seconds: Double(verse) * 8); word.end += MediaTime(seconds: Double(verse) * 8)
            return word
        } }
        let began = ContinuousClock.now
        let result = try LyricAligner.suggestions(for: lines, heard: words)
        #expect(result.count == 120)
        #expect(result.last?.start == words[words.count - 5].start)
        print("aligned \(words.count) words in \(ContinuousClock.now - began)")
    }
}
