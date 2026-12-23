/// One setting that search can find.
struct SettingsEntry: Identifiable {
    let title: String
    let category: SettingsCategory
    let keywords: String
    var id: String { title }

    static let all = [
        SettingsEntry(title: "Copy media into projects", category: .general, keywords: "song pictures files link portable import"),
        SettingsEntry(title: "Show safe areas", category: .general, keywords: "guides canvas preview"),
        SettingsEntry(title: "Snap while dragging", category: .timing, keywords: "beats magnet timeline"),
        SettingsEntry(title: "Follow the playhead", category: .timing, keywords: "scroll timeline playing"),
        SettingsEntry(title: "Nudge by", category: .timing, keywords: "arrow keys step milliseconds"),
        SettingsEntry(title: "Larger nudge by", category: .timing, keywords: "shift arrow keys step milliseconds"),
        SettingsEntry(title: "Tap correction", category: .timing, keywords: "latency delay late early bluetooth headphones sync"),
        SettingsEntry(title: "Included fonts", category: .credits, keywords: "license open font bangla hindi credits"),
    ]

    static func matching(_ search: String) -> [SettingsEntry] {
        all.filter { entry in [entry.title, entry.keywords, entry.category.title].contains { $0.localizedStandardContains(search) } }
    }
}
