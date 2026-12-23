import LyricCore
import LyricEditor
import SwiftUI

struct PicturesSection: View {
    let model: EditorModel

    var body: some View {
        InspectorSection("Pictures") {
            let pictures = model.project.background.pictures
            if pictures.isEmpty {
                Text("Without pictures, the video uses the background color in Style.").font(.subheadline).foregroundStyle(.secondary)
            }
            ForEach(pictures) { picture in
                PictureRow(picture: picture, isSelected: model.selection == .picture(picture.id), model: model)
            }
            HStack {
                Button("Add Pictures…") { MediaPanels.addPictures(to: model) }
                if pictures.count > 1 {
                    Button("Space Evenly") { model.edit("Space Pictures Evenly") { $0.background.distributeEvenly(over: $0.duration) } }
                }
            }
        }
    }
}
