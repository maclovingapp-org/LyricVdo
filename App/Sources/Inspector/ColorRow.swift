import LyricCore
import SwiftUI

struct ColorRow: View {
    let title: String
    @Binding var color: RGBA
    var body: some View {
        InspectorRow(title) { ColorPicker(title, selection: $color.picked, supportsOpacity: false) }
    }
}
