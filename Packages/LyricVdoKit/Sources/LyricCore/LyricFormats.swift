import Foundation

public enum LyricFormat: String, CaseIterable, Sendable {
    case srt, lrc, vtt, txt

    public init?(fileExtension: String) {
        switch fileExtension.lowercased() {
        case "srt": self = .srt
        case "lrc": self = .lrc
        case "vtt", "webvtt": self = .vtt
        case "txt", "text": self = .txt
        default: return nil
        }
    }
}

public enum LyricFormatError: LocalizedError, Equatable {
    case unreadableText, noLyrics
    public var errorDescription: String? {
        switch self {
        case .unreadableText: "The file’s text encoding isn’t supported."
        case .noLyrics: "No lyrics were found in the file."
        }
    }
    public var recoverySuggestion: String? {
        switch self {
        case .unreadableText: "Save the file as UTF-8 text and import it again."
        case .noLyrics: "Check that it is an SRT, LRC, VTT or plain text file with at least one line."
        }
    }
}

public enum LyricImporter {
    /// UTF-8, or UTF-16 with a byte order mark. Other encodings are refused instead of guessed, so text is never garbled.
    public static func decode(_ data: Data) throws -> String {
        if data.starts(with: [0xFF, 0xFE]) || data.starts(with: [0xFE, 0xFF]) {
            if let text = String(data: data, encoding: .utf16) { return text }
        } else if let text = String(data: data.starts(with: [0xEF, 0xBB, 0xBF]) ? data.dropFirst(3) : data, encoding: .utf8) {
            return text
        }
        throw LyricFormatError.unreadableText
    }

    public static func lines(from data: Data, format: LyricFormat) throws -> [LyricLine] {
        let text = try decode(data)
        let lines = switch format {
        case .srt, .vtt: cues(in: text)
        case .lrc: lrc(text)
        case .txt: Project.lines(fromPlainText: text)
        }
        guard !lines.isEmpty else { throw LyricFormatError.noLyrics }
        return lines
    }

    private static func rows(_ text: String) -> [String] {
        // Characters, not scalars: "\r\n" is one Character, so it is one break.
        text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).map(String.init)
    }

    /// SRT and VTT share the same shape: a timing row, then text until a blank row.
    private static func cues(in text: String) -> [LyricLine] {
        let rows = rows(text)
        var result: [LyricLine] = []
        var index = 0
        while index < rows.count {
            guard let (start, end) = timingRow(rows[index]) else { index += 1; continue }
            index += 1
            var body: [String] = []
            while index < rows.count, !rows[index].allSatisfy(\.isWhitespace), timingRow(rows[index]) == nil {
                body.append(rows[index]); index += 1
            }
            let (plain, stamps) = extractStamps(body.joined(separator: "\n"), opening: "<", closing: ">", dropTags: true)
            guard !plain.allSatisfy(\.isWhitespace), end > start else { continue }
            var line = LyricLine(text: plain, start: start, end: end)
            apply(stamps, to: &line)
            result.append(line)
        }
        return result
    }

    private static func timingRow(_ row: String) -> (MediaTime, MediaTime)? {
        guard let arrow = row.range(of: "-->") else { return nil }
        let right = row[arrow.upperBound...].split(separator: " ").first.map(String.init) ?? ""
        guard let start = clock(row[..<arrow.lowerBound].trimmingCharacters(in: .whitespaces)), let end = clock(right) else { return nil }
        return (start, end)
    }

    /// Whole-number parsing, so `00:01:02,345` is exactly 62345 ms.
    static func clock(_ text: String) -> MediaTime? {
        let halves = text.replacingOccurrences(of: ",", with: ".").split(separator: ".", omittingEmptySubsequences: false)
        guard (1...2).contains(halves.count) else { return nil }
        var total: Int64 = 0
        let parts = halves[0].split(separator: ":", omittingEmptySubsequences: false)
        guard (2...3).contains(parts.count) else { return nil }
        for part in parts {
            guard !part.isEmpty, part.count <= 6, part.allSatisfy({ $0.isASCII && $0.isNumber }), let value = Int64(part) else { return nil }
            total = total * 60 + value
        }
        var micros: Int64 = 0
        if halves.count == 2 {
            let digits = halves[1].prefix(6)
            guard !digits.isEmpty, digits.allSatisfy({ $0.isASCII && $0.isNumber }), let value = Int64(digits) else { return nil }
            micros = value
            for _ in digits.count..<6 { micros *= 10 }
        }
        return MediaTime(microseconds: total * 1_000_000 + micros)
    }

    /// Removes `<…>` marks from text. Time marks are returned with their UTF-16 place in what is left.
    private static func extractStamps(_ text: String, opening: Character, closing: Character, dropTags: Bool) -> (String, [(Int, MediaTime)]) {
        var plain = ""
        var stamps: [(Int, MediaTime)] = []
        var rest = text[...]
        while let open = rest.firstIndex(of: opening) {
            plain += rest[..<open]
            guard let close = rest[open...].firstIndex(of: closing) else { rest = rest[open...]; break }
            let inside = String(rest[rest.index(after: open)..<close])
            if let time = clock(inside) {
                stamps.append((plain.utf16.count, time))
            } else if !(dropTags && isFormattingTag(inside)) {
                plain += rest[open...close]
            }
            rest = rest[rest.index(after: close)...]
        }
        return (plain + rest, stamps)
    }

    private static func isFormattingTag(_ tag: String) -> Bool {
        let name = tag.drop { $0 == "/" }.prefix { $0.isASCII && $0.isLetter }.lowercased()
        return ["i", "b", "u", "s", "c", "v", "font", "lang", "ruby", "rt"].contains(name)
    }

    private static func apply(_ stamps: [(Int, MediaTime)], to line: inout LyricLine) {
        guard !stamps.isEmpty else { return }
        for (offset, time) in stamps {
            if let index = line.words.firstIndex(where: { $0.lower >= offset }) {
                // The mark may sit before the space that leads to its word.
                line.setWordTiming(index, start: time, end: nil)
            } else { line.end = line.end ?? time }
        }
    }

    private static func lrc(_ text: String) -> [LyricLine] {
        var offset = MediaTime.zero
        var entries: [(time: MediaTime?, text: String, order: Int)] = []
        for row in rows(text) {
            var rest = row[...]
            var times: [MediaTime] = []
            var isHeader = false
            while true {
                let trimmed = rest.drop(while: \.isWhitespace)
                guard trimmed.first == "[", let close = trimmed.firstIndex(of: "]") else { break }
                let tag = String(trimmed[trimmed.index(after: trimmed.startIndex)..<close])
                if let time = clock(tag) { times.append(time) }
                else if times.isEmpty, let colon = tag.firstIndex(of: ":"), tag[..<colon].allSatisfy({ $0.isASCII && $0.isLetter }) {
                    isHeader = true
                    if tag[..<colon].lowercased() == "offset", let value = Int64(tag[tag.index(after: colon)...].trimmingCharacters(in: .whitespaces)) {
                        offset = MediaTime(milliseconds: value)
                    }
                } else { break }
                rest = trimmed[trimmed.index(after: close)...]
            }
            if isHeader && times.isEmpty { continue }
            if times.isEmpty {
                if !rest.allSatisfy(\.isWhitespace), !SectionHeading.matches(rest) { entries.append((nil, String(rest), entries.count)) }
            } else {
                for time in times { entries.append((time, String(rest), entries.count)) }
            }
        }
        // A repeated chorus lists several times on one row, so timed rows need sorting.
        let timed = entries.filter { $0.time != nil }.sorted { ($0.time!, $0.order) < ($1.time!, $1.order) }
        // The first later time after each entry, found from the back so many rows at one time stay quick.
        var nextTimes = [MediaTime?](repeating: nil, count: timed.count)
        for index in timed.indices.dropLast().reversed() {
            nextTimes[index] = timed[index + 1].time! > timed[index].time! ? timed[index + 1].time : nextTimes[index + 1]
        }
        var result: [LyricLine] = []
        for (index, entry) in timed.enumerated() {
            let (plain, stamps) = extractStamps(entry.text, opening: "<", closing: ">", dropTags: false)
            guard !plain.allSatisfy(\.isWhitespace), !SectionHeading.matches(plain) else { continue }
            // A positive LRC offset means the words should show earlier.
            let next = nextTimes[index]
            var line = LyricLine(text: plain, start: entry.time, end: next)
            if next == nil, let last = stamps.last, last.0 >= (line.words.last?.upper ?? 0) { line.end = last.1 }
            apply(stamps, to: &line)
            line.shift(by: .zero - offset)
            result.append(line)
        }
        return result + entries.filter { $0.time == nil }.map { LyricLine(text: $0.text) }
    }
}

public enum LyricExporter {
    public static func text(for project: Project, format: LyricFormat) -> String {
        let ends = project.resolvedEnds()
        let timed = project.lyrics.indices.compactMap { index -> (LyricLine, MediaTime, MediaTime)? in
            guard let start = project.lyrics[index].start, let end = ends[index] else { return nil }
            return (project.lyrics[index], start, end)
        }.sorted { $0.1 < $1.1 }
        switch format {
        case .txt:
            return project.lyrics.map(\.text).joined(separator: "\n") + "\n"
        case .srt:
            return timed.enumerated().map { index, item in
                "\(index + 1)\n\(stamp(item.1, ",")) --> \(stamp(item.2, ","))\n\(item.0.text)\n"
            }.joined(separator: "\n")
        case .vtt:
            return "WEBVTT\n\n" + timed.map { line, start, end in
                "\(stamp(start, ".")) --> \(stamp(end, "."))\n\(withStamps(line) { "<\(stamp($0, "."))>" })\n"
            }.joined(separator: "\n")
        case .lrc:
            var rows: [String] = []
            for (index, (line, start, end)) in timed.enumerated() {
                // LRC can't hold a line break inside a line.
                let body = withStamps(line) { "<\(lrcStamp($0))>" }.split(whereSeparator: \.isNewline).joined(separator: " ")
                rows.append("[\(lrcStamp(start))]\(body)")
                let next = index + 1 < timed.count ? timed[index + 1].1 : nil
                if next == nil || next!.microseconds - end.microseconds >= 10_000 { rows.append("[\(lrcStamp(end))]") }
            }
            return rows.joined(separator: "\n") + "\n"
        }
    }

    private static func withStamps(_ line: LyricLine, _ mark: (MediaTime) -> String) -> String {
        guard line.hasWordTiming else { return line.text }
        let string = line.text as NSString
        var result = ""
        var cursor = 0
        for word in line.words {
            result += string.substring(with: NSRange(cursor..<word.lower))
            if let start = word.start { result += mark(start) }
            result += string.substring(with: NSRange(word.range))
            cursor = word.upper
        }
        return result + string.substring(from: cursor)
    }
    private static func stamp(_ time: MediaTime, _ point: String) -> String {
        let ms = max(0, (time.microseconds + 500) / 1_000)
        return String(format: "%02lld:%02lld:%02lld%@%03lld", ms / 3_600_000, ms / 60_000 % 60, ms / 1_000 % 60, point, ms % 1_000)
    }
    private static func lrcStamp(_ time: MediaTime) -> String {
        let cs = max(0, (time.microseconds + 5_000) / 10_000)
        return String(format: "%02lld:%02lld.%02lld", cs / 6_000, cs / 100 % 60, cs % 100)
    }
}
