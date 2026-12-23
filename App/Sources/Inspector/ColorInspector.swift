import LyricCore
import LyricEditor
import SwiftUI

struct ColorInspector: View {
    @Bindable var model: EditorModel

    var body: some View {
        InspectorSection("Words") {
            ColorRow(title: "Being sung", color: $model.style.activeColor)
            ColorRow(title: "Not yet sung", color: $model.style.upcomingColor)
            if model.style.layout == .scrolling {
                SliderRow(title: "Other lines", value: $model.style.inactiveOpacity.percent, range: 0...100, unit: "%")
            }
            ReadabilityNotice(model: model)
        }
        PaletteSection(model: model)
        InspectorSection("Outline") {
            SliderRow(title: "Width", value: $model.style.outlineWidth, range: 0...20, digits: 1)
            if model.style.outlineWidth > 0 { ColorRow(title: "Color", color: $model.style.outlineColor) }
        }
        InspectorSection("Shadow") {
            SliderRow(title: "Strength", value: $model.style.shadowOpacity.percent, range: 0...100, unit: "%")
            if model.style.shadowOpacity > 0 {
                ColorRow(title: "Color", color: $model.style.shadowColor)
                SliderRow(title: "Softness", value: $model.style.shadowRadius, range: 0...60)
                SliderRow(title: "Distance", value: $model.style.shadowOffset, range: 0...40)
            }
        }
        InspectorSection("Box") {
            Toggle("Box behind the words", isOn: $model.style.pillEnabled)
            if model.style.pillEnabled {
                ColorRow(title: "Color", color: $model.style.pillColor)
                SliderRow(title: "Opacity", value: $model.style.pillOpacity.percent, range: 0...100, unit: "%")
                SliderRow(title: "Padding", value: $model.style.pillPadding, range: 0...100)
                SliderRow(title: "Corners", value: $model.style.pillRadius, range: 0...100)
            }
        }
    }
}
