import LyricCore
import LyricEditor
import SwiftUI

struct SongSection: View {
    @Bindable var model: EditorModel

    var body: some View {
        InspectorSection("Song") {
            if let shown = model.song {
                let song = $model[songShown: shown]
                let name = model.project.mediaItem(song.wrappedValue.mediaID)?.name ?? "Song"
                VStack(alignment: .leading, spacing: 2) {
                    Text(name).lineLimit(2).truncationMode(.middle).help(name)
                    if let info = model.songInfo {
                        Text("\(info.format), \((info.sampleRate / 1000).formatted()) kHz, \(info.duration.shown)")
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                InspectorRow("Starts at") { TimeField(title: "Song starts at", time: song.wrappedValue.offset) { model.song?.offset = $0 } }
                Text("Lyrics move with the song when you change where it starts.").font(.subheadline).foregroundStyle(.secondary).padding(.top, -6)
                InspectorRow("Trim start") { TimeField(title: "Trim start", time: song.wrappedValue.trimStart) { model.song?.trimStart = $0 } }
                InspectorRow("Trim end") { TimeField(title: "Trim end", time: song.wrappedValue.trimEnd) { model.song?.trimEnd = $0 } }
                SliderRow(title: "Fade in", value: song.fadeIn.inSeconds, range: 0...10, digits: 1, unit: "s")
                SliderRow(title: "Fade out", value: song.fadeOut.inSeconds, range: 0...10, digits: 1, unit: "s")
                HStack {
                    Button("Replace…") { MediaPanels.addSong(to: model) }
                    Button("Remove", action: model.removeSong)
                }
            } else {
                Text("Add a WAV, MP3, M4A, AIFF or FLAC file, or drop it on the window.").font(.subheadline).foregroundStyle(.secondary)
                Button("Add Song…") { MediaPanels.addSong(to: model) }
                InspectorRow("Video length") { TimeField(title: "Video length", time: model.silentDuration) { model.silentDuration = $0 } }
            }
        }
    }
}
