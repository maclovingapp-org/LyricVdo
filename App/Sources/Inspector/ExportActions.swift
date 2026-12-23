import AppKit
import ImageIO
import LyricCore
import LyricEditor
import LyricMedia
import LyricRender
import UniformTypeIdentifiers

/// Asks where to save, then starts the work.
@MainActor
enum ExportActions {
    static func export(_ model: EditorModel, name: String) { start(model, name: name, range: nil) }

    static func exportTest(_ model: EditorModel, name: String) {
        let end = model.project.duration
        let start = min(model.transport.time, max(.zero, end - MediaTime(seconds: 10)))
        self.start(model, name: "\(name) test", range: start..<min(end, start + MediaTime(seconds: 10)))
    }

    private static func start(_ model: EditorModel, name: String, range: Range<MediaTime>?) {
        guard !model.export.isRunning else { return }
        model.transport.pause()
        Task {
            guard let url = await MediaPanels.save(name: name, type: model.project.export.isProRes ? .quickTimeMovie : .mpeg4Movie, for: model) else { return }
            model.commitDrafts()
            model.export.start(ExportRequest(project: model.project, mediaURLs: model.mediaURLs, destination: url, range: range))
        }
    }

    static func saveFrame(_ model: EditorModel, name: String) {
        let project = model.project, time = model.transport.time, renderer = model.renderer
        Task {
            guard let url = await MediaPanels.save(name: "\(name) frame", type: .png, for: model) else { return }
            do { try await writeFrame(of: project, at: time, renderer: renderer, to: url) } catch { model.alert = EditorAlert(error) }
        }
    }

    @concurrent private static func writeFrame(of project: Project, at time: MediaTime, renderer: FrameRenderer, to url: URL) async throws {
        let canvas = project.canvas.scaled(shortSide: project.export.shortSide)
        let data = NSMutableData()
        guard let image = renderer.cgImage(project, at: time, width: canvas.width, height: canvas.height),
              let target = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else { throw CocoaError(.fileWriteUnknown) }
        CGImageDestinationAddImage(target, image, nil)
        guard CGImageDestinationFinalize(target) else { throw CocoaError(.fileWriteUnknown) }
        try (data as Data).write(to: url, options: .atomic)
    }
}
