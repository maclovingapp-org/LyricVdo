import LyricEditor
import LyricMedia
import SwiftUI

/// Finds the typed lyrics in the song with the speech models in macOS. Nothing changes until the times are used.
struct AutoSyncSection: View {
    let model: EditorModel

    var body: some View {
        let job = model.autoSync
        InspectorSection("Auto Sync") {
            switch job.state {
            case .idle: AutoSyncSetup(model: model)
            case .failed(let title, let advice):
                Notice(.warning, "\(title) \(advice)")
                AutoSyncSetup(model: model)
            case .downloading(let value):
                ProgressView(value: value) { Text("Getting the speech model from Apple") }
                Button("Cancel", role: .cancel, action: job.discard)
            case .listening(let value):
                ProgressView(value: value) { Text("Listening to the song") }
                Button("Cancel", role: .cancel, action: job.discard)
            case .suggested(let suggestions, let count): AutoSyncResult(model: model, suggestions: suggestions, lineCount: count)
            case .drafted(let lines, _):
                Text("\(CountText.heard(lines.count)) Read closely, as some words may be wrong.").font(.subheadline).foregroundStyle(.secondary)
                Button("Add as Lyrics") { model.useSuggestions(replacing: true) }.disabled(!model.project.lyrics.isEmpty)
                Button("Discard", action: job.discard)
            }
            AutoSyncReview(model: model)
        }
        .task { if !job.hasLoadedLanguages { await job.loadLanguages() } }
    }
}
