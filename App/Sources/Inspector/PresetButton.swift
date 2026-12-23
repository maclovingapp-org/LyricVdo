import LyricCore
import LyricEditor
import LyricRender
import SwiftUI

/// A preset drawn by the real renderer, with the person's own words when there are some.
struct PresetButton: View {
    let preset: StylePreset
    let model: EditorModel
    @State private var image: CGImage?
    @State private var isHovered = false

    var body: some View {
        Button { model.edit("Use \(preset.name)") { $0.style = preset.applied(to: $0.style) } } label: {
            VStack(spacing: 4) {
                Color.black
                    .overlay { if let image { Image(decorative: image, scale: 2).resizable().scaledToFill() } }
                    .aspectRatio(16 / 9, contentMode: .fit)
                    .clipShape(.rect(cornerRadius: Metrics.rowRadius))
                    .overlay { RoundedRectangle(cornerRadius: Metrics.rowRadius).strokeBorder(isHovered ? AnyShapeStyle(.tint) : AnyShapeStyle(Palette.separator)) }
                Text(preset.name).font(.subheadline).lineLimit(1)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .task(id: words) { image = await Self.draw(preset, words: words) }
        .accessibilityLabel("\(preset.name) preset")
    }

    private var words: [String] {
        let own = (model.orderedSelection + model.project.lyrics).prefix(3).map(\.text)
        return own.isEmpty ? ["আলোর গান", "रोशनी का गीत", "Song of light"] : own
    }

    @concurrent private static func draw(_ preset: StylePreset, words: [String]) async -> CGImage? {
        var project = Project(canvas: .landscape)
        project.style = preset.style
        project.style.fontSize *= 1.5
        project.lyrics = words.enumerated().map { index, text in
            LyricLine(text: text, start: MediaTime(seconds: Double(index * 4)), end: MediaTime(seconds: Double(index * 4 + 4)))
        }
        return FrameRenderer().cgImage(project, at: MediaTime(seconds: 2.2), width: 480, height: 270)
    }
}
