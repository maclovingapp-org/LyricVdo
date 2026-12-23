import LyricCore
import LyricEditor
import SwiftUI

/// Where one word ends and the next begins, for word and karaoke timing.
struct WordsSection: View {
    let line: LyricLine
    let model: EditorModel

    var body: some View {
        InspectorSection("Words") {
            FlowLayout(spacing: 4) {
                ForEach(Array(line.words.enumerated()), id: \.element.lower) { index, word in
                    let isSelected = model.selection == .word(line: line.id, index: index)
                    Button { model.selection = .word(line: line.id, index: index) } label: {
                        Text(line.text(of: word))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(isSelected ? AnyShapeStyle(.tint.opacity(0.35)) : AnyShapeStyle(Palette.quiet), in: .capsule)
                            .overlay { if isSelected { Capsule().strokeBorder(.tint, lineWidth: 2) } }
                            .contentShape(.capsule)
                    }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
            if case .word(line.id, let index) = model.selection, line.words.indices.contains(index) {
                HStack {
                    SplitWordMenu(line: line, index: index, model: model).fixedSize()
                    Button("Join Next") { change("Join Words") { $0.mergeWordWithNext(index) } }
                        .disabled(index == line.words.count - 1)
                }
            } else {
                Text("Select a word to split it or join it with the next.").font(.subheadline).foregroundStyle(.secondary)
            }
        }
    }

    private func change(_ name: String, _ action: (inout LyricLine) -> Void) {
        model.edit(name) { p in if let i = p.lineIndex(line.id) { action(&p.lyrics[i]) } }
    }
}
