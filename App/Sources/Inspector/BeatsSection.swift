import LyricEditor
import SwiftUI

struct BeatsSection: View {
    let model: EditorModel
    var body: some View {
        InspectorSection("Beats") {
            let count = model.project.markers.count { $0.kind == .beat }
            Text(CountText.beats(count))
                .font(.subheadline).foregroundStyle(.secondary)
            HStack {
                Button("Find Beats", action: model.findBeats).disabled(model.waveform.waveform == nil)
                if count > 0 { Button("Remove", action: model.clearBeats) }
            }
        }
    }
}
