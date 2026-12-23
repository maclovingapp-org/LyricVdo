import AVFoundation
import LyricCore

public enum MediaError: LocalizedError, Equatable {
    case unsupportedAudio(String), noAudioTrack(String), protectedAudio(String), decodingFailed(String)
    public var errorDescription: String? {
        switch self {
        case .unsupportedAudio(let name): "macOS can’t read “\(name)” as audio."
        case .noAudioTrack(let name): "“\(name)” has no audio in it."
        case .protectedAudio(let name): "“\(name)” is copy protected."
        case .decodingFailed(let name): "The audio in “\(name)” could not be read to the end."
        }
    }
    public var recoverySuggestion: String? {
        switch self {
        case .unsupportedAudio, .decodingFailed: "Convert the song to WAV, AIFF, M4A, MP3 or FLAC, then import it again."
        case .noAudioTrack: "Choose a file that contains a song."
        case .protectedAudio: "Use a copy without protection."
        }
    }
}

/// What the app shows about an imported song.
public struct AudioFile: Equatable, Sendable {
    public var duration: MediaTime
    public var sampleRate: Double
    public var channels: Int
    public var format: String

    public static func inspect(_ url: URL) async throws -> AudioFile {
        let name = url.lastPathComponent
        let asset = SongComposition.asset(url)
        do {
            if try await asset.load(.hasProtectedContent) { throw MediaError.protectedAudio(name) }
            guard let track = try await asset.loadTracks(withMediaType: .audio).first else { throw MediaError.noAudioTrack(name) }
            let (range, descriptions, decodable) = try await track.load(.timeRange, .formatDescriptions, .isDecodable)
            guard decodable, let description = descriptions.first, let stream = description.audioStreamBasicDescription,
                  range.duration.seconds > 0 else { throw MediaError.unsupportedAudio(name) }
            return AudioFile(duration: MediaTime(seconds: range.duration.seconds), sampleRate: stream.mSampleRate,
                             channels: Int(stream.mChannelsPerFrame), format: Self.name(of: stream.mFormatID))
        } catch let error as MediaError { throw error }
        catch is CancellationError { throw CancellationError() }
        catch { throw MediaError.unsupportedAudio(name) }
    }

    private static func name(of id: AudioFormatID) -> String {
        switch id {
        case kAudioFormatLinearPCM: "PCM"
        case kAudioFormatMPEG4AAC, kAudioFormatMPEG4AAC_HE, kAudioFormatMPEG4AAC_HE_V2: "AAC"
        case kAudioFormatMPEGLayer3: "MP3"
        case kAudioFormatAppleLossless: "Apple Lossless"
        case kAudioFormatFLAC: "FLAC"
        case kAudioFormatOpus: "Opus"
        default: "Audio"
        }
    }
}
