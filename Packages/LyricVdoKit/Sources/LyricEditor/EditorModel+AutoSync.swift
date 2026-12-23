import Foundation
import LyricCore

extension EditorModel {
    public var canAutoSync: Bool { project.song.flatMap { mediaURLs[$0.mediaID] } != nil && !autoSync.isRunning }

    /// Listens to the song for the lyrics, or for words to start from when there are none.
    public func beginAutoSync() {
        commitDrafts()
        guard let song = project.song, let url = mediaURLs[song.mediaID], let language = autoSync.language(for: project.lyrics) else { return }
        endSync()
        autoSync.start(url: url, lines: project.lyrics, language: language)
    }

    /// Uses the suggested times as one change, which Undo takes back.
    public func useSuggestions(replacing: Bool) {
        switch autoSync.state {
        case .suggested(let suggestions, _):
            edit("Auto Sync") { $0.apply(suggestions, replacing: replacing) }
        case .drafted(let lines, let suggestions):
            guard project.lyrics.isEmpty else { break }
            edit("Draft Lyrics from Song") { p in
                p.lyrics = lines
                p.apply(suggestions, replacing: true)
                for index in p.lyrics.indices { p.lyrics[index].needsReview = true }
            }
        default: return
        }
        autoSync.discard()
        if let first = project.lyrics.first(where: \.needsReview) { selection = .lines([first.id]) }
    }

    /// Selects the next line whose suggested time should be checked.
    public func selectNextToReview() {
        let after = orderedSelection.last.flatMap { project.lineIndex($0.id) }.map { $0 + 1 } ?? 0
        guard let line = project.lyrics[after...].first(where: \.needsReview) ?? project.lyrics.first(where: \.needsReview) else { return }
        select(line: line.id, toggling: false, extending: false)
    }
}
