import AppKit
import LyricCore
import LyricEditor
import SwiftUI

/// The frame itself. Dragging moves the lyrics, or the picture when one is selected.
struct CanvasView: View {
    let model: EditorModel
    @AppStorage(Preferences.safeAreas) private var showsSafeAreas = false
    @State private var size = CGSize.zero
    @State private var isHovered = false
    @State private var dragStart: CGPoint?
    @State private var guides: Set<Axis> = []

    var body: some View {
        PreviewSurface(model: model)
            .overlay { if showsSafeAreas { SafeAreaGuides(canvas: model.project.canvas) } }
            .overlay { CenterGuides(axes: guides) }
            .overlay { if isHovered, model.sync == nil { LyricFrame(model: model, size: size) } }
            .onGeometryChange(for: CGSize.self, of: \.size) { size = $0 }
            .onHover { isHovered = $0 }
            .pointerStyle(model.sync != nil ? .default : dragStart == nil ? .grabIdle : .grabActive)
            .gesture(DragGesture(minimumDistance: 2).onChanged(drag).onEnded { _ in endDrag() })
            .accessibilityElement()
            .accessibilityLabel("Video preview")
            .accessibilityValue(currentWords)
            .accessibilityHint("Set the exact position of the lyrics in Style, Text.")
    }

    private var currentWords: String {
        let time = model.transport.isPlaying ? nil : model.transport.time
        guard let time, let index = model.project.lyrics.indices.last(where: { i in
            guard let start = model.project.lyrics[i].start, let end = model.project.resolvedEnd(ofLine: i) else { return false }
            return start <= time && time < end
        }) else { return "" }
        return model.project.lyrics[index].text
    }

    private func drag(_ value: DragGesture.Value) {
        guard size.width > 0, size.height > 0, model.sync == nil else { return }
        NSApp.keyWindow?.makeFirstResponder(nil)
        let dx = value.translation.width / size.width, dy = value.translation.height / size.height
        if case .picture(let id) = model.selection, let picture = model[picture: id] {
            let start = dragStart ?? CGPoint(x: picture.focusX, y: picture.focusY)
            dragStart = start
            model.edit("Move Picture", key: "gesture-focus") { p in
                guard let i = p.background.pictures.firstIndex(where: { $0.id == id }) else { return }
                p.background.pictures[i].focusX = min(1, max(-1, start.x - dx * 2))
                p.background.pictures[i].focusY = min(1, max(-1, start.y + dy * 2))
            }
        } else {
            let start = dragStart ?? CGPoint(x: model.style.positionX, y: model.style.positionY)
            dragStart = start
            var x = min(1, max(0, start.x + dx)), y = min(1, max(0, start.y + dy))
            guides = []
            if abs(x - 0.5) * size.width < 6 { x = 0.5; guides.insert(.vertical) }
            if abs(y - 0.5) * size.height < 6 { y = 0.5; guides.insert(.horizontal) }
            model.edit("Move Lyrics", key: "gesture-position") { $0.style.positionX = x; $0.style.positionY = y }
        }
    }

    private func endDrag() { dragStart = nil; guides = []; model.endJoining() }
}
