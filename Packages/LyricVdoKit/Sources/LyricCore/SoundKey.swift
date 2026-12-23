import Foundation

/// A rough spelling of how a word sounds, so “আকাশে” can be matched with “akase”. Only used for comparing;
/// it never reaches the lyrics.
struct SoundKey: Hashable, Sendable {
    let letters: [UInt8]
    let consonants: [UInt8]

    init(_ text: String) {
        let isLatin = !text.unicodeScalars.contains { $0.properties.isAlphabetic && $0.value > 0x24F }
        let latin = (text.applyingTransform(.toLatin, reverse: false) ?? text)
            .folding(options: [.diacriticInsensitive, .caseInsensitive, .widthInsensitive], locale: Locale(identifier: "en_US_POSIX"))
        letters = latin.lowercased().utf8.filter { (97...122).contains($0) || (48...57).contains($0) }
        consonants = Self.consonants(in: letters, isLatin: isLatin)
    }
    private init(letters: [UInt8], consonants: [UInt8]) { self.letters = letters; self.consonants = consonants }

    static func + (left: SoundKey, right: SoundKey) -> SoundKey {
        SoundKey(letters: left.letters + right.letters, consonants: left.consonants + right.consonants)
    }

    /// 0 for nothing in common, 1 for the same sound.
    func similarity(to other: SoundKey) -> Double {
        let spelling = Self.similarity(letters, other.letters)
        guard !consonants.isEmpty, !other.consonants.isEmpty else { return spelling }
        return max(spelling, 0.35 * spelling + 0.65 * Self.similarity(consonants, other.consonants))
    }

    /// Vowels and breath sounds vary most between spellings, so they are left out, and letters that stand for
    /// nearly the same sound become one.
    private static func consonants(in letters: [UInt8], isLatin: Bool) -> [UInt8] {
        var result: [UInt8] = []
        for (index, letter) in letters.enumerated() {
            let next = index + 1 < letters.count ? letters[index + 1] : 0
            let sound: UInt8?
            switch UnicodeScalar(letter) {
            case "a", "e", "i", "o", "u": sound = nil
            case "h": sound = index == 0 ? letter : nil
            case "y": sound = index == 0 ? UInt8(ascii: "j") : nil
            case "z": sound = UInt8(ascii: "j")
            case "v", "w": sound = UInt8(ascii: "b")
            case "f": sound = UInt8(ascii: "p")
            case "q": sound = UInt8(ascii: "k")
            case "m": sound = UInt8(ascii: "n")
            // In transliterated text “c” is the sound of “ch”. In English it is usually “k”.
            case "c": sound = isLatin && next != UInt8(ascii: "h") ? UInt8(ascii: "k") : UInt8(ascii: "c")
            default: sound = letter
            }
            if let sound, result.last != sound { result.append(sound) }
        }
        return result
    }

    private static func similarity(_ a: [UInt8], _ b: [UInt8]) -> Double {
        guard !a.isEmpty, !b.isEmpty else { return 0 }
        var row = Array(0...b.count)
        for i in a.indices {
            var diagonal = row[0]
            row[0] = i + 1
            for j in b.indices {
                let above = row[j + 1]
                row[j + 1] = min(above + 1, row[j] + 1, diagonal + (a[i] == b[j] ? 0 : 1))
                diagonal = above
            }
        }
        return 1 - Double(row[b.count]) / Double(max(a.count, b.count))
    }
}
