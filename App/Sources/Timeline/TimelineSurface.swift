import LyricEditor
import SwiftUI

struct TimelineSurface: NSViewRepresentable {
    let model: EditorModel
    let state: TimelineState
    func makeNSView(context: Context) -> TimelineScrollView { TimelineScrollView(model: model, state: state) }
    func updateNSView(_ view: TimelineScrollView, context: Context) {}
}
