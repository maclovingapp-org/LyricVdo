import LyricCore
import LyricEditor
import SwiftUI

/// Splits a word between any two of its characters. The text stays the same, only the timing is divided.
struct SplitWordMenu: View {
    let line: LyricLine
    let index: Int
    let model: EditorModel

    var body: some View {
        let word = line.words[index]
        let text = line.text(of: word)
        Menu("Split Word") {
            ForEach(Array(text.indices.dropFirst()), id: \.self) { cut in
                Button("\(text[..<cut]) | \(text[cut...])") {
                    let offset = word.lower + text[..<cut].utf16.count
                    model.edit("Split Word") { p in if let i = p.lineIndex(line.id) { p.lyrics[i].splitWord(index, at: offset) } }
                }
            }
        }
        .disabled(text.count < 2)
    }
}
