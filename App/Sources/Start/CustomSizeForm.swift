import LyricCore
import SwiftUI

/// Two numbers for any other video shape.
struct CustomSizeForm: View {
    static let range = 240...4096
    let actionTitle: String
    let action: (LyricCore.Canvas) -> Void
    // As text, so the button uses what was just typed.
    @State private var width = "1080"
    @State private var height = "1350"
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .trailing, spacing: 12) {
            Grid(alignment: .leadingFirstTextBaseline) {
                GridRow { Text("Width"); TextField("Width", text: $width).frame(width: 80) }
                GridRow { Text("Height"); TextField("Height", text: $height).frame(width: 80) }
            }
            .labelsHidden()
            Text("From \(Self.range.lowerBound) to 4096 pixels.").font(.subheadline).foregroundStyle(.secondary)
            Button(actionTitle, action: finish)
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
                .disabled(canvas == nil)
        }
        .padding()
    }

    private var canvas: LyricCore.Canvas? {
        guard let width = Int(width), let height = Int(height), Self.range.contains(width), Self.range.contains(height) else { return nil }
        // Video needs even sides.
        return LyricCore.Canvas(width: width / 2 * 2, height: height / 2 * 2)
    }
    private func finish() {
        guard let canvas else { return }
        dismiss()
        action(canvas)
    }
}
