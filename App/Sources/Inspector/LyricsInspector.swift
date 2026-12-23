import LyricCore
import LyricEditor
import SwiftUI

struct LyricsInspector: View {
    let model: EditorModel
    let screen: EditorScreen

    var body: some View {
        let lines = model.orderedSelection
        if let line = lines.first, lines.count == 1 {
            LineSection(line: line, model: model).id(line.id)
            WordsSection(line: line, model: model)
        } else if lines.count > 1 {
            InspectorSection("\(lines.count) Lines") {
                LanguagePicker(model: model, lines: lines)
                Button("Delete Lines", role: .destructive, action: model.deleteSelection)
            }
        } else {
            InspectorSection("Words of the Song") {
                Text("Select a line to change its words, language or where it breaks.").font(.subheadline).foregroundStyle(.secondary)
            }
        }
        InspectorSection("All Lyrics") {
            Button("Edit All Lyrics…") { screen.isEditingAllLyrics = true }
            Button("Import Lyrics…") { MediaPanels.importLyrics(to: model) }.help("Import an SRT, LRC, VTT or text file")
        }
        MissingCharactersNotice(model: model)
    }
}
