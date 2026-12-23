import Foundation
import LyricCore
import LyricMedia
import LyricRender
import Observation

/// One open project: its content, what is selected, and every edit. The document owns it.
@MainActor @Observable
public final class EditorModel {
    public private(set) var project: Project
    public var selection = EditorSelection.none
    public var alert: EditorAlert?
    public private(set) var mediaURLs: [UUID: URL] = [:]
    /// Goes up with every change that could alter a frame.
    public private(set) var revision = 0
    public private(set) var missingMedia: [MediaItem] = []
    public private(set) var waveform = WaveformState.none
    public private(set) var songInfo: AudioFile?
    public private(set) var sync: SyncSession?
    /// Imported lines waiting for the person to agree to replace what they have.
    public var lyricsToConfirm: [LyricLine]?

    public let transport = Transport()
    @ObservationIgnored public let renderer = FrameRenderer()
    @ObservationIgnored public let media: MediaStore
    @ObservationIgnored public var undoManager: UndoManager?
    @ObservationIgnored public var settings = EditorSettings()
    public let export = ExportJob()
    public let autoSync: AutoSync
    /// Derived files saved with the project.
    @ObservationIgnored public private(set) var caches: [String: Data] = [:]
    @ObservationIgnored private var coalescing: (key: String, until: ContinuousClock.Instant)?
    @ObservationIgnored private var drafts: [(key: String, commit: () -> Void)] = []
    /// Where a range selection starts, and the end that moves.
    @ObservationIgnored private var range: (anchor: UUID, lead: UUID)?
    @ObservationIgnored private var songTask: Task<Void, Never>?
    @ObservationIgnored private var waveformTask: Task<Void, Never>?
    @ObservationIgnored private let clock = ContinuousClock()

    public init(project: Project, media: MediaStore, speech: any AlignmentProvider = AppleSpeechProvider()) {
        autoSync = AutoSync(provider: speech)
        self.project = project
        self.media = media
        locateMedia()
        transport.setDuration(project.duration)
        reloadSong()
        reloadWaveform()
    }

    public func close() {
        drafts = []
        songTask?.cancel(); waveformTask?.cancel()
        export.cancel()
        autoSync.discard()
        transport.pause()
        transport.load(nil)
        media.close()
    }

    /// The project was saved somewhere, or moved. Embedded files may have a new path.
    public func packageMoved(to url: URL?) {
        guard media.packageURL != url else { return }
        let songURL = project.song.flatMap { mediaURLs[$0.mediaID] }
        media.packageURL = url
        locateMedia()
        // The player opened the song by its old path.
        if let songURL, !FileManager.default.fileExists(atPath: songURL.path(percentEncoded: false)) { reloadSong() }
    }

    // MARK: Editing

    /// Makes one undoable change. Calls with the same `key` in quick succession become a single undo step.
    public func edit(_ name: String, key: String? = nil, _ change: (inout Project) -> Void) {
        commitDrafts()
        var next = project
        change(&next)
        guard !next.isIdentical(to: project) else { return }
        let before = project
        let joins = key != nil && coalescing?.key == key && (coalescing.map { clock.now < $0.until } ?? false)
        replace(with: next)
        if !joins { registerUndo(to: before, name: name) }
        coalescing = key.map { ($0, clock.now.advanced(by: .seconds($0.hasPrefix("gesture") ? 3600 : 1))) }
    }
    /// Ends a run of joined edits, for example when a drag finishes.
    public func endJoining() { coalescing = nil }

    // Text that is still being typed lives in its field until Return or a click elsewhere. Holding it here too means
    // saving, dragging or closing can't lose it.

    /// Remembers what to do with text that is being typed, replacing what `key` held before.
    public func holdDraft(_ key: String, commit: @escaping () -> Void) {
        drafts.removeAll { $0.key == key }
        drafts.append((key, commit))
    }
    public func dropDraft(_ key: String) { drafts.removeAll { $0.key == key } }
    public func commitDraft(_ key: String) {
        guard let index = drafts.firstIndex(where: { $0.key == key }) else { return }
        drafts.remove(at: index).commit()
    }
    /// Returns true when there was something to commit.
    @discardableResult
    public func commitDrafts() -> Bool {
        let waiting = drafts
        drafts = []
        for draft in waiting { draft.commit() }
        return !waiting.isEmpty
    }

    private func registerUndo(to state: Project, name: String) {
        guard let undoManager else { return }
        let opensGroup = !undoManager.isUndoing && !undoManager.isRedoing
        // A group opened for the current event stays open until the next one, and the document would not know it
        // changed. Edits that finish in the background may have no next event for a while.
        let groupsByEvent = undoManager.groupsByEvent
        if opensGroup {
            if undoManager.groupingLevel == 0 { undoManager.groupsByEvent = false }
            undoManager.beginUndoGrouping()
        }
        undoManager.registerUndo(withTarget: self) { model in
            MainActor.assumeIsolated {
                let current = model.project
                model.coalescing = nil
                model.sync = nil
                model.replace(with: state)
                model.registerUndo(to: current, name: name)
            }
        }
        undoManager.setActionName(name)
        if opensGroup {
            undoManager.endUndoGrouping()
            undoManager.groupsByEvent = groupsByEvent
        }
    }

    private func replace(with next: Project) {
        let old = project
        project = next
        revision += 1
        if old.media != next.media { locateMedia() }
        if old.duration != next.duration { transport.setDuration(next.duration) }
        let item = { (project: Project) in project.song.flatMap { project.mediaItem($0.mediaID) } }
        if old.song != next.song || item(old) != item(next) { reloadSong() }
        // Taps count lines, so they can't go on when lines come or go.
        if sync != nil, old.lyrics.map(\.id) != next.lyrics.map(\.id) { endSync() }
        if old.song?.mediaID != next.song?.mediaID { autoSync.discard() }
        if item(old) != item(next) { reloadWaveform() }
        dropStaleSelection()
    }

    private func dropStaleSelection() {
        switch selection {
        case .none: break
        case .lines(let ids):
            let left = ids.intersection(project.lyrics.map(\.id))
            if left != ids { selection = left.isEmpty ? .none : .lines(left) }
        case .word(let id, let index):
            if let line = project.lineIndex(id).map({ project.lyrics[$0] }) {
                if !line.words.indices.contains(index) { selection = .lines([id]) }
            } else { selection = .none }
        case .picture(let id): if !project.background.pictures.contains(where: { $0.id == id }) { selection = .none }
        case .card(let id): if !project.cards.contains(where: { $0.id == id }) { selection = .none }
        }
    }

    // Writable views of the project for controls to bind to. Each becomes one undo step per adjustment.
    public var style: LyricStyle {
        get { project.style }
        set { edit("Change Lyric Style", key: "style") { $0.style = newValue } }
    }
    public var background: Background {
        get { project.background }
        set { edit("Change Background", key: "background") { $0.background = newValue } }
    }
    public var exportSettings: ExportSettings {
        get { project.export }
        set { edit("Change Export Settings", key: "export") { $0.export = newValue } }
    }
    public var canvas: Canvas {
        get { project.canvas }
        set { edit("Change Canvas Size", key: "canvas") { $0.canvas = newValue } }
    }
    public var song: Song? {
        get { project.song }
        set { edit("Change Song", key: "song") { p in
            guard let newValue, let old = p.song else { return }
            p.placeSong(offset: newValue.offset, trimStart: newValue.trimStart, trimEnd: newValue.trimEnd)
            p.song?.fadeIn = max(.zero, newValue.fadeIn)
            p.song?.fadeOut = max(.zero, newValue.fadeOut)
            if p.song?.playedDuration == .zero { p.song = old }
        } }
    }
    public var silentDuration: MediaTime {
        get { project.silentDuration }
        set { edit("Change Length", key: "length") { $0.silentDuration = newValue.clamped(MediaTime(seconds: 1), MediaTime(seconds: 7200)) } }
    }
    public subscript(marker id: UUID) -> Marker? {
        get { project.markers.first { $0.id == id } }
        set {
            guard let newValue else { return }
            edit("Change Section", key: "marker-\(id)") { p in
                if let i = p.markers.firstIndex(where: { $0.id == id }) { p.markers[i] = newValue }
            }
        }
    }
    public func addSection() {
        edit("Add Section") { p in
            let count = p.markers.count { $0.kind == .section }
            p.markers.append(Marker(kind: .section, time: transport.time, label: "Section \(count + 1)"))
        }
    }
    public func removeMarker(_ id: UUID) { edit("Remove Section") { $0.markers.removeAll { $0.id == id } } }
    public func removeSong() { edit("Remove Song") { $0.song = nil; $0.removeUnusedMedia() } }
    public subscript(picture id: UUID) -> Picture? {
        get { project.background.pictures.first { $0.id == id } }
        set {
            guard let newValue else { return }
            edit("Change Picture", key: "picture-\(id)") { p in
                if let i = p.background.pictures.firstIndex(where: { $0.id == id }) { p.background.pictures[i] = newValue }
            }
        }
    }
    public subscript(card id: UUID) -> TextCard? {
        get { project.cards.first { $0.id == id } }
        set {
            guard let newValue else { return }
            edit("Change Title Card", key: "card-\(id)") { p in
                if let i = p.cards.firstIndex(where: { $0.id == id }) { p.cards[i] = newValue }
            }
        }
    }

    // MARK: Files

    private func locateMedia() {
        var found: [UUID: URL] = [:]
        for item in project.media { found[item.id] = media.url(for: item) }
        missingMedia = project.media.filter { found[$0.id] == nil }
        if found != mediaURLs { mediaURLs = found; renderer.setMedia(found); revision += 1 }
    }

    private func reloadSong() {
        songTask?.cancel()
        guard let song = project.song, let url = mediaURLs[song.mediaID] else { transport.load(nil); return }
        songTask = Task { [weak self] in
            // Dragging a trim handle changes the song many times a second.
            try? await Task.sleep(for: .milliseconds(60))
            guard !Task.isCancelled else { return }
            let composition = try? await SongComposition.make(song: song, url: url)
            guard let self, !Task.isCancelled, project.song == song else { return }
            transport.load(composition)
        }
    }

    private func reloadWaveform() {
        waveformTask?.cancel()
        guard let song = project.song, let url = mediaURLs[song.mediaID] else { waveform = .none; songInfo = nil; return }
        let id = song.mediaID
        let cacheName = project.mediaItem(id)?.waveformCacheName ?? "\(id.uuidString).waveform"
        let saved = caches[cacheName] ?? media.packageURL.flatMap { try? Data(contentsOf: $0.appending(path: ProjectFile.cacheFolder).appending(path: cacheName)) }
        let cached = saved.flatMap { Waveform(encoded: $0) }
        waveform = cached.map { .ready($0) } ?? .loading(0)
        waveformTask = Task { [weak self] in
            let info = try? await AudioFile.inspect(url)
            guard let self, !Task.isCancelled, project.song?.mediaID == id else { return }
            songInfo = info
            if let cached { caches = [cacheName: cached.encoded()]; return }
            do {
                let result = try await Waveform.make(from: url) { [weak self] value in
                    Task { @MainActor in self?.reportWaveform(value, for: id) }
                }
                guard !Task.isCancelled, project.song?.mediaID == id else { return }
                waveform = .ready(result)
                caches = [cacheName: result.encoded()]
            } catch is CancellationError {} catch {
                if project.song?.mediaID == id { waveform = .failed(error.localizedDescription) }
            }
        }
    }
    private func reportWaveform(_ value: Double, for id: UUID) {
        if project.song?.mediaID == id, case .loading(let shown) = waveform, value > shown { waveform = .loading(value) }
    }

    public func importSong(_ url: URL) async {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        do {
            let info = try await AudioFile.inspect(url)
            let item = try media.add(url, kind: .audio, copying: settings.copiesMedia)
            edit(project.song == nil ? "Add Song" : "Replace Song") { p in
                let wereEven = p.background.isEvenlySpaced(over: p.duration)
                var song = Song(mediaID: item.id, sourceDuration: info.duration)
                // A new mix of the same song usually lines up, so the place and lyrics stay.
                song.offset = p.song?.offset ?? .zero
                p.media.append(item)
                p.song = song
                p.removeUnusedMedia()
                if wereEven { p.background.distributeEvenly(over: p.duration) }
            }
        } catch is CancellationError {} catch { alert = EditorAlert(error) }
    }

    public func importPictures(_ urls: [URL]) {
        var items: [MediaItem] = []
        for url in urls {
            do { items.append(try media.add(url, kind: .image, copying: settings.copiesMedia)) } catch { alert = EditorAlert(error) }
        }
        guard !items.isEmpty else { return }
        edit(items.count == 1 ? "Add Picture" : "Add Pictures") { p in
            // Lengths someone set by hand stay.
            let wereEven = p.background.isEvenlySpaced(over: p.duration)
            p.media += items
            p.background.pictures += items.map { Picture(mediaID: $0.id, duration: MediaTime(seconds: 5)) }
            if wereEven { p.background.distributeEvenly(over: p.duration) }
        }
        if let last = project.background.pictures.last { selection = .picture(last.id) }
    }

    public static func readLyrics(_ url: URL) throws -> [LyricLine] {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        return try LyricImporter.lines(from: Data(contentsOf: url), format: LyricFormat(fileExtension: url.pathExtension) ?? .txt)
    }
    public func importLyrics(_ url: URL) {
        do {
            let lines = try Self.readLyrics(url)
            if project.lyrics.isEmpty { useLyrics(lines) } else { lyricsToConfirm = lines }
        } catch { alert = EditorAlert(error) }
    }
    public func useLyrics(_ lines: [LyricLine]) {
        lyricsToConfirm = nil
        edit("Import Lyrics") { $0.lyrics = lines }
        selection = project.lyrics.first.map { .lines([$0.id]) } ?? .none
    }

    /// Points a missing item at a file. The item keeps its place in the project.
    public func relink(_ item: MediaItem, to url: URL) async {
        do {
            if item.kind == .audio { _ = try await AudioFile.inspect(url) }
            let replacement = try media.add(url, kind: item.kind, copying: settings.copiesMedia, id: item.id)
            edit("Relink \(item.name)") { p in
                if let index = p.media.firstIndex(where: { $0.id == item.id }) { p.media[index] = replacement }
            }
        } catch { alert = EditorAlert(error) }
    }

    /// Copies every linked file into the project, so it can move to another Mac.
    public func collectMedia() {
        var replacements: [UUID: MediaItem] = [:]
        for item in project.media {
            guard case .linked = item.storage, let url = mediaURLs[item.id] else { continue }
            do { replacements[item.id] = try media.add(url, kind: item.kind, copying: true, id: item.id) } catch { alert = EditorAlert(error); return }
        }
        guard !replacements.isEmpty else { return }
        edit("Copy Media into Project") { p in p.media = p.media.map { replacements[$0.id] ?? $0 } }
    }
    public var hasLinkedMedia: Bool { project.media.contains { if case .linked = $0.storage { true } else { false } } }

    // MARK: Lyrics

    public var orderedSelection: [LyricLine] { project.lyrics.filter { selection.lines.contains($0.id) } }

    public func addLine(after id: UUID? = nil) -> UUID {
        let line = LyricLine(text: "New line")
        edit("Add Line") { p in
            let index = id.flatMap { p.lineIndex($0) }.map { $0 + 1 } ?? p.lyrics.count
            p.lyrics.insert(line, at: index)
        }
        selection = .lines([line.id])
        return line.id
    }
    public func setText(_ text: String, ofLine id: UUID) {
        guard !text.allSatisfy(\.isWhitespace) else { return deleteLines([id]) }
        edit("Edit Lyrics") { p in if let i = p.lineIndex(id) { p.lyrics[i].setText(text) } }
    }
    public func deleteLines(_ ids: Set<UUID>) {
        let next = project.lyrics.lastIndex { ids.contains($0.id) }.flatMap { index in
            project.lyrics[(index + 1)...].first?.id ?? project.lyrics[..<index].last { !ids.contains($0.id) }?.id
        }
        edit(ids.count == 1 ? "Delete Line" : "Delete Lines") { $0.lyrics.removeAll { ids.contains($0.id) } }
        selection = next.map { .lines([$0]) } ?? .none
    }
    public func deleteSelection() {
        switch selection {
        case .none: break
        case .lines(let ids): deleteLines(ids)
        case .word: break
        case .picture(let id):
            let next = Self.neighbour(of: id, in: project.background.pictures.map(\.id))
            edit("Delete Picture") { p in p.background.pictures.removeAll { $0.id == id }; p.removeUnusedMedia() }
            selection = next.map { .picture($0) } ?? .none
        case .card(let id):
            let next = Self.neighbour(of: id, in: project.cards.map(\.id))
            edit("Delete Title Card") { $0.cards.removeAll { $0.id == id } }
            selection = next.map { .card($0) } ?? .none
        }
    }
    private static func neighbour(of id: UUID, in ids: [UUID]) -> UUID? {
        guard let index = ids.firstIndex(of: id) else { return nil }
        return index + 1 < ids.count ? ids[index + 1] : index > 0 ? ids[index - 1] : nil
    }
    public func setLanguage(_ code: String?, ofLines ids: Set<UUID>) {
        edit("Set Language") { p in for i in p.lyrics.indices where ids.contains(p.lyrics[i].id) { p.lyrics[i].language = code } }
    }
    public func clearTiming() {
        let ids = selection.lines.isEmpty ? Set(project.lyrics.map(\.id)) : selection.lines
        edit("Clear Timing") { $0.clearTiming(ofLines: ids) }
    }
    public func acceptTiming(ofLines ids: Set<UUID>) {
        edit("Accept Timing") { p in for i in p.lyrics.indices where ids.contains(p.lyrics[i].id) { p.lyrics[i].markReviewed() } }
    }
    public func addCard() {
        let card = TextCard(heading: "Song Title", detail: "Artist", start: transport.time, duration: MediaTime(seconds: 4))
        edit("Add Title Card") { $0.cards.append(card) }
        selection = .card(card.id)
    }
    public func movePicture(_ id: UUID, by step: Int) {
        edit("Move Picture") { p in
            guard let from = p.background.pictures.firstIndex(where: { $0.id == id }) else { return }
            let to = from + step
            if p.background.pictures.indices.contains(to) { p.background.pictures.swapAt(from, to) }
        }
    }
    public func setLength(_ length: MediaTime, ofPicture id: UUID) {
        edit("Change Picture Length") { p in
            if let i = p.background.pictures.firstIndex(where: { $0.id == id }) { p.background.pictures[i].duration = max(Picture.minimumDuration, length) }
        }
    }
    public func findBeats() {
        guard let song = project.song, let wave = waveform.waveform else { return }
        let beats = BeatFinder.beats(in: wave).map { song.videoTime(atSourceTime: $0) }.filter { $0 >= .zero && $0 <= project.duration }
        guard !beats.isEmpty else {
            alert = EditorAlert(title: "No steady beat was found.", message: "You can still sync by tapping, or snap to the waveform by eye.")
            return
        }
        edit("Find Beats") { p in
            p.markers.removeAll { $0.kind == .beat }
            p.markers += beats.map { Marker(kind: .beat, time: $0) }
        }
    }
    public func clearBeats() { edit("Remove Beats") { $0.markers.removeAll { $0.kind == .beat } } }

    // MARK: Timing

    /// Moves the selection: lines as a whole, or the start of a word.
    public func nudge(by delta: MediaTime) {
        switch selection {
        case .lines(let ids): edit("Nudge Timing", key: "nudge") { $0.moveLines(ids, by: delta) }
        case .word(let id, let index):
            guard let i = project.lineIndex(id), let start = project.lyrics[i].start, let end = project.resolvedEnd(ofLine: i) else { return }
            let current = WordSpan.resolve(line: project.lyrics[i], start: start, end: end)[index].start
            edit("Nudge Word", key: "nudge") { $0.moveWordStart(line: id, word: index, to: current + delta) }
        default: break
        }
    }
    public func setEdge(_ edge: Project.Edge, to time: MediaTime) {
        guard edge == .start ? canSetStart : canSetEnd, let id = orderedSelection.first?.id else { return }
        setEdge(edge, ofLine: id, to: time)
    }
    public func setEdge(_ edge: Project.Edge, ofLine id: UUID, to time: MediaTime) {
        edit(edge == .start ? "Set Start" : "Set End") { p in
            guard let i = p.lineIndex(id) else { return }
            if p.lyrics[i].start == nil {
                if edge == .start { p.lyrics[i].start = time; p.lyrics[i].end = nil }
            } else { p.moveEdge(edge, ofLine: id, to: time) }
        }
    }

    public func beginSync(unit: TapSync.Unit) {
        commitDrafts()
        guard !project.lyrics.isEmpty else { return }
        // Start at the selection, or the first line without a time.
        let selected = orderedSelection.first.flatMap { project.lineIndex($0.id) }
        let first = selected ?? project.lyrics.firstIndex { !$0.isTimed } ?? 0
        sync = SyncSession(tap: TapSync(unit: unit, startingAt: first))
        coalescing = nil
        // Run in from the line before, so the person hears where they are.
        let before = project.lyrics[..<first].last { $0.isTimed }?.start
        transport.loop = nil
        transport.seek(to: before ?? .zero)
        transport.play()
    }
    public func tap() {
        guard var session = sync else { return }
        guard transport.isPlaying else { transport.play(); return }
        transport.tick()
        let time = tapTime
        session.history.append((session.tap, project.lyrics, transport.time))
        edit("Sync Lyrics", key: "gesture-sync") { session.tap.tap(at: time, in: &$0) }
        finishTap(session)
    }
    /// A reaction takes the same time at any speed, so slow playback needs a smaller correction.
    private var tapTime: MediaTime { transport.time - MediaTime(seconds: settings.tapDelay.seconds * transport.rate) }
    /// Ends the current line without starting the next one.
    public func rest() {
        guard var session = sync, transport.isPlaying else { return }
        transport.tick()
        let time = tapTime
        session.history.append((session.tap, project.lyrics, transport.time))
        edit("Sync Lyrics", key: "gesture-sync") { session.tap.release(at: time, in: &$0) }
        finishTap(session)
    }
    private func finishTap(_ session: SyncSession) {
        sync = session
        if project.lyrics.indices.contains(session.tap.line) { selection = .lines([project.lyrics[session.tap.line].id]) }
    }
    /// Takes back the last tap and plays again from just before it.
    public func stepBack() {
        guard var session = sync, let last = session.history.popLast() else { return }
        session.tap = last.tap
        edit("Sync Lyrics", key: "gesture-sync") { p in
            for index in p.lyrics.indices {
                guard let old = last.lyrics.first(where: { $0.id == p.lyrics[index].id }) else { continue }
                // Words corrected since that tap stay corrected.
                if old.text.utf8.elementsEqual(p.lyrics[index].text.utf8) { p.lyrics[index] = old }
                else { p.lyrics[index].start = old.start; p.lyrics[index].end = old.end }
            }
        }
        finishTap(session)
        transport.seek(to: last.time - MediaTime(seconds: 3))
    }
    public func endSync() {
        guard sync != nil else { return }
        sync = nil
        coalescing = nil
        transport.pause()
    }

    // MARK: Keys

    /// Handles a key no text field wanted. Returns false to let the system have it.
    public func handle(_ key: EditorKey, shift: Bool = false, option: Bool = false) -> Bool {
        if sync != nil {
            switch key {
            case .space, .returnKey: tap()
            case .down: rest()
            case .delete, .left: stepBack()
            case .escape: endSync()
            default: return false
            }
            return true
        }
        let frame = project.export.frameRate
        switch key {
        case .space: transport.toggle()
        case .left, .right:
            let sign: Int64 = key == .right ? 1 : -1
            if option {
                let step = shift ? settings.largeNudge : settings.nudge
                nudge(by: MediaTime(microseconds: step.microseconds * sign))
            } else if shift {
                transport.seek(to: transport.time + MediaTime(seconds: Double(sign)))
            } else {
                transport.pause()
                transport.seek(to: frame.time(ofFrame: max(0, frame.nearestFrame(to: transport.time) + Int(sign))))
            }
        case .up, .down: moveSelection(by: key == .down ? 1 : -1, extending: shift)
        case .delete: guard selection != .none else { return false }; deleteSelection()
        case .escape: guard selection != .none else { return false }; selection = .none
        case .home: transport.seek(to: .zero)
        case .end: transport.seek(to: project.duration)
        case .character("["): setEdge(.start, to: transport.time)
        case .character("]"): setEdge(.end, to: transport.time)
        default: return false
        }
        return true
    }

    public func moveSelection(by step: Int, extending: Bool) {
        guard !project.lyrics.isEmpty else { return }
        let indices = project.lyrics.indices.filter { selection.lines.contains(project.lyrics[$0].id) }
        let edge = step > 0 ? indices.last : indices.first
        let target = edge.map { min(project.lyrics.count - 1, max(0, $0 + step)) } ?? (step > 0 ? 0 : project.lyrics.count - 1)
        let id = project.lyrics[target].id
        if extending, let lead = range?.lead, let from = project.lineIndex(lead), selection.lines.contains(lead) {
            extend(to: project.lyrics[min(project.lyrics.count - 1, max(0, from + step))].id)
            return
        }
        if extending, let edge, let far = step > 0 ? indices.first : indices.last { range = (project.lyrics[far].id, project.lyrics[edge].id); extend(to: id); return }
        range = (id, id)
        selection = .lines([id])
        if !transport.isPlaying, let start = project.lyrics[target].start { transport.seek(to: start) }
    }

    /// How a click on a row changes the selection.
    public func select(line id: UUID, toggling: Bool, extending: Bool) {
        let current = selection.lines
        if toggling {
            let next = current.symmetricDifference([id])
            selection = next.isEmpty ? .none : .lines(next)
            range = (id, id)
        } else if extending, let first = project.lyrics.first(where: { current.contains($0.id) })?.id {
            if range.map({ current.contains($0.anchor) }) != true { range = (first, first) }
            extend(to: id)
        } else {
            range = (id, id)
            selection = .lines([id])
            if sync == nil, !transport.isPlaying, let start = project.lineIndex(id).flatMap({ project.lyrics[$0].start }) { transport.seek(to: start) }
        }
    }

    private func extend(to id: UUID) {
        guard let anchor = range?.anchor, let from = project.lineIndex(anchor), let to = project.lineIndex(id) else { return }
        range = (anchor, id)
        selection = .lines(Set(project.lyrics[min(from, to)...max(from, to)].map(\.id)))
    }

    // What can be done now. Menus, buttons and keys all ask these.
    private var hasTimedSelection: Bool { orderedSelection.contains(where: \.isTimed) }
    public var canSetStart: Bool { selection.lines.count == 1 }
    public var canSetEnd: Bool { selection.lines.count == 1 && hasTimedSelection }
    public var canNudge: Bool { hasTimedSelection }
    public var canClearTiming: Bool { hasTimedSelection }
    public var canLoop: Bool { transport.loop != nil || hasTimedSelection }
    public var canSync: Bool { !project.lyrics.isEmpty }
    public var canExport: Bool { missingMedia.isEmpty && !export.isRunning }

    /// Plays the selected lines over and over.
    public func toggleLoop() {
        if transport.loop != nil { transport.loop = nil; return }
        let spans = project.lyrics.indices.filter { selection.lines.contains(project.lyrics[$0].id) }
            .compactMap { i in project.lyrics[i].start.flatMap { start in project.resolvedEnd(ofLine: i).map { (start, $0) } } }
        guard let low = spans.map(\.0).min(), let high = spans.map(\.1).max(), high > low else { return }
        transport.loop = low..<high
        transport.seek(to: low)
    }
}

extension Project {
    /// Equality that also sees a change of Unicode encoding, which Swift's string comparison ignores.
    fileprivate func isIdentical(to other: Project) -> Bool {
        self == other && zip(lyrics, other.lyrics).allSatisfy { $0.text.utf8.elementsEqual($1.text.utf8) }
    }
}
