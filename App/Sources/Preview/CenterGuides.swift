import SwiftUI

struct CenterGuides: View {
    let axes: Set<Axis>
    var body: some View {
        ZStack {
            if axes.contains(.vertical) { Rectangle().fill(.tint).frame(width: 1) }
            if axes.contains(.horizontal) { Rectangle().fill(.tint).frame(height: 1) }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
