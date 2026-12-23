import SwiftUI

/// A label on the left and its control on the right.
struct InspectorRow<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    init(_ title: String, @ViewBuilder content: () -> Content) { self.title = title; self.content = content() }

    var body: some View {
        HStack(spacing: 8) {
            Text(title).lineLimit(1).accessibilityHidden(true)
            Spacer(minLength: 4)
            content.labelsHidden()
        }
        .frame(minHeight: 24)
    }
}
