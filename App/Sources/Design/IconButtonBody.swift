import SwiftUI

struct IconButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let isOn: Bool
    let size: Double
    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovered = false

    var body: some View {
        configuration.label
            .labelStyle(.iconOnly)
            .foregroundStyle(isOn ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
            .opacity(isEnabled ? 1 : 0.35)
            .frame(minWidth: size, minHeight: size)
            // On has its own shape, not only a colour.
            .background(isOn ? AnyShapeStyle(.tint.opacity(0.18)) : AnyShapeStyle(.clear), in: .capsule)
            .background(isEnabled && (isHovered || configuration.isPressed) ? Palette.quiet.opacity(configuration.isPressed ? 1 : 0.7) : .clear, in: .capsule)
            .contentShape(.capsule)
            .onHover { isHovered = $0 }
    }
}
