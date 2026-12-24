import Foundation
import LyricCore

/// The one mapping between time and position in the timeline. Ruler, clips, playhead and hits all use it.
public struct TimelineGeometry: Equatable, Sendable {
    /// Space before zero and after the end, so edges and handles there stay reachable.
    public static let inset = 12.0
    public static let zoomRange = 0.1...1200.0
    public static let edgeReach = 6.0

    public var pointsPerSecond: Double
    public var duration: MediaTime
    public init(pointsPerSecond: Double, duration: MediaTime) {
        self.pointsPerSecond = pointsPerSecond; self.duration = duration
    }

    public var contentWidth: Double { duration.seconds * pointsPerSecond + Self.inset * 2 }
    public func x(_ time: MediaTime) -> Double { Self.inset + time.seconds * pointsPerSecond }
    public func time(atX x: Double) -> MediaTime { MediaTime(seconds: (x - Self.inset) / pointsPerSecond) }
    public func length(_ points: Double) -> MediaTime { MediaTime(seconds: points / pointsPerSecond) }

    /// Zoom that shows the whole video in a width.
    public static func fitting(_ duration: MediaTime, width: Double) -> Double {
        min(zoomRange.upperBound, max(zoomRange.lowerBound, (width - inset * 2) / max(0.1, duration.seconds)))
    }

    /// Scroll position after a zoom that keeps `anchor` where it was on screen.
    public func scrollOffset(keeping anchor: MediaTime, atViewX viewX: Double, viewWidth: Double) -> Double {
        min(max(0, contentWidth - viewWidth), max(0, x(anchor) - viewX))
    }

    /// Seconds between labels and between ticks, so labels never touch.
    public var ruler: (label: Double, tick: Double) {
        let steps: [(Double, Double)] = [(0.1, 0.02), (0.2, 0.05), (0.5, 0.1), (1, 0.2), (2, 0.5), (5, 1), (10, 2), (15, 5), (30, 10), (60, 15), (120, 30), (300, 60), (600, 120), (1200, 300), (3600, 600)]
        return steps.first { $0.0 * pointsPerSecond >= 72 }.map { ($0.0, $0.1) } ?? (7200, 1800)
    }
}

/// What is under the pointer in the timeline.
public enum TimelineHit: Equatable, Sendable {
    case ruler
    case songEdge(Project.Edge)
    case line(UUID)
    case lineEdge(UUID, Project.Edge)
    case word(UUID, Int)
    case wordEdge(UUID, Int)
    case picture(UUID)
    case pictureEdge(UUID)
    case card(UUID)
    case empty
}

public enum TimelineLane: Int, CaseIterable, Sendable { case ruler, song, lyrics, words, pictures, titles }

extension TimelineGeometry {
    public func hit(x: Double, lane: TimelineLane, project: Project, selection: EditorSelection) -> TimelineHit {
        switch lane {
        case .ruler: return .ruler
        case .song:
            guard let song = project.song else { return .empty }
            if abs(x - self.x(song.offset)) <= Self.edgeReach { return .songEdge(.start) }
            if abs(x - self.x(song.offset + song.playedDuration)) <= Self.edgeReach { return .songEdge(.end) }
            return .empty
        case .titles:
            return project.cards.last { x >= self.x($0.start) && x <= self.x($0.end) }.map { .card($0.id) } ?? .empty
        case .lyrics:
            var body: TimelineHit = .empty
            var nearest = Self.edgeReach
            let ends = project.resolvedEnds()
            // Later lines are drawn on top.
            for index in project.lyrics.indices.reversed() {
                let line = project.lyrics[index]
                guard let start = line.start, let end = ends[index] else { continue }
                let (left, right) = (self.x(start), self.x(end))
                // Edges reach further outside than in, so short lines can still be moved.
                let inner = min(Self.edgeReach, (right - left) / 4)
                for (edge, gap) in [(Project.Edge.start, x - left), (.end, right - x)] where gap >= -Self.edgeReach && gap <= inner {
                    // Where two lines meet, the side the pointer is on wins.
                    let distance = abs(gap) + (gap < 0 ? 0.5 : 0)
                    if distance < nearest { nearest = distance; body = .lineEdge(line.id, edge) }
                }
                if case .empty = body, x >= left, x <= right { body = .line(line.id) }
            }
            return body
        case .words:
            for (id, words) in visibleWords(project, selection) {
                for (index, span) in words.enumerated().reversed() {
                    let left = self.x(span.start), right = self.x(span.end)
                    if abs(x - left) <= min(Self.edgeReach, max(2, (right - left) / 3)) { return .wordEdge(id, index) }
                    if x > left, x <= right { return .word(id, index) }
                }
            }
            return .empty
        case .pictures:
            let schedule = project.background.schedule(videoEnd: duration)
            for entry in schedule.dropLast() where abs(x - self.x(entry.end)) <= Self.edgeReach { return .pictureEdge(entry.picture.id) }
            return schedule.first { x >= self.x($0.start) && x < self.x($0.end) }.map { .picture($0.picture.id) } ?? .empty
        }
    }

    /// Words are shown for the selected lines only, so the lane stays readable.
    public func visibleWords(_ project: Project, _ selection: EditorSelection) -> [(UUID, [WordSpan])] {
        project.lyrics.indices.compactMap { index in
            let line = project.lyrics[index]
            guard selection.lines.contains(line.id), let start = line.start, let end = project.resolvedEnd(ofLine: index) else { return nil }
            return (line.id, WordSpan.resolve(line: line, start: start, end: end))
        }
    }
}
