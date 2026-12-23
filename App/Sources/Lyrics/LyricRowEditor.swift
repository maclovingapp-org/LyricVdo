import LyricCore
import LyricEditor
import SwiftUI

/// Edits a line in place. Return keeps the text, Escape leaves it as it was.
struct LyricRowEditor: View {
    let line: LyricLine
    let model: EditorModel
    let screen: EditorScreen
    @State private var draft = ""
    @FocusState private var isFocused: Bool

    var body: some View {
        TextField("Line", text: $draft, axis: .vertical)
            .textFieldStyle(.plain)
            .focused($isFocused)
            .onSubmit { screen.editingLine = nil }
            .onExitCommand { model.dropDraft(key); screen.editingLine = nil }
            .onAppear { draft = line.text; isFocused = true }
            .onChange(of: isFocused) { _, focused in if !focused, screen.editingLine == line.id { screen.editingLine = nil } }
            .onChange(of: draft, hold)
            .onDisappear { model.commitDraft(key) }
    }

    private var key: String { "row-\(line.id)" }
    private func hold() {
        guard !draft.utf8.elementsEqual(line.text.utf8) else { model.dropDraft(key); return }
        model.holdDraft(key) { [model, draft, id = line.id] in model.setText(draft, ofLine: id) }
    }
}
