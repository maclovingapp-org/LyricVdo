import LyricCore
import LyricEditor
import SwiftUI

struct NudgeButtons: View {
    let model: EditorModel
    var body: some View {
        Button("Nudge Earlier", systemImage: "chevron.left") { model.nudge(by: .zero - model.settings.nudge) }
            .help("A little earlier (Option-Left Arrow; add Shift for a bigger step)")
        Button("Nudge Later", systemImage: "chevron.right") { model.nudge(by: model.settings.nudge) }
            .help("A little later (Option-Right Arrow; add Shift for a bigger step)")
    }
}
