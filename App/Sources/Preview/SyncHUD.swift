import LyricCore
import LyricEditor
import SwiftUI

/// What to tap for next, over the canvas while syncing.
struct SyncHUD: View {
    let model: EditorModel
    let sync: SyncSession

    var body: some View {
        VStack(spacing: 10) {
            if sync.tap.isFinished(in: model.project) {
                Text("Every line is timed").font(.title3).bold()
            } else {
                Text(sync.tap.unit == .word ? "Tap when this word starts" : "Tap when this line starts").font(.subheadline).foregroundStyle(.secondary)
                Text(next).font(.title3).bold().lineLimit(2).multilineTextAlignment(.center)
            }
            HStack(spacing: 8) {
                Button("Tap", systemImage: "hand.tap", action: model.tap)
                    .help("Space")
                Button("Rest", systemImage: "pause", action: model.rest)
                    .help("End this line before the next one starts (Down Arrow)")
                Button("Back", systemImage: "arrow.uturn.backward", action: model.stepBack)
                    .disabled(!sync.canStepBack)
                    .help("Take back the last tap (Delete)")
                Button("Done", action: model.endSync)
                    .help("Escape")
            }
            Text("Space to tap, Down Arrow to rest, Delete to go back, Escape when done").font(.subheadline).foregroundStyle(.secondary)
        }
        .padding(16)
        .frame(maxWidth: 420)
        .glassEffect(.regular, in: .rect(cornerRadius: Metrics.inspectorRadius))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Tap to sync")
    }

    private var next: String {
        guard model.project.lyrics.indices.contains(sync.tap.line) else { return "" }
        let line = model.project.lyrics[sync.tap.line]
        guard sync.tap.unit == .word, line.words.indices.contains(sync.tap.word) else { return line.text }
        return line.text(of: line.words[sync.tap.word])
    }
}
