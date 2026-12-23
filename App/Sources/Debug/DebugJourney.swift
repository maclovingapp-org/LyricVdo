#if DEBUG
import AppKit
import CryptoKit
import LyricCore
import LyricEditor
import LyricMedia

/// The acceptance scenario, through the same document, model and exporter the windows use.
@MainActor
enum DebugJourney {
    static func check(_ name: String, _ passed: Bool) { print(passed ? "PASS" : "FAIL", name); fflush(stdout) }

    static func run() async {
        do { try await scenario() } catch { check("finished without errors: \(error)", false) }
    }

    private static func hash(_ url: URL) throws -> String { SHA256.hash(data: try Data(contentsOf: url)).description }

    private static func save(_ document: LyricDocument, to url: URL, _ operation: NSDocument.SaveOperationType) async throws {
        try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, any Error>) in
            document.save(to: url, ofType: LyricDocument.typeName, for: operation) { error in
                if let error { done.resume(throwing: error) } else { done.resume() }
            }
        }
    }

    /// Generated speech stands in for a singer, and its known word times for a person's careful timing.
    private static func autoSync(in folder: URL) async throws {
        let voice = folder.appending(path: "voice.caf")
        let spoken = try await DebugVoice.speak(["আজ সকালে আকাশে মেঘ জমেছে", "নদীর ধারে আমি একা বসে আছি", "চলো আমরা বাড়ি ফিরে যাই"], voice: "Piya", to: voice)
        let document = LyricDocument(project: Project())
        let model = document.model
        await model.importSong(voice)
        model.edit("Lyrics") { $0.lyrics = spoken.map { LyricLine(text: $0.text) } }
        let before = model.project
        await model.autoSync.loadLanguages()
        model.beginAutoSync()
        await model.autoSync.wait()
        guard case .suggested = model.autoSync.state else { check("auto sync: \(model.autoSync.state)", false); return }
        check("auto sync only suggests, listening for \(model.autoSync.language(for: model.project.lyrics)?.id ?? "none")", model.project == before)
        model.useSuggestions(replacing: false)
        let errors = zip(model.project.lyrics, spoken).map { line, reference in line.start.map { Int(abs($0.seconds - reference.start) * 1000) } ?? -1 }
        check("auto sync against known times; line starts are off by \(errors) ms", errors.count == 3 && errors.allSatisfy { (0..<300).contains($0) })
        check("auto sync keeps the words exactly", zip(model.project.lyrics, spoken).allSatisfy { $0.text.utf8.elementsEqual($1.text.utf8) })
        document.undoManager?.undo()
        check("auto sync is one undo step", model.project == before)
        document.close()
    }

    private static func scenario() async throws {
        let folder = URL.temporaryDirectory.appending(path: "Journey-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let sources = try ExampleProject.make(in: folder.appending(path: "Sources"))
        let originals = [sources.song] + sources.pictures
        let before = try originals.map(hash)

        let document = LyricDocument(project: Project(canvas: .landscape))
        NSDocumentController.shared.addDocument(document)
        let model = document.model
        await model.importSong(sources.song)
        model.importPictures(sources.pictures)
        check("imports a WAV and two pictures", model.project.song != nil && model.project.background.pictures.count == 2 && model.alert == nil)

        let text = "ক্ষণিকের আলোয় হৃদয় জাগে\nস্বপ্নের নদী বয়ে যায়\nज़िंदगी की राह में\nHold on to the light"
        model.edit("Lyrics") { $0.setLyrics(fromEditable: text) }
        check("keeps Bangla, Hindi and English exactly", model.project.lyrics.map(\.text).joined(separator: "\n").utf8.elementsEqual(text.utf8))

        let pressed = ContinuousClock.now
        model.beginSync(unit: .line)
        let returned = pressed.duration(to: .now)
        var longest = Duration.zero
        var taps: [ContinuousClock.Instant] = []
        for _ in 0..<4 {
            let slept = ContinuousClock.now
            try await Task.sleep(for: .milliseconds(700))
            longest = max(longest, slept.duration(to: .now))
            taps.append(.now)
            _ = model.handle(.space)
        }
        model.endSync()
        check("starting to play doesn't block: returned in \(returned), longest 700 ms wait \(longest)", returned < .milliseconds(250) && longest < .milliseconds(1000))
        let starts = model.project.lyrics.compactMap(\.start?.seconds)
        let gaps = zip(taps, taps.dropFirst()).map { $0.duration(to: $1) / .seconds(1) }
        let errors = zip(zip(starts, starts.dropFirst()).map { $1 - $0 }, gaps).map { abs($0 - $1) }
        check("tap to sync follows the song; spacing is off by \(errors.map { "\(Int($0 * 1000)) ms" })", starts.count == 4 && errors.allSatisfy { $0 < 0.03 })
        // Room to see each line.
        model.edit("Spread") { p in for i in p.lyrics.indices { p.lyrics[i].start = MediaTime(seconds: 1 + Double(i) * 2); p.lyrics[i].end = MediaTime(seconds: 2.8 + Double(i) * 2) } }
        model.selection = .lines([model.project.lyrics[2].id])
        _ = model.handle(.right, option: true)
        check("keyboard nudge moves 10 ms", model.project.lyrics[2].start == MediaTime(milliseconds: 5010))
        model.style.positionY = 0.72
        model.style.fontSize = 96

        let saved = folder.appending(path: "Song.lyricvdo")
        try await save(document, to: saved, .saveAsOperation)
        let state = model.project
        check("saves as a package", document.fileURL == saved && !document.isDocumentEdited)
        model.style.fontSize = 60
        // The document hears about a change on the next pass of the run loop.
        try await Task.sleep(for: .milliseconds(50))
        check("an edit marks the document", document.isDocumentEdited)
        document.undoManager?.undo()
        check("undo restores it exactly", model.project == state)
        document.undoManager?.redo()
        check("redo", model.project.style.fontSize == 60)
        document.undoManager?.undo()
        try await save(document, to: saved, .autosaveInPlaceOperation)
        document.close()

        let (opened, _) = try await NSDocumentController.shared.openDocument(withContentsOf: saved, display: false)
        guard let reopened = opened as? LyricDocument else { check("reopens", false); return }
        check("reopens with everything", reopened.model.project == state && reopened.model.missingMedia.isEmpty)

        for (side, size) in [(1080, (1920, 1080)), (2160, (3840, 2160))] {
            let target = folder.appending(path: "video-\(side).mp4")
            reopened.model.exportSettings.shortSide = side
            reopened.model.export.start(ExportRequest(project: reopened.model.project, mediaURLs: reopened.model.mediaURLs, destination: target))
            await reopened.model.export.wait()
            if case .finished(_, let report) = reopened.model.export.state {
                check("\(side) export verified: \(report)", report.width == size.0 && report.height == size.1 && report.hasAudio && abs(report.duration - 20) < 0.1)
            } else { check("\(side) export: \(reopened.model.export.state)", false) }
        }
        let cancelled = folder.appending(path: "cancelled.mp4")
        reopened.model.export.start(ExportRequest(project: reopened.model.project, mediaURLs: reopened.model.mediaURLs, destination: cancelled))
        try await Task.sleep(for: .seconds(1))
        reopened.model.export.cancel()
        await reopened.model.export.wait()
        check("cancel leaves no file", reopened.model.export.state == .cancelled && !FileManager.default.fileExists(atPath: cancelled.path(percentEncoded: false)))
        check("the original files are unchanged", try originals.map(hash) == before)

        // Deleting a picture, saving, then undoing must bring its file back.
        let pictures = reopened.model.project.background.pictures
        reopened.model.selection = .picture(pictures[0].id)
        reopened.model.deleteSelection()
        try await save(reopened, to: saved, .saveOperation)
        reopened.undoManager?.undo()
        check("undo after a save brings a deleted picture back", reopened.model.missingMedia.isEmpty && reopened.model.project.background.pictures == pictures)
        let first = reopened.model.project.lyrics[0]
        reopened.model.holdDraft("check") { [model = reopened.model] in model.setText("typed, not entered", ofLine: first.id) }
        try await save(reopened, to: saved, .saveOperation)
        let written = try ProjectPackage.read(saved).project
        check("saving includes text still being typed", written.lyrics[0].text == "typed, not entered" && reopened.screen.saveStatus == .saved)
        try await autoSync(in: folder)
        let pasteboard = NSPasteboard.withUniqueName()
        func accepts(_ urls: [URL]) -> Bool {
            pasteboard.clearContents()
            return pasteboard.writeObjects(urls as [NSURL]) && FileDrop.files(on: pasteboard).count == urls.count && MediaPanels.canAdd(FileDrop.files(on: pasteboard))
        }
        let unusable = folder.appending(path: "notes.zip")
        try Data([0]).write(to: unusable)
        check("a drop offers to take songs and pictures, not other files", accepts([sources.song]) && accepts(sources.pictures) && !accepts([unusable]))
        pasteboard.releaseGlobally()

        // Recovery: what macOS does with an unsaved project after a crash.
        let unsaved = try LyricDocument.example()
        let autosaved = folder.appending(path: "Unsaved.lyricvdo")
        try await save(unsaved, to: autosaved, .autosaveElsewhereOperation)
        let content = unsaved.model.project
        unsaved.close()
        let recovered = try LyricDocument(for: nil, withContentsOf: autosaved, ofType: LyricDocument.typeName)
        check("an unsaved project comes back with its media", recovered.model.project == content && recovered.model.missingMedia.isEmpty && recovered.fileURL == nil)
        recovered.close()

        // Keys reach the model from the window, but not while typing.
        reopened.makeWindowControllers()
        if let window = reopened.windowControllers.first?.window as? EditorWindow,
           let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil, characters: " ", charactersIgnoringModifiers: " ", isARepeat: false, keyCode: 49) {
            window.keyDown(with: event)
            check("Space plays", reopened.model.transport.isPlaying)
            window.keyDown(with: event)
            let field = NSTextField(frame: CGRect(x: 0, y: 0, width: 100, height: 22))
            window.contentView?.addSubview(field)
            window.makeFirstResponder(field)
            window.firstResponder?.keyDown(with: event)
            check("Space types in a text field", !reopened.model.transport.isPlaying && field.currentEditor()?.string == " ")
        } else { check("window", false) }
        reopened.close()
    }
}
#endif
