import Foundation

/// When a word is sung. `isEstimated` marks times spread out for animation because nobody set them.
public struct WordSpan: Equatable, Sendable {
    public var start: MediaTime
    public var end: MediaTime
    public var isEstimated: Bool

    /// Times for every word. Set times are used as they are; gaps are shared out by word length.
    public static func resolve(line: LyricLine, start: MediaTime, end: MediaTime) -> [WordSpan] {
        let words = line.words
        guard !words.isEmpty else { return [] }
        let weights = words.map { Double(line.text(of: $0).count) + 1 }
        var starts = words.map { $0.start?.seconds }
        if starts[0] == nil { starts[0] = start.seconds }
        var index = 0
        while index < words.count {
            guard starts[index] == nil else { index += 1; continue }
            let from = index - 1
            var to = index
            while to < words.count, starts[to] == nil { to += 1 }
            let low = starts[from]!
            let high = max(low, to < words.count ? starts[to]! : end.seconds)
            let total = weights[from..<to].reduce(0, +)
            var used = 0.0
            for i in index..<to { used += weights[i - 1]; starts[i] = low + (high - low) * used / total }
            index = to
        }
        return words.indices.map { i in
            let from = MediaTime(seconds: starts[i]!)
            let next = i + 1 < words.count ? MediaTime(seconds: starts[i + 1]!) : end
            let until = words[i].end.map { $0.clamped(from, max(from, next)) } ?? max(from, next)
            return WordSpan(start: words[i].start ?? from, end: until, isEstimated: words[i].start == nil)
        }
    }
}

/// What is on screen at one moment. A pure function of project and time, shared by preview and export.
public struct Stage: Equatable, Sendable {
    public struct Line: Equatable, Sendable {
        public var index: Int
        public var opacity = 1.0
        public var scale = 1.0
        /// Upward shift, in font sizes.
        public var lift = 0.0
        /// Blur, in font sizes.
        public var blur = 0.0
        /// How much of the whole line has the active colour.
        public var lineActive = 0.0
        /// How much of each word has the active colour. Empty when the line changes as a whole.
        public var wordActive: [Double] = []
        /// Opacity and scale of each word, for word-by-word layouts. Empty otherwise.
        public var wordOpacity: [Double] = []
        public var wordScale: [Double] = []
        /// Position in the scrolling list relative to the focus; nil outside it.
        public var scrollOffset: Double?
        /// Counts up when lines overlap in time, so they stack instead of colliding.
        public var slot = 0
    }
    public struct PictureLayer: Equatable, Sendable {
        public var picture: Picture
        public var opacity: Double
        /// 0 to 1 through the picture's time on screen, for motion.
        public var progress: Double
    }
    public struct CardLayer: Equatable, Sendable { public var card: TextCard; public var opacity: Double }

    public var lines: [Line] = []
    public var pictures: [PictureLayer] = []
    /// Black drawn over the pictures, for a fade through black.
    public var blackout = 0.0
    public var cards: [CardLayer] = []
}

public enum Easing {
    public static func smooth(_ x: Double) -> Double { let t = min(1, max(0, x)); return t * t * (3 - 2 * t) }
    public static func pop(_ x: Double) -> Double {
        let t = min(1, max(0, x)) - 1
        return 1 + 2.2 * t * t * t + 1.2 * t * t
    }
}

extension Stage {
    public init(project: Project, at time: MediaTime) {
        let now = time.seconds
        let style = project.style
        let ends = project.resolvedEnds()
        let timed: [Timed] = project.lyrics.indices.compactMap { index in
            guard let start = project.lyrics[index].start, let end = ends[index] else { return nil }
            return Timed(index: index, start: start.seconds, end: end.seconds)
        }.sorted { ($0.start, $0.index) < ($1.start, $1.index) }

        lines = style.layout == .scrolling
            ? Self.scrolling(timed, project, now)
            : Self.oneAtATime(timed, project, now)
        placePictures(project, now)
        cards = project.cards.compactMap { card in
            let fade = min(0.5, card.duration.seconds / 2)
            let opacity = min(Easing.smooth((now - card.start.seconds) / fade), Easing.smooth((card.end.seconds - now) / fade))
            return opacity > 0 && now >= card.start.seconds && now < card.end.seconds ? CardLayer(card: card, opacity: opacity) : nil
        }
    }

    private struct Timed { var index: Int; var start, end: Double }

    private static func highlight(_ line: inout Line, _ timed: Timed, _ project: Project, _ now: Double) {
        let lyric = project.lyrics[timed.index]
        if project.style.highlight == .line { line.lineActive = 1; return }
        let spans = WordSpan.resolve(line: lyric, start: MediaTime(seconds: timed.start), end: MediaTime(seconds: timed.end))
        line.wordActive = spans.map { span in
            let (start, end) = (span.start.seconds, span.end.seconds)
            if project.style.highlight == .word {
                return now >= start && now < max(end, start + 0.04) ? 1 : 0
            }
            return now <= start ? 0 : now >= end ? 1 : (now - start) / (end - start)
        }
    }

    private static func oneAtATime(_ timed: [Timed], _ project: Project, _ now: Double) -> [Line] {
        let style = project.style
        let full = style.entrance == .none ? 0 : max(0, style.entranceDuration.seconds)
        var result: [Line] = []
        var shown: [Timed] = []
        for item in timed {
            let duration = min(full, (item.end - item.start) * 0.8)
            let half = duration / 2
            guard now >= item.start - half, now < item.end + half else { continue }
            let appear = duration == 0 ? 1 : Easing.smooth((now - item.start + half) / duration)
            let leave = duration == 0 ? 1 : Easing.smooth((item.end + half - now) / duration)
            var line = Line(index: item.index, opacity: min(appear, leave))
            switch style.entrance {
            case .none, .fade: break
            case .rise: line.lift = (leave < 1 && leave < appear ? 1 - leave : appear - 1) * 0.45
            case .zoom: line.scale = 0.88 + 0.12 * (leave < appear ? 1 : appear)
            case .blur: line.blur = (1 - line.opacity) * 0.25
            }
            highlight(&line, item, project, now)
            if style.layout == .wordBuild || style.layout == .wordSolo {
                // Words make their own entrance, so the line itself only leaves.
                line.opacity = now < item.start ? 0 : leave
                line.lift = 0; line.scale = 1; line.blur = 0
                let spans = WordSpan.resolve(line: project.lyrics[item.index], start: MediaTime(seconds: item.start), end: MediaTime(seconds: item.end))
                for (i, span) in spans.enumerated() {
                    let start = span.start.seconds
                    let length = min(0.2, max(0.04, (span.end - span.start).seconds * 0.6))
                    let x = style.entrance == .none ? (now >= start ? 1 : 0) : (now - start) / length
                    var opacity = now < start ? 0 : Easing.smooth(x * 1.6)
                    if style.layout == .wordSolo {
                        let next = i + 1 < spans.count ? spans[i + 1].start.seconds : .infinity
                        if now >= next { opacity = 0 }
                    }
                    line.wordOpacity.append(opacity)
                    line.wordScale.append(style.entrance == .zoom ? 0.6 + 0.4 * Easing.pop(x) : 1)
                }
            }
            // A line that begins well before an earlier one ends is sung together with it.
            line.slot = shown.filter { $0.end - item.start > max(0.25, full) }.count
            shown.append(item)
            if line.opacity > 0 { result.append(line) }
        }
        return result
    }

    private static func scrolling(_ timed: [Timed], _ project: Project, _ now: Double) -> [Line] {
        guard let first = timed.first, let last = timed.last else { return [] }
        let style = project.style
        let move = max(0.05, min(1.5, style.entranceDuration.seconds))
        // Lines come in a little before the first and leave after the last.
        let visibility = min(Easing.smooth((now - (first.start - 3)) / 0.8 + (first.start < 3 ? 1 : 0)), Easing.smooth((last.end + 1.5 - now) / 0.8))
        guard visibility > 0 else { return [] }
        var focus = 0.0
        for (position, item) in timed.enumerated().dropFirst() {
            let previous = timed[position - 1].start
            let duration = min(move, max(0.02, item.start - previous))
            let step = Easing.smooth((now - item.start + duration / 2) / duration)
            if step <= 0 { break }
            focus = Double(position - 1) + step
        }
        let reach = Double(max(1, style.visibleLines)) / 2
        return timed.enumerated().compactMap { position, item in
            let offset = Double(position) - focus
            let edge = Easing.smooth((reach + 0.5 - abs(offset)) / 1)
            guard edge > 0 else { return nil }
            let nearness = Easing.smooth(1 - abs(offset))
            let isSung = now >= item.start && now < item.end
            var line = Line(index: item.index)
            line.opacity = visibility * edge * (style.inactiveOpacity + (1 - style.inactiveOpacity) * nearness)
            line.scale = 0.92 + 0.08 * nearness
            line.scrollOffset = offset
            if style.highlight == .line { line.lineActive = nearness }
            else if isSung || nearness > 0 { highlight(&line, item, project, now) }
            return line
        }
    }

    private mutating func placePictures(_ project: Project, _ now: Double) {
        let schedule = project.background.schedule(videoEnd: project.duration)
        for (index, entry) in schedule.enumerated() {
            let (start, end) = (entry.start.seconds, entry.end.seconds)
            let picture = entry.picture
            let next = index + 1 < schedule.count ? schedule[index + 1].picture : nil
            // The outgoing picture stays underneath while the next one dissolves in over it.
            let overlap = next?.transition == .dissolve ? next!.transitionDuration.seconds : 0
            guard now >= start, now < end + overlap || index == schedule.count - 1 else { continue }
            var opacity = picture.opacity
            let length = picture.transitionDuration.seconds
            if index > 0, length > 0 {
                let x = (now - start) / length
                switch picture.transition {
                case .cut: break
                case .dissolve: opacity *= Easing.smooth(x)
                case .fadeThroughBlack: blackout = max(blackout, 1 - Easing.smooth(x * 2))
                }
            }
            if let next, next.transition == .fadeThroughBlack, next.transitionDuration.seconds > 0 {
                blackout = max(blackout, 1 - Easing.smooth((end - now) / (next.transitionDuration.seconds / 2)))
            }
            let progress = min(1, max(0, (now - start) / max(0.001, end + overlap - start)))
            pictures.append(PictureLayer(picture: picture, opacity: opacity, progress: progress))
        }
    }
}
