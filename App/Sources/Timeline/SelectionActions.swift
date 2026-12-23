import LyricEditor
import SwiftUI

struct SelectionActions: View {
    let model: EditorModel

    var body: some View {
        switch model.selection {
        case .none:
            Text("Select something to edit it").font(.subheadline).foregroundStyle(.secondary)
        case .lines(let ids):
            let lines = model.orderedSelection
            Button("Set Start to Playhead", systemImage: "arrow.right.to.line") { model.setEdge(.start, to: model.transport.time) }
                .disabled(!model.canSetStart)
                .help("Start the line at the playhead ( [ )")
            Button("Set End to Playhead", systemImage: "arrow.left.to.line") { model.setEdge(.end, to: model.transport.time) }
                .disabled(!model.canSetEnd)
                .help("End the line at the playhead ( ] )")
            NudgeButtons(model: model).disabled(!model.canNudge)
            Button("Clear Timing", systemImage: "clock.badge.xmark", action: model.clearTiming)
                .disabled(!model.canClearTiming)
                .help("Clear the timing of the selected lines")
            if lines.contains(where: \.needsReview) {
                Button("Accept Timing", systemImage: "checkmark.circle") { model.acceptTiming(ofLines: ids) }
                    .help("Accept the suggested timing")
            }
            Text(ids.count == 1 ? "1 line" : "\(ids.count) lines").font(.subheadline).foregroundStyle(.secondary).padding(.leading, 4)
        case .word:
            NudgeButtons(model: model).disabled(!model.canNudge)
            Text("Word start").font(.subheadline).foregroundStyle(.secondary).padding(.leading, 4)
        case .picture(let id):
            let pictures = model.project.background.pictures
            Button("Move Earlier", systemImage: "arrow.left") { model.movePicture(id, by: -1) }
                .disabled(pictures.first?.id == id)
                .help("Show this picture earlier")
            Button("Move Later", systemImage: "arrow.right") { model.movePicture(id, by: 1) }
                .disabled(pictures.last?.id == id)
                .help("Show this picture later")
            Button("Delete Picture", systemImage: "trash", action: model.deleteSelection).help("Delete picture")
        case .card:
            Button("Delete Title", systemImage: "trash", action: model.deleteSelection).help("Delete title")
        }
    }
}
