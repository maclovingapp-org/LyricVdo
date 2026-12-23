import SwiftUI

/// A short message with a symbol, so its meaning never depends on colour alone.
struct Notice: View {
    enum Kind { case info, success, warning }
    let kind: Kind
    let text: String

    init(_ kind: Kind, _ text: String) { self.kind = kind; self.text = text }

    var body: some View {
        Label {
            Text(text).font(.subheadline).foregroundStyle(kind == .info ? .secondary : .primary)
                .fixedSize(horizontal: false, vertical: true)
        } icon: {
            switch kind {
            case .info: Image(systemName: "info.circle").foregroundStyle(.secondary)
            case .success: Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
            case .warning: Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
