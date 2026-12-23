import Foundation

/// Everything a lyric video is made of. A plain value: an edit replaces it, undo puts the old one back.
public struct Project: Codable, Equatable, Sendable {
    public static let currentSchema = 1

    public var schemaVersion = Project.currentSchema
    public var id = UUID()
    public var canvas: Canvas
    public var song: Song?
    public var media: [MediaItem] = []
    public var lyrics: [LyricLine] = []
    public var style = LyricStyle()
    public var background = Background()
    public var cards: [TextCard] = []
    public var markers: [Marker] = []
    public var export = ExportSettings()
    /// Length of the video when there is no song, and extra time kept after the song ends.
    public var silentDuration = MediaTime(seconds: 30)
    public var tail = MediaTime.zero

    public init(canvas: Canvas = .landscape) { self.canvas = canvas }

    public var duration: MediaTime {
        guard let song else { return max(silentDuration, MediaTime(milliseconds: 500)) }
        return max(song.offset + song.playedDuration + tail, MediaTime(milliseconds: 500))
    }
    public func mediaItem(_ id: UUID) -> MediaItem? { media.first { $0.id == id } }
}

public struct Canvas: Codable, Hashable, Sendable {
    public var width: Int
    public var height: Int
    public init(width: Int, height: Int) {
        // Video encoders need even dimensions.
        self.width = max(64, min(8192, width)) / 2 * 2
        self.height = max(64, min(8192, height)) / 2 * 2
    }
    public static let landscape = Canvas(width: 1920, height: 1080)
    public static let portrait = Canvas(width: 1080, height: 1920)
    public static let square = Canvas(width: 1080, height: 1080)

    public var aspect: Double { Double(width) / Double(height) }
    public var shortSide: Int { min(width, height) }
    /// The same shape with a different short side, so 1080 becomes 2160 for 4K.
    public func scaled(shortSide: Int) -> Canvas {
        let factor = Double(shortSide) / Double(self.shortSide)
        return Canvas(width: Int((Double(width) * factor).rounded()), height: Int((Double(height) * factor).rounded()))
    }
}

/// A file the project uses. The original is never changed.
public struct MediaItem: Codable, Equatable, Identifiable, Sendable {
    public enum Kind: String, Codable, Sendable { case audio, image }
    public enum Storage: Codable, Equatable, Sendable {
        /// A copy inside the project package, under `Media/`.
        case embedded(fileName: String)
        /// The file where it was, found again through a bookmark.
        case linked(bookmark: Data, lastPath: String)
    }
    public var id = UUID()
    public var kind: Kind
    public var name: String
    public var storage: Storage
    public init(id: UUID = UUID(), kind: Kind, name: String, storage: Storage) {
        self.id = id; self.kind = kind; self.name = name; self.storage = storage
    }
}

public struct Song: Codable, Hashable, Sendable {
    public var mediaID: UUID
    /// Full length of the file.
    public var sourceDuration: MediaTime
    /// Where the song begins in the video.
    public var offset = MediaTime.zero
    public var trimStart = MediaTime.zero
    public var trimEnd: MediaTime
    public var fadeIn = MediaTime.zero
    public var fadeOut = MediaTime.zero

    public init(mediaID: UUID, sourceDuration: MediaTime) {
        self.mediaID = mediaID; self.sourceDuration = sourceDuration; trimEnd = sourceDuration
    }
    public var playedDuration: MediaTime { max(.zero, trimEnd - trimStart) }
    public func sourceTime(atVideoTime time: MediaTime) -> MediaTime { time - offset + trimStart }
    public func videoTime(atSourceTime time: MediaTime) -> MediaTime { time - trimStart + offset }
}

public struct Marker: Codable, Hashable, Identifiable, Sendable {
    public enum Kind: String, Codable, Sendable { case beat, section }
    public var id = UUID()
    public var kind: Kind
    public var time: MediaTime
    public var label: String
    public init(kind: Kind, time: MediaTime, label: String = "") { self.kind = kind; self.time = time; self.label = label }
}

/// A title, intro or credit card shown over the background.
public struct TextCard: Codable, Hashable, Identifiable, Sendable {
    public var id = UUID()
    public var heading: String
    public var detail: String
    public var start: MediaTime
    public var duration: MediaTime
    public init(heading: String, detail: String, start: MediaTime, duration: MediaTime) {
        self.heading = heading; self.detail = detail; self.start = start; self.duration = duration
    }
    public var end: MediaTime { start + duration }
}

public struct Background: Codable, Equatable, Sendable {
    public enum Fill: Codable, Equatable, Sendable {
        case solid(RGBA)
        /// `angle` in degrees: 0 runs left to right, 90 runs bottom to top.
        case gradient(RGBA, RGBA, angle: Double)
    }
    public var fill = Fill.gradient(RGBA(0x1B2A49), RGBA(0x0B0F1A), angle: 270)
    /// Pictures play one after another. The last one holds to the end of the video.
    public var pictures: [Picture] = []
    /// A wash over the pictures that keeps lyrics readable.
    public var tint = RGBA(0x000000)
    public var tintOpacity = 0.25
    public init() {}

    /// When each picture starts and ends. The last one reaches at least `videoEnd`.
    public func schedule(videoEnd: MediaTime) -> [(picture: Picture, start: MediaTime, end: MediaTime)] {
        var cursor = MediaTime.zero
        return pictures.enumerated().map { index, picture in
            let start = cursor
            cursor += picture.duration
            return (picture, start, index == pictures.count - 1 ? max(cursor, videoEnd) : cursor)
        }
    }
    /// True when there is nothing to keep: no pictures, or lengths that only came from spacing them evenly.
    public func isEvenlySpaced(over duration: MediaTime) -> Bool {
        var even = self
        even.distributeEvenly(over: duration)
        return zip(pictures, even.pictures).allSatisfy { abs(($0.duration - $1.duration).microseconds) < 1_000 }
    }
    public mutating func distributeEvenly(over duration: MediaTime) {
        guard !pictures.isEmpty else { return }
        let count = Int64(pictures.count)
        for index in pictures.indices {
            let from = duration.microseconds * Int64(index) / count
            let to = duration.microseconds * Int64(index + 1) / count
            pictures[index].duration = max(Picture.minimumDuration, MediaTime(microseconds: to - from))
        }
    }
}

public struct Picture: Codable, Hashable, Identifiable, Sendable {
    public enum Scaling: String, Codable, CaseIterable, Sendable { case fill, fit }
    public enum Motion: String, Codable, CaseIterable, Sendable { case none, zoomIn, zoomOut, panLeft, panRight, panUp, panDown }
    public enum Transition: String, Codable, CaseIterable, Sendable { case cut, dissolve, fadeThroughBlack }
    public static let minimumDuration = MediaTime(milliseconds: 200)

    public var id = UUID()
    public var mediaID: UUID
    public var duration: MediaTime
    public var scaling = Scaling.fill
    public var zoom = 1.0
    /// Which part stays in view when cropped: -1 to 1 on each axis, 0 is the middle, positive is right and up.
    public var focusX = 0.0
    public var focusY = 0.0
    public var motion = Motion.zoomIn
    public var motionAmount = 0.08
    /// Blur radius in points on a 1080-point short side.
    public var blur = 0.0
    public var opacity = 1.0
    /// How this picture replaces the one before it.
    public var transition = Transition.dissolve
    public var transitionDuration = MediaTime(milliseconds: 800)
    public init(mediaID: UUID, duration: MediaTime) { self.mediaID = mediaID; self.duration = duration }
}

public struct ExportSettings: Codable, Equatable, Sendable {
    public enum Codec: String, Codable, CaseIterable, Sendable { case h264, proRes422, proRes422HQ, proRes4444Overlay }
    public enum Quality: String, Codable, CaseIterable, Sendable { case standard, high, maximum }
    public var codec = Codec.h264
    public var shortSide = 1080
    public var frameRate = FrameRate.fps30
    public var quality = Quality.high
    public var includesAudio = true
    public init() {}

    public var isProRes: Bool { codec != .h264 }
    public var fileExtension: String { isProRes ? "mov" : "mp4" }

    /// Average video bits per second. H.264 scales with pixels and frame rate; ProRes uses Apple's published
    /// targets for 1920 x 1080 at 29.97, scaled the same way.
    public func videoBitRate(for canvas: Canvas) -> Double {
        let pixels = Double(canvas.width * canvas.height)
        let rate = Double(frameRate.rawValue)
        switch codec {
        case .h264:
            let bitsPerPixel = switch quality { case .standard: 0.10; case .high: 0.18; case .maximum: 0.32 }
            // Higher frame rates compress better, so they don't need bits in full proportion.
            return pixels * 30 * pow(rate / 30, 0.7) * bitsPerPixel
        case .proRes422: return 147e6 * pixels / 2_073_600 * rate / 29.97
        case .proRes422HQ: return 220e6 * pixels / 2_073_600 * rate / 29.97
        case .proRes4444Overlay: return 330e6 * pixels / 2_073_600 * rate / 29.97
        }
    }
    public var audioBitRate: Double { !includesAudio ? 0 : isProRes ? 48_000 * 24 * 2 : 256_000 }
    public func estimatedBytes(for canvas: Canvas, duration: MediaTime) -> Int64 {
        Int64((videoBitRate(for: canvas) + audioBitRate) / 8 * max(0, duration.seconds))
    }
}
