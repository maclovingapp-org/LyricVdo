import LyricCore
import LyricEditor
import SwiftUI

struct TitlesSection: View {
    let model: EditorModel

    var body: some View {
        InspectorSection("Titles") {
            ForEach(model.project.cards) { card in
                Button { model.selection = .card(card.id) } label: {
                    HStack {
                        Label(card.heading.isEmpty ? "Title" : card.heading, systemImage: "textformat")
                        Spacer()
                        Text(card.start.shown).monospacedDigit().foregroundStyle(.secondary)
                    }
                    .lineLimit(1)
                    .padding(6)
                    .background(model.selection == .card(card.id) ? Palette.quiet : .clear, in: .rect(cornerRadius: Metrics.rowRadius))
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(model.selection == .card(card.id) ? .isSelected : [])
            }
            Button("Add Title at Playhead", action: model.addCard)
        }
    }
}
