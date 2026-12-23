import AppKit
import LyricRender
import SwiftUI

struct CreditsSettings: View {
    var body: some View {
        Section("Included fonts") {
            Text("These fonts come with LyricVdo under the SIL Open Font License. You can use them in videos you sell or share.")
            ForEach(FontLibrary.bundledFamilies, id: \.self) { family in
                LabeledContent(family) { Text("আলো रोशनी Light").font(.custom(family, size: 15)) }
            }
            if let folder = FontLibrary.licenceFolder {
                Button("Show License Files") { NSWorkspace.shared.activateFileViewerSelecting([folder]) }
            }
        }
        Section("Software") {
            LabeledContent("Sparkle") { Text("Updates, MIT License") }
        }
    }
}
