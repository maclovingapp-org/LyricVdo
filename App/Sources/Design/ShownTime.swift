import Foundation
import LyricCore

extension MediaTime {
    /// The time with this region's decimal separator. Subtitle files always use their own format instead.
    var shown: String { display.replacing(".", with: Locale.current.decimalSeparator ?? ".") }
}
