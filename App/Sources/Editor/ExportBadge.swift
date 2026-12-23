import LyricEditor
import SwiftUI

/// Keeps a running export in view while the person works on another step.
struct ExportBadge: View {
    let job: ExportJob
    let screen: EditorScreen

    var body: some View {
        if case .running(let value) = job.state, screen.step != .export {
            Button { screen.step = .export } label: {
                HStack(spacing: 8) {
                    ProgressView(value: value).progressViewStyle(.circular).controlSize(.small)
                    Text(value, format: .percent.precision(.fractionLength(0))).monospacedDigit()
                }
                .padding(.horizontal, 12)
                .frame(height: Metrics.barHeight)
                .contentShape(.capsule)
            }
            .buttonStyle(.plain)
            .glassEffect(.regular.interactive(), in: .capsule)
            .help("Show the export")
            .accessibilityLabel("Exporting video")
            .accessibilityValue(Text(value, format: .percent.precision(.fractionLength(0))))
        }
    }
}
