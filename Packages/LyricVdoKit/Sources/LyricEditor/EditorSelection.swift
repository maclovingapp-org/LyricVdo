import Foundation

/// What is selected in the editor. Only one kind of thing at a time.
public enum EditorSelection: Equatable, Sendable {
    case none
    case lines(Set<UUID>)
    /// A word in a line, by position.
    case word(line: UUID, index: Int)
    case picture(UUID)
    case card(UUID)

    public var lines: Set<UUID> {
        switch self {
        case .lines(let ids): ids
        case .word(let line, _): [line]
        default: []
        }
    }
}
