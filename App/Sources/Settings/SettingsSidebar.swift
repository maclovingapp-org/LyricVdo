import SwiftUI

struct SettingsSidebar: View {
    @Binding var category: SettingsCategory
    @Binding var search: String
    @Binding var found: String?

    var body: some View {
        let results = SettingsEntry.matching(search)
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary).accessibilityHidden(true)
                TextField("Search", text: $search)
                    .textFieldStyle(.plain)
                    .onExitCommand { search = "" }
                    .onSubmit { if let first = results.first { show(first) } }
                if !search.isEmpty {
                    Button("Clear Search", systemImage: "xmark.circle.fill") { search = "" }
                        .labelStyle(.iconOnly).buttonStyle(.plain).foregroundStyle(.secondary).help("Clear search")
                }
            }
            .padding(.horizontal, 8)
            .frame(height: Metrics.rowHeight)
            .background(Palette.quiet.opacity(0.6), in: .rect(cornerRadius: Metrics.rowRadius))
            VStack(spacing: 2) {
                if search.isEmpty {
                    ForEach(SettingsCategory.allCases) { item in
                        SettingsRow(title: item.title, symbol: item.symbol, isSelected: item == category) { category = item; found = nil }
                    }
                } else if results.isEmpty {
                    Text("No settings match.").font(.subheadline).foregroundStyle(.secondary)
                } else {
                    ForEach(results) { entry in
                        SettingsRow(title: entry.title, symbol: entry.category.symbol, isSelected: found == entry.title) { show(entry) }
                    }
                }
            }
            Spacer()
        }
        .padding(.horizontal, Metrics.margin)
        .padding(.top, Metrics.trafficLightsInset)
    }

    private func show(_ entry: SettingsEntry) { category = entry.category; found = entry.title }
}
