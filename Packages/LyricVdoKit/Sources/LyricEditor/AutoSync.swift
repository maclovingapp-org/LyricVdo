import Foundation
import LyricCore
import LyricMedia
import Observation

/// Listens to the song and keeps the suggested times until someone uses or discards them. It never edits the project.
@MainActor @Observable
public final class AutoSync {
    public enum State: Equatable, Sendable {
        case idle
        case downloading(Double)
        case listening(Double)
        /// Times for typed lyrics.
        case suggested([TimingSuggestion], of: Int)
        /// Lines written from what was heard, for a project without lyrics.
        case drafted([LyricLine], [TimingSuggestion])
        case failed(title: String, advice: String)
    }
    public private(set) var state = State.idle
    public private(set) var languages: [SpeechLanguage] = []
    public private(set) var hasLoadedLanguages = false
    /// Nil picks one from the lyrics.
    public var chosen: SpeechLanguage.ID?
    @ObservationIgnored private let provider: any AlignmentProvider
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var run = 0

    public init(provider: any AlignmentProvider = AppleSpeechProvider()) { self.provider = provider }

    public var isRunning: Bool {
        switch state {
        case .downloading, .listening: true
        default: false
        }
    }

    public func loadLanguages() async {
        let found = await provider.languages()
        languages = found.sorted { $0.name().localizedStandardCompare($1.name()) == .orderedAscending }
        hasLoadedLanguages = true
    }
    public func language(for lines: [LyricLine]) -> SpeechLanguage? {
        languages.first { $0.id == chosen } ?? SpeechLanguage.best(for: lines, in: languages)
    }

    public func start(url: URL, lines: [LyricLine], language: SpeechLanguage) {
        guard !isRunning else { return }
        run += 1
        let id = run
        state = language.isInstalled ? .listening(0) : .downloading(0)
        task = Task { [weak self, provider] in
            do {
                try await provider.prepare(language) { value in Task { @MainActor in self?.report(value, downloading: true, run: id) } }
                try Task.checkCancellation()
                self?.finish(.listening(0), run: id)
                let heard = try await provider.listen(to: url, language: language) { value in Task { @MainActor in self?.report(value, downloading: false, run: id) } }
                guard !heard.isEmpty else { throw SpeechError.nothingHeard }
                let written = lines.isEmpty ? LyricAligner.draftLines(from: heard) : lines
                let suggestions = try await Self.align(written, heard)
                guard !suggestions.isEmpty else { throw SpeechError.nothingMatched }
                self?.finish(lines.isEmpty ? .drafted(written, suggestions) : .suggested(suggestions, of: lines.count), run: id)
            } catch is CancellationError {
                self?.finish(.idle, run: id)
            } catch {
                let alert = EditorAlert(error)
                self?.finish(.failed(title: alert.title, advice: alert.message), run: id)
            }
            await self?.loadLanguages()
        }
    }

    @concurrent private static func align(_ lines: [LyricLine], _ heard: [HeardWord]) async throws -> [TimingSuggestion] {
        try LyricAligner.suggestions(for: lines, heard: heard)
    }
    private func finish(_ next: State, run id: Int) { if id == run, isRunning { state = next } }
    private func report(_ value: Double, downloading: Bool, run id: Int) {
        guard id == run else { return }
        switch state {
        case .downloading(let shown) where downloading && value > shown: state = .downloading(value)
        case .listening(let shown) where !downloading && value > shown: state = .listening(value)
        default: break
        }
    }

    /// Stops listening, or drops suggestions nobody used.
    public func discard() {
        run += 1
        task?.cancel()
        state = .idle
    }
    public func wait() async { await task?.value }
}
