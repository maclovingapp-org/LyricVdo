import SwiftUI

/// Glass in the top bar, a quiet flat fill inside panels.
struct CapsuleTrack: ViewModifier {
    let isGlass: Bool
    func body(content: Content) -> some View {
        if isGlass { content.glassEffect(.regular, in: .capsule) } else { content.background(Palette.quiet.opacity(0.6), in: .capsule) }
    }
}
