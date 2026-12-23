import Foundation

public enum SpeechError: LocalizedError, Equatable {
    case modelUnavailable(String), listeningFailed, nothingMatched, nothingHeard
    public var errorDescription: String? {
        switch self {
        case .modelUnavailable(let name): "The speech model for \(name) could not be downloaded."
        case .listeningFailed: "macOS could not listen to this song."
        case .nothingMatched: "None of the lyrics could be found in the song."
        case .nothingHeard: "No words were heard in the song."
        }
    }
    public var recoverySuggestion: String? {
        switch self {
        case .modelUnavailable: "Check the internet connection and free space, then try again. Tapping along works without a model."
        case .listeningFailed: "Try again, or tap along with the song instead."
        case .nothingMatched, .nothingHeard: "Check the language. Loud music can hide the words; a vocals-only copy of the song may work better. Tapping along always works."
        }
    }
}
