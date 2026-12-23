import AppKit
import LyricRender
import SwiftUI

struct FontPicker: View {
    private static let installed = NSFontManager.shared.availableFontFamilies.filter { !$0.hasPrefix(".") && !FontLibrary.bundledFamilies.contains($0) }
    let title: String
    @Binding var family: String

    var body: some View {
        InspectorRow(title) {
            Picker(title, selection: $family) {
                Text("System").tag(FontLibrary.systemFamily)
                Section("Included") { ForEach(FontLibrary.bundledFamilies, id: \.self) { Text($0).tag($0) } }
                Section("On This Mac") { ForEach(Self.installed, id: \.self) { Text($0).tag($0) } }
                if !family.isEmpty, !FontLibrary.bundledFamilies.contains(family), !Self.installed.contains(family) {
                    Text("\(family) (missing)").tag(family)
                }
            }
            .frame(maxWidth: 150)
        }
    }
}
