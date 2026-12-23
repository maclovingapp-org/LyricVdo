import LyricCore
import LyricEditor
import SwiftUI

/// What was found, and the choice to use it.
struct AutoSyncResult: View {
    let model: EditorModel
    let suggestions: [TimingSuggestion]
    let lineCount: Int

    var body: some View {
        let toCheck = suggestions.count(where: \.needsReview)
        let ids = Set(suggestions.map(\.lineID))
        let hasTimed = model.project.lyrics.contains { $0.isTimed && ids.contains($0.id) }
        let hasUntimed = model.project.lyrics.contains { !$0.isTimed && ids.contains($0.id) }
        Notice(suggestions.count == lineCount ? .success : .info, CountText.found(suggestions.count, of: lineCount))
        if toCheck > 0 { Notice(.warning, toCheck == 1 ? "1 line is uncertain and will be marked to check." : "\(toCheck) lines are uncertain and will be marked to check.") }
        if hasUntimed { Button(hasTimed ? "Use for Lines Without Timing" : "Use Timing") { model.useSuggestions(replacing: false) } }
        if hasTimed { Button("Replace Timing of All Found Lines") { model.useSuggestions(replacing: true) } }
        Button("Discard", action: model.autoSync.discard)
        Text("You can undo this in one step.").font(.subheadline).foregroundStyle(.secondary)
    }
}
