import Foundation

/// An sRGB colour with straight alpha.
public struct RGBA: Codable, Hashable, Sendable {
    public var red, green, blue, alpha: Double
    public init(red: Double, green: Double, blue: Double, alpha: Double = 1) {
        self.red = red; self.green = green; self.blue = blue; self.alpha = alpha
    }
    public init(_ hex: UInt32, alpha: Double = 1) {
        self.init(red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255, alpha: alpha)
    }
    public func opacity(_ value: Double) -> RGBA { RGBA(red: red, green: green, blue: blue, alpha: alpha * value) }

    public func mixed(with other: RGBA, amount: Double) -> RGBA {
        func mix(_ a: Double, _ b: Double) -> Double { a + (b - a) * amount }
        return RGBA(red: mix(red, other.red), green: mix(green, other.green), blue: mix(blue, other.blue), alpha: mix(alpha, other.alpha))
    }
    /// WCAG relative luminance.
    public var luminance: Double {
        func linear(_ c: Double) -> Double { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }
    /// WCAG contrast ratio, 1 to 21.
    public func contrast(with other: RGBA) -> Double {
        let (a, b) = (luminance, other.luminance)
        return (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }
}

public enum ScriptGroup: String, Codable, CaseIterable, Sendable { case bengali, devanagari, arabic }

public struct LyricStyle: Codable, Equatable, Sendable {
    public enum Layout: String, Codable, CaseIterable, Sendable {
        case single      // one line at a time
        case scrolling   // several lines, the current one bright
        case wordBuild   // words appear in place as they are sung
        case wordSolo    // one word at a time
    }
    public enum Highlight: String, Codable, CaseIterable, Sendable {
        case line        // the whole phrase
        case word        // the word being sung
        case sweep       // karaoke fill
        case character   // karaoke fill that steps letter by letter
    }
    public enum Entrance: String, Codable, CaseIterable, Sendable { case none, fade, rise, zoom, blur }
    public enum Alignment: String, Codable, CaseIterable, Sendable { case leading, center, trailing }

    public var layout = Layout.single
    public var highlight = Highlight.sweep
    public var entrance = Entrance.fade
    public var entranceDuration = MediaTime(milliseconds: 350)
    /// Lines on screen in the scrolling layout.
    public var visibleLines = 5

    /// Sizes are points on a canvas whose short side is 1080, so a look holds at every resolution.
    public var fontFamily = "Poppins"
    public var fontWeight = 600
    /// Families tried first for letters the main font doesn't have.
    public var scriptFonts: [ScriptGroup: String] = [.bengali: "Hind Siliguri", .devanagari: "Poppins"]
    public var fontSize = 84.0
    public var tracking = 0.0
    public var lineSpacing = 1.15
    public var alignment = Alignment.center

    public var activeColor = RGBA(0xFFD166)
    public var upcomingColor = RGBA(0xFFFFFF)
    /// How visible lines before and after the current one are, in the scrolling layout.
    public var inactiveOpacity = 0.4

    public var outlineColor = RGBA(0x000000)
    public var outlineWidth = 0.0
    public var shadowColor = RGBA(0x000000)
    public var shadowOpacity = 0.55
    public var shadowRadius = 14.0
    public var shadowOffset = 4.0

    public var pillEnabled = false
    public var pillColor = RGBA(0x000000)
    public var pillOpacity = 0.55
    public var pillPadding = 28.0
    public var pillRadius = 28.0

    /// Centre of the lyric block: 0 to 1 from the left and from the top.
    public var positionX = 0.5
    public var positionY = 0.5
    /// Widest a line may be, as a share of the canvas width, before it wraps.
    public var maxWidth = 0.84
    public init() {}
}

extension ScriptGroup: CodingKeyRepresentable {}

/// Starting points a person can apply and then change. Position is left alone.
public struct StylePreset: Identifiable, Sendable {
    public let id: String
    public let name: String
    public let style: LyricStyle

    private init(_ id: String, _ name: String, _ change: (inout LyricStyle) -> Void) {
        var style = LyricStyle()
        change(&style)
        self.id = id; self.name = name; self.style = style
    }

    public static let all: [StylePreset] = [
        StylePreset("karaoke", "Karaoke") { $0.fontSize = 88; $0.outlineWidth = 5 },
        StylePreset("soft-fade", "Soft Fade") {
            $0.highlight = .line; $0.fontFamily = "Playfair Display"; $0.fontWeight = 500; $0.fontSize = 86
            $0.scriptFonts = [.bengali: "Tiro Bangla", .devanagari: "Tiro Devanagari Hindi"]
            $0.activeColor = RGBA(0xFFFFFF); $0.entranceDuration = MediaTime(milliseconds: 600)
        },
        StylePreset("scroll", "Scrolling") {
            $0.layout = .scrolling; $0.highlight = .line; $0.fontFamily = "Montserrat"; $0.fontWeight = 700; $0.fontSize = 70
            $0.alignment = .leading; $0.activeColor = RGBA(0xFFFFFF); $0.inactiveOpacity = 0.35; $0.lineSpacing = 1.1
            $0.scriptFonts = [.bengali: "Baloo Da 2", .devanagari: "Baloo 2"]
        },
        StylePreset("word-pop", "Word by Word") {
            $0.layout = .wordBuild; $0.highlight = .word; $0.entrance = .zoom; $0.fontFamily = "Baloo 2"; $0.fontWeight = 800
            $0.fontSize = 108; $0.scriptFonts = [.bengali: "Baloo Da 2", .devanagari: "Baloo 2"]
            $0.activeColor = RGBA(0x7CF5C4); $0.outlineWidth = 6
        },
        StylePreset("one-word", "One Word") {
            $0.layout = .wordSolo; $0.highlight = .line; $0.entrance = .zoom; $0.fontFamily = "Bebas Neue"; $0.fontWeight = 400
            $0.fontSize = 190; $0.scriptFonts = [.bengali: "Galada", .devanagari: "Yatra One"]; $0.activeColor = RGBA(0xFFFFFF)
        },
        StylePreset("caption", "Caption") {
            $0.highlight = .word; $0.fontFamily = "Hind Siliguri"; $0.fontWeight = 700; $0.fontSize = 60
            $0.scriptFonts = [.bengali: "Hind Siliguri", .devanagari: "Poppins"]
            $0.pillEnabled = true; $0.shadowOpacity = 0; $0.entrance = .none
        },
    ]

    /// This preset's look with the person's own placement kept.
    public func applied(to current: LyricStyle) -> LyricStyle {
        var result = style
        result.positionX = current.positionX; result.positionY = current.positionY; result.maxWidth = current.maxWidth
        return result
    }
}
