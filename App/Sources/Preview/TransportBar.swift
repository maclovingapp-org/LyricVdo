import LyricEditor
import SwiftUI

/// Playback controls, centred under the canvas.
struct TransportBar: View {
    let model: EditorModel

    var body: some View {
        HStack(spacing: 8) {
            TimeReadout(transport: model.transport)
                .frame(maxWidth: .infinity, alignment: .leading)
            PlayControls(model: model)
            CanvasOptions(model: model)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .buttonStyle(IconButtonStyle())
        .frame(height: 36)
    }
}
