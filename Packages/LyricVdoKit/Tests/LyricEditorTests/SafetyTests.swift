import Foundation
import LyricCore
import LyricMedia
import Testing
@testable import LyricEditor

private func s(_ value: Double) -> MediaTime { MediaTime(seconds: value) }

/// Ways work could be lost or land in the wrong place.
@MainActor @Suite(.serialized) struct SafetyTests {
    let folder: URL
    let example: (project: Project, song: URL, pictures: [URL])
    let undo = UndoManager()

    init() throws {
        folder = .temporaryDirectory.appending(path: "safety-\(UUID())")
        example = try ExampleProject.make(in: folder.appending(path: "Sources"))
        undo.groupsByEvent = false
    }

    private func saved(_ model: EditorModel, as name: String, previous: URL? = nil) throws -> URL {
        let url = folder.appending(path: name)
        try model.media.keepForUndo(leavingOutOf: model.project)
        try ProjectPackage.write(.init(project: model.project, mediaFolders: model.media.folders, caches: model.caches), to: url, previous: previous)
        return url
    }
    private func opened(_ package: URL, speech: any AlignmentProvider = AppleSpeechProvider()) throws -> EditorModel {
        let media = MediaStore(base: folder)
        media.packageURL = package
        let model = EditorModel(project: try ProjectPackage.read(package).project, media: media, speech: speech)
        model.undoManager = undo
        return model
    }
    private func lines(_ texts: String...) throws -> EditorModel {
        let model = EditorModel(project: Project(), media: MediaStore(base: folder))
        model.undoManager = undo
        model.edit("Lyrics") { $0.lyrics = texts.map { LyricLine(text: $0) } }
        return model
    }

    @Test func undoBringsBackAPictureDeletedBeforeASave() async throws {
        let start = EditorModel(project: Project(), media: MediaStore(base: folder))
        await start.importSong(example.song)
        start.importPictures(example.pictures)
        let first = try saved(start, as: "One.lyricvdo")
        start.close()

        let model = try opened(first)
        let picture = try #require(model.project.background.pictures.first)
        model.selection = .picture(picture.id)
        model.deleteSelection()
        #expect(model.selection == .picture(model.project.background.pictures[0].id))
        let second = try saved(model, as: "Two.lyricvdo", previous: first)
        #expect(ProjectPackage.mediaNames(in: second).count == 2)
        try FileManager.default.removeItem(at: first)
        model.packageMoved(to: second)
        undo.undo()
        #expect(model.missingMedia.isEmpty && model.project.background.pictures.count == 2)
        let third = try saved(model, as: "Three.lyricvdo", previous: second)
        #expect(ProjectPackage.mediaNames(in: third).count == 3)
    }

    @Test func aRelinkedSongPlaysAndDrawsItsOwnWaveform() async throws {
        let model = EditorModel(project: Project(), media: MediaStore(base: folder))
        await model.importSong(example.song)
        let name = try #require(model.project.media.first?.waveformCacheName)
        let item = try #require(model.project.media.first)
        let other = folder.appending(path: "other.wav")
        try FileManager.default.copyItem(at: example.song, to: other)
        await model.relink(item, to: other)
        #expect(model.project.media.first?.id == item.id)
        #expect(model.project.media.first?.waveformCacheName != name)
        for _ in 0..<100 where !model.transport.hasSong || model.waveform.waveform == nil { try await Task.sleep(for: .milliseconds(50)) }
        #expect(model.transport.hasSong && model.waveform.waveform != nil)
    }

    @Test func textBeingTypedIsKeptByOtherEditsAndSync() throws {
        let model = try lines("one", "two")
        let (a, b) = (model.project.lyrics[0].id, model.project.lyrics[1].id)
        model.holdDraft("line") { model.setText("one more", ofLine: a) }
        model.setEdge(.start, ofLine: b, to: s(1))
        #expect(model.project.lyrics.map(\.text) == ["one more", "two"])
        model.holdDraft("line") { model.setText("ONE", ofLine: a) }
        model.beginSync(unit: .line)
        #expect(model.project.lyrics[0].text == "ONE")
        model.holdDraft("line") { model.setText("no", ofLine: a) }
        model.dropDraft("line")
        #expect(!model.commitDrafts())
    }

    @Test func rangeSelectionGrowsAndShrinksFromItsAnchor() throws {
        let model = try lines("a", "b", "c", "d")
        let ids = model.project.lyrics.map(\.id)
        model.select(line: ids[1], toggling: false, extending: false)
        model.moveSelection(by: 1, extending: true)
        model.moveSelection(by: 1, extending: true)
        #expect(model.selection.lines == Set(ids[1...3]))
        model.moveSelection(by: -1, extending: true)
        #expect(model.selection.lines == Set(ids[1...2]))
        model.select(line: ids[0], toggling: false, extending: true)
        #expect(model.selection.lines == Set(ids[0...1]))
    }

    @Test func shiftUpKeepsTheLinesLeftAfterOneIsTakenOut() throws {
        let model = try lines("a", "b", "c", "d", "e")
        let ids = model.project.lyrics.map(\.id)
        model.select(line: ids[1], toggling: false, extending: false)
        model.select(line: ids[4], toggling: false, extending: true)
        model.select(line: ids[4], toggling: true, extending: false)
        model.moveSelection(by: -1, extending: true)
        #expect(model.selection.lines == Set(ids[0...3]))
    }

    @Test func syncStopsWhenLinesAreRemovedAndKeepsCorrectedWords() throws {
        let model = try lines("a", "b", "c")
        model.beginSync(unit: .line)
        model.tap()
        model.setText("A!", ofLine: model.project.lyrics[0].id)
        model.stepBack()
        #expect(model.project.lyrics[0].text == "A!" && model.project.lyrics[0].start == nil)
        model.deleteLines([model.project.lyrics[0].id])
        #expect(model.sync == nil)
    }

    @Test func handSetPictureLengthsSurviveAnotherPicture() throws {
        let model = EditorModel(project: Project(), media: MediaStore(base: folder))
        model.importPictures(example.pictures)
        model.edit("Length") { $0.background.pictures[0].duration = s(2) }
        model.importPictures([example.pictures[0]])
        #expect(model.project.background.pictures[0].duration == s(2))
        #expect(model.project.background.pictures.count == 3)
    }

    @Test func wholeLongSongFitsTheTimeline() {
        let zoom = TimelineGeometry.fitting(s(3600), width: 1000)
        let geometry = TimelineGeometry(pointsPerSecond: zoom, duration: s(3600))
        #expect(abs(geometry.contentWidth - 1000) < 1)
        #expect(geometry.ruler.label * zoom >= 72)
    }

    // MARK: Automatic sync

    private struct FakeSpeech: AlignmentProvider {
        var heard: [HeardWord]
        var waits = false
        func languages() async -> [SpeechLanguage] { ["bn_IN", "en_US", "hi_IN", "mul_IN"].map { SpeechLanguage(id: $0, isInstalled: true) } }
        func prepare(_ language: SpeechLanguage, progress: @escaping @Sendable (Double) -> Void) async throws {}
        func listen(to url: URL, language: SpeechLanguage, progress: @escaping @Sendable (Double) -> Void) async throws -> [HeardWord] {
            if waits { try await Task.sleep(for: .seconds(30)) }
            return heard
        }
    }
    private static let words = ["hold ", "on ", "tonight "].enumerated().map { HeardWord(text: $1, start: s(Double($0) + 1), end: s(Double($0) + 1.5), confidence: 0.9) }

    private func withSong(_ speech: FakeSpeech) async -> EditorModel {
        let model = EditorModel(project: Project(), media: MediaStore(base: folder), speech: speech)
        model.undoManager = undo
        await model.importSong(example.song)
        await model.autoSync.loadLanguages()
        return model
    }

    @Test func suggestionsChangeNothingUntilUsedAndUndoInOneStep() async throws {
        let model = await withSong(FakeSpeech(heard: Self.words))
        model.edit("Lyrics") { $0.lyrics = [LyricLine(text: "Hold on tonight")] }
        let before = model.project
        model.beginAutoSync()
        await model.autoSync.wait()
        guard case .suggested(let suggestions, of: 1) = model.autoSync.state else { Issue.record("\(model.autoSync.state)"); return }
        #expect(suggestions.count == 1 && model.project == before)
        model.useSuggestions(replacing: false)
        #expect(model.project.lyrics[0].words.map(\.start) == [s(1), s(2), s(3)])
        #expect(model.autoSync.state == .idle)
        undo.undo()
        #expect(model.project == before)
    }

    @Test func draftsLyricsOnlyWhenThereAreNone() async throws {
        let model = await withSong(FakeSpeech(heard: Self.words))
        model.beginAutoSync()
        await model.autoSync.wait()
        model.useSuggestions(replacing: true)
        #expect(model.project.lyrics.map(\.text) == ["hold on tonight"])
        #expect(model.project.lyrics.allSatisfy { $0.needsReview && $0.isTimed })
    }

    @Test func cancellingAndFailingLeaveTheProjectAlone() async throws {
        let slow = await withSong(FakeSpeech(heard: Self.words, waits: true))
        slow.beginAutoSync()
        #expect(slow.autoSync.isRunning)
        slow.autoSync.discard()
        await slow.autoSync.wait()
        #expect(slow.autoSync.state == .idle)
        let silent = await withSong(FakeSpeech(heard: []))
        silent.beginAutoSync()
        await silent.autoSync.wait()
        guard case .failed = silent.autoSync.state else { Issue.record("\(silent.autoSync.state)"); return }
    }

    @Test func picksTheLanguageFromTheLyrics() async {
        let all = await FakeSpeech(heard: []).languages()
        let us = Locale(identifier: "en_US")
        func best(_ texts: String...) -> String? { SpeechLanguage.best(for: texts.map { LyricLine(text: $0) }, in: all, preferred: us)?.id }
        #expect(best("আলো জ্বলে") == "bn_IN")
        #expect(best("चलो साथ") == "hi_IN")
        #expect(best("hold on") == "en_US")
        #expect(best("আলো জ্বলে", "चलो साथ", "hold on") == "mul_IN")
        #expect(best() == "en_US")
    }
}
