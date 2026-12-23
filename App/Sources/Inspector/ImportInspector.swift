import LyricCore
import LyricEditor
import SwiftUI

struct ImportInspector: View {
    let model: EditorModel

    var body: some View {
        if !model.missingMedia.isEmpty {
            InspectorSection("Missing Files") {
                ForEach(model.missingMedia) { item in
                    Notice(.warning, "“\(item.name)” can’t be found.")
                    Button("Find “\(item.name)”…") { MediaPanels.relink(item, in: model) }
                }
            }
        }
        // What is selected comes first, so a click in the timeline shows its settings without scrolling.
        switch model.selection {
        case .picture(let id): PictureSettings(model: model, id: id).id(id)
        case .card(let id): TitleSettings(model: model, id: id).id(id)
        default: EmptyView()
        }
        SongSection(model: model)
        PicturesSection(model: model)
        TitlesSection(model: model)
        if model.hasLinkedMedia {
            InspectorSection("Linked Media") {
                Text("Some files are used from where they are on this Mac.").font(.subheadline).foregroundStyle(.secondary)
                Button("Copy All Media into Project", action: model.collectMedia)
            }
        }
    }
}
