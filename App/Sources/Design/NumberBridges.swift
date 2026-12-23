import CoreGraphics
import Foundation
import LyricCore

// Writable views of stored values, so controls can bind to them directly.

extension Double {
    /// Even steps on a slider for values people judge by ratio.
    var logarithm: Double {
        get { log(self) }
        set { self = exp(newValue) }
    }
    /// For fields that show 0 to 100.
    var percent: Double {
        get { self * 100 }
        set { self = newValue / 100 }
    }
}

extension MediaTime {
    var inSeconds: Double {
        get { seconds }
        set { self = MediaTime(seconds: newValue) }
    }
}

extension RGBA {
    var picked: CGColor {
        get { CGColor(srgbRed: red, green: green, blue: blue, alpha: alpha) }
        set {
            guard let space = CGColorSpace(name: CGColorSpace.sRGB), let color = newValue.converted(to: space, intent: .defaultIntent, options: nil),
                  let parts = color.components, parts.count >= 3 else { return }
            self = RGBA(red: min(1, max(0, parts[0])), green: min(1, max(0, parts[1])), blue: min(1, max(0, parts[2])), alpha: parts.count > 3 ? parts[3] : 1)
        }
    }
}

extension Comparable {
    subscript(limitedTo range: ClosedRange<Self>) -> Self {
        get { min(range.upperBound, max(range.lowerBound, self)) }
        set { self = min(range.upperBound, max(range.lowerBound, newValue)) }
    }
}
