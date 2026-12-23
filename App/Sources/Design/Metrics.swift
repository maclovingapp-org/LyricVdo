import AppKit

/// Sizes shared by every screen: the Macloving main-window profile plus the studio layout.
enum Metrics {
    static let lyricsWidth = 272.0
    static let trafficLightsInset = 46.0
    static let margin = 12.0
    static let containerRadius = 12.0
    static let barHeight = 36.0
    static let barSpacing = 10.0
    static let barTop = 14.0
    static let barSide = 14.0
    static let barBottom = 10.0
    static let rowHeight = 28.0
    static let rowRadius = 8.0
    static let iconSize = 14.0
    static let iconColumn = 18.0
    static let iconGap = 8.0
    static let inspectorWidth = 288.0
    /// Space after every field for a unit, so fields line up with or without one.
    static let unitWidth = 16.0
    static let inspectorRadius = 18.0
    static let settingsSidebar = 200.0
    static let settingsSize = CGSize(width: 740, height: 500)
    static let defaultWindow = CGSize(width: 1360, height: 880)
    static let minimumWindow = CGSize(width: 1080, height: 700)
}
