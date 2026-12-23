import Foundation
import LyricCore
import LyricEditor

/// Names and starting values of the settings kept between launches.
enum Preferences {
    static let copiesMedia = "copiesMedia"
    static let nudge = "nudgeMilliseconds"
    static let largeNudge = "largeNudgeMilliseconds"
    static let tapDelay = "tapDelayMilliseconds"
    static let snapping = "snapping"
    static let followsPlayhead = "followsPlayhead"
    static let safeAreas = "showsSafeAreas"

    static func register() {
        UserDefaults.standard.register(defaults: [
            copiesMedia: true, nudge: 10, largeNudge: 100, tapDelay: 0, snapping: true, followsPlayhead: true, safeAreas: false,
        ])
    }

    static var editorSettings: EditorSettings {
        let defaults = UserDefaults.standard
        func time(_ key: String) -> MediaTime { MediaTime(milliseconds: Int64(defaults.integer(forKey: key))) }
        var settings = EditorSettings()
        settings.copiesMedia = defaults.bool(forKey: copiesMedia)
        settings.nudge = time(nudge)
        settings.largeNudge = time(largeNudge)
        settings.tapDelay = time(tapDelay)
        return settings
    }
}
