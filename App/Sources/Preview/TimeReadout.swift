import LyricEditor
import SwiftUI

/// On its own, so only this redraws as time passes.
struct TimeReadout: View {
    let transport: Transport
    var body: some View {
        Text("\(transport.time.shown) \(Text("/ \(transport.duration.shown)").foregroundStyle(.secondary))")
            .monospacedDigit()
            .lineLimit(1)
            .fixedSize()
            .accessibilityLabel("Time")
            .accessibilityValue("\(transport.time.shown) of \(transport.duration.shown)")
    }
}
