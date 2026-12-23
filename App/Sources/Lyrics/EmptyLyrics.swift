import LyricEditor
import SwiftUI

struct EmptyLyrics: View {
    let screen: EditorScreen

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "text.quote").font(.title).foregroundStyle(.secondary).accessibilityHidden(true)
            Text("No lyrics yet").font(.headline)
            Text("Paste the words, one line each, or import an SRT, LRC or VTT file.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button("Paste or Type Lyrics…") { screen.isEditingAllLyrics = true }
        }
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
