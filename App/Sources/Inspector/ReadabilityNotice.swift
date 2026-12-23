import LyricCore
import LyricEditor
import LyricRender
import SwiftUI

/// Checks the words against what is behind them at the playhead.
struct ReadabilityNotice: View {
    let model: EditorModel
    @State private var contrast: Double?

    var body: some View {
        let warning = Notice(.warning, "May be hard to read here. Try another color, an outline, a box or a darker tint in Scene.")
        // Always as tall as the warning, so the sliders below stay where they are.
        ZStack(alignment: .topLeading) {
            warning.hidden()
            if let contrast, contrast < ReadabilityCheck.minimum {
                warning
            } else if contrast != nil {
                Notice(.success, "Easy to read at this point in the video")
            }
        }
        .task(id: Moment(revision: model.revision, time: model.transport.isPlaying ? nil : model.transport.time)) {
            guard !model.transport.isPlaying else { return }
            // Wait for the slider or playhead to rest.
            do { try await Task.sleep(for: .milliseconds(250)) } catch { return }
            contrast = await Self.check(model.project, at: model.transport.time, renderer: model.renderer)
        }
    }

    private struct Moment: Equatable { var revision: Int; var time: MediaTime? }

    @concurrent private static func check(_ project: Project, at time: MediaTime, renderer: FrameRenderer) async -> Double? {
        ReadabilityCheck.contrast(in: project, at: time, renderer: renderer)
    }
}
