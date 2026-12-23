import LyricCore
import LyricEditor
import SwiftUI

struct SyncInspector: View {
    @Bindable var model: EditorModel
    @Bindable var screen: EditorScreen

    var body: some View {
        let lyrics = model.project.lyrics
        InspectorSection("Tap to Sync") {
            Text(lyrics.isEmpty ? "Add lyrics first, then tap along with the song." : "Play the song and press Space as each line or word starts. Begins at the selected line.")
                .font(.subheadline).foregroundStyle(.secondary)
            Picker("Tap for each", selection: $screen.tapUnit) {
                Text("Line").tag(TapSync.Unit.line)
                Text("Word").tag(TapSync.Unit.word)
            }
            .pickerStyle(.segmented)
            if model.sync == nil {
                Button("Start Tapping", systemImage: "hand.tap") { model.beginSync(unit: screen.tapUnit) }
                    .buttonStyle(.borderedProminent)
                    .disabled(lyrics.isEmpty)
            } else {
                Button("Stop Tapping", action: model.endSync)
            }
            if !lyrics.isEmpty {
                let timed = lyrics.count(where: \.isTimed)
                Notice(timed == lyrics.count ? .success : .info, CountText.timed(timed, of: lyrics.count))
            }
        }
        AutoSyncSection(model: model)
        if let line = model.orderedSelection.first, let index = model.project.lineIndex(line.id), model.orderedSelection.count == 1 {
            InspectorSection("Selected Line") {
                Text(line.text).lineLimit(2)
                InspectorRow("Start") { TimeField(title: "Line start", time: line.start) { model.setEdge(.start, ofLine: line.id, to: $0) } }
                InspectorRow("End") { TimeField(title: "Line end", time: model.project.resolvedEnd(ofLine: index)) { model.setEdge(.end, ofLine: line.id, to: $0) } }
                    .disabled(!line.isTimed)
                if line.hasWordTiming {
                    Button("Clear Word Timing") { model.edit("Clear Word Timing") { $0.lyrics[index].clearWordTiming() } }
                }
            }
            .id(line.id)
        }
        BeatsSection(model: model)
        SectionsSection(model: model)
    }
}
