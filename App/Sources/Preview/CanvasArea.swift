import LyricEditor
import SwiftUI

/// The video on its neutral surround, with the transport below it.
struct CanvasArea: View {
    let model: EditorModel
    let screen: EditorScreen

    var body: some View {
        VStack(spacing: 8) {
            ZStack(alignment: .bottom) {
                RoundedRectangle(cornerRadius: Metrics.rowRadius).fill(Palette.surround)
                CanvasView(model: model)
                    .aspectRatio(model.project.canvas.aspect, contentMode: .fit)
                    .padding(16)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                if let sync = model.sync { SyncHUD(model: model, sync: sync).padding(28) }
            }
            TransportBar(model: model)
        }
    }
}
