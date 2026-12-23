import LyricEditor
import SwiftUI

/// Settings for the current step, in one inset flat panel with its own scrolling body.
struct InspectorPanel: View {
    let model: EditorModel
    @Bindable var screen: EditorScreen

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Group {
                if screen.step == .style {
                    CapsulePicker(items: StyleTab.allCases, title: \.title, label: "Style sections", selection: $screen.styleTab)
                } else {
                    Text(screen.step.title).font(.headline).accessibilityAddTraits(.isHeader)
                        .frame(height: Metrics.barHeight)
                        .padding(.leading, 4)
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 10)
            .padding(.bottom, 8)
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    switch screen.step {
                    case .add: ImportInspector(model: model)
                    case .lyrics: LyricsInspector(model: model, screen: screen)
                    case .sync: SyncInspector(model: model, screen: screen)
                    case .style:
                        switch screen.styleTab {
                        case .look: LookInspector(model: model)
                        case .text: TextInspector(model: model)
                        case .color: ColorInspector(model: model)
                        case .scene: SceneInspector(model: model)
                        }
                    case .export: ExportInspector(model: model, screen: screen)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 16)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Palette.quiet.opacity(0.6), in: .rect(cornerRadius: Metrics.inspectorRadius))
        .clipShape(.rect(cornerRadius: Metrics.inspectorRadius))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(screen.step.title) settings")
    }
}
