import AppKit
import LyricCore
import LyricEditor

/// Receives the pointer in the timeline. `TimelinePainter` draws it.
final class TimelineCanvas: NSView {
    let model: EditorModel
    var geometry = TimelineGeometry(pointsPerSecond: 40, duration: MediaTime(seconds: 30))
    var lanes: TimelineLanes { TimelineLanes(project: model.project) }
    var isDragging: Bool { drag != nil }

    private struct Drag { var hit: TimelineHit; var start: MediaTime; var original: Project; var moved = false; var togglesOnRelease = false }
    private var drag: Drag?
    private var elements: [NSAccessibilityElement]?
    private var elementsByLine: [UUID: TimelineLineElement] = [:]

    init(model: EditorModel) {
        self.model = model
        super.init(frame: .zero)
        setAccessibilityRole(.group)
        setAccessibilityLabel("Timeline")
    }
    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { false }

    override func draw(_ dirtyRect: NSRect) {
        TimelinePainter(model: model, geometry: geometry, lanes: lanes, visible: visibleRect).draw()
    }
    /// Labels stay in view as clips scroll, so only what is on screen can be drawn ahead of time.
    override func prepareContent(in rect: NSRect) { super.prepareContent(in: visibleRect) }

    // MARK: Pointer

    private func hit(at point: CGPoint) -> TimelineHit {
        guard let lane = lanes.lane(atY: point.y) else { return .empty }
        return geometry.hit(x: point.x, lane: lane, project: model.project, selection: model.selection)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .activeInKeyWindow, .inVisibleRect, .cursorUpdate], owner: self))
    }
    override func cursorUpdate(with event: NSEvent) { updateCursor(event) }
    override func mouseMoved(with event: NSEvent) { updateCursor(event) }
    private func updateCursor(_ event: NSEvent) {
        // Nothing can be dragged while tapping.
        guard model.sync == nil else { NSCursor.arrow.set(); return }
        switch hit(at: convert(event.locationInWindow, from: nil)) {
        case .lineEdge, .wordEdge, .pictureEdge, .songEdge: NSCursor.resizeLeftRight.set()
        default: NSCursor.arrow.set()
        }
    }

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        let point = convert(event.locationInWindow, from: nil)
        let target = hit(at: point)
        let flags = event.modifierFlags
        guard model.sync == nil else { return }
        // Before the drag remembers the project, or it would put the old words back.
        model.commitDrafts()
        var togglesOnRelease = false
        switch target {
        case .line(let id):
            if flags.contains(.command), model.selection.lines.contains(id) {
                // Command also means "don't snap", so a drag must keep the line selected.
                togglesOnRelease = true
            } else if flags.contains(.command) || flags.contains(.shift) {
                model.select(line: id, toggling: flags.contains(.command), extending: flags.contains(.shift))
            } else if !model.selection.lines.contains(id) { model.selection = .lines([id]) }
        case .lineEdge(let id, _): model.selection = .lines([id])
        case .word(let id, let index), .wordEdge(let id, let index): model.selection = .word(line: id, index: index)
        case .picture(let id), .pictureEdge(let id): model.selection = .picture(id)
        case .card(let id): model.selection = .card(id)
        case .ruler, .empty: model.transport.seek(to: geometry.time(atX: point.x))
        case .songEdge: break
        }
        drag = Drag(hit: target, start: geometry.time(atX: point.x), original: model.project, togglesOnRelease: togglesOnRelease)
    }

    override func mouseDragged(with event: NSEvent) {
        guard var drag else { return }
        autoscroll(with: event)
        let time = geometry.time(atX: convert(event.locationInWindow, from: nil).x)
        if case .ruler = drag.hit { model.transport.seek(to: time); return }
        if case .empty = drag.hit { model.transport.seek(to: time); return }
        // A click that wobbles isn't a drag.
        if !drag.moved, abs((time - drag.start).seconds) * geometry.pointsPerSecond < 3 { return }
        drag.moved = true
        self.drag = drag
        move(drag, to: time, snaps: UserDefaults.standard.bool(forKey: Preferences.snapping) && !event.modifierFlags.contains(.command))
    }

    override func mouseUp(with event: NSEvent) {
        if let drag, !drag.moved, drag.togglesOnRelease, case .line(let id) = drag.hit {
            model.select(line: id, toggling: true, extending: false)
        } else if let drag, !drag.moved, case .line(let id) = drag.hit, !event.modifierFlags.contains(.command), !event.modifierFlags.contains(.shift) {
            model.select(line: id, toggling: false, extending: false)
        }
        drag = nil
        model.endJoining()
    }

    /// Every step starts from the project as it was, so a drag out and back leaves nothing behind.
    private func move(_ drag: Drag, to time: MediaTime, snaps: Bool) {
        let original = drag.original
        func snapped(_ time: MediaTime, excluding ids: Set<UUID> = []) -> MediaTime {
            guard snaps else { return time }
            return Snapping.snap(time, to: Snapping.candidates(in: original, excluding: ids, playhead: model.transport.time), tolerance: geometry.length(8))
        }
        switch drag.hit {
        case .line(let id):
            guard let start = original.lineIndex(id).flatMap({ original.lyrics[$0].start }) else { return }
            let ids = model.selection.lines
            let target = snapped(start + (time - drag.start), excluding: ids)
            model.edit(ids.count == 1 ? "Move Line" : "Move Lines", key: "gesture-drag") { $0 = original; $0.moveLines(ids, by: target - start) }
        case .lineEdge(let id, let edge):
            model.edit(edge == .start ? "Change Start" : "Change End", key: "gesture-drag") { $0 = original; $0.moveEdge(edge, ofLine: id, to: snapped(time, excluding: [id])) }
        case .wordEdge(let id, let word):
            model.edit("Change Word Timing", key: "gesture-drag") { $0 = original; $0.moveWordStart(line: id, word: word, to: snapped(time, excluding: [id])) }
        case .pictureEdge(let id):
            guard let entry = original.background.schedule(videoEnd: original.duration).first(where: { $0.picture.id == id }) else { return }
            model.edit("Change Picture Length", key: "gesture-drag") { p in
                p = original
                guard let i = p.background.pictures.firstIndex(where: { $0.id == id }) else { return }
                p.background.pictures[i].duration = max(LyricCore.Picture.minimumDuration, snapped(time) - entry.start)
            }
        case .songEdge(let edge):
            guard let song = original.song else { return }
            let source = song.sourceTime(atVideoTime: max(time, song.offset - song.trimStart))
            model.edit("Trim Song", key: "gesture-drag") { p in
                p = original
                if edge == .start { p.placeSong(trimStart: source) } else { p.placeSong(trimEnd: source) }
            }
        case .card(let id):
            model.edit("Move Title", key: "gesture-drag") { p in
                p = original
                guard let i = p.cards.firstIndex(where: { $0.id == id }) else { return }
                p.cards[i].start = max(.zero, snapped(p.cards[i].start + (time - drag.start)))
            }
        case .word, .picture, .ruler, .empty: break
        }
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        guard case .line(let id) = hit(at: convert(event.locationInWindow, from: nil)) else { return nil }
        // A selected word also counts as its line, but the menu is about whole lines.
        if case .lines(let ids) = model.selection, ids.contains(id) {} else { model.selection = .lines([id]) }
        let menu = NSMenu()
        for (title, action) in [("Loop Selected Lines", #selector(loop)), ("Clear Timing", #selector(clearTiming)), ("Delete", #selector(deleteLines))] {
            menu.addItem(withTitle: title, action: action, keyEquivalent: "").target = self
        }
        return menu
    }
    @objc private func loop() { model.transport.loop = nil; model.toggleLoop() }
    @objc private func clearTiming() { model.clearTiming() }
    @objc private func deleteLines() { model.deleteSelection() }

    // MARK: Accessibility

    func contentChanged() { elements = nil }

    override func accessibilityChildren() -> [Any]? {
        if let elements { return elements }
        let lanes = lanes
        let ends = model.project.resolvedEnds()
        let made: [NSAccessibilityElement] = model.project.lyrics.indices.compactMap { index in
            let line = model.project.lyrics[index]
            guard let start = line.start, let end = ends[index] else { return nil }
            // Kept between edits, so VoiceOver stays where it is.
            let element = elementsByLine[line.id] ?? TimelineLineElement()
            elementsByLine[line.id] = element
            element.select = { [weak model] in model?.select(line: line.id, toggling: false, extending: false) }
            element.nudge = { [weak model] later in
                guard let model else { return }
                model.selection = .lines([line.id])
                model.nudge(by: later ? model.settings.nudge : .zero - model.settings.nudge)
            }
            element.setAccessibilityParent(self)
            element.setAccessibilityRole(.slider)
            element.setAccessibilityLabel(line.text)
            element.setAccessibilityValue("\(start.shown) to \(end.shown)")
            element.setAccessibilitySelected(model.selection.lines.contains(line.id))
            element.setAccessibilityFrameInParentSpace(CGRect(x: geometry.x(start), y: lanes.top(of: .lyrics), width: geometry.x(end) - geometry.x(start), height: TimelineLanes.height(.lyrics)))
            return element
        }
        elements = made
        return made
    }
}
