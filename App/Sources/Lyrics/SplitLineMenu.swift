import LyricCore
import LyricEditor
import SwiftUI

/// Splits a line before any of its words.
struct SplitLineMenu: View {
    let line: LyricLine
    let model: EditorModel

    var body: some View {
        Menu("Split Line Before") {
            ForEach(line.words.dropFirst(), id: \.lower) { word in
                Button(line.text(of: word)) { model.edit("Split Line") { $0.splitLine(line.id, at: word.lower) } }
            }
        }
        .disabled(line.words.count < 2)
    }
}
