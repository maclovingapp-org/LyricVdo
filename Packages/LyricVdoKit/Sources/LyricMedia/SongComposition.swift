import AVFoundation
import LyricCore

extension MediaTime {
    public var cmTime: CMTime { CMTime(value: microseconds, timescale: 1_000_000) }
}

/// The song as it sounds in the video: placed, trimmed and faded. Playback and export share it.
public struct SongComposition: @unchecked Sendable {
    // Safe to share: neither object is changed after `make` returns.
    public let asset: AVComposition
    public let mix: AVAudioMix

    static func asset(_ url: URL) -> AVURLAsset {
        AVURLAsset(url: url, options: [AVURLAssetPreferPreciseDurationAndTimingKey: true])
    }

    public static func make(song: Song, url: URL) async throws -> SongComposition {
        let source = Self.asset(url)
        guard let track = try await source.loadTracks(withMediaType: .audio).first else { throw MediaError.noAudioTrack(url.lastPathComponent) }
        let available = try await track.load(.timeRange)
        let composition = AVMutableComposition()
        guard let target = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) else {
            throw MediaError.unsupportedAudio(url.lastPathComponent)
        }
        let wanted = CMTimeRange(start: available.start + song.trimStart.cmTime, duration: song.playedDuration.cmTime)
        try target.insertTimeRange(wanted.intersection(available), of: track, at: .zero)
        if song.offset > .zero { target.insertEmptyTimeRange(CMTimeRange(start: .zero, duration: song.offset.cmTime)) }

        let parameters = AVMutableAudioMixInputParameters(track: target)
        let half = MediaTime(microseconds: song.playedDuration.microseconds / 2)
        let (fadeIn, fadeOut) = (min(song.fadeIn, half), min(song.fadeOut, half))
        if fadeIn > .zero {
            parameters.setVolumeRamp(fromStartVolume: 0, toEndVolume: 1, timeRange: CMTimeRange(start: song.offset.cmTime, duration: fadeIn.cmTime))
        }
        if fadeOut > .zero {
            let end = song.offset + song.playedDuration
            parameters.setVolumeRamp(fromStartVolume: 1, toEndVolume: 0, timeRange: CMTimeRange(start: (end - fadeOut).cmTime, duration: fadeOut.cmTime))
        }
        let mix = AVMutableAudioMix()
        mix.inputParameters = [parameters]
        guard let frozen = composition.copy() as? AVComposition, let frozenMix = mix.copy() as? AVAudioMix else {
            throw MediaError.unsupportedAudio(url.lastPathComponent)
        }
        return SongComposition(asset: frozen, mix: frozenMix)
    }
}
