import Observation

/// Zoom of the timeline. The view keeps its own scroll position.
@MainActor @Observable
final class TimelineState {
    var pointsPerSecond = 40.0
    /// Goes up when the whole video should be shown.
    private(set) var fitRequests = 0
    func fit() { fitRequests += 1 }
}
