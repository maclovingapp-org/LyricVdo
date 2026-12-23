import AVFoundation
import LyricCore
import Speech

/// Listens with the speech models built into macOS. The song never leaves this Mac.
public struct AppleSpeechProvider: AlignmentProvider {
    public init() {}

    public func languages() async -> [SpeechLanguage] {
        guard SpeechTranscriber.isAvailable else { return [] }
        let installed = Set(await SpeechTranscriber.installedLocales.map(\.identifier))
        return await SpeechTranscriber.supportedLocales.map { SpeechLanguage(id: $0.identifier, isInstalled: installed.contains($0.identifier)) }
    }

    private func transcriber(_ language: SpeechLanguage) -> SpeechTranscriber {
        SpeechTranscriber(locale: Locale(identifier: language.id), transcriptionOptions: [], reportingOptions: [],
                          attributeOptions: [.audioTimeRange, .transcriptionConfidence])
    }

    /// macOS lets each app keep only a few languages. It may list one in another form than it was asked for, so this
    /// compares languages and regions, and gives up a different language before another region of the same one.
    static func localeToRelease(for wanted: Locale, reserved: [Locale], limit: Int) -> Locale? {
        func isWanted(_ locale: Locale) -> Bool { locale.language.languageCode == wanted.language.languageCode && locale.region == wanted.region }
        guard reserved.count >= limit, !reserved.contains(where: isWanted) else { return nil }
        return reserved.first { $0.language.languageCode != wanted.language.languageCode } ?? reserved.first
    }

    public func prepare(_ language: SpeechLanguage, progress: @escaping @Sendable (Double) -> Void) async throws {
        do {
            if let extra = Self.localeToRelease(for: Locale(identifier: language.id), reserved: await AssetInventory.reservedLocales, limit: AssetInventory.maximumReservedLocales) {
                await AssetInventory.release(reservedLocale: extra)
            }
            guard let request = try await AssetInventory.assetInstallationRequest(supporting: [transcriber(language)]) else { return }
            let watcher = Task {
                while !Task.isCancelled {
                    progress(request.progress.fractionCompleted)
                    try await Task.sleep(for: .milliseconds(250))
                }
            }
            defer { watcher.cancel() }
            try await withTaskCancellationHandler { try await request.downloadAndInstall() } onCancel: { request.progress.cancel() }
            try Task.checkCancellation()
        } catch {
            if Task.isCancelled { throw CancellationError() }
            throw SpeechError.modelUnavailable(language.name())
        }
    }

    public func listen(to url: URL, language: SpeechLanguage, progress: @escaping @Sendable (Double) -> Void) async throws -> [HeardWord] {
        guard let file = try? AVAudioFile(forReading: url), file.length > 0 else { throw MediaError.unsupportedAudio(url.lastPathComponent) }
        let duration = Double(file.length) / file.processingFormat.sampleRate
        let transcriber = transcriber(language)
        let analyzer = SpeechAnalyzer(modules: [transcriber])
        let reader = Task {
            var words: [HeardWord] = []
            for try await result in transcriber.results {
                for run in result.text.runs {
                    guard let range = run.audioTimeRange else { continue }
                    words.append(HeardWord(text: String(result.text[run.range].characters), start: MediaTime(seconds: range.start.seconds),
                                           end: MediaTime(seconds: range.end.seconds), confidence: run.transcriptionConfidence ?? 0.5))
                }
                progress(min(1, result.range.end.seconds / duration))
            }
            return words
        }
        do {
            return try await withTaskCancellationHandler {
                if let end = try await analyzer.analyzeSequence(from: file) { try await analyzer.finalizeAndFinish(through: end) }
                else { await analyzer.cancelAndFinishNow() }
                let words = try await reader.value
                try Task.checkCancellation()
                return words
            } onCancel: {
                reader.cancel()
                Task { await analyzer.cancelAndFinishNow() }
            }
        } catch {
            reader.cancel()
            if Task.isCancelled { throw CancellationError() }
            await analyzer.cancelAndFinishNow()
            throw SpeechError.listeningFailed
        }
    }
}
