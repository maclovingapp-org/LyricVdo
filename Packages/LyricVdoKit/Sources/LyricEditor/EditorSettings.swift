import LyricCore

/// The person's preferences that change how editing behaves.
public struct EditorSettings: Equatable, Sendable {
    public var copiesMedia = true
    public var nudge = MediaTime(milliseconds: 10)
    public var largeNudge = MediaTime(milliseconds: 100)
    /// Taken off each tap, for people who tap a little late.
    public var tapDelay = MediaTime.zero
    public init() {}
}
