import Foundation
import LyricCore

/// A language a speech model can listen for.
public struct SpeechLanguage: Hashable, Identifiable, Sendable {
    public var id: String
    public var isInstalled: Bool
    public init(id: String, isInstalled: Bool) { self.id = id; self.isInstalled = isInstalled }

    private var language: String { Locale(identifier: id).language.languageCode?.identifier ?? id }
    public var isMixed: Bool { language == "mul" }
    /// The system writes what it hears in these languages in Latin letters.
    public var writesLatinLetters: Bool { isMixed || (Locale(identifier: id).region?.identifier == "IN" && language != "en") }

    public func name(in locale: Locale = .current) -> String {
        isMixed ? "Indian and English" : locale.localizedString(forIdentifier: id) ?? id
    }

    /// The best language for these lyrics, judged by what was set on the lines and by their script.
    public static func best(for lines: [LyricLine], in available: [SpeechLanguage], preferred: Locale = .current) -> SpeechLanguage? {
        let codes = Set(lines.compactMap { $0.language ?? Self.code(of: $0.text) })
        let indian: Set = ["bn", "hi", "gu", "kn", "ml", "mr", "ne", "or", "pa", "ta", "te"]
        if codes.count > 1, !codes.isDisjoint(with: indian), let mixed = available.first(where: \.isMixed) { return mixed }
        let wanted = codes.count == 1 ? codes.first : codes.sorted().first { code in lines.count { ($0.language ?? Self.code(of: $0.text)) == code } * 2 > lines.count }
        let code = wanted ?? preferred.language.languageCode?.identifier ?? "en"
        let matches = available.filter { $0.language == code }
        return matches.first { $0.id == preferred.identifier } ?? matches.first { $0.isInstalled } ?? matches.first { $0.id.hasSuffix("_US") || $0.id.hasSuffix("_IN") } ?? matches.first
    }

    /// The language a script usually means. Several languages share some scripts, so this is only a first guess.
    private static func code(of text: String) -> String? {
        for scalar in text.unicodeScalars {
            switch scalar.value {
            case 0x0041...0x007A where scalar.properties.isAlphabetic: return "en"
            case 0x0600...0x06FF: return "ur"
            case 0x0900...0x097F: return "hi"
            case 0x0980...0x09FF: return "bn"
            case 0x0A00...0x0A7F: return "pa"
            case 0x0A80...0x0AFF: return "gu"
            case 0x0B00...0x0B7F: return "or"
            case 0x0B80...0x0BFF: return "ta"
            case 0x0C00...0x0C7F: return "te"
            case 0x0C80...0x0CFF: return "kn"
            case 0x0D00...0x0D7F: return "ml"
            case 0x3040...0x30FF: return "ja"
            case 0x4E00...0x9FFF: return "zh"
            case 0xAC00...0xD7AF: return "ko"
            default: continue
            }
        }
        return nil
    }
}
