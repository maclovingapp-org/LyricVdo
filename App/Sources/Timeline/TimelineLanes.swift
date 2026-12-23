import LyricCore
import LyricEditor

/// Where each lane sits. Labels, drawing and hit testing all read this.
struct TimelineLanes: Equatable {
    static let gap = 4.0
    static let labelWidth = 76.0
    /// Room for the scroller under the last lane.
    static let scrollerSpace = 16.0
    let lanes: [TimelineLane]

    init(project: Project) { lanes = TimelineLane.allCases.filter { $0 != .titles || !project.cards.isEmpty } }

    static func height(_ lane: TimelineLane) -> Double {
        switch lane {
        case .ruler: 24
        case .song: 52
        case .lyrics: 34
        case .words: 26
        case .pictures: 30
        case .titles: 24
        }
    }
    static func title(_ lane: TimelineLane) -> String {
        switch lane {
        case .ruler: ""
        case .song: "Song"
        case .lyrics: "Lines"
        case .words: "Words"
        case .pictures: "Pictures"
        case .titles: "Titles"
        }
    }
    var totalHeight: Double { lanes.reduce(-Self.gap) { $0 + Self.height($1) + Self.gap } }

    func top(of lane: TimelineLane) -> Double {
        lanes.prefix { $0 != lane }.reduce(0) { $0 + Self.height($1) + Self.gap }
    }
    func lane(atY y: Double) -> TimelineLane? {
        lanes.first { y >= top(of: $0) && y < top(of: $0) + Self.height($0) + Self.gap }
    }
}
