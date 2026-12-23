import LyricCore
import SwiftUI

extension View {
    /// Asks before imported lines replace the words there are. Keeping them is the safe default.
    func replaceLyricsDialog(_ lines: Binding<[LyricLine]?>, message: String, replace: @escaping ([LyricLine]) -> Void) -> some View {
        confirmationDialog("Replace the lyrics in this project?", isPresented: lines.isPresent, presenting: lines.wrappedValue) { lines in
            Button(lines.count == 1 ? "Replace with 1 Line" : "Replace with \(lines.count) Lines", role: .destructive) { replace(lines) }
            Button("Keep Current Lyrics", role: .cancel) {}.keyboardShortcut(.defaultAction)
        } message: { _ in
            Text(message)
        }
    }
}
