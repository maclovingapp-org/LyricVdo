import AppKit
import LyricCore
import LyricEditor
import Observation
import QuartzCore

/// Shows the current frame and drives the clock while playing. Idle when nothing changes.
final class PreviewNSView: NSView {
    private let model: EditorModel
    private let worker: PreviewWorker
    private var link: CADisplayLink?
    private var isDirty = true
    private var isDrawing = false

    init(model: EditorModel) {
        self.model = model
        worker = PreviewWorker(renderer: model.renderer)
        super.init(frame: .zero)
        wantsLayer = true
        layer?.contentsGravity = .resize
        layer?.backgroundColor = .black
        setAccessibilityElement(false)
        watch()
    }
    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidMoveToWindow() {
        link?.invalidate()
        link = nil
        guard window != nil else { return }
        let link = displayLink(target: self, selector: #selector(refresh))
        link.add(to: .main, forMode: .common)
        self.link = link
        markDirty()
    }
    override func setFrameSize(_ newSize: NSSize) { super.setFrameSize(newSize); markDirty() }
    override func viewDidChangeBackingProperties() { super.viewDidChangeBackingProperties(); markDirty() }

    func stop() { link?.invalidate(); link = nil }

    private func watch() {
        withObservationTracking {
            _ = model.transport.time
            _ = model.transport.isPlaying
            _ = model.revision
        } onChange: { [weak self] in
            Task { @MainActor in
                self?.markDirty()
                self?.watch()
            }
        }
    }

    private func markDirty() {
        isDirty = true
        link?.isPaused = false
        // A window that is off every screen gets no refreshes.
        if window?.screen == nil { draw() }
    }

    @objc private func refresh() {
        model.transport.tick()
        if isDirty { draw() } else if !model.transport.isPlaying { link?.isPaused = true }
    }

    private func draw() {
        guard !isDrawing, let window, bounds.width > 1, bounds.height > 1 else { return }
        isDirty = false
        isDrawing = true
        let canvas = model.project.canvas
        // Never more pixels than the video has.
        let scale = min(1, bounds.width * window.backingScaleFactor / Double(canvas.width))
        let width = max(2, Int(Double(canvas.width) * scale)), height = max(2, Int(Double(canvas.height) * scale))
        let project = model.project, time = model.transport.time
        Task {
            let frame = await worker.frame(project, at: time, width: width, height: height)
            isDrawing = false
            show(frame, project: project, time: time, width: width, height: height)
            if isDirty { markDirty() }
        }
    }

    private func show(_ frame: PreviewWorker.Frame?, project: Project, time: MediaTime, width: Int, height: Int) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer?.contents = frame?.surface
        #if DEBUG
        // Offscreen pictures of the window can't read a surface.
        if DebugRuns.isActive { layer?.contents = model.renderer.cgImage(project, at: time, width: width, height: height) }
        #endif
        CATransaction.commit()
    }
}
