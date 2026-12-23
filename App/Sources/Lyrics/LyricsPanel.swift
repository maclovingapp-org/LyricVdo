import LyricEditor
import SwiftUI

/// The words, a row for each line. Click to select, double-click to edit.
struct LyricsPanel: View {
    let model: EditorModel
    let screen: EditorScreen

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 4) {
                Text("Lyrics").font(.subheadline).bold().foregroundStyle(.secondary).accessibilityAddTraits(.isHeader)
                Spacer()
                Button("Edit All Lyrics", systemImage: "square.and.pencil") { screen.isEditingAllLyrics = true }
                    .help("Edit or paste all lyrics as text")
                Button("Add Line", systemImage: "plus", action: addLine)
                    .help("Add a line after the selected one")
            }
            .buttonStyle(IconButtonStyle(size: 24))
            .padding(.leading, Metrics.margin + 8)
            .padding(.trailing, Metrics.margin)
            .padding(.bottom, 4)
            if model.project.lyrics.isEmpty {
                EmptyLyrics(screen: screen)
            } else {
                LyricsList(model: model, screen: screen)
            }
        }
        .padding(.top, Metrics.trafficLightsInset)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Lyrics")
    }

    private func addLine() { screen.editingLine = model.addLine(after: model.orderedSelection.last?.id) }
}
