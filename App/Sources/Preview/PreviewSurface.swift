import LyricEditor
import SwiftUI

struct PreviewSurface: NSViewRepresentable {
    let model: EditorModel
    func makeNSView(context: Context) -> PreviewNSView { PreviewNSView(model: model) }
    func updateNSView(_ view: PreviewNSView, context: Context) {}
    static func dismantleNSView(_ view: PreviewNSView, coordinator: ()) { view.stop() }
}
