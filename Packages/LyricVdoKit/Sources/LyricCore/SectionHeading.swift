import Foundation

/// Rows such as [Verse 1] or [Guitar Solo], which lyric sites and song makers put between the words. They are not sung.
enum SectionHeading {
    private static let sections: Set<String> = [
        "verse", "chorus", "prechorus", "postchorus", "bridge", "intro", "outro", "hook", "refrain", "interlude", "instrumental",
        "solo", "break", "breakdown", "drop", "buildup", "coda", "end", "ending",
        "কোরাস", "ভার্স", "স্থায়ী", "অন্তরা", "সঞ্চারী", "আভোগ", "মুখড়া", "मुखड़ा", "अंतरा", "अन्तरा", "स्थायी", "कोरस",
    ]
    /// Words that may stand beside a section's name.
    private static let extras: Set<String> = [
        "pre", "post", "first", "second", "third", "final", "last", "repeat", "reprise", "double", "half", "short", "long", "big",
        "guitar", "piano", "flute", "drum", "bass", "violin", "sitar", "tabla", "sarangi", "harmonium", "vocal", "fade", "out",
        "i", "ii", "iii", "iv", "v", "vi", "a", "b", "c", "x2", "x3", "x4", "2x", "3x", "4x",
    ]

    /// True only for a whole row in square brackets that names a section and says nothing else before a colon. Any other
    /// row could be words someone wants to show, so it stays.
    static func matches(_ row: some StringProtocol) -> Bool {
        let trimmed = row.trimmingCharacters(in: .whitespaces)
        guard trimmed.count > 2, trimmed.first == "[", trimmed.last == "]" else { return false }
        let inside = trimmed.dropFirst().dropLast()
        guard !inside.contains(where: { $0 == "[" || $0 == "]" }) else { return false }
        // Details after a colon, as in [Verse 1: Both].
        let name = inside.prefix { $0 != ":" }.lowercased()
        let words = name.split { $0.isWhitespace || $0 == "-" || $0 == "–" }.map(String.init)
        return words.contains(where: sections.contains)
            && words.allSatisfy { sections.contains($0) || extras.contains($0) || $0.allSatisfy(\.isNumber) }
    }
}
