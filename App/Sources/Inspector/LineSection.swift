import LyricCore
import LyricEditor
import SwiftUI

struct LineSection: View {
    let line: LyricLine
    let model: EditorModel
    @State private var draft = ""
    @FocusState private var isFocused: Bool

    var body: some View {
        InspectorSection("Selected Line") {
            TextField("Line", text: $draft, axis: .vertical)
                .lineLimit(2...5)
                .focused($isFocused)
                .onSubmit { model.commitDraft(key) }
                .onChange(of: line.text, initial: true) { draft = line.text }
                .onChange(of: draft, hold)
                .onChange(of: isFocused) { _, focused in if !focused { model.commitDraft(key) } }
                .onDisappear { model.commitDraft(key) }
            LanguagePicker(model: model, lines: [line])
            HStack {
                SplitLineMenu(line: line, model: model).fixedSize()
                    // The menu lists the words as they were before typing.
                    .disabled(isChanged)
                Button("Join Next") { model.edit("Join Lines") { $0.mergeLineWithNext(line.id) } }
                    .disabled(model.project.lyrics.last?.id == line.id)
            }
        }
    }

    private var key: String { "line-\(line.id)" }
    private var isChanged: Bool { !draft.utf8.elementsEqual(line.text.utf8) }
    private func hold() {
        guard isChanged else { model.dropDraft(key); return }
        model.holdDraft(key) { [model, draft, id = line.id] in model.setText(draft, ofLine: id) }
    }
}
