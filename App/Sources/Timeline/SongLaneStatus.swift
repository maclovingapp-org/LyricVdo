import LyricEditor
import SwiftUI

/// What to show in the song lane when there is no waveform.
struct SongLaneStatus: View {
    let model: EditorModel

    var body: some View {
        HStack(spacing: 8) {
            switch model.waveform {
            case .none where model.project.song == nil:
                Button("Add Song…") { MediaPanels.addSong(to: model) }
            case .none: Notice(.warning, "The song file is missing. Find it in the Import step.")
            case .loading(let value):
                ProgressView(value: value).frame(width: 120)
                Text("Reading the song…").font(.subheadline).foregroundStyle(.secondary)
            case .failed(let reason): Notice(.warning, reason)
            case .ready: EmptyView()
            }
        }
        .padding(.leading, TimelineGeometry.inset + 8)
        .frame(height: TimelineLanes.height(.song))
    }
}
