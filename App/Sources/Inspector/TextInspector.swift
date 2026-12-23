import LyricCore
import LyricEditor
import SwiftUI

struct TextInspector: View {
    @Bindable var model: EditorModel

    var body: some View {
        InspectorSection("Font") {
            FontPicker(title: "Main font", family: $model.style.fontFamily)
            ForEach(ScriptGroup.allCases, id: \.self) { script in
                FontPicker(title: script.title, family: $model.style[font: script])
            }
            SliderRow(title: "Weight", value: $model.style.weightValue, range: 100...900)
            SliderRow(title: "Size", value: $model.style.fontSize, range: 20...300)
            SliderRow(title: "Letter spacing", value: $model.style.tracking, range: -10...40, digits: 1)
            SliderRow(title: "Line spacing", value: $model.style.lineSpacing.percent, range: 80...220, unit: "%")
            MissingCharactersNotice(model: model)
        }
        InspectorSection("Position") {
            Picker("Alignment", selection: $model.style.alignment) {
                Label("Left", systemImage: "text.alignleft").help("Align left").tag(LyricStyle.Alignment.leading)
                Label("Center", systemImage: "text.aligncenter").help("Align center").tag(LyricStyle.Alignment.center)
                Label("Right", systemImage: "text.alignright").help("Align right").tag(LyricStyle.Alignment.trailing)
            }
            .pickerStyle(.segmented)
            .labelStyle(.iconOnly)
            .labelsHidden()
            .help("Alignment of the words")
            SliderRow(title: "Across", value: $model.style.positionX.percent, range: 0...100, unit: "%")
            SliderRow(title: "Down", value: $model.style.positionY.percent, range: 0...100, unit: "%")
            SliderRow(title: "Widest line", value: $model.style.maxWidth.percent, range: 20...100, unit: "%")
            Button("Center in Frame") { model.edit("Center Lyrics") { $0.style.positionX = 0.5; $0.style.positionY = 0.5 } }
        }
    }
}
