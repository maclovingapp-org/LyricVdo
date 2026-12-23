import LyricCore
import LyricEditor
import SwiftUI

/// Named places in the song, such as Chorus. They show in the timeline only.
struct SectionsSection: View {
    @Bindable var model: EditorModel

    var body: some View {
        InspectorSection("Sections") {
            let sections = model.project.markers.filter { $0.kind == .section }
            if !sections.isEmpty {
                HStack {
                    Text("Name")
                    Spacer()
                    Text("Starts at").padding(.trailing, Metrics.unitWidth + 30)
                }
                .font(.subheadline).foregroundStyle(.secondary).accessibilityHidden(true)
            }
            ForEach(sections) { marker in
                HStack(spacing: 4) {
                    TextField("Section name", text: $model[marker: marker.id, shown: marker].label).labelsHidden()
                    TimeField(title: "Start of \(marker.label)", time: marker.time) { model[marker: marker.id]?.time = $0 }
                    Button("Remove \(marker.label)", systemImage: "minus.circle") { model.removeMarker(marker.id) }
                        .buttonStyle(IconButtonStyle(size: 22))
                        .help("Remove section")
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel(marker.label)
            }
            Button("Add Section at Playhead", action: model.addSection)
        }
    }
}
