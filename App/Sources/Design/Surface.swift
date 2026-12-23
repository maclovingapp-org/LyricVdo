import SwiftUI

extension View {
    /// The opaque rounded card that holds content on the translucent window.
    func containerSurface() -> some View {
        background(Palette.container, in: .rect(cornerRadius: Metrics.containerRadius))
            .clipShape(.rect(cornerRadius: Metrics.containerRadius))
            .shadow(color: .black.opacity(0.02), radius: 5, y: 1)
    }
}
