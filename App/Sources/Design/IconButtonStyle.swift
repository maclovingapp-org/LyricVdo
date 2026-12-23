import SwiftUI

/// A borderless icon button with a soft shape on hover.
struct IconButtonStyle: ButtonStyle {
    var isOn = false
    var size = 28.0
    func makeBody(configuration: Configuration) -> some View {
        IconButtonBody(configuration: configuration, isOn: isOn, size: size)
    }
}
