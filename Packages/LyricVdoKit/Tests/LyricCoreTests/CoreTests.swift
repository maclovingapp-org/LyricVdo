import Foundation
import Testing
@testable import LyricCore

private func s(_ value: Double) -> MediaTime { MediaTime(seconds: value) }
/// Original test lines, written for this project.
enum Sample {
    static let bengali = "নদীর বুকে চাঁদের আলো, ক্ষণিক স্বপ্ন জাগে"
    static let hindi = "क्षितिज पर रोशनी है, चलो साथ चलें"
    static let english = "Hold the light until the morning"
    static let arabic = "ضوء القمر فوق البحر"
    static let decomposed = "Cafe\u{301} \u{09A1}\u{09BC} \u{0995}\u{09C7}\u{09BE} 👩‍👩‍👧 \u{200D}x\u{200C}y"
}

@Suite struct TimeTests {
    @Test func frameTimesAreExact() {
        for rate in FrameRate.allCases {
            #expect(rate.time(ofFrame: rate.rawValue * 3600) == s(3600))
            for frame in stride(from: 0, to: 20_000, by: 7) { #expect(rate.nearestFrame(to: rate.time(ofFrame: frame)) == frame) }
            #expect(rate.frameCount(for: s(30)) == rate.rawValue * 30)
        }
    }
    @Test func display() {
        #expect(s(62.345).display == "1:02.345")
        #expect(s(3661.5).display == "1:01:01.500")
        #expect(MediaTime(display: "1:02.345") == s(62.345))
        #expect(MediaTime(display: "83.5") == s(83.5))
        #expect(MediaTime(display: "1:75") == nil)
        #expect(MediaTime(display: "abc") == nil)
    }
}

@Suite struct TextTests {
    @Test func wordsStayOnWholeCharacters() {
        for text in [Sample.bengali, Sample.hindi, Sample.english, Sample.arabic, Sample.decomposed, "月の光が海を照らす", "แสงจันทร์ส่องทะเล", "  leading\nand  gaps "] {
            let line = LyricLine(text: text)
            var valid = line
            valid.validateWords()
            #expect(valid.words == line.words)
            #expect(line.words.map { line.text(of: $0) }.joined().filter { !$0.isWhitespace } == text.filter { !$0.isWhitespace })
        }
        #expect(LyricLine(text: Sample.bengali).words.count == 7)
        #expect(LyricLine(text: Sample.hindi).words.count == 7)
        #expect(LyricLine(text: "月の光が海を照らす").words.count > 2)
    }
    @Test func textSurvivesTheFileByteForByte() throws {
        var project = Project()
        project.lyrics = [Sample.bengali, Sample.hindi, Sample.arabic, Sample.decomposed, "  two  spaces \n next"].map { LyricLine(text: $0) }
        let back = try ProjectFile.decode(ProjectFile.encode(project)).project
        for (a, b) in zip(project.lyrics, back.lyrics) { #expect(Array(a.text.utf8) == Array(b.text.utf8)) }
        #expect(back == project)
    }
    @Test func editingKeepsMatchingWordTimes() {
        var line = LyricLine(text: "one two three", start: s(1), end: s(4))
        for i in 0..<3 { line.setWordTiming(i, start: s(Double(i + 1)), end: s(Double(i + 2))) }
        line.setText("one two new three")
        #expect(line.words.map(\.start) == [s(1), s(2), nil, s(3)])
    }
    @Test func splittingAWordNeverBreaksACluster() {
        var line = LyricLine(text: "ক্ষণিক", start: s(0), end: s(1))
        let string = line.text as NSString
        for offset in 1..<string.length {
            var copy = line
            copy.splitWord(0, at: offset)
            var checked = copy
            checked.validateWords()
            #expect(checked.words == copy.words)
        }
        line.splitWord(0, at: string.length - 1)
        line.mergeWordWithNext(0)
        #expect(line.words.count == 1 && line.words[0].range == 0..<string.length)
    }
    @Test func badRangesAreRepaired() throws {
        var project = Project()
        project.lyrics = [LyricLine(text: "ab cd")]
        let json = String(decoding: try ProjectFile.encode(project), as: UTF8.self).replacingOccurrences(of: "\"upper\" : 5", with: "\"upper\" : 99")
        #expect(json.contains("99"))
        #expect(try ProjectFile.decode(Data(json.utf8)).project.lyrics[0].words.last?.upper == 5)
    }
}

@Suite struct EditTests {
    func project() -> Project {
        var p = Project()
        p.lyrics = [LyricLine(text: "one two", start: s(1), end: s(3)), LyricLine(text: "three four", start: s(3), end: s(5)), LyricLine(text: "five")]
        return p
    }
    @Test func pastingAgainKeepsUnchangedLines() {
        var p = project()
        p.setLyrics(fromPlainText: "one two\r\n\r\nthree FOUR\nfive\nsix")
        #expect(p.lyrics.map(\.text) == ["one two", "three FOUR", "five", "six"])
        #expect(p.lyrics[0].start == s(1))
        #expect(p.lyrics[1].start == nil)
    }
    @Test(arguments: ["[Verse]", "[Chorus]", "  [verse 2] ", "[Pre-Chorus]", "[Verse 1: Both singers]", "[Guitar Solo]", "[Final Chorus x2]", "[অন্তরা]", "[स्थायी]"])
    func sectionHeadingsAreLeftOut(_ heading: String) {
        #expect(Project.lines(fromPlainText: "\(heading)\n আলো  জ্বলে \n\(heading)\r\nhold on").map(\.text) == [" আলো  জ্বলে ", "hold on"])
    }
    @Test(arguments: ["Chorus", "[laughs]", "(Chorus)", "[Chorus] hold on", "[Bridge over the river]", "[]", "[1]", "[Verse] [Chorus]"])
    func otherRowsStay(_ row: String) {
        #expect(Project.lines(fromPlainText: row).map(\.text) == [row])
    }
    @Test func headingsInTheLyricsWindow() {
        var p = project()
        p.setLyrics(fromEditable: "[Verse]\none two\n[Chorus]\nthree four")
        #expect(p.lyrics.map(\.text) == ["one two", "three four"] && p.lyrics[0].start == s(1))
        // Already a line of this project, so it stays with its timing.
        p.lyrics.insert(LyricLine(text: "[Chorus]", start: s(2)), at: 1)
        p.setLyrics(fromEditable: p.editableLyrics)
        #expect(p.lyrics.map(\.text) == ["one two", "[Chorus]", "three four"] && p.lyrics[1].start == s(2))
    }
    @Test func headingsInLRC() throws {
        let lines = try LyricImporter.lines(from: Data("[Verse]\n[00:01.00]one\n[00:03.00][Chorus]\n[00:04.00]two\n[Outro]".utf8), format: .lrc)
        #expect(lines.map(\.text) == ["one", "two"] && lines[0].end == s(3))
        #expect(throws: LyricFormatError.noLyrics) { try LyricImporter.lines(from: Data("[Verse]\n[Chorus]".utf8), format: .txt) }
    }
    @Test func splitAndMerge() {
        var p = project()
        let id = p.lyrics[0].id
        p.splitLine(id, at: 4)
        #expect(p.lyrics.map(\.text) == ["one", "two", "three four", "five"])
        #expect(p.lyrics[0].end == p.lyrics[1].start && p.lyrics[1].end == s(3))
        p.mergeLineWithNext(id)
        #expect(p.lyrics[0].text == "one two" && p.lyrics[0].start == s(1) && p.lyrics[0].end == s(3))
    }
    @Test func edgesAndMoves() {
        var p = project()
        p.moveEdge(.start, ofLine: p.lyrics[0].id, to: s(9))
        #expect(p.lyrics[0].start == s(2.95))
        p.moveLines([p.lyrics[0].id, p.lyrics[1].id], by: s(-60))
        #expect(p.lyrics[0].start == .zero && p.lyrics[1].start == s(0.05))
    }
    @Test func tapLines() {
        var p = project()
        p.clearTiming(ofLines: Set(p.lyrics.map(\.id)))
        var tap = TapSync(unit: .line, startingAt: 0)
        tap.tap(at: s(1), in: &p); tap.tap(at: s(2.5), in: &p); tap.release(at: s(4), in: &p); tap.tap(at: s(6), in: &p)
        #expect(p.lyrics.map(\.start) == [s(1), s(2.5), s(6)])
        #expect(p.lyrics.map(\.end) == [s(2.5), s(4), nil])
        #expect(tap.isFinished(in: p))
        #expect(p.resolvedEnd(ofLine: 2) == s(14))
    }
    @Test func tapWords() {
        var p = project()
        var tap = TapSync(unit: .word, startingAt: 0)
        for t in [1.0, 1.5, 2.2, 2.8] { tap.tap(at: s(t), in: &p) }
        #expect(p.lyrics[0].words.map(\.start) == [s(1), s(1.5)] && p.lyrics[0].end == s(2.2))
        #expect(p.lyrics[1].start == s(2.2) && p.lyrics[1].words[1].start == s(2.8))
    }
    @Test func lyricsFollowTheSong() {
        var p = project()
        p.song = Song(mediaID: UUID(), sourceDuration: s(100))
        let before = p
        p.placeSong(offset: s(5))
        #expect(p.lyrics[0].start == s(6))
        p.placeSong(trimStart: s(2))
        #expect(p.lyrics[0].start == s(4) && p.duration == s(103))
        p.placeSong(offset: .zero, trimStart: .zero)
        #expect(p == before)
    }
    @Test func snapping() {
        #expect(Snapping.snap(s(1.02), to: [s(1), s(2)], tolerance: s(0.05)) == s(1))
        #expect(Snapping.snap(s(1.2), to: [s(1), s(2)], tolerance: s(0.05)) == s(1.2))
    }
}

@Suite struct FormatTests {
    @Test func srt() throws {
        let file = "\u{FEFF}1\r\n00:00:01,000 --> 00:00:03,500\r\n<i>\(Sample.bengali)</i>\r\n\r\n2\r\n00:00:04,001 --> 00:01:02,345\r\n\(Sample.hindi)\r\nline < two\r\n"
        let lines = try LyricImporter.lines(from: Data(file.utf8), format: .srt)
        #expect(lines.map(\.text) == [Sample.bengali, "\(Sample.hindi)\nline < two"])
        #expect(lines[1].start == MediaTime(milliseconds: 4001) && lines[1].end == MediaTime(milliseconds: 62345))
    }
    @Test func lrc() throws {
        let file = "[ti:Test]\n[offset:+500]\n[00:01.50][00:10.50]Chorus here\n[00:03.00]<00:03.00>one <00:03.50>two\n[00:05.00]\n"
        let lines = try LyricImporter.lines(from: Data(file.utf8), format: .lrc)
        #expect(lines.map(\.text) == ["Chorus here", "one two", "Chorus here"])
        #expect(lines.map(\.start) == [s(1), s(2.5), s(10)])
        #expect(lines[0].end == s(2.5) && lines[1].end == s(4.5) && lines[2].end == nil)
        #expect(lines[1].words.map(\.start) == [s(2.5), s(3)])
    }
    @Test func roundTrips() throws {
        var p = Project()
        var first = LyricLine(text: Sample.bengali, start: s(1.25), end: s(4))
        for i in first.words.indices { first.setWordTiming(i, start: s(1.25 + Double(i) * 0.3), end: nil) }
        p.lyrics = [first, LyricLine(text: Sample.arabic, start: s(5), end: s(7.5))]
        for format in [LyricFormat.srt, .vtt, .lrc] {
            let lines = try LyricImporter.lines(from: Data(LyricExporter.text(for: p, format: format).utf8), format: format)
            #expect(lines.map(\.text) == p.lyrics.map(\.text), "\(format)")
            #expect(lines.map(\.start) == p.lyrics.map(\.start), "\(format)")
            #expect(lines.map(\.end) == p.lyrics.map(\.end), "\(format)")
            if format != .srt { #expect(lines[0].words.map(\.start) == first.words.map(\.start), "\(format)") }
        }
    }
    @Test func refusesBadFiles() {
        #expect(throws: LyricFormatError.unreadableText) { try LyricImporter.lines(from: Data([0xC3, 0x28, 0xA0]), format: .txt) }
        #expect(throws: LyricFormatError.noLyrics) { try LyricImporter.lines(from: Data("hello".utf8), format: .srt) }
        #expect(throws: Never.self) { try LyricImporter.lines(from: Sample.hindi.data(using: .utf16)!, format: .txt) }
    }
}

@Suite struct FileTests {
    @Test func versions() throws {
        var project = Project()
        project.lyrics = [LyricLine(text: Sample.hindi)]
        let data = try ProjectFile.encode(project)
        let newer = Data(String(decoding: data, as: UTF8.self).replacingOccurrences(of: "\"schemaVersion\" : 1", with: "\"schemaVersion\" : 9").utf8)
        #expect(throws: ProjectFileError.newerVersion) { try ProjectFile.decode(newer) }
        #expect(throws: ProjectFileError.damaged) { try ProjectFile.decode(data.prefix(200)) }
        // A made-up older format that called the tail "ending".
        var object = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        object["schemaVersion"] = 0; object["tail"] = nil; object["ending"] = 2_000_000
        let old = try JSONSerialization.data(withJSONObject: object)
        let loaded = try ProjectFile.decode(old, current: 1, migrations: [0: { $0["tail"] = $0.removeValue(forKey: "ending") }])
        #expect(loaded.project.tail == s(2) && loaded.project.lyrics == project.lyrics)
        #expect(loaded.upgradedFrom?.data == old)
    }
    @Test func presetsSurviveTheFile() throws {
        for preset in StylePreset.all {
            var p = Project(); p.style = preset.style
            #expect(try ProjectFile.decode(ProjectFile.encode(p)).project.style == preset.style)
        }
    }
}

@Suite struct StageTests {
    func project(_ layout: LyricStyle.Layout, _ highlight: LyricStyle.Highlight = .sweep) -> Project {
        var p = Project()
        p.lyrics = [LyricLine(text: "aa bb", start: s(1), end: s(3)), LyricLine(text: "cc dd", start: s(3), end: s(5)), LyricLine(text: "untimed")]
        p.style.layout = layout; p.style.highlight = highlight
        return p
    }
    @Test func singleLine() {
        let p = project(.single)
        #expect(Stage(project: p, at: s(0.5)).lines.isEmpty)
        let mid = Stage(project: p, at: s(2)).lines
        #expect(mid.count == 1 && mid[0].index == 0 && mid[0].opacity == 1)
        #expect(mid[0].wordActive == [1, 0])
        let change = Stage(project: p, at: s(3)).lines
        #expect(change.count == 2 && change.allSatisfy { abs($0.opacity - 0.5) < 1e-9 && $0.slot == 0 })
        #expect(Stage(project: p, at: s(6)).lines.isEmpty)
    }
    @Test func togetherLinesStack() {
        var p = project(.single)
        p.lyrics[1].start = s(1.5)
        #expect(Stage(project: p, at: s(2.5)).lines.map(\.slot) == [0, 1])
    }
    @Test func sweepIsMonotonic() {
        let p = project(.single)
        var last = 0.0
        for frame in 0..<120 {
            let total = Stage(project: p, at: s(1 + Double(frame) / 60)).lines.first { $0.index == 0 }!.wordActive.reduce(0, +)
            #expect(total >= last); last = total
        }
        #expect(last > 1.9)
    }
    @Test func setWordTimesWin() {
        var p = project(.single)
        p.lyrics[0].setWordTiming(1, start: s(2.6), end: s(2.8))
        let spans = WordSpan.resolve(line: p.lyrics[0], start: s(1), end: s(3))
        #expect(spans.map(\.isEstimated) == [true, false])
        #expect(spans[0].end == s(2.6) && spans[1].end == s(2.8))
    }
    @Test func scrollFocus() {
        let lines = Stage(project: project(.scrolling, .line), at: s(4)).lines
        #expect(lines.map(\.scrollOffset) == [-1, 0])
        #expect(lines[1].opacity == 1 && lines[0].opacity < 0.5 && lines[1].lineActive == 1)
    }
    @Test func wordsAppearInOrder() {
        let build = Stage(project: project(.wordBuild), at: s(1.5)).lines[0]
        #expect(build.wordOpacity == [1, 0])
        let solo = Stage(project: project(.wordSolo), at: s(2.6)).lines[0]
        #expect(solo.wordOpacity == [0, 1])
    }
    @Test func pictures() {
        var p = project(.single)
        p.background.pictures = [Picture(mediaID: UUID(), duration: s(4)), Picture(mediaID: UUID(), duration: s(4))]
        #expect(Stage(project: p, at: s(2)).pictures.count == 1)
        let during = Stage(project: p, at: s(4.4)).pictures
        #expect(during.count == 2 && during[0].opacity == 1 && abs(during[1].opacity - 0.5) < 1e-6)
        #expect(Stage(project: p, at: s(29)).pictures.count == 1)
        p.background.distributeEvenly(over: s(10.000001))
        #expect(p.background.pictures.map(\.duration).reduce(.zero, +) == s(10.000001))
    }
    @Test func contrast() {
        #expect(abs(RGBA(0xFFFFFF).contrast(with: RGBA(0)) - 21) < 0.01)
    }
}
