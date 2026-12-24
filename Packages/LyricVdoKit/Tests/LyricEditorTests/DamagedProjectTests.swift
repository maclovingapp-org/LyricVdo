import CoreVideo
import Foundation
import LyricCore
import LyricMedia
import LyricRender
import Testing
@testable import LyricEditor

/// Projects and lyric files from someone else can hold any number. None may crash the app.
@MainActor @Suite struct DamagedProjectTests {
    private func project() -> Project {
        var p = Project(canvas: Canvas(width: 320, height: 180))
        let song = MediaItem(kind: .audio, name: "a.wav", storage: .embedded(fileName: "a.wav")), picture = MediaItem(kind: .image, name: "b.png", storage: .embedded(fileName: "b.png"))
        p.media = [song, picture]
        p.song = Song(mediaID: song.id, sourceDuration: MediaTime(seconds: 20))
        p.background.pictures = [Picture(mediaID: picture.id, duration: MediaTime(seconds: 5)), Picture(mediaID: picture.id, duration: MediaTime(seconds: 5))]
        p.lyrics = [LyricLine(text: "one two", start: MediaTime(seconds: 1), end: MediaTime(seconds: 3)), LyricLine(text: "three", start: MediaTime(seconds: 4))]
        p.cards = [TextCard(heading: "Title", detail: "Name", start: .zero, duration: MediaTime(seconds: 4))]
        p.markers = [Marker(kind: .beat, time: MediaTime(seconds: 1))]
        p.style.pillEnabled = true
        return p
    }

    /// Replaces every number in a JSON tree.
    private func replacing(_ value: Any, with number: NSNumber) -> Any {
        if let d = value as? [String: Any] { return Dictionary(uniqueKeysWithValues: d.map { ($0, $0 == "schemaVersion" ? $1 : replacing($1, with: number)) }) }
        if let a = value as? [Any] { return a.map { replacing($0, with: number) } }
        if let n = value as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID() { return number }
        return value
    }
    /// Every path to a number.
    private func paths(_ value: Any, _ path: [String] = []) -> [[String]] {
        if let d = value as? [String: Any] { return d.sorted { $0.key < $1.key }.flatMap { paths($1, path + [$0]) } }
        if let a = value as? [Any] { return a.enumerated().flatMap { paths($1, path + [String($0)]) } }
        if let n = value as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID() { return [path] }
        return []
    }
    private func setting(_ value: Any, _ path: ArraySlice<String>, to number: NSNumber) -> Any {
        guard let key = path.first else { return number }
        if var d = value as? [String: Any] { d[key] = setting(d[key]!, path.dropFirst(), to: number); return d }
        if var a = value as? [Any], let i = Int(key) { a[i] = setting(a[i], path.dropFirst(), to: number); return a }
        return value
    }

    private func use(_ p: Project, _ renderer: FrameRenderer) {
        _ = (p.duration, p.export.estimatedBytes(for: p.canvas, duration: p.duration), p.canvas.scaled(shortSide: p.export.shortSide))
        _ = Snapping.candidates(in: p)
        for format in LyricFormat.allCases { _ = LyricExporter.text(for: p, format: format) }
        for t in [0.0, 1.5, 4.5] { _ = renderer.cgImage(p, at: MediaTime(seconds: t), width: 64, height: 36) }
        _ = renderer.lyricBounds(p, at: MediaTime(seconds: 1.5))
        _ = ExportRequest(project: p, mediaURLs: [:], destination: URL(filePath: "/x"), range: .zero..<p.duration).estimatedBytes
    }

    @Test(arguments: [NSNumber(value: Int64.max), NSNumber(value: Int64.min), NSNumber(value: 1e300), NSNumber(value: -1e300), NSNumber(value: 0), NSNumber(value: -7)])
    func anyNumberInAProjectFileIsSafe(number: NSNumber) throws {
        let renderer = FrameRenderer()
        let json = try JSONSerialization.jsonObject(with: ProjectFile.encode(project()))
        var opened = 0
        for path in paths(json) where path != ["schemaVersion"] {
            let data = try JSONSerialization.data(withJSONObject: setting(json, path[...], to: number))
            if let p = try? ProjectFile.decode(data).project { opened += 1; use(p, renderer) }
        }
        if let p = try? ProjectFile.decode(JSONSerialization.data(withJSONObject: replacing(json, with: number))).project { use(p, renderer) }
        #expect(opened > 10)
    }

    @Test func aValidProjectIsReadBackUnchanged() throws {
        let p = project()
        #expect(try ProjectFile.decode(ProjectFile.encode(p)).project == p)
    }

    @Test(arguments: ["[offset:9223372036854775807]\n[00:01.00]a", "[offset:-9223372036854775808]\n[00:01.00]a", "[999999:59.99]a\n[00:01.00]<999999:59.99>b"])
    func anyNumberInAnLRCFileIsSafe(text: String) throws {
        var p = Project()
        p.lyrics = try LyricImporter.lines(from: Data(text.utf8), format: .lrc)
        use(p, FrameRenderer())
    }

    @Test func manyLinesAtOneMomentImportQuickly() throws {
        let text = (0..<20_000).map { "[00:01.00]line \($0)" }.joined(separator: "\n")
        let clock = ContinuousClock()
        var lines: [LyricLine] = []
        let t = try clock.measure { lines = try LyricImporter.lines(from: Data(text.utf8), format: .lrc) }
        print("PERF import 20,000 LRC lines at one moment: \(t)")
        #expect(lines.count == 20_000)
        #expect(t < .seconds(20))
    }

    @Test(arguments: [LyricStyle.Layout.single, .scrolling]) func longLyricsStayQuickToDraw(layout: LyricStyle.Layout) {
        var p = Project()
        p.style.layout = layout
        // Tapping along leaves lines without an end of their own.
        p.lyrics = (0..<1500).map { LyricLine(text: "word word word", start: MediaTime(milliseconds: Int64($0) * 700)) }
        p.silentDuration = MediaTime(seconds: 1100)
        let clock = ContinuousClock()
        var shown = 0
        let t = clock.measure { for i in 0..<60 { shown += Stage(project: p, at: MediaTime(seconds: Double(i) * 15)).lines.count } }
        print("PERF work out 60 frames of a 1,500-line song (\(layout)): \(t)")
        #expect(shown >= 60)
        #expect(t < .seconds(20))
    }

    @Test func savingPrefersTheCopyInTheProject() throws {
        // On another disk a file from the working folder must be copied in full, so later saves use the project's own.
        let files = FileManager.default
        let folder = URL.temporaryDirectory.appending(path: "saving-\(UUID())")
        defer { try? files.removeItem(at: folder) }
        let staging = folder.appending(path: "Staging"), first = folder.appending(path: "One.lyricvdo"), second = folder.appending(path: "Two.lyricvdo")
        try files.createDirectory(at: ProjectPackage.mediaFolder(in: first), withIntermediateDirectories: true)
        try files.createDirectory(at: staging, withIntermediateDirectories: true)
        for name in ["a.wav", "b.png"] {
            try Data("media".utf8).write(to: staging.appending(path: name))
            try Data("media".utf8).write(to: ProjectPackage.mediaFolder(in: first).appending(path: name))
        }
        try ProjectPackage.write(.init(project: project(), mediaFolders: [staging]), to: second, previous: first)
        func inode(_ url: URL) throws -> Int { try #require(files.attributesOfItem(atPath: url.path(percentEncoded: false))[.systemFileNumber] as? Int) }
        #expect(try inode(ProjectPackage.mediaFolder(in: second).appending(path: "a.wav")) == inode(ProjectPackage.mediaFolder(in: first).appending(path: "a.wav")))
    }
}
