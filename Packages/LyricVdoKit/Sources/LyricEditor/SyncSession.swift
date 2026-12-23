import LyricCore

/// A run of tap-to-sync, with the steps needed to take a tap back.
public struct SyncSession: Sendable {
    public internal(set) var tap: TapSync
    var history: [(tap: TapSync, lyrics: [LyricLine], time: MediaTime)] = []
    public var canStepBack: Bool { !history.isEmpty }
}
