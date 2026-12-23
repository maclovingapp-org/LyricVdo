import LyricCore
import LyricEditor
import SwiftUI

struct SceneInspector: View {
    @Bindable var model: EditorModel

    var body: some View {
        InspectorSection("Background") {
            Picker("Background", selection: $model.background.fillKind) {
                Text("Color").tag(Background.FillKind.solid)
                Text("Gradient").tag(Background.FillKind.gradient)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            ColorRow(title: model.background.fillKind == .solid ? "Color" : "From", color: $model.background.firstColor)
            if model.background.fillKind == .gradient {
                ColorRow(title: "To", color: $model.background.secondColor)
                SliderRow(title: "Angle", value: $model.background.angle, range: 0...360, unit: "°")
            }
            if !model.project.background.pictures.isEmpty {
                Text("Pictures cover this. It shows around pictures that don’t fill the frame.").font(.subheadline).foregroundStyle(.secondary)
            }
        }
        InspectorSection("Tint Over Pictures") {
            ColorRow(title: "Color", color: $model.background.tint)
            SliderRow(title: "Strength", value: $model.background.tintOpacity.percent, range: 0...100, unit: "%")
            ReadabilityNotice(model: model)
        }
        if case .picture(let id) = model.selection { PictureSettings(model: model, id: id) }
    }
}
