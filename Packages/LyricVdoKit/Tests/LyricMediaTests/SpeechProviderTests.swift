import Foundation
@testable import LyricMedia
import Testing

struct SpeechProviderTests {
    private func release(_ wanted: String, from reserved: [String], limit: Int) -> String? {
        AppleSpeechProvider.localeToRelease(for: Locale(identifier: wanted), reserved: reserved.map(Locale.init(identifier:)), limit: limit)?.identifier
    }

    @Test func givesUpALanguageOnlyWhenItMust() {
        #expect(release("bn_IN", from: ["hi_IN"], limit: 2) == nil)
        #expect(release("bn_IN", from: ["bn-IN", "hi_IN"], limit: 2) == nil)
        #expect(release("bn_IN", from: ["bn-Beng-IN", "hi_IN"], limit: 2) == nil)
        #expect(release("bn_IN", from: ["hi_IN", "en_US"], limit: 2) == "hi_IN")
        #expect(release("en_US", from: ["en_GB", "hi_IN"], limit: 2) == "hi_IN")
        #expect(release("en_US", from: ["en_GB"], limit: 1) == "en_GB")
    }
}
