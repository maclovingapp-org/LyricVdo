import LyricCore
import LyricEditor
import LyricMedia
import SwiftUI

struct ExportInspector: View {
    @Bindable var model: EditorModel
    let screen: EditorScreen

    var body: some View {
        let settings = model.exportSettings
        let canvas = model.project.canvas.scaled(shortSide: settings.shortSide)
        ExportStatus(model: model, screen: screen)
        InspectorSection("Video") {
            InspectorRow("Format") { Picker("Format", selection: $model.exportSettings.codec) { ForEach(ExportSettings.Codec.allCases, id: \.self) { Text($0.title).tag($0) } } }
            if settings.codec == .proRes4444Overlay {
                Text("Only the words, on a transparent background, to place over footage in another editor.").font(.subheadline).foregroundStyle(.secondary)
            }
            InspectorRow("Size") {
                Picker("Size", selection: $model.exportSettings.shortSide) {
                    Text("HD 720").tag(720)
                    Text("Full HD 1080").tag(1080)
                    Text("1440").tag(1440)
                    Text("4K 2160").tag(2160)
                }
            }
            InspectorRow("Frames a second") { Picker("Frames a second", selection: $model.exportSettings.frameRate) { ForEach(FrameRate.allCases, id: \.self) { Text($0.rawValue, format: .number).tag($0) } } }
            if settings.codec == .h264 {
                InspectorRow("Quality") { Picker("Quality", selection: $model.exportSettings.quality) { ForEach(ExportSettings.Quality.allCases, id: \.self) { Text($0.title).tag($0) } } }
            }
            Toggle("Include the song", isOn: $model.exportSettings.includesAudio).disabled(model.project.song == nil)
            let size = settings.estimatedBytes(for: canvas, duration: model.project.duration)
            Text(verbatim: "\(canvas.width) × \(canvas.height), \(model.project.duration.shown), up to about \(size.formatted(.byteCount(style: .file)))")
                .font(.subheadline).foregroundStyle(.secondary).monospacedDigit()
        }
        ExportChecks(model: model)
        InspectorSection("Also") {
            Button("Export 10 Seconds from Playhead…") { ExportActions.exportTest(model, name: screen.name) }
                .disabled(model.export.isRunning)
            Button("Save Frame as Picture…") { ExportActions.saveFrame(model, name: screen.name) }
            Menu("Export Lyrics") {
                ForEach(LyricFormat.allCases, id: \.self) { format in
                    Button("\(format.rawValue.uppercased())…") { MediaPanels.exportLyrics(format, from: model, name: screen.name) }
                }
            }
            .fixedSize()
            .disabled(model.project.lyrics.isEmpty)
        }
    }
}
