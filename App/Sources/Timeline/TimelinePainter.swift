import AppKit
import LyricCore
import LyricEditor

/// Draws the part of the timeline that is on screen.
@MainActor
struct TimelinePainter {
    let model: EditorModel
    let geometry: TimelineGeometry
    let lanes: TimelineLanes
    let visible: CGRect

    private var project: Project { model.project }
    private static let textFont = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize)
    private static let numberFont = NSFont.monospacedDigitSystemFont(ofSize: NSFont.smallSystemFontSize, weight: .regular)

    func draw() {
        drawLaneBackgrounds()
        drawLoop()
        drawRuler()
        drawSong()
        drawBeats()
        drawLines()
        drawWords()
        drawPictures()
        if lanes.lanes.contains(.titles) { drawTitles() }
        drawSections()
    }

    private func rect(_ start: MediaTime, _ end: MediaTime, _ lane: TimelineLane) -> CGRect {
        CGRect(x: geometry.x(start), y: lanes.top(of: lane), width: max(2, geometry.x(end) - geometry.x(start)), height: TimelineLanes.height(lane))
    }

    private func drawLaneBackgrounds() {
        NSColor.quaternaryLabelColor.withAlphaComponent(0.05).setFill()
        for lane in lanes.lanes where lane != .ruler {
            NSBezierPath(roundedRect: rect(.zero, geometry.duration, lane), xRadius: 6, yRadius: 6).fill()
        }
    }

    private func drawLoop() {
        guard let loop = model.transport.loop else { return }
        NSColor.controlAccentColor.withAlphaComponent(0.18).setFill()
        CGRect(x: geometry.x(loop.lowerBound), y: 0, width: geometry.x(loop.upperBound) - geometry.x(loop.lowerBound), height: lanes.totalHeight).fill(using: .sourceOver)
    }

    private func drawRuler() {
        let (label, tick) = geometry.ruler
        let attributes: [NSAttributedString.Key: Any] = [.font: Self.numberFont, .foregroundColor: NSColor.secondaryLabelColor]
        let perLabel = Int((label / tick).rounded())
        let first = max(0, Int(geometry.time(atX: visible.minX - 80).seconds / tick))
        let last = min(Int(geometry.duration.seconds / tick), Int(geometry.time(atX: visible.maxX).seconds / tick) + 1)
        guard first <= last else { return }
        let flags = sectionFlags
        for index in first...last {
            let seconds = Double(index) * tick
            let x = geometry.x(MediaTime(seconds: seconds))
            let isLabelled = index % perLabel == 0
            (isLabelled ? NSColor.secondaryLabelColor : .tertiaryLabelColor).setFill()
            CGRect(x: x, y: isLabelled ? 14 : 18, width: 1, height: isLabelled ? 10 : 6).fill(using: .sourceOver)
            if isLabelled {
                let whole = Duration.seconds(seconds).formatted(.time(pattern: .minuteSecond(padMinuteToLength: 1, fractionalSecondsLength: label < 1 ? 1 : 0)))
                // A label at the very end would be cut off, and a section flag covers what is under it.
                let room = x...(x + 4 + (whole as NSString).size(withAttributes: attributes).width)
                if room.upperBound <= geometry.contentWidth, !flags.contains(where: { $0.area.minX <= room.upperBound && $0.area.maxX >= room.lowerBound }) {
                    (whole as NSString).draw(at: CGPoint(x: x + 4, y: 3), withAttributes: attributes)
                }
            }
        }
    }

    private func drawSong() {
        guard let song = project.song else { return }
        let area = rect(song.offset, song.offset + song.playedDuration, .song)
        let shape = NSBezierPath(roundedRect: area, xRadius: 6, yRadius: 6)
        NSColor.controlAccentColor.withAlphaComponent(0.10).setFill()
        shape.fill()
        guard let wave = model.waveform.waveform else { return }
        let left = max(area.minX, visible.minX.rounded(.down)), right = min(area.maxX, visible.maxX.rounded(.up))
        guard right - left >= 1 else { return }
        let count = Int(right - left)
        let from = song.sourceTime(atVideoTime: geometry.time(atX: left)).seconds
        let to = song.sourceTime(atVideoTime: geometry.time(atX: left + Double(count))).seconds
        let bars = NSBezierPath()
        for (index, peak) in wave.peaks(from: from, to: to, count: count).enumerated() {
            let height = max(1, Double(peak) * (area.height - 6))
            bars.appendRect(CGRect(x: left + Double(index), y: area.midY - height / 2, width: 1, height: height))
        }
        NSGraphicsContext.saveGraphicsState()
        shape.addClip()
        NSColor.controlAccentColor.withAlphaComponent(0.75).setFill()
        bars.fill()
        NSGraphicsContext.restoreGraphicsState()
    }

    private func drawBeats() {
        NSColor.secondaryLabelColor.withAlphaComponent(0.35).setFill()
        let bottom = lanes.top(of: .lyrics) + TimelineLanes.height(.lyrics)
        var lastX = -Double.infinity
        for beat in project.markers where beat.kind == .beat {
            let x = geometry.x(beat.time)
            guard x >= visible.minX - 1, x <= visible.maxX, x - lastX >= 4 else { continue }
            lastX = x
            CGRect(x: x, y: lanes.top(of: .song), width: 1, height: bottom - lanes.top(of: .song)).fill(using: .sourceOver)
        }
    }

    /// Section names, each cut short where the next one starts.
    private var sectionFlags: [(area: CGRect, text: NSAttributedString)] {
        let sections = project.markers.filter { $0.kind == .section }.sorted { $0.time < $1.time }
        let style = NSMutableParagraphStyle()
        style.lineBreakMode = .byTruncatingTail
        return sections.enumerated().map { index, section in
            let text = NSAttributedString(string: section.label, attributes: [.font: Self.textFont, .foregroundColor: NSColor.white, .paragraphStyle: style])
            let x = geometry.x(section.time)
            let room = index + 1 < sections.count ? geometry.x(sections[index + 1].time) - x - 2 : .infinity
            return (CGRect(x: x, y: 0, width: max(2, min(text.size().width.rounded(.up) + 10, room)), height: 15), text)
        }
    }

    private func drawSections() {
        for (area, text) in sectionFlags {
            NSColor.systemPurple.setFill()
            CGRect(x: area.minX, y: 0, width: 1.5, height: lanes.totalHeight).fill()
            NSBezierPath(roundedRect: area, xRadius: min(4, area.width / 2), yRadius: 4).fill()
            if area.width > 18 { text.draw(with: CGRect(x: area.minX + 5, y: 0.5, width: area.width - 8, height: 14), options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine]) }
        }
    }

    private func clip(_ area: CGRect, text: String, color: NSColor, isSelected: Bool, dashed: Bool = false, textColor: NSColor = .labelColor, isFileName: Bool = false) {
        guard area.maxX >= visible.minX, area.minX <= visible.maxX else { return }
        let box = area.insetBy(dx: 0.5, dy: 1)
        let radius = min(6, box.width / 2)
        let shape = NSBezierPath(roundedRect: box, xRadius: radius, yRadius: radius)
        color.withAlphaComponent(isSelected ? 0.5 : 0.24).setFill()
        shape.fill()
        (isSelected ? NSColor.controlAccentColor : color.withAlphaComponent(0.7)).setStroke()
        shape.lineWidth = isSelected ? 2 : 1
        if dashed { shape.setLineDash([3, 2], count: 2, phase: 0) }
        shape.stroke()
        guard box.width > 16, !text.isEmpty else { return }
        // Text stays in view while any of its clip does.
        let left = max(box.minX, visible.minX) + 6
        let room = CGRect(x: left, y: box.midY - 8, width: box.maxX - left - 4, height: 18)
        guard room.width > 8 else { return }
        let style = NSMutableParagraphStyle()
        style.lineBreakMode = isFileName ? .byTruncatingMiddle : .byTruncatingTail
        (text as NSString).draw(with: room, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine], attributes: [.font: Self.textFont, .foregroundColor: textColor, .paragraphStyle: style])
    }

    private func drawLines() {
        let ends = project.resolvedEnds()
        for index in project.lyrics.indices {
            let line = project.lyrics[index]
            guard let start = line.start, let end = ends[index] else { continue }
            clip(rect(start, end, .lyrics), text: line.text, color: line.needsReview ? .systemOrange : .controlAccentColor,
                 isSelected: model.selection.lines.contains(line.id), dashed: line.needsReview)
        }
    }

    private func drawWords() {
        let shown = geometry.visibleWords(project, model.selection)
        if shown.isEmpty {
            let hint = "Select a timed line to adjust its words"
            (hint as NSString).draw(at: CGPoint(x: max(visible.minX, geometry.x(.zero)) + 8, y: lanes.top(of: .words) + 6), withAttributes: [.font: Self.textFont, .foregroundColor: NSColor.tertiaryLabelColor])
        }
        for (id, spans) in shown {
            guard let line = project.lineIndex(id).map({ project.lyrics[$0] }) else { continue }
            for (index, span) in spans.enumerated() {
                // A dashed edge marks a word whose time is only worked out from the line.
                clip(rect(span.start, span.end, .words), text: line.text(of: line.words[index]), color: .systemTeal,
                     isSelected: model.selection == .word(line: id, index: index), dashed: span.isEstimated)
            }
        }
    }

    private func drawPictures() {
        for entry in project.background.schedule(videoEnd: geometry.duration) {
            let name = project.mediaItem(entry.picture.mediaID)?.name ?? ""
            let isMissing = model.mediaURLs[entry.picture.mediaID] == nil
            clip(rect(entry.start, entry.end, .pictures), text: isMissing ? "Missing: \(name)" : name, color: isMissing ? .systemOrange : .systemGreen,
                 isSelected: model.selection == .picture(entry.picture.id), isFileName: true)
        }
    }

    private func drawTitles() {
        for card in project.cards { clip(rect(card.start, card.end, .titles), text: card.heading, color: .systemPurple, isSelected: model.selection == .card(card.id)) }
    }
}
