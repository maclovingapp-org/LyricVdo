import SwiftUI

struct SettingsRow: View {
    let title: String
    let symbol: String
    let isSelected: Bool
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: Metrics.iconGap) {
                Image(systemName: symbol).font(.system(size: Metrics.iconSize)).foregroundStyle(.secondary).frame(width: Metrics.iconColumn)
                Text(title).fontWeight(isSelected ? .semibold : .regular).lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8)
            .frame(height: Metrics.rowHeight)
            .background(isSelected ? Palette.quiet : isHovered ? Palette.quiet.opacity(0.5) : .clear, in: .rect(cornerRadius: Metrics.rowRadius))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help(title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
