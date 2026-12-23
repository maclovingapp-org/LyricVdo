import Foundation

/// A word's place in its line's text, with its own timing when someone or something set it.
public struct LyricWord: Codable, Equatable, Sendable {
    /// UTF-16 offsets into the line's text, always on whole characters.
    public var lower: Int
    public var upper: Int
    public var start: MediaTime?
    public var end: MediaTime?
    /// 0 to 1 when a model suggested the time and nobody has checked it yet.
    public var confidence: Double?
    public init(lower: Int, upper: Int, start: MediaTime? = nil, end: MediaTime? = nil, confidence: Double? = nil) {
        self.lower = lower; self.upper = upper; self.start = start; self.end = end; self.confidence = confidence
    }
    public var range: Range<Int> { lower..<upper }
}

public struct LyricLine: Codable, Equatable, Identifiable, Sendable {
    public var id = UUID()
    /// Exactly what the person typed, including line breaks. Never normalised.
    public private(set) var text: String
    public private(set) var words: [LyricWord]
    public var start: MediaTime?
    /// Nil means "until the next line".
    public var end: MediaTime?
    /// BCP 47 code, such as `bn`, when the person set one.
    public var language: String?
    /// True after a low-confidence suggestion, until someone edits or accepts the line.
    public var needsReview = false

    public static let minimumDuration = MediaTime(milliseconds: 50)

    public init(id: UUID = UUID(), text: String, start: MediaTime? = nil, end: MediaTime? = nil, language: String? = nil) {
        self.id = id; self.text = text; self.start = start; self.end = end; self.language = language
        words = WordTokenizer.words(in: text)
    }

    public var isTimed: Bool { start != nil }
    public var hasWordTiming: Bool { words.contains { $0.start != nil } }
    public func text(of word: LyricWord) -> String { (text as NSString).substring(with: NSRange(word.range)) }

    /// Replaces the text. Words that still line up keep their timing; the rest lose it.
    public mutating func setText(_ newText: String) {
        let old = words.map { (text(of: $0), $0) }
        var fresh = WordTokenizer.words(in: newText)
        let names = fresh.map { (newText as NSString).substring(with: NSRange($0.range)) }
        func copy(_ from: LyricWord, to index: Int) {
            fresh[index].start = from.start; fresh[index].end = from.end; fresh[index].confidence = from.confidence
        }
        if fresh.count == old.count {
            for index in fresh.indices { copy(old[index].1, to: index) }
        } else {
            var head = 0
            while head < min(old.count, fresh.count), old[head].0 == names[head] { copy(old[head].1, to: head); head += 1 }
            var tail = 0
            while tail < min(old.count, fresh.count) - head, old[old.count - 1 - tail].0 == names[fresh.count - 1 - tail] {
                copy(old[old.count - 1 - tail].1, to: fresh.count - 1 - tail); tail += 1
            }
        }
        text = newText
        words = fresh
    }

    public mutating func setWordTiming(_ index: Int, start: MediaTime?, end: MediaTime?, confidence: Double? = nil) {
        guard words.indices.contains(index) else { return }
        words[index].start = start; words[index].end = end; words[index].confidence = confidence
    }
    public mutating func clearWordTiming() {
        for index in words.indices { setWordTiming(index, start: nil, end: nil) }
    }
    public mutating func markReviewed() {
        needsReview = false
        for index in words.indices { words[index].confidence = nil }
    }

    /// Splits a word in two. `offset` is UTF-16 and moves to the nearest whole character.
    public mutating func splitWord(_ index: Int, at offset: Int) {
        guard words.indices.contains(index) else { return }
        let word = words[index]
        let cut = (text as NSString).rangeOfComposedCharacterSequence(at: max(0, min(offset, (text as NSString).length - 1))).location
        guard cut > word.lower, cut < word.upper else { return }
        var (left, right) = (word, word)
        left.upper = cut; right.lower = cut
        if let start = word.start, let end = word.end {
            let share = Double(cut - word.lower) / Double(word.upper - word.lower)
            let middle = MediaTime(seconds: start.seconds + (end - start).seconds * share)
            left.end = middle; right.start = middle
        } else { right.start = nil; right.end = nil }
        words.replaceSubrange(index...index, with: [left, right])
    }
    /// Joins a word with the one after it, so both are sung as one.
    public mutating func mergeWordWithNext(_ index: Int) {
        guard words.indices.contains(index), words.indices.contains(index + 1) else { return }
        var joined = words[index]
        joined.upper = words[index + 1].upper
        joined.end = words[index + 1].end ?? joined.end
        words.replaceSubrange(index...(index + 1), with: [joined])
    }

    public mutating func shift(by delta: MediaTime) {
        start = start.map { $0 + delta }
        end = end.map { $0 + delta }
        for index in words.indices {
            words[index].start = words[index].start.map { $0 + delta }
            words[index].end = words[index].end.map { $0 + delta }
        }
    }
    /// Keeps word times inside the line after an edge moved.
    mutating func clampWords() {
        guard let start else { return clearWordTiming() }
        let end = self.end ?? MediaTime(microseconds: .max / 4)
        for index in words.indices {
            words[index].start = words[index].start?.clamped(start, end)
            words[index].end = words[index].end?.clamped(start, end)
        }
    }

    /// Repairs word ranges that don't fit the text, for example after a hand edit of the project file.
    mutating func validateWords() {
        let string = text as NSString
        var previous = 0
        for word in words {
            func onBoundary(_ offset: Int) -> Bool {
                offset == string.length || string.rangeOfComposedCharacterSequence(at: offset).location == offset
            }
            guard word.lower >= previous, word.upper > word.lower, word.upper <= string.length,
                  onBoundary(word.lower), onBoundary(word.upper) else {
                words = WordTokenizer.words(in: text)
                return
            }
            previous = word.upper
        }
    }
}

public enum WordTokenizer {
    /// Splits on white space and keeps punctuation with its word. Scripts written without spaces
    /// (Chinese, Japanese, Thai, Lao, Khmer, Burmese) use the system's word breaker.
    public static func words(in text: String) -> [LyricWord] {
        var result: [LyricWord] = []
        var offset = 0
        var chunkStart: Int?
        for character in text {
            let length = character.utf16.count
            if character.isWhitespace {
                if let start = chunkStart { append(start..<offset, of: text, to: &result) }
                chunkStart = nil
            } else if chunkStart == nil { chunkStart = offset }
            offset += length
        }
        if let start = chunkStart { append(start..<offset, of: text, to: &result) }
        return result
    }

    private static func append(_ range: Range<Int>, of text: String, to result: inout [LyricWord]) {
        let string = text as NSString
        let chunk = string.substring(with: NSRange(range))
        guard chunk.unicodeScalars.contains(where: isUnspaced) else {
            result.append(LyricWord(lower: range.lowerBound, upper: range.upperBound))
            return
        }
        var cuts = [range.lowerBound]
        let tokenizer = CFStringTokenizerCreate(nil, chunk as CFString, CFRange(location: 0, length: range.count), kCFStringTokenizerUnitWord, nil)
        while !CFStringTokenizerAdvanceToNextToken(tokenizer).isEmpty {
            let location = range.lowerBound + CFStringTokenizerGetCurrentTokenRange(tokenizer).location
            let cut = string.rangeOfComposedCharacterSequence(at: location).location
            if cut > cuts.last! { cuts.append(cut) }
        }
        // Opening punctuation before the first token belongs to it.
        if cuts.count > 1, !string.substring(with: NSRange(cuts[0]..<cuts[1])).contains(where: { $0.isLetter || $0.isNumber }) { cuts.remove(at: 1) }
        cuts.append(range.upperBound)
        for (lower, upper) in zip(cuts, cuts.dropFirst()) where upper > lower { result.append(LyricWord(lower: lower, upper: upper)) }
    }

    private static func isUnspaced(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.value {
        case 0x0E00...0x0EFF, 0x1000...0x109F, 0x1780...0x17FF, 0x3040...0x30FF, 0x3400...0x4DBF, 0x4E00...0x9FFF, 0x20000...0x323AF: true
        default: false
        }
    }
}
