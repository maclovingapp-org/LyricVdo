enum SettingsCategory: String, CaseIterable, Identifiable {
    case general, timing, credits
    var id: Self { self }
    var title: String {
        switch self {
        case .general: "General"
        case .timing: "Timing"
        case .credits: "Fonts and Licenses"
        }
    }
    var symbol: String {
        switch self {
        case .general: "gearshape"
        case .timing: "metronome"
        case .credits: "textformat"
        }
    }
}
