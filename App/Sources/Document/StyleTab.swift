enum StyleTab: String, CaseIterable, Identifiable {
    case look, text, color, scene
    var id: Self { self }
    var title: String {
        switch self {
        case .look: "Look"
        case .text: "Text"
        case .color: "Color"
        case .scene: "Scene"
        }
    }
}
