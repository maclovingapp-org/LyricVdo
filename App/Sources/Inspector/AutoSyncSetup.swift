import LyricEditor
import LyricMedia
import SwiftUI

struct AutoSyncSetup: View {
    let model: EditorModel

    var body: some View {
        @Bindable var job = model.autoSync
        let hasLyrics = !model.project.lyrics.isEmpty
        let language = job.language(for: model.project.lyrics)
        if job.hasLoadedLanguages, job.languages.isEmpty {
            Text("This Mac can’t listen for words. Tap along instead.").font(.subheadline).foregroundStyle(.secondary)
        } else {
            Text(hasLyrics ? "Listens to the song on this Mac and suggests a time for each word. Your lyrics stay as you typed them."
                           : "Listens to the song on this Mac and writes a first draft of the lyrics.")
                .font(.subheadline).foregroundStyle(.secondary)
            InspectorRow("Song is in") {
                Picker("Song is in", selection: $job.chosen) {
                    Text(job.chosen == nil ? language.map { $0.name() } ?? "Choose" : "Automatic").tag(SpeechLanguage.ID?.none)
                    Divider()
                    ForEach(job.languages) { Text($0.name()).tag(SpeechLanguage.ID?.some($0.id)) }
                }
            }
            if let language, !language.isInstalled {
                Text("macOS downloads a speech model from Apple the first time.").font(.subheadline).foregroundStyle(.secondary)
            }
            if !hasLyrics, language?.writesLatinLetters == true {
                Text("Drafts in this language come in Latin letters. For its own script, paste the lyrics first.").font(.subheadline).foregroundStyle(.secondary)
            }
            Button(hasLyrics ? "Suggest Timing" : "Draft Lyrics from Song", action: model.beginAutoSync)
                .disabled(language == nil || !model.canAutoSync)
            if model.project.song == nil { Text("Add a song first.").font(.subheadline).foregroundStyle(.secondary) }
        }
    }
}
