import Foundation

public enum ProjectFileError: LocalizedError, Equatable {
    case newerVersion, damaged
    public var errorDescription: String? {
        switch self {
        case .newerVersion: "This project was made with a newer version of LyricVdo."
        case .damaged: "The project file is damaged."
        }
    }
    public var recoverySuggestion: String? {
        switch self {
        case .newerVersion: "Update LyricVdo, then open the project again."
        case .damaged: "Restore an earlier copy from a backup, or use File > Revert To in another copy of the project."
        }
    }
}

/// Reads and writes `project.json`, and upgrades older versions.
public enum ProjectFile {
    public static let manifestName = "project.json"
    public static let previousName = "project.previous.json"
    public static let mediaFolder = "Media"
    public static let cacheFolder = "Cache"
    public static let backupFolder = "Backups"

    public struct Loaded: Sendable {
        public var project: Project
        /// The manifest as it was before an upgrade, kept in the package as a backup.
        public var upgradedFrom: (version: Int, data: Data)?
    }

    public typealias Migration = @Sendable (inout [String: Any]) throws -> Void
    /// `migrations[n]` turns version n into n + 1.
    public static let migrations: [Int: Migration] = [:]

    public static func encode(_ project: Project) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(project)
    }

    public static func decode(_ data: Data) throws -> Loaded { try decode(data, current: Project.currentSchema, migrations: migrations) }

    static func decode(_ data: Data, current: Int, migrations: [Int: Migration]) throws -> Loaded {
        guard var object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let version = object["schemaVersion"] as? Int else { throw ProjectFileError.damaged }
        guard version <= current else { throw ProjectFileError.newerVersion }
        var source = data
        if version < current {
            for step in version..<current {
                guard let migrate = migrations[step] else { throw ProjectFileError.damaged }
                try migrate(&object)
                object["schemaVersion"] = step + 1
            }
            source = try JSONSerialization.data(withJSONObject: object)
        }
        guard var project = try? JSONDecoder().decode(Project.self, from: source) else { throw ProjectFileError.damaged }
        project.repair()
        return Loaded(project: project, upgradedFrom: version < current ? (version, data) : nil)
    }
}

extension Project {
    /// Makes sure values that code relies on are in range, whatever the file said.
    mutating func repair() {
        func keep(_ value: inout Double, _ range: ClosedRange<Double>) { value = min(range.upperBound, max(range.lowerBound, value)) }
        func keep(_ color: inout RGBA) {
            keep(&color.red, 0...1); keep(&color.green, 0...1); keep(&color.blue, 0...1); keep(&color.alpha, 0...1)
        }
        canvas = Canvas(width: canvas.width, height: canvas.height)
        export.shortSide = min(8192, max(64, export.shortSide))
        var seen = Set<UUID>()
        for index in lyrics.indices {
            if !seen.insert(lyrics[index].id).inserted { lyrics[index].id = UUID() }
            lyrics[index].validateWords()
        }
        let known = Set(media.map(\.id))
        background.pictures.removeAll { !known.contains($0.mediaID) }
        for index in background.pictures.indices {
            background.pictures[index].duration = max(Picture.minimumDuration, background.pictures[index].duration)
            background.pictures[index].transitionDuration = max(.zero, background.pictures[index].transitionDuration)
            keep(&background.pictures[index].zoom, 0.1...20)
            keep(&background.pictures[index].focusX, -1...1); keep(&background.pictures[index].focusY, -1...1)
            keep(&background.pictures[index].motionAmount, 0...2)
            keep(&background.pictures[index].blur, 0...500)
            keep(&background.pictures[index].opacity, 0...1)
        }
        switch background.fill {
        case .solid(var color): keep(&color); background.fill = .solid(color)
        case .gradient(var a, var b, var angle): keep(&a); keep(&b); keep(&angle, -3600...3600); background.fill = .gradient(a, b, angle: angle)
        }
        keep(&background.tint); keep(&background.tintOpacity, 0...1)
        if let song, !known.contains(song.mediaID) { self.song = nil }
        if var fixed = song {
            fixed.sourceDuration = max(.zero, fixed.sourceDuration)
            fixed.trimStart = fixed.trimStart.clamped(.zero, fixed.sourceDuration)
            fixed.trimEnd = fixed.trimEnd.clamped(fixed.trimStart, fixed.sourceDuration)
            fixed.offset = max(.zero, fixed.offset)
            fixed.fadeIn = max(.zero, fixed.fadeIn); fixed.fadeOut = max(.zero, fixed.fadeOut)
            song = fixed
        }
        for index in cards.indices { cards[index].duration = max(.zero, cards[index].duration) }
        silentDuration = max(.zero, silentDuration); tail = max(.zero, tail)
        style.entranceDuration = max(.zero, style.entranceDuration)
        style.fontWeight = min(1000, max(1, style.fontWeight))
        keep(&style.tracking, -500...500); keep(&style.lineSpacing, 0.1...10)
        keep(&style.inactiveOpacity, 0...1); keep(&style.shadowOpacity, 0...1); keep(&style.pillOpacity, 0...1)
        keep(&style.outlineWidth, 0...200); keep(&style.shadowRadius, 0...500); keep(&style.shadowOffset, -500...500)
        keep(&style.pillPadding, 0...1000); keep(&style.pillRadius, 0...1000)
        keep(&style.positionX, -2...3); keep(&style.positionY, -2...3)
        keep(&style.activeColor); keep(&style.upcomingColor); keep(&style.outlineColor); keep(&style.shadowColor); keep(&style.pillColor)
        style.fontSize = style.fontSize.isFinite ? min(600, max(8, style.fontSize)) : 84
        style.maxWidth = style.maxWidth.isFinite ? min(1, max(0.1, style.maxWidth)) : 0.84
        style.visibleLines = min(11, max(1, style.visibleLines))
    }
}
