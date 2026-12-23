import LyricCore

/// Keys that work without a modifier, or with one that text fields don't need.
public enum EditorKey: Equatable, Sendable {
    case space, left, right, up, down, returnKey, delete, escape, home, end
    case character(Character)
}
