import LyricCore
import LyricEditor
import SwiftUI

struct LookInspector: View {
    @Bindable var model: EditorModel

    var body: some View {
        InspectorSection("Presets") {
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                ForEach(StylePreset.all) { PresetButton(preset: $0, model: model) }
            }
        }
        InspectorSection("Layout") {
            InspectorRow("Show") { Picker("Show", selection: $model.style.layout) { ForEach(LyricStyle.Layout.allCases, id: \.self) { Text($0.title).tag($0) } } }
            if model.style.layout == .scrolling {
                InspectorRow("Lines in view") {
                    Stepper(value: $model.style.visibleLines, in: 1...9) { Text("Lines in view") }
                        .labelsHidden()
                    Text(model.style.visibleLines, format: .number).monospacedDigit()
                }
            }
            InspectorRow("Highlight") { Picker("Highlight", selection: $model.style.highlight) { ForEach(LyricStyle.Highlight.allCases, id: \.self) { Text($0.title).tag($0) } } }
        }
        InspectorSection("Movement") {
            InspectorRow("Comes in with") { Picker("Comes in with", selection: $model.style.entrance) { ForEach(LyricStyle.Entrance.allCases, id: \.self) { Text($0.title).tag($0) } } }
            if model.style.entrance != .none {
                SliderRow(title: "Length", value: $model.style.entranceDuration.inSeconds, range: 0.05...2, digits: 2, unit: "s")
            }
        }
    }
}
