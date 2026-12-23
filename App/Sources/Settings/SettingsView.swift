import SwiftUI

/// A fixed list of categories with search, and one page of native controls.
struct SettingsView: View {
    @State private var category: SettingsCategory
    @State private var search = ""
    @State private var found: String?

    init(category: SettingsCategory = .general) { _category = State(initialValue: category) }

    var body: some View {
        HStack(spacing: 0) {
            SettingsSidebar(category: $category, search: $search, found: $found)
                .frame(width: Metrics.settingsSidebar)
            VStack(alignment: .leading, spacing: 0) {
                Text(category.title).font(.title3).bold().accessibilityAddTraits(.isHeader)
                    .padding(.horizontal, 20)
                    .padding(.top, 16)
                Form {
                    switch category {
                    case .general: GeneralSettings(found: found)
                    case .timing: TimingSettings(found: found)
                    case .credits: CreditsSettings()
                    }
                }
                .formStyle(.grouped)
                .scrollContentBackground(.hidden)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(Color(nsColor: .windowBackgroundColor))
        }
        .frame(width: Metrics.settingsSize.width, height: Metrics.settingsSize.height)
        .ignoresSafeArea()
        .containerBackground(for: .window) { WindowMaterial() }
    }
}
