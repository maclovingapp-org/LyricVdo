import LyricCore
import SwiftUI

/// Where text stays clear of edges and, in portrait, of the buttons apps draw over a video. A guide, not a standard.
struct SafeAreaGuides: View {
    let canvas: LyricCore.Canvas

    var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width, h = proxy.size.height
            let area = canvas.aspect < 0.7
                ? CGRect(x: w * 0.06, y: h * 0.14, width: w * 0.80, height: h * 0.64)
                : CGRect(x: w * 0.05, y: h * 0.05, width: w * 0.90, height: h * 0.90)
            Rectangle()
                .strokeBorder(.white.opacity(0.75), style: StrokeStyle(lineWidth: 1, dash: [6, 4]))
                .shadow(color: .black, radius: 1)
                .frame(width: area.width, height: area.height)
                .offset(x: area.minX, y: area.minY)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
