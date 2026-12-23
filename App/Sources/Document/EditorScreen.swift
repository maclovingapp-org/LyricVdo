import Foundation
import LyricCore
import LyricEditor
import Observation

/// How one project's window is arranged. None of this is saved with the project.
@MainActor @Observable
final class EditorScreen {
    enum SaveStatus { case unsaved, edited, saving, saved, failed }

    var model: EditorModel
    var name = ""
    var saveStatus = SaveStatus.unsaved
    var step = WorkStep.add
    var styleTab = StyleTab.look
    var tapUnit = TapSync.Unit.line
    var isEditingAllLyrics = false
    var editingLine: UUID?
    let timeline = TimelineState()

    init(model: EditorModel) { self.model = model }
}
