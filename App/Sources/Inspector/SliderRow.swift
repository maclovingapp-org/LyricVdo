import SwiftUI

/// A slider with a field for the exact value.
struct SliderRow: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    var digits = 0
    var unit = ""

    var body: some View {
        VStack(spacing: 2) {
            HStack(spacing: 4) {
                Text(title).lineLimit(1).accessibilityHidden(true)
                Spacer(minLength: 4)
                TextField(title, value: $value.limited(to: range), format: .number.precision(.fractionLength(0...max(digits, 0))))
                    .labelsHidden()
                    .multilineTextAlignment(.trailing)
                    .monospacedDigit()
                    .frame(width: 56)
                Text(unit).foregroundStyle(.secondary).frame(width: Metrics.unitWidth, alignment: .leading).accessibilityHidden(true)
            }
            Slider(value: $value.limited(to: range), in: range) { Text(title) }
                .labelsHidden()
                .controlSize(.small)
        }
    }
}
