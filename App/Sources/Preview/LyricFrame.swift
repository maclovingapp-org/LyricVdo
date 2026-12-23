import LyricEditor
import SwiftUI

/// An outline round the lyrics under the pointer, to show they can be dragged.
struct LyricFrame: View {
    let model: EditorModel
    let size: CGSize

    var body: some View {
        if !model.transport.isPlaying, let area = model.renderer.lyricBounds(model.project, at: model.transport.time) {
            RoundedRectangle(cornerRadius: 4)
                .strokeBorder(.white.opacity(0.9), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                .shadow(color: .black.opacity(0.6), radius: 1)
                .frame(width: area.width * size.width + 12, height: area.height * size.height + 12)
                .position(x: area.midX * size.width, y: area.midY * size.height)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}
