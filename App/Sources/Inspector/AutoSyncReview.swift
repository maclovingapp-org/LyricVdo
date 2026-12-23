import LyricEditor
import SwiftUI

/// Steps through the lines a person should listen to.
struct AutoSyncReview: View {
    let model: EditorModel

    var body: some View {
        let waiting = model.project.lyrics.count(where: \.needsReview)
        if waiting > 0 {
            Notice(.warning, waiting == 1 ? "1 line to check" : "\(waiting) lines to check")
            FlowLayout(spacing: 8) {
                Button("Next Line to Check", action: model.selectNextToReview)
                Button("Accept Timing") { model.acceptTiming(ofLines: model.selection.lines) }
                    .disabled(!model.orderedSelection.contains(where: \.needsReview))
                    .help("Keep the timing of the selected lines")
            }
        }
    }
}
