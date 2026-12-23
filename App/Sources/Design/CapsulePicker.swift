import SwiftUI

/// A row of choices in one capsule, with the chosen one raised. The inner shape keeps an even gap all round.
struct CapsulePicker<Item: Identifiable & Hashable>: View {
    static var inset: Double { 3 }
    let items: [Item]
    let title: (Item) -> String
    let label: String
    @Binding var selection: Item
    var isGlass = false
    @Namespace private var namespace
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 0) {
            ForEach(items) { item in
                Button { select(item) } label: {
                    // Always as wide as the bold label, so choosing one moves nothing.
                    Text(title(item))
                        .fontWeight(.semibold)
                        .hidden()
                        .overlay { Text(title(item)).fontWeight(item == selection ? .semibold : .regular).fixedSize() }
                        .lineLimit(1)
                        .padding(.horizontal, isGlass ? 14 : 6)
                        .frame(maxWidth: isGlass ? nil : .infinity)
                        .frame(height: Metrics.barHeight - Self.inset * 2)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .background {
                    if item == selection {
                        Capsule().fill(Palette.quiet).matchedGeometryEffect(id: "selection", in: namespace)
                    }
                }
                .accessibilityAddTraits(item == selection ? .isSelected : [])
            }
        }
        .padding(Self.inset)
        .modifier(CapsuleTrack(isGlass: isGlass))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }

    private func select(_ item: Item) {
        withAnimation(reduceMotion ? nil : .snappy(duration: 0.2)) { selection = item }
    }
}
