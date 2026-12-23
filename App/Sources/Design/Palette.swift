import AppKit
import SwiftUI

/// Colour roles. Everything is a system colour, so light, dark and increased contrast all work.
enum Palette {
    static let container = Color(nsColor: .controlBackgroundColor)
    static let quiet = Color(nsColor: .quaternaryLabelColor)
    static let separator = Color(nsColor: .separatorColor)
    /// Behind the canvas: neutral, so it doesn't change how the video's colours look.
    static let surround = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? NSColor(white: 0.10, alpha: 1) : NSColor(white: 0.88, alpha: 1)
    })
}
