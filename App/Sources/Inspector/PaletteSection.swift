import Accessibility
import LyricCore
import LyricEditor
import SwiftUI

/// Colours taken from the pictures, to use for the words.
struct PaletteSection: View {
    let model: EditorModel
    @State private var colors: [RGBA] = []

    var body: some View {
        let urls = model.project.background.pictures.prefix(4).compactMap { model.mediaURLs[$0.mediaID] }
        VStack(alignment: .leading) {
            if !urls.isEmpty {
                InspectorSection("From Your Pictures") {
                    FlowLayout(spacing: 6) {
                        ForEach(colors, id: \.self) { color in
                            Menu {
                                Button("Use for Words Being Sung") { model.style.activeColor = color }
                                Button("Use for Words Not Yet Sung") { model.style.upcomingColor = color }
                                Button("Use as Tint") { model.background.tint = color }
                            } label: {
                                Circle().fill(Color(cgColor: color.picked)).strokeBorder(Palette.separator).frame(width: 24, height: 24)
                            }
                            .menuStyle(.button)
                            .buttonStyle(.plain)
                            .menuIndicator(.hidden)
                            .accessibilityLabel("\(AXNameFromColor(color.picked)), from your pictures")
                            .help("Use this \(AXNameFromColor(color.picked)) color")
                        }
                    }
                }
            }
        }
        .task(id: urls) { colors = await Self.read(urls) }
    }

    @concurrent private static func read(_ urls: [URL]) async -> [RGBA] {
        var result: [RGBA] = []
        for color in urls.flatMap({ ImageColors.palette(of: $0, count: 5) }) where !result.contains(color) { result.append(color) }
        return Array(result.prefix(14))
    }
}
