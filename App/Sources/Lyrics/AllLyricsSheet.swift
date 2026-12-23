import LyricCore
import LyricEditor
import SwiftUI

/// All the words as plain text. Lines that don't change keep their timing.
struct AllLyricsSheet: View {
    let model: EditorModel
    @State private var draft = ""
    @State private var imported: [LyricLine]?
    @State private var alert: EditorAlert?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Lyrics").font(.title3).bold()
            Text("One line of the video per row. Rows such as [Chorus] are left out. Lines you don’t change keep their timing.").foregroundStyle(.secondary)
            TextEditor(text: $draft)
                .font(.title3)
                .lineSpacing(4)
                .scrollContentBackground(.hidden)
                .padding(8)
                .background(Palette.container, in: .rect(cornerRadius: Metrics.rowRadius))
                .overlay { RoundedRectangle(cornerRadius: Metrics.rowRadius).strokeBorder(Palette.separator) }
                .accessibilityLabel("Lyrics text")
            HStack {
                Button("Import Lyrics…", action: importFile)
                Spacer()
                Button("Cancel", role: .cancel, action: dismiss.callAsFunction).keyboardShortcut(.cancelAction)
                Button("Use Lyrics", action: finish).buttonStyle(.borderedProminent).keyboardShortcut(.return, modifiers: .command)
            }
        }
        .padding(20)
        .frame(minWidth: 520, idealWidth: 560, minHeight: 440, idealHeight: 520)
        .onAppear(perform: load)
        .alert(item: $alert)
        .replaceLyricsDialog($imported, message: "The words and timing you have now are replaced, with any changes in this window.", replace: use)
    }

    private func load() { model.commitDrafts(); draft = model.project.editableLyrics }
    /// What was typed stays until the file has been read and accepted.
    private func importFile() {
        Task {
            guard let url = await MediaPanels.chooseLyrics(for: model) else { return }
            do {
                let lines = try EditorModel.readLyrics(url)
                if model.project.lyrics.isEmpty, draft.allSatisfy(\.isWhitespace) { use(lines) } else { imported = lines }
            } catch { alert = EditorAlert(error) }
        }
    }
    private func use(_ lines: [LyricLine]) {
        model.useLyrics(lines)
        dismiss()
    }
    private func finish() {
        model.edit("Edit Lyrics") { $0.setLyrics(fromEditable: draft) }
        dismiss()
    }
}
