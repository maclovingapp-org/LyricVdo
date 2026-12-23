import Foundation

/// Finds where typed lyrics were sung, given the words a speech model heard. The typed text always wins: the model's
/// spelling is only used to recognise a word by its sound.
public enum LyricAligner {
    private struct Word { var line: Int; var index: Int; var key: SoundKey; var opensLine: Bool }
    private struct Match { var first: MediaTime; var last: MediaTime; var confidence: Double }
    private enum Move: UInt8 { case none, skipLyric, skipHeard, one, lyricIsTwo, heardIsTwo }

    /// A match must sound at least this alike.
    private static let threshold = 0.45
    /// A line needs this share of its letters matched, or nothing is suggested for it.
    private static let coverage = 0.4

    public static func suggestions(for lines: [LyricLine], heard: [HeardWord]) throws -> [TimingSuggestion] {
        let heard = heard.filter { !SoundKey($0.text).letters.isEmpty }
        let words = lines.indices.flatMap { line in
            lines[line].words.indices.map { index in
                Word(line: line, index: index, key: SoundKey(lines[line].text(of: lines[line].words[index])), opensLine: index == 0)
            }
        }
        guard !words.isEmpty, !heard.isEmpty else { return [] }
        let matches = try match(words, heard)
        var result: [TimingSuggestion] = []
        var offset = 0
        for line in lines {
            defer { offset += line.words.count }
            let floor = result.last?.end ?? .zero
            let span = offset..<(offset + line.words.count)
            let next = matches[span.upperBound...].lazy.compactMap { $0 }.first?.first
            if let suggestion = fill(line, matches: Array(matches[span]), keys: words[span].map(\.key), floor: floor, ceiling: next) { result.append(suggestion) }
        }
        return result
    }

    /// The best pairing that keeps both in order. Words may be left out on either side, but hearing something else in
    /// the middle of a line costs more than between lines, so a line stays together.
    private static func match(_ words: [Word], _ heard: [HeardWord]) throws -> [Match?] {
        let keys = heard.map { SoundKey($0.text) }
        // Songs repeat themselves, so each pair of sounds is compared once.
        var numbers: [SoundKey: Int] = [:]
        func number(_ key: SoundKey) -> Int {
            if let known = numbers[key] { return known }
            numbers[key] = numbers.count
            return numbers.count - 1
        }
        let single = keys.map(number)
        let double = zip(keys, keys.dropFirst()).map { number($0 + $1) }
        var rows: [SoundKey: [Double]] = [:]
        let width = heard.count + 1
        var moves = [UInt8](repeating: 0, count: (words.count + 1) * width)
        var twoBack = [Double](repeating: -.infinity, count: width)
        var previous = [Double](repeating: 0, count: width)
        for j in 1..<width { previous[j] = previous[j - 1] - 0.02; moves[j] = Move.skipHeard.rawValue }
        func scores(_ key: SoundKey) -> [Double] {
            if let known = rows[key] { return known }
            var row = [Double](repeating: -.infinity, count: numbers.count)
            for (other, index) in numbers {
                let value = key.similarity(to: other)
                if value >= threshold { row[index] = value * 2 - 0.8 }
            }
            rows[key] = row
            return row
        }
        for i in 1...words.count {
            try Task.checkCancellation()
            let word = words[i - 1]
            let gap = i < words.count && !words[i].opensLine ? 0.3 : 0.02
            let alone = scores(word.key)
            let pair = i > 1 && !word.opensLine ? scores(words[i - 2].key + word.key) : nil
            var current = [Double](repeating: 0, count: width)
            current[0] = previous[0] - 0.2
            moves[i * width] = Move.skipLyric.rawValue
            for j in 1..<width {
                var best = previous[j] - 0.2
                var move = Move.skipLyric
                func offer(_ value: Double, _ candidate: Move) { if value > best { best = value; move = candidate } }
                offer(current[j - 1] - gap, .skipHeard)
                offer(previous[j - 1] + alone[single[j - 1]], .one)
                if j > 1 { offer(previous[j - 2] + alone[double[j - 2]] - 0.1, .heardIsTwo) }
                if let pair { offer(twoBack[j - 1] + pair[single[j - 1]] * 1.3 - 0.1, .lyricIsTwo) }
                current[j] = best
                moves[i * width + j] = move.rawValue
            }
            twoBack = previous
            previous = current
        }
        var result = [Match?](repeating: nil, count: words.count)
        var (i, j) = (words.count, heard.count)
        while i > 0 || j > 0 {
            switch Move(rawValue: moves[i * width + j]) ?? .none {
            case .none: return result
            case .skipLyric: i -= 1
            case .skipHeard: j -= 1
            case .one:
                let sound = words[i - 1].key.similarity(to: keys[j - 1])
                result[i - 1] = Match(first: heard[j - 1].start, last: heard[j - 1].end, confidence: sound * heard[j - 1].confidence)
                i -= 1; j -= 1
            case .heardIsTwo:
                let sound = words[i - 1].key.similarity(to: keys[j - 2] + keys[j - 1])
                result[i - 1] = Match(first: heard[j - 2].start, last: heard[j - 1].end, confidence: sound * min(heard[j - 2].confidence, heard[j - 1].confidence))
                i -= 1; j -= 2
            case .lyricIsTwo:
                let (left, right, whole) = (words[i - 2].key, words[i - 1].key, heard[j - 1])
                let sound = (left + right).similarity(to: keys[j - 1]) * whole.confidence * 0.8
                let share = Double(left.letters.count) / Double(max(1, left.letters.count + right.letters.count))
                let middle = whole.start + MediaTime(seconds: (whole.end - whole.start).seconds * share)
                result[i - 2] = Match(first: whole.start, last: middle, confidence: sound)
                result[i - 1] = Match(first: middle, last: whole.end, confidence: sound)
                i -= 2; j -= 1
            }
        }
        return result
    }

    /// Gives the words that weren't heard a time between their neighbours, by length.
    private static func fill(_ line: LyricLine, matches: [Match?], keys: [SoundKey], floor: MediaTime, ceiling: MediaTime?) -> TimingSuggestion? {
        let lengths = keys.map { Double(max(1, $0.letters.count)) }
        let known = matches.indices.filter { matches[$0] != nil }
        let matched = known.reduce(0) { $0 + lengths[$1] }
        guard let first = known.first, let last = known.last, matched / lengths.reduce(0, +) >= coverage else { return nil }
        let sung = known.reduce(0.0) { $0 + ((matches[$1].map { $0.last - $0.first }) ?? .zero).seconds }
        let pace = min(0.15, max(0.03, sung / matched))
        var words = matches.map { $0.map { TimingSuggestion.Word(start: $0.first, end: $0.last, confidence: $0.confidence) } }
        func spread(_ range: Range<Int>, from: MediaTime, to: MediaTime) {
            let total = lengths[range].reduce(0, +)
            var time = from.seconds
            for index in range {
                let next = time + max(0, (to - from).seconds) * lengths[index] / total
                words[index] = .init(start: MediaTime(seconds: time), end: MediaTime(seconds: next), confidence: 0.2)
                time = next
            }
        }
        if first > 0, let start = matches[first]?.first {
            let wanted = start - MediaTime(seconds: pace * lengths[..<first].reduce(0, +))
            spread(0..<first, from: min(start, max(floor, wanted)), to: start)
        }
        for (left, right) in zip(known, known.dropFirst()) where right > left + 1 {
            if let from = matches[left]?.last, let to = matches[right]?.first { spread((left + 1)..<right, from: from, to: to) }
        }
        if last < matches.count - 1, let end = matches[last]?.last {
            let wanted = end + MediaTime(seconds: pace * lengths[(last + 1)...].reduce(0, +))
            spread((last + 1)..<matches.count, from: end, to: max(end, min(wanted, ceiling ?? wanted)))
        }
        let filled = words.compactMap { $0 }
        let confidence = zip(filled, lengths).reduce(0) { $0 + $1.0.confidence * $1.1 } / lengths.reduce(0, +)
        return TimingSuggestion(lineID: line.id, text: line.text, words: filled, confidence: confidence)
    }

    /// Lines to start from when there are no lyrics yet, broken where the singer pauses.
    public static func draftLines(from heard: [HeardWord]) -> [LyricLine] {
        var lines: [String] = []
        var text = ""
        var end: MediaTime?
        func close() {
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { lines.append(trimmed) }
            text = ""
        }
        for word in heard {
            if let end, word.start - end > MediaTime(milliseconds: 600) || text.count > 48 { close() }
            text += word.text
            end = word.end
        }
        close()
        return lines.map { LyricLine(text: $0) }
    }
}
