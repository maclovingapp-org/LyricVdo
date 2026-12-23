import AVFoundation
import Foundation
import ImageIO
import LyricCore
import LyricMedia
import LyricRender
import Testing
@testable import LyricEditor

private func s(_ value: Double) -> MediaTime { MediaTime(seconds: value) }

@MainActor @Suite(.serialized) struct EditorTests {
    let folder: URL
    let model: EditorModel
    let undo = UndoManager()

    init() throws {
        folder = .temporaryDirectory.appending(path: "editor-\(UUID())")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        undo.groupsByEvent = false
        model = EditorModel(project: Project(), media: MediaStore(base: folder))
        model.undoManager = undo
    }

    func tone(_ name: String, seconds: Double = 2) throws -> URL {
        let url = folder.appending(path: name)
        let file = try AVAudioFile(forWriting: url, settings: [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 48_000, AVNumberOfChannelsKey: 1, AVLinearPCMBitDepthKey: 16])
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(seconds * 48_000)))
        buffer.frameLength = buffer.frameCapacity
        for i in 0..<Int(buffer.frameLength) { buffer.floatChannelData![0][i] = sin(Float(i) * 0.05) * 0.4 }
        try file.write(from: buffer)
        return url
    }
    func addLyrics() {
        model.edit("Lyrics") { $0.setLyrics(fromPlainText: "আলো জ্বলে\nचलो साथ\nhold on") }
    }

    @Test func undoRestoresTextAndTimesExactly() {
        addLyrics()
        let id = model.project.lyrics[0].id
        let first = model.project
        model.selection = .lines([id])
        model.setEdge(.start, to: s(1.234567))
        model.setEdge(.end, to: s(3))
        model.setText("আলো জ্বলে আজ", ofLine: id)
        let last = model.project
        undo.undo(); undo.undo(); undo.undo()
        #expect(model.project == first)
        undo.redo(); undo.redo(); undo.redo()
        #expect(model.project == last && model.project.lyrics[0].start?.microseconds == 1_234_567)
    }

    @Test func slidersMakeOneUndoStep() {
        let before = model.project
        for size in 60..<90 { model.style.fontSize = Double(size) }
        undo.undo()
        #expect(model.project == before && !undo.canUndo)
    }

    @Test func importsWithoutTouchingTheOriginal() async throws {
        let url = try tone("song.wav")
        let bytes = try Data(contentsOf: url)
        await model.importSong(url)
        #expect(model.alert == nil && model.missingMedia.isEmpty)
        #expect(abs(model.project.duration.seconds - 2) < 0.001)
        let id = try #require(model.project.song?.mediaID)
        #expect(model.mediaURLs[id] != url)
        for _ in 0..<200 where model.waveform.waveform == nil { try await Task.sleep(for: .milliseconds(10)) }
        #expect(model.waveform.waveform != nil)
        #expect(try Data(contentsOf: url) == bytes)
        undo.undo()
        #expect(model.project.song == nil && model.waveform == .none)
        undo.redo()
        #expect(model.missingMedia.isEmpty)
    }

    @Test func saveReopenAndMoveKeepEverything() async throws {
        addLyrics()
        await model.importSong(try tone("song.wav"))
        for _ in 0..<200 where model.waveform.waveform == nil { try await Task.sleep(for: .milliseconds(10)) }
        model.selection = .lines([model.project.lyrics[0].id]); model.setEdge(.start, to: s(0.333333))
        let one = folder.appending(path: "one.lyricvdo"), two = folder.appending(path: "two.lyricvdo")
        try ProjectPackage.write(.init(project: model.project, mediaFolders: model.media.folders, caches: model.caches), to: one, previous: nil)
        let saved = model.project
        model.close()
        // Saving again from the first package alone, as after a relaunch.
        let opened = try ProjectPackage.read(one)
        #expect(opened.project == saved)
        try ProjectPackage.write(.init(project: opened.project, mediaFolders: []), to: two, previous: one)
        try FileManager.default.removeItem(at: one)
        let store = MediaStore(base: folder); store.packageURL = two
        let again = EditorModel(project: try ProjectPackage.read(two).project, media: store)
        #expect(again.missingMedia.isEmpty && again.project == saved)
        again.close()
    }

    @Test func damagedFileFallsBackToThePreviousSave() throws {
        addLyrics()
        let one = folder.appending(path: "a.lyricvdo"), two = folder.appending(path: "b.lyricvdo")
        try ProjectPackage.write(.init(project: model.project, mediaFolders: []), to: one, previous: nil)
        let old = model.project
        model.style.fontSize = 120
        try ProjectPackage.write(.init(project: model.project, mediaFolders: []), to: two, previous: one)
        try Data("{ broken".utf8).write(to: two.appending(path: ProjectFile.manifestName))
        let opened = try ProjectPackage.read(two)
        #expect(opened.usedPreviousSave && opened.project == old)
        try FileManager.default.removeItem(at: two.appending(path: ProjectFile.previousName))
        #expect(throws: ProjectFileError.damaged) { try ProjectPackage.read(two) }
    }

    @Test func missingMediaCanBeRelinked() async throws {
        model.settings.copiesMedia = false
        let url = try tone("linked.wav")
        await model.importSong(url)
        #expect(model.hasLinkedMedia)
        try FileManager.default.removeItem(at: url)
        let store = MediaStore(base: folder)
        let reopened = EditorModel(project: model.project, media: store)
        #expect(reopened.missingMedia.map(\.name) == ["linked.wav"])
        await reopened.relink(reopened.missingMedia[0], to: try tone("found.wav"))
        #expect(reopened.missingMedia.isEmpty && !reopened.hasLinkedMedia)
        reopened.close()
    }

    @Test func unsafeNamesAreRefused() {
        let item = MediaItem(kind: .audio, name: "x", storage: .embedded(fileName: "../../etc/passwd"))
        #expect(model.media.url(for: item) == nil)
    }

    @Test func importNeverReplacesLyricsUnasked() throws {
        addLyrics()
        let before = model.project
        let file = folder.appending(path: "new.lrc")
        try Data("[00:01.00]other words".utf8).write(to: file)
        model.importLyrics(file)
        #expect(model.project == before && model.lyricsToConfirm?.count == 1)
        model.useLyrics(try #require(model.lyricsToConfirm))
        #expect(model.project.lyrics.map(\.text) == ["other words"])
    }

    @Test func tapSyncIsOneUndoStepAndCanStepBack() async throws {
        addLyrics()
        let before = model.project
        model.beginSync(unit: .line)
        for _ in 0..<2 { try await Task.sleep(for: .milliseconds(80)); #expect(model.handle(.space)) }
        #expect(model.project.lyrics.filter(\.isTimed).count == 2)
        #expect(model.handle(.delete))
        #expect(model.project.lyrics.filter(\.isTimed).count == 1)
        #expect(model.handle(.escape) && model.sync == nil && !model.transport.isPlaying)
        undo.undo()
        #expect(model.project == before)
    }

    @Test func keys() {
        addLyrics()
        #expect(!model.handle(.character("x")))
        #expect(model.handle(.down) && model.selection == .lines([model.project.lyrics[0].id]))
        #expect(model.handle(.right) && model.transport.time == FrameRate.fps30.time(ofFrame: 1))
        #expect(model.handle(.character("[")) && model.project.lyrics[0].start == FrameRate.fps30.time(ofFrame: 1))
        #expect(model.handle(.right, option: true) && model.project.lyrics[0].start == FrameRate.fps30.time(ofFrame: 1) + MediaTime(milliseconds: 10))
        #expect(model.handle(.delete) && model.project.lyrics.count == 2)
        #expect(model.selection == .lines([model.project.lyrics[0].id]))
    }

    @Test func silentClockRunsAndLoops() async throws {
        model.transport.loop = s(1)..<s(1.1)
        model.transport.play()
        for _ in 0..<30 { try await Task.sleep(for: .milliseconds(10)); model.transport.tick(); #expect(model.transport.time >= s(1) && model.transport.time < s(1.1)) }
        model.transport.pause()
    }

    @Test func timelineMapping() {
        addLyrics()
        model.edit("t") { p in
            p.lyrics[0].start = s(1); p.lyrics[0].end = s(2); p.lyrics[1].start = s(2); p.lyrics[1].end = s(4)
        }
        let ids = model.project.lyrics.map(\.id)
        let g = TimelineGeometry(pointsPerSecond: 100, duration: s(30))
        #expect(g.time(atX: g.x(s(12.5))) == s(12.5))
        func hit(_ t: Double) -> TimelineHit { g.hit(x: g.x(s(t)), lane: .lyrics, project: model.project, selection: .none) }
        #expect(hit(1.5) == .line(ids[0]) && hit(0.5) == .empty)
        #expect(hit(1.98) == .lineEdge(ids[0], .end) && hit(2.02) == .lineEdge(ids[1], .start))
        for zoom in [4.0, 10, 37, 100, 333, 1200] {
            let ruler = TimelineGeometry(pointsPerSecond: zoom, duration: s(600)).ruler
            #expect(ruler.label * zoom >= 72 && ruler.tick < ruler.label)
        }
        let zoomed = TimelineGeometry(pointsPerSecond: 400, duration: s(30))
        #expect(abs(zoomed.x(s(10)) - zoomed.scrollOffset(keeping: s(10), atViewX: 300, viewWidth: 800) - 300) < 0.001)
    }

    @Test func exampleProjectIsCompleteAndReadable() async throws {
        let made = try ExampleProject.make(in: folder.appending(path: "example"))
        let info = try await AudioFile.inspect(made.song)
        #expect(abs(info.duration.seconds - 20) < 0.01)
        let renderer = FrameRenderer()
        let files = [made.song] + made.pictures
        renderer.setMedia(Dictionary(uniqueKeysWithValues: zip(made.project.media.map(\.id), files)))
        for line in made.project.lyrics {
            let contrast = try #require(ReadabilityCheck.contrast(in: made.project, at: line.start! + s(1), renderer: renderer))
            #expect(contrast >= ReadabilityCheck.minimum, "\(line.text): \(contrast)")
            #expect(FontLibrary.missingCharacters(in: line.text, style: made.project.style).isEmpty)
        }
        #expect(ImageColors.palette(of: made.pictures[0]).count >= 4)
        if let path = ProcessInfo.processInfo.environment["LYRICVDO_SNAPSHOTS"] {
            let image = try #require(renderer.cgImage(made.project, at: s(8), width: 1280, height: 720))
            let target = try #require(CGImageDestinationCreateWithURL(URL(filePath: path).appending(path: "example.png") as CFURL, "public.png" as CFString, 1, nil))
            CGImageDestinationAddImage(target, image, nil); CGImageDestinationFinalize(target)
        }
    }

    @Test func exportJobFinishesAndCancels() async throws {
        let made = try ExampleProject.make(in: folder.appending(path: "job"), canvas: .square)
        let urls = Dictionary(uniqueKeysWithValues: zip(made.project.media.map(\.id), [made.song] + made.pictures))
        let target = folder.appending(path: "out.mp4")
        let job = ExportJob()
        job.start(ExportRequest(project: made.project, mediaURLs: urls, destination: target, range: s(3)..<s(4)))
        await job.wait()
        guard case .finished(target, let report) = job.state else { Issue.record("\(job.state)"); return }
        #expect(report.width == 1080 && report.hasAudio)
        let bytes = try Data(contentsOf: target)
        job.start(ExportRequest(project: made.project, mediaURLs: urls, destination: target))
        while case .running(let value) = job.state, value < 0.05 { try await Task.sleep(for: .milliseconds(5)) }
        job.cancel()
        await job.wait()
        #expect(job.state == .cancelled)
        #expect(try Data(contentsOf: target) == bytes)
    }
}
