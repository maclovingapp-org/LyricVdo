import LyricCore
import LyricEditor
import SwiftUI

struct PictureSettings: View {
    @Bindable var model: EditorModel
    let id: UUID

    var body: some View {
        if let shown = model[picture: id] {
            let picture = $model[picture: id, shown: shown]
            InspectorSection("Selected Picture") {
                if picture.wrappedValue.id != model.project.background.pictures.last?.id {
                    InspectorRow("Length") {
                        TimeField(title: "Picture length", time: picture.wrappedValue.duration) { model.setLength($0, ofPicture: id) }
                    }
                } else {
                    Text("The last picture stays until the video ends.").font(.subheadline).foregroundStyle(.secondary)
                }
                InspectorRow("Fit") {
                    Picker("Fit", selection: picture.scaling) {
                        Text("Fill frame").tag(LyricCore.Picture.Scaling.fill)
                        Text("Show all").tag(LyricCore.Picture.Scaling.fit)
                    }
                }
                SliderRow(title: "Zoom", value: picture.zoom.percent, range: 100...400, unit: "%")
                SliderRow(title: "Left and right", value: picture.focusX.percent, range: -100...100)
                SliderRow(title: "Up and down", value: picture.focusY.percent, range: -100...100)
                InspectorRow("Movement") {
                    Picker("Movement", selection: picture.motion) { ForEach(LyricCore.Picture.Motion.allCases, id: \.self) { Text($0.title).tag($0) } }
                }
                if picture.wrappedValue.motion != .none {
                    SliderRow(title: "Amount", value: picture.motionAmount.percent, range: 0...30, unit: "%")
                }
                SliderRow(title: "Blur", value: picture.blur, range: 0...60)
                SliderRow(title: "Opacity", value: picture.opacity.percent, range: 0...100, unit: "%")
                InspectorRow("Comes in with") {
                    Picker("Comes in with", selection: picture.transition) { ForEach(LyricCore.Picture.Transition.allCases, id: \.self) { Text($0.title).tag($0) } }
                }
                if picture.wrappedValue.transition != .cut {
                    SliderRow(title: "Transition length", value: picture.transitionDuration.inSeconds, range: 0.1...4, digits: 1, unit: "s")
                }
                HStack {
                    Button("Move Earlier") { model.movePicture(id, by: -1) }.disabled(model.project.background.pictures.first?.id == id)
                    Button("Move Later") { model.movePicture(id, by: 1) }.disabled(model.project.background.pictures.last?.id == id)
                }
                Button("Delete Picture", role: .destructive, action: model.deleteSelection)
            }
        }
    }
}
