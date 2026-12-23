import AppKit
import LyricCore
import LyricEditor
import Observation

/// Scrolls and zooms the timeline. Zooming keeps the time under the pointer, or the playhead, where it is.
final class TimelineScrollView: NSScrollView {
    private let model: EditorModel
    private let state: TimelineState
    private let canvas: TimelineCanvas
    private let playhead = PlayheadView()
    private var shownZoom = 0.0
    private var shownFits = -1

    init(model: EditorModel, state: TimelineState) {
        self.model = model
        self.state = state
        canvas = TimelineCanvas(model: model)
        super.init(frame: .zero)
        drawsBackground = false
        hasHorizontalScroller = true
        scrollerStyle = .overlay
        horizontalScrollElasticity = .allowed
        verticalScrollElasticity = .none
        documentView = canvas
        canvas.addSubview(playhead)
        watchContent()
        watchTime()
    }
    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func reflectScrolledClipView(_ view: NSClipView) {
        super.reflectScrolledClipView(view)
        canvas.needsDisplay = true
    }

    override func layout() {
        super.layout()
        refresh()
    }

    private func watchContent() {
        withObservationTracking {
            _ = model.revision; _ = model.selection; _ = model.waveform; _ = model.transport.duration; _ = model.transport.loop
            _ = state.pointsPerSecond; _ = state.fitRequests
        } onChange: { [weak self] in
            Task { @MainActor in
                self?.refresh()
                self?.canvas.needsDisplay = true
                self?.canvas.contentChanged()
                self?.watchContent()
            }
        }
    }
    private func watchTime() {
        withObservationTracking { _ = model.transport.time } onChange: { [weak self] in
            Task { @MainActor in
                self?.movePlayhead()
                self?.watchTime()
            }
        }
    }

    private func refresh() {
        guard contentSize.width > 1 else { return }
        if shownFits != state.fitRequests {
            shownFits = state.fitRequests
            state.pointsPerSecond = TimelineGeometry.fitting(model.transport.duration, width: contentSize.width)
        }
        let duration = model.transport.duration
        let geometry = TimelineGeometry(pointsPerSecond: state.pointsPerSecond, duration: duration)
        let anchor = model.transport.time
        let viewX = canvas.geometry.x(anchor) - contentView.bounds.minX
        let keepsPlayhead = (0...contentSize.width).contains(viewX)
        let middle = canvas.geometry.time(atX: contentView.bounds.midX)
        let isZoomed = shownZoom != geometry.pointsPerSecond
        shownZoom = geometry.pointsPerSecond
        resize(to: geometry)
        if isZoomed {
            scroll(to: keepsPlayhead
                ? geometry.scrollOffset(keeping: anchor, atViewX: viewX, viewWidth: contentSize.width)
                : geometry.scrollOffset(keeping: middle, atViewX: contentSize.width / 2, viewWidth: contentSize.width))
        }
        movePlayhead()
    }

    private func resize(to geometry: TimelineGeometry) {
        canvas.geometry = geometry
        let size = CGSize(width: max(contentSize.width, geometry.contentWidth), height: contentSize.height)
        if canvas.frame.size != size { canvas.setFrameSize(size) }
    }
    private func scroll(to x: Double) {
        contentView.scroll(to: CGPoint(x: x, y: 0))
        reflectScrolledClipView(contentView)
    }

    private func movePlayhead() {
        let x = canvas.geometry.x(model.transport.time)
        playhead.frame = CGRect(x: x - PlayheadView.width / 2, y: 0, width: PlayheadView.width, height: canvas.lanes.totalHeight)
        guard model.transport.isPlaying, !canvas.isDragging, UserDefaults.standard.bool(forKey: Preferences.followsPlayhead) else { return }
        let visible = contentView.bounds
        if x > visible.maxX - 24 || x < visible.minX {
            scroll(to: min(max(0, canvas.frame.width - visible.width), max(0, x - 48)))
        }
    }

    private func zoom(by factor: Double, at event: NSEvent) {
        let viewX = convert(event.locationInWindow, from: nil).x
        let time = canvas.geometry.time(atX: contentView.bounds.minX + viewX)
        let zoom = min(TimelineGeometry.zoomRange.upperBound, max(TimelineGeometry.zoomRange.lowerBound, state.pointsPerSecond * factor))
        guard zoom != state.pointsPerSecond else { return }
        let geometry = TimelineGeometry(pointsPerSecond: zoom, duration: model.transport.duration)
        shownZoom = zoom
        resize(to: geometry)
        scroll(to: geometry.scrollOffset(keeping: time, atViewX: viewX, viewWidth: contentSize.width))
        state.pointsPerSecond = zoom
        canvas.needsDisplay = true
        movePlayhead()
    }
    override func magnify(with event: NSEvent) { zoom(by: 1 + event.magnification, at: event) }
    override func scrollWheel(with event: NSEvent) {
        if event.modifierFlags.contains(.command) { zoom(by: exp(event.scrollingDeltaY * 0.01), at: event) } else { super.scrollWheel(with: event) }
    }
}
