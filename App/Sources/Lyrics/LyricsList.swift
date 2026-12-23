import LyricEditor
import SwiftUI

struct LyricsList: View {
    let model: EditorModel
    let screen: EditorScreen

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 2) {
                    ForEach(model.project.lyrics) { line in
                        LyricRow(line: line, isSelected: model.selection.lines.contains(line.id), model: model, screen: screen)
                    }
                }
                .padding(.horizontal, Metrics.margin)
                .padding(.bottom, Metrics.margin)
            }
            .onChange(of: model.selection) { _, selection in
                if selection.lines.count == 1, let id = selection.lines.first { proxy.scrollTo(id) }
            }
        }
    }
}
