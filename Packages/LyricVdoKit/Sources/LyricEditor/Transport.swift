import AVFoundation
import LyricCore
import LyricMedia
import Observation

/// Plays the song and knows what time it is in the video. Keeps time on its own where there is no song.
@MainActor @Observable
public final class Transport {
    public private(set) var time = MediaTime.zero
    public private(set) var isPlaying = false
    public private(set) var duration = MediaTime(seconds: 30)
    public var loop: Range<MediaTime>?
    public var rate = 1.0 { didSet { if isPlaying { startClock(at: time) } } }
    public static let rates = [0.5, 0.75, 1, 1.25, 1.5]

    @ObservationIgnored private let player = AVPlayer()
    @ObservationIgnored private var songEnd = MediaTime.zero
    @ObservationIgnored private var clockStart: (time: MediaTime, at: ContinuousClock.Instant)?
    @ObservationIgnored private let clock = ContinuousClock()
    /// The player reports its old time until a seek lands.
    @ObservationIgnored private var seeking = 0

    public init() {
        player.actionAtItemEnd = .pause
        player.automaticallyWaitsToMinimizeStalling = false
    }

    public func setDuration(_ duration: MediaTime) {
        self.duration = duration
        if time > duration { seek(to: duration) }
    }

    public var hasSong: Bool { player.currentItem != nil }

    /// Swaps in a new song without losing the place.
    public func load(_ composition: SongComposition?) {
        if let composition {
            let item = AVPlayerItem(asset: composition.asset)
            item.audioMix = composition.mix
            item.audioTimePitchAlgorithm = .spectral
            songEnd = MediaTime(seconds: composition.asset.duration.seconds)
            player.replaceCurrentItem(with: item)
        } else {
            songEnd = .zero
            player.replaceCurrentItem(with: nil)
        }
        seek(to: time)
    }

    public func toggle() { isPlaying ? pause() : play() }

    public func play() {
        if let loop, !(loop.contains(time)) { seek(to: loop.lowerBound) }
        else if time >= duration { seek(to: .zero) }
        isPlaying = true
        startClock(at: time)
    }

    public func pause() {
        guard isPlaying else { return }
        tick()
        isPlaying = false
        clockStart = nil
        player.pause()
    }

    public func seek(to target: MediaTime) {
        time = target.clamped(.zero, duration)
        if isPlaying { startClock(at: time) } else { seekPlayer(to: time) }
    }

    private func seekPlayer(to time: MediaTime) {
        guard player.currentItem != nil else { return }
        seeking += 1
        player.seek(to: min(time, songEnd).cmTime, toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] _ in
            Task { @MainActor in self?.seeking -= 1 }
        }
    }

    private func startClock(at time: MediaTime) {
        clockStart = (time, clock.now)
        if player.currentItem != nil, time < songEnd {
            seekPlayer(to: time)
            player.rate = Float(rate)
        } else { player.pause() }
    }

    /// Reads the time. Call once for each screen refresh while playing, and before using `time` for a tap.
    public func tick() {
        guard isPlaying, let start = clockStart else { return }
        let own = MediaTime(seconds: start.time.seconds + (start.at.duration(to: clock.now) / .seconds(1)) * rate)
        var now = own
        if player.currentItem != nil, start.time < songEnd {
            let heard = MediaTime(seconds: player.currentTime().seconds)
            if seeking > 0 { now = time }
            else if heard < songEnd - MediaTime(milliseconds: 30), player.timeControlStatus != .paused {
                // Follow the sound, so words change with what is heard.
                now = max(time, heard)
                clockStart = (now, clock.now)
            }
        }
        if let loop, now >= loop.upperBound { time = loop.lowerBound; startClock(at: time); return }
        if now >= duration {
            time = duration
            isPlaying = false; clockStart = nil
            player.pause()
            return
        }
        time = now
    }
}
