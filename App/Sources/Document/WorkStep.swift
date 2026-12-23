/// The steps from a song to a video, in the top bar.
enum WorkStep: String, CaseIterable, Identifiable {
    case add, lyrics, sync, style, export
    var id: Self { self }
    var title: String {
        switch self {
        case .add: "Import"
        case .lyrics: "Lyrics"
        case .sync: "Sync"
        case .style: "Style"
        case .export: "Export"
        }
    }
}
