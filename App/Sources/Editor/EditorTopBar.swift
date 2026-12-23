import LyricEditor
import SwiftUI

struct EditorTopBar: View {
    let model: EditorModel
    @Bindable var screen: EditorScreen

    var body: some View {
        GlassEffectContainer(spacing: Metrics.barSpacing) {
            HStack(spacing: Metrics.barSpacing) {
                ProjectTitle(screen: screen)
                    .frame(maxWidth: .infinity, alignment: .leading)
                CapsulePicker(items: WorkStep.allCases, title: \.title, label: "Steps", selection: $screen.step, isGlass: true)
                    .fixedSize()
                // Takes the same room as the title, so the steps stay centred with or without a badge.
                HStack { ExportBadge(job: model.export, screen: screen) }
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .frame(height: Metrics.barHeight)
        }
        .padding(.horizontal, Metrics.barSide)
        .padding(.top, Metrics.barTop)
        .padding(.bottom, Metrics.barBottom)
    }
}
