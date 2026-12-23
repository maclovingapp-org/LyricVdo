import SwiftUI

struct MillisecondsField: View {
    let title: String
    @Binding var value: Int
    let range: ClosedRange<Int>
    let isFound: Bool

    var body: some View {
        LabeledContent {
            HStack(spacing: 4) {
                TextField(title, value: $value.limited(to: range), format: .number.grouping(.never))
                    .labelsHidden().multilineTextAlignment(.trailing).frame(width: 64)
                Text("ms").foregroundStyle(.secondary)
                Stepper(title, value: $value, in: range, step: 5).labelsHidden()
            }
        } label: { Text(title).bold(isFound) }
    }
}
