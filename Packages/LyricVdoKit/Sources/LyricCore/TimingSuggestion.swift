import Foundation

/// Suggested times for one line. Times are in the song file, so moving or trimming the song doesn't spoil them.
public struct TimingSuggestion: Equatable, Sendable {
    public struct Word: Equatable, Sendable {
        public var start: MediaTime
        public var end: MediaTime
        public var confidence: Double
    }
    public var lineID: UUID
    /// The line as it was. A suggestion for text that has changed since is not used.
    public var text: String
    public var words: [Word]
    /// 0 to 1, weighted by the length of the words.
    public var confidence: Double

    public var start: MediaTime { words.first?.start ?? .zero }
    public var end: MediaTime { words.last?.end ?? .zero }
    /// Below this, someone should listen before trusting the line.
    public static let trusted = 0.65
    public var needsReview: Bool { confidence < Self.trusted }
}

extension Project {
    /// Uses suggested times. Lines that someone timed by hand stay as they are unless `replacing` is true.
    /// Returns how many lines changed.
    @discardableResult
    public mutating func apply(_ suggestions: [TimingSuggestion], replacing: Bool) -> Int {
        guard let song else { return 0 }
        let byLine = Dictionary(suggestions.map { ($0.lineID, $0) }, uniquingKeysWith: { first, _ in first })
        var changed: [Int] = []
        for index in lyrics.indices {
            let line = lyrics[index]
            guard let suggestion = byLine[line.id], replacing || !line.isTimed, suggestion.words.count == line.words.count,
                  suggestion.text.utf8.elementsEqual(line.text.utf8),
                  suggestion.start >= song.trimStart, suggestion.start < song.trimEnd else { continue }
            let start = song.videoTime(atSourceTime: suggestion.start)
            // A time out of order with the lines around it must be a wrong match.
            let kept = { (other: Int) in lyrics[other].isTimed && !(replacing && byLine[lyrics[other].id] != nil) }
            if let before = lyrics[..<index].indices.last(where: kept), let time = lyrics[before].start, time >= start { continue }
            if let after = lyrics[(index + 1)...].indices.first(where: kept), let time = lyrics[after].start, time <= start { continue }
            lyrics[index].start = start
            lyrics[index].end = song.videoTime(atSourceTime: min(suggestion.end, song.trimEnd))
            for (word, time) in suggestion.words.enumerated() {
                lyrics[index].setWordTiming(word, start: song.videoTime(atSourceTime: min(time.start, song.trimEnd)),
                                            end: song.videoTime(atSourceTime: min(time.end, song.trimEnd)), confidence: time.confidence)
            }
            lyrics[index].needsReview = suggestion.needsReview
            changed.append(index)
        }
        for index in changed {
            guard let start = lyrics[index].start, let end = lyrics[index].end else { continue }
            let next = index + 1 < lyrics.count ? lyrics[index + 1].start : nil
            if let next, next - end < MediaTime(seconds: 1) { lyrics[index].end = nil }
            else { lyrics[index].end = max(start + LyricLine.minimumDuration, min(end + MediaTime(milliseconds: 300), max(duration, end))) }
        }
        return changed.count
    }
}
