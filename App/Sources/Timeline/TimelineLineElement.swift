import AppKit

/// A line in the timeline for VoiceOver. Adjusting it nudges the timing. AppKit calls it on the main thread.
final class TimelineLineElement: NSAccessibilityElement {
    var select: (@MainActor @Sendable () -> Void)?
    var nudge: (@MainActor @Sendable (_ later: Bool) -> Void)?

    override func accessibilityPerformPress() -> Bool {
        let select = select
        MainActor.assumeIsolated { select?() }
        return true
    }
    override func accessibilityPerformIncrement() -> Bool { move(later: true) }
    override func accessibilityPerformDecrement() -> Bool { move(later: false) }

    private func move(later: Bool) -> Bool {
        let nudge = nudge
        MainActor.assumeIsolated { nudge?(later) }
        return true
    }
}
