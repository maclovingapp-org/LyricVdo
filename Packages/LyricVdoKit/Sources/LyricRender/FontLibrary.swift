import AppKit
import CoreText
import LyricCore

/// Finds fonts by family and weight, including the ones that ship with the app.
public enum FontLibrary {
    /// The system font, spelled as an empty family name.
    public static let systemFamily = ""

    /// Families that ship with LyricVdo, in the order the font menu shows them.
    public static let bundledFamilies = [
        "Poppins", "Montserrat", "Playfair Display", "Bebas Neue",
        "Hind Siliguri", "Baloo Da 2", "Tiro Bangla", "Galada",
        "Baloo 2", "Tiro Devanagari Hindi", "Kalam", "Yatra One",
    ]

    /// Makes the bundled fonts available to this process only. Safe to call more than once.
    public static func registerBundledFonts() { _ = registration }

    private static let registration: Bool = {
        guard let folder = Bundle.module.url(forResource: "Fonts", withExtension: nil),
              let files = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) else { return false }
        for url in files where url.pathExtension == "ttf" { CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil) }
        return true
    }()

    public static var licenceFolder: URL? { Bundle.module.url(forResource: "Fonts", withExtension: nil) }

    public static func isAvailable(_ family: String) -> Bool {
        registerBundledFonts()
        return family == systemFamily || !members(of: family).isEmpty
    }

    private static func members(of family: String) -> [CTFontDescriptor] {
        let query = CTFontDescriptorCreateWithAttributes([kCTFontFamilyNameAttribute: family] as CFDictionary)
        let found = CTFontDescriptorCreateMatchingFontDescriptors(query, NSSet(object: kCTFontFamilyNameAttribute)) as? [CTFontDescriptor]
        return found ?? []
    }

    /// The closest member of a family to a CSS weight. A missing family falls back to the system font.
    public static func font(family: String, weight: Int, size: CGFloat) -> CTFont {
        registerBundledFonts()
        let system = { NSFont.systemFont(ofSize: size, weight: NSFont.Weight(trait(forWeight: weight))) as CTFont }
        guard family != systemFamily else { return system() }
        let target = trait(forWeight: weight)
        var best: (descriptor: CTFontDescriptor, distance: CGFloat)?
        for member in members(of: family) {
            let traits = CTFontDescriptorCopyAttribute(member, kCTFontTraitsAttribute) as? [CFString: Any]
            let symbolic = (traits?[kCTFontSymbolicTrait] as? NSNumber)?.uint32Value ?? 0
            let value = (traits?[kCTFontWeightTrait] as? NSNumber).map { CGFloat($0.doubleValue) } ?? 0
            let distance = abs(value - target) + (symbolic & CTFontSymbolicTraits.traitItalic.rawValue != 0 ? 10 : 0)
            if best == nil || distance < best!.distance { best = (member, distance) }
        }
        guard let best else { return system() }
        let font = CTFontCreateWithFontDescriptor(best.descriptor, size, nil)
        let axes = CTFontCopyVariationAxes(font) as? [[CFString: Any]] ?? []
        let weightTag = 0x7767_6874 // 'wght'
        guard let axis = axes.first(where: { ($0[kCTFontVariationAxisIdentifierKey] as? Int) == weightTag }),
              let low = axis[kCTFontVariationAxisMinimumValueKey] as? Double,
              let high = axis[kCTFontVariationAxisMaximumValueKey] as? Double else { return font }
        let variation = [kCTFontVariationAttribute: [weightTag: min(high, max(low, Double(weight)))]]
        return CTFontCreateCopyWithAttributes(font, size, nil, CTFontDescriptorCreateWithAttributes(variation as CFDictionary))
    }

    private static func trait(forWeight weight: Int) -> CGFloat {
        let stops: [(Int, CGFloat)] = [(100, -0.8), (200, -0.6), (300, -0.4), (400, 0), (500, 0.23), (600, 0.3), (700, 0.4), (800, 0.56), (900, 0.62)]
        return stops.min { abs($0.0 - weight) < abs($1.0 - weight) }!.1
    }

    /// Characters in `text` that no installed font can draw with this style.
    public static func missingCharacters(in text: String, style: LyricStyle) -> [Character] {
        let string = StyledText.attributed(text, style: style, size: 20, language: nil)
        let line = CTLineCreateWithAttributedString(string)
        var missing: [Character] = []
        for run in CTLineGetGlyphRuns(line) as? [CTRun] ?? [] {
            let font = StyledText.font(of: run)
            let isLastResort = (CTFontCopyPostScriptName(font) as String).contains("LastResort")
            let count = CTRunGetGlyphCount(run)
            var glyphs = [CGGlyph](repeating: 0, count: count)
            var indices = [CFIndex](repeating: 0, count: count)
            CTRunGetGlyphs(run, CFRange(), &glyphs)
            CTRunGetStringIndices(run, CFRange(), &indices)
            for i in 0..<count where isLastResort || glyphs[i] == 0 {
                let range = (text as NSString).rangeOfComposedCharacterSequence(at: indices[i])
                if let character = (text as NSString).substring(with: range).first, !character.isWhitespace, !missing.contains(character) {
                    missing.append(character)
                }
            }
        }
        return missing
    }
}

/// Turns lyric text into an attributed string with the right font for each script.
enum StyledText {
    static func attributed(_ text: String, style: LyricStyle, size: CGFloat, language: String?) -> NSAttributedString {
        let main = FontLibrary.font(family: style.fontFamily, weight: style.fontWeight, size: size)
        var fonts: [ScriptGroup: CTFont] = [:]
        for (group, family) in style.scriptFonts where family != FontLibrary.systemFamily && FontLibrary.isAvailable(family) {
            fonts[group] = FontLibrary.font(family: family, weight: style.fontWeight, size: size)
        }
        var writingDirection = CTWritingDirection.natural
        let paragraph = withUnsafeBytes(of: &writingDirection) { bytes in
            let settings = [CTParagraphStyleSetting(spec: .baseWritingDirection, valueSize: bytes.count, value: bytes.baseAddress!)]
            return CTParagraphStyleCreate(settings, 1)
        }
        var base: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): main,
            NSAttributedString.Key(kCTParagraphStyleAttributeName as String): paragraph,
        ]
        if let language { base[NSAttributedString.Key(kCTLanguageAttributeName as String)] = language }
        let result = NSMutableAttributedString(string: text, attributes: base)

        var offset = 0
        var current: ScriptGroup?
        for character in text {
            let length = character.utf16.count
            let joined: Bool
            switch script(of: character) {
            case .group(let group): current = group; joined = true
            case .shared: joined = current != nil
            case .other: current = nil; joined = false
            }
            let range = NSRange(location: offset, length: length)
            if joined, let current, let font = fonts[current] {
                result.addAttribute(NSAttributedString.Key(kCTFontAttributeName as String), value: font, range: range)
            }
            // Spacing letters apart would break the headline of Bengali and Hindi and the joins of Arabic.
            if !joined, style.tracking != 0 {
                result.addAttribute(NSAttributedString.Key(kCTKernAttributeName as String), value: style.tracking / 1000 * size, range: range)
            }
            offset += length
        }
        return result
    }

    private enum Script { case group(ScriptGroup), shared, other }
    private static func script(of character: Character) -> Script {
        for scalar in character.unicodeScalars {
            switch scalar.value {
            case 0x0980...0x09FF: return .group(.bengali)
            case 0x0964, 0x0965: return .shared // danda, used by both
            case 0x0900...0x097F, 0xA8E0...0xA8FF, 0x1CD0...0x1CFF: return .group(.devanagari)
            case 0x0600...0x06FF, 0x0750...0x077F, 0x08A0...0x08FF, 0xFB50...0xFDFF, 0xFE70...0xFEFE: return .group(.arabic)
            case 0x200C, 0x200D: return .shared
            default: continue
            }
        }
        return .other
    }

    static func font(of run: CTRun) -> CTFont {
        (CTRunGetAttributes(run) as NSDictionary)[kCTFontAttributeName as String] as! CTFont
    }
}
