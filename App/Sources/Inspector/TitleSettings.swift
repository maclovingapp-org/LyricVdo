import LyricCore
import LyricEditor
import SwiftUI

struct TitleSettings: View {
    @Bindable var model: EditorModel
    let id: UUID

    var body: some View {
        if let shown = model[card: id] {
            let card = $model[card: id, shown: shown]
            InspectorSection("Selected Title") {
                InspectorRow("Title") { TextField("Title", text: card.heading) }
                InspectorRow("Second line") { TextField("Second line", text: card.detail) }
                InspectorRow("Starts at") { TimeField(title: "Title starts at", time: card.wrappedValue.start) { model[card: id]?.start = $0 } }
                SliderRow(title: "Length", value: card.duration.inSeconds, range: 0.5...30, digits: 1, unit: "s")
                Button("Delete Title", role: .destructive, action: model.deleteSelection)
            }
        }
    }
}
