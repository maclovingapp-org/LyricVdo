import LyricCore
import LyricEditor
import LyricRender
import SwiftUI

/// Warns when the chosen fonts can't draw something in the lyrics, and macOS would use another font.
struct MissingCharactersNotice: View {
    let model: EditorModel
    @State private var missing: [Character] = []

    var body: some View {
        let style = model.project.style
        let families = [style.fontFamily] + style.scriptFonts.values
        // A stack, as a check attached to nothing would never run.
        VStack(alignment: .leading) {
            ForEach(families.filter { !FontLibrary.isAvailable($0) }.sorted(), id: \.self) { family in
                Notice(.warning, "The font “\(family)” isn’t on this Mac. Another font is used until you install it or pick a different one.")
            }
            if !missing.isEmpty {
                Notice(.warning, "The chosen fonts don’t include \(missing.prefix(6).map(String.init).joined(separator: " ")). A system font fills in.")
            }
        }
        // An empty stack would still take the space between rows.
        .padding(.top, missing.isEmpty && families.allSatisfy(FontLibrary.isAvailable) ? -10 : 0)
        .task(id: Subject(text: model.project.lyrics.map(\.text).joined(separator: "\n"), families: families.sorted())) {
            do { try await Task.sleep(for: .milliseconds(200)) } catch { return }
            missing = await Self.find(in: model.project)
        }
    }

    private struct Subject: Equatable { var text: String; var families: [String] }

    @concurrent private static func find(in project: Project) async -> [Character] {
        Array(FontLibrary.missingCharacters(in: project.lyrics.map(\.text).joined(separator: "\n"), style: project.style))
    }
}
