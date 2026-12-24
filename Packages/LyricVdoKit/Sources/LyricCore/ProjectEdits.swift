import Foundation

/// Edits used by the editor. Each keeps the project valid, so the UI can call them freely.
extension Project {
    public static let longestOpenLine = MediaTime(seconds: 8)

    public func lineIndex(_ id: UUID) -> Int? { lyrics.firstIndex { $0.id == id } }

    /// When a line leaves the screen: its own end, or the next timed line, or a sensible limit.
    public func resolvedEnd(ofLine index: Int) -> MediaTime? {
        guard let start = lyrics[index].start else { return nil }
        if let end = lyrics[index].end { return max(end, start + LyricLine.minimumDuration) }
        let next = lyrics.compactMap(\.start).filter { $0 > start }.min()
        return min(next ?? .init(microseconds: .max / 4), start + Self.longestOpenLine)
    }

    /// `resolvedEnd` for every line. Asking line by line reads the whole song each time.
    public func resolvedEnds() -> [MediaTime?] {
        let starts = lyrics.compactMap(\.start).sorted()
        return lyrics.map { line in
            guard let start = line.start else { return nil }
            if let end = line.end { return max(end, start + LyricLine.minimumDuration) }
            // The first start after this one.
            var low = 0, high = starts.count
            while low < high { let middle = (low + high) / 2; if starts[middle] > start { high = middle } else { low = middle + 1 } }
            let limit = start + Self.longestOpenLine
            return low < starts.count ? min(starts[low], limit) : limit
        }
    }

    /// One line per row. Blank rows and section headings are skipped; the rest is kept exactly, including leading and
    /// trailing spaces.
    public static func lines(fromPlainText text: String) -> [LyricLine] {
        text.split(omittingEmptySubsequences: true, whereSeparator: \.isNewline)
            .filter { !$0.allSatisfy(\.isWhitespace) && !SectionHeading.matches($0) }
            .map { LyricLine(text: String($0)) }
    }

    /// Replaces all lyrics from text. Lines whose text is unchanged keep their timing and settings.
    public mutating func setLyrics(fromPlainText text: String) {
        var old = lyrics[...]
        lyrics = Self.lines(fromPlainText: text).map { line in
            guard let match = old.firstIndex(where: { $0.text.utf8.elementsEqual(line.text.utf8) }) else { return line }
            defer { old = old[(match + 1)...] }
            return old[match]
        }
    }

    /// All lyrics as one text to edit, a row for each line. A break inside a line becomes a Unicode line separator.
    public var editableLyrics: String {
        lyrics.map { $0.text.replacing("\r\n", with: "\u{2028}").replacing("\n", with: "\u{2028}") }.joined(separator: "\n")
    }
    /// Section headings are skipped, except one that is already a line: the user kept it or typed it there.
    public mutating func setLyrics(fromEditable text: String) {
        var old = lyrics[...]
        lyrics = text.split(omittingEmptySubsequences: true) { $0 == "\n" || $0 == "\r\n" || $0 == "\r" }
            .filter { !$0.allSatisfy(\.isWhitespace) }
            .compactMap { row in
                let text = String(row).replacing("\u{2028}", with: "\n")
                guard let match = old.firstIndex(where: { $0.text.utf8.elementsEqual(text.utf8) }) else {
                    return SectionHeading.matches(text) ? nil : LyricLine(text: text)
                }
                defer { old = old[(match + 1)...] }
                return old[match]
            }
    }

    /// Splits a line at a UTF-16 offset, moved to a whole character. Time divides where the words do.
    public mutating func splitLine(_ id: UUID, at offset: Int) {
        guard let index = lineIndex(id) else { return }
        let line = lyrics[index]
        let string = line.text as NSString
        guard offset > 0, offset < string.length else { return }
        let cut = string.rangeOfComposedCharacterSequence(at: offset).location
        let first = string.substring(to: cut), second = string.substring(from: cut)
        guard !first.allSatisfy(\.isWhitespace), !second.allSatisfy(\.isWhitespace) else { return }
        let secondTrimmed = String(second.drop(while: \.isWhitespace))
        let skipped = string.length - (secondTrimmed as NSString).length
        var firstTrimmed = first
        while firstTrimmed.last?.isWhitespace == true { firstTrimmed.removeLast() }

        var a = LyricLine(id: line.id, text: firstTrimmed, start: line.start, end: line.end, language: line.language)
        var b = LyricLine(text: secondTrimmed, language: line.language)
        for word in line.words {
            if let i = a.words.firstIndex(where: { $0.range == word.range }) {
                a.setWordTiming(i, start: word.start, end: word.end, confidence: word.confidence)
            } else if let i = b.words.firstIndex(where: { $0.lower + skipped == word.lower && $0.upper + skipped == word.upper }) {
                b.setWordTiming(i, start: word.start, end: word.end, confidence: word.confidence)
            }
        }
        if let start = line.start, let end = resolvedEnd(ofLine: index) {
            let share = Double(cut) / Double(string.length)
            let middle = b.words.first?.start ?? MediaTime(seconds: start.seconds + (end - start).seconds * share)
            a.end = middle; b.start = middle; b.end = line.end
        }
        a.needsReview = line.needsReview; b.needsReview = line.needsReview
        lyrics.replaceSubrange(index...index, with: [a, b])
    }

    public mutating func mergeLineWithNext(_ id: UUID, separator: String = " ") {
        guard let index = lineIndex(id), index + 1 < lyrics.count else { return }
        let (a, b) = (lyrics[index], lyrics[index + 1])
        var joined = LyricLine(id: a.id, text: a.text + separator + b.text, start: a.start ?? b.start, end: b.end, language: a.language ?? b.language)
        let timed = a.words + b.words
        if joined.words.count == timed.count {
            for (i, word) in timed.enumerated() { joined.setWordTiming(i, start: word.start, end: word.end, confidence: word.confidence) }
        }
        joined.needsReview = a.needsReview || b.needsReview
        lyrics.replaceSubrange(index...(index + 1), with: [joined])
    }

    public enum Edge: Sendable { case start, end }

    /// Moves one edge of a line. It can't pass the line's other edge.
    public mutating func moveEdge(_ edge: Edge, ofLine id: UUID, to time: MediaTime) {
        guard let index = lineIndex(id), let start = lyrics[index].start, let end = resolvedEnd(ofLine: index) else { return }
        switch edge {
        case .start: lyrics[index].start = time.clamped(.zero, end - LyricLine.minimumDuration); lyrics[index].end = end
        case .end: lyrics[index].end = max(time, start + LyricLine.minimumDuration)
        }
        lyrics[index].clampWords()
        lyrics[index].markReviewed()
    }

    /// Moves whole lines by the same amount, stopping at the start of the video.
    public mutating func moveLines(_ ids: Set<UUID>, by delta: MediaTime) {
        let starts = lyrics.filter { ids.contains($0.id) }.compactMap(\.start)
        guard let earliest = starts.min() else { return }
        let allowed = max(delta, .zero - earliest)
        for index in lyrics.indices where ids.contains(lyrics[index].id) && lyrics[index].isTimed {
            lyrics[index].shift(by: allowed)
            lyrics[index].markReviewed()
        }
    }

    /// Moves the boundary between two words. The word before ends where the next begins.
    public mutating func moveWordStart(line id: UUID, word: Int, to time: MediaTime) {
        guard let index = lineIndex(id), let start = lyrics[index].start, let end = resolvedEnd(ofLine: index),
              lyrics[index].words.indices.contains(word) else { return }
        let spans = WordSpan.resolve(line: lyrics[index], start: start, end: end)
        let low = word > 0 ? spans[word - 1].start : start
        let time = time.clamped(low, spans[word].end)
        if word > 0 { lyrics[index].setWordTiming(word - 1, start: spans[word - 1].start, end: time) }
        lyrics[index].setWordTiming(word, start: time, end: spans[word].end)
        lyrics[index].needsReview = false
    }

    public mutating func clearTiming(ofLines ids: Set<UUID>) {
        for index in lyrics.indices where ids.contains(lyrics[index].id) {
            lyrics[index].start = nil; lyrics[index].end = nil
            lyrics[index].clearWordTiming(); lyrics[index].needsReview = false
        }
    }

    /// Changes where the song sits or is trimmed. Lyrics and markers stay with the music.
    public mutating func placeSong(offset: MediaTime? = nil, trimStart: MediaTime? = nil, trimEnd: MediaTime? = nil) {
        guard var song else { return }
        let before = song.offset - song.trimStart
        song.trimStart = (trimStart ?? song.trimStart).clamped(.zero, song.sourceDuration - MediaTime(milliseconds: 100))
        song.trimEnd = (trimEnd ?? song.trimEnd).clamped(song.trimStart + MediaTime(milliseconds: 100), song.sourceDuration)
        song.offset = max(.zero, offset ?? song.offset)
        self.song = song
        let delta = song.offset - song.trimStart - before
        guard delta != .zero else { return }
        for index in lyrics.indices { lyrics[index].shift(by: delta) }
        for index in markers.indices { markers[index].time += delta }
    }

    /// Removes files nothing refers to any more.
    public mutating func removeUnusedMedia() {
        let used = Set(background.pictures.map(\.mediaID) + [song?.mediaID].compactMap { $0 })
        media.removeAll { !used.contains($0.id) }
    }
}

/// Tap-to-sync. Each tap starts the next line or word and ends the one before it.
public struct TapSync: Sendable {
    public enum Unit: Sendable { case line, word }
    public private(set) var unit: Unit
    public private(set) var line: Int
    public private(set) var word = 0
    private var open: (line: Int, word: Int)?

    public init(unit: Unit, startingAt line: Int) { self.unit = unit; self.line = line }
    public func isFinished(in project: Project) -> Bool { line >= project.lyrics.count }

    /// Starts the waiting line or word at `time`.
    public mutating func tap(at time: MediaTime, in project: inout Project) {
        let time = max(.zero, time)
        guard line < project.lyrics.count else { return release(at: time, in: &project) }
        release(at: time, in: &project)
        switch unit {
        case .line:
            if let old = project.lyrics[line].start, project.lyrics[line].hasWordTiming {
                project.lyrics[line].shift(by: time - old)
            } else { project.lyrics[line].end = nil }
            project.lyrics[line].start = time
            project.lyrics[line].markReviewed()
            open = (line, 0)
            line += 1
        case .word:
            if word == 0 {
                project.lyrics[line].clearWordTiming()
                project.lyrics[line].start = time
                project.lyrics[line].end = nil
                project.lyrics[line].markReviewed()
            }
            project.lyrics[line].setWordTiming(word, start: time, end: nil)
            open = (line, word)
            word += 1
            if word >= project.lyrics[line].words.count { line += 1; word = 0 }
        }
    }

    /// Ends what is being sung without starting the next, for a pause or an instrumental part.
    public mutating func release(at time: MediaTime, in project: inout Project) {
        guard let open, project.lyrics.indices.contains(open.line) else { return }
        self.open = nil
        guard let start = project.lyrics[open.line].start, time > start else { return }
        switch unit {
        case .line:
            project.lyrics[open.line].end = max(time, start + LyricLine.minimumDuration)
            project.lyrics[open.line].clampWords()
        case .word:
            let words = project.lyrics[open.line].words
            guard words.indices.contains(open.word) else { return }
            project.lyrics[open.line].setWordTiming(open.word, start: words[open.word].start, end: time)
            if open.word == words.count - 1 { project.lyrics[open.line].end = max(time, start + LyricLine.minimumDuration) }
        }
    }
}

public enum Snapping {
    /// The nearest candidate within `tolerance`, or the time unchanged.
    public static func snap(_ time: MediaTime, to candidates: some Sequence<MediaTime>, tolerance: MediaTime) -> MediaTime {
        var best = time
        var distance = tolerance.microseconds
        for candidate in candidates {
            let gap = abs(candidate.microseconds - time.microseconds)
            if gap <= distance { distance = gap; best = candidate }
        }
        return best
    }
    public static func candidates(in project: Project, excluding ids: Set<UUID> = [], playhead: MediaTime? = nil) -> [MediaTime] {
        var times = [MediaTime.zero, project.duration] + project.markers.map(\.time)
        let ends = project.resolvedEnds()
        for index in project.lyrics.indices where !ids.contains(project.lyrics[index].id) {
            if let start = project.lyrics[index].start { times.append(start) }
            if let end = ends[index] { times.append(end) }
        }
        if let playhead { times.append(playhead) }
        return times
    }
}
