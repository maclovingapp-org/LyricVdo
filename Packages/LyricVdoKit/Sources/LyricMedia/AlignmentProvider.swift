import Foundation
import LyricCore

/// Something that can listen to a song on this Mac and say which words it heard and when.
public protocol AlignmentProvider: Sendable {
    /// Languages it can listen for on this Mac, downloaded or not.
    func languages() async -> [SpeechLanguage]
    /// Gets ready, downloading a model if this Mac doesn't have it.
    func prepare(_ language: SpeechLanguage, progress: @escaping @Sendable (Double) -> Void) async throws
    func listen(to url: URL, language: SpeechLanguage, progress: @escaping @Sendable (Double) -> Void) async throws -> [HeardWord]
}
