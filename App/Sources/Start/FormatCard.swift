import LyricCore
import SwiftUI

/// One video shape to start with, drawn in its real proportions.
struct FormatCard: View {
    let canvas: LyricCore.Canvas
    let name: String
    let detail: String
    @Environment(AppState.self) private var state
    @State private var isHovered = false

    var body: some View {
        Button { state.newProject(canvas: canvas) } label: {
            VStack(spacing: 12) {
                RoundedRectangle(cornerRadius: 6)
                    .fill(Palette.quiet)
                    .strokeBorder(.secondary, lineWidth: 1)
                    .overlay { Image(systemName: "text.aligncenter").foregroundStyle(.secondary) }
                    .aspectRatio(canvas.aspect, contentMode: .fit)
                    .frame(height: 112)
                VStack(spacing: 2) {
                    Text(name).font(.headline)
                    Text(detail).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity)
            .background(Palette.container, in: .rect(cornerRadius: Metrics.containerRadius))
            .overlay { RoundedRectangle(cornerRadius: Metrics.containerRadius).strokeBorder(isHovered ? AnyShapeStyle(.tint) : AnyShapeStyle(Palette.separator)) }
            .contentShape(.rect(cornerRadius: Metrics.containerRadius))
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .accessibilityLabel("\(name), \(detail)")
    }
}
