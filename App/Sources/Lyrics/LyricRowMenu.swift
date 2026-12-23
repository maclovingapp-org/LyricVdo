import LyricCore
import LyricEditor
import SwiftUI

struct LyricRowMenu: View {
    let line: LyricLine
    let model: EditorModel
    let screen: EditorScreen

    var body: some View {
        Button("Edit Line") { screen.editingLine = line.id }
        SplitLineMenu(line: line, model: model)
        Button("Join with Next Line") { model.edit("Join Lines") { $0.mergeLineWithNext(line.id) } }
            .disabled(model.project.lyrics.last?.id == line.id)
        Divider()
        if lines.contains(where: \.needsReview) { Button("Accept Timing") { model.acceptTiming(ofLines: targets) } }
        Button("Clear Timing") { model.edit("Clear Timing") { $0.clearTiming(ofLines: targets) } }
            .disabled(!lines.contains(where: \.isTimed))
        Button("Delete", role: .destructive) { model.deleteLines(targets) }
    }

    private var lines: [LyricLine] { model.project.lyrics.filter { targets.contains($0.id) } }
    /// A menu on a selected row acts on the whole selection.
    private var targets: Set<UUID> { model.selection.lines.contains(line.id) ? model.selection.lines : [line.id] }
}
