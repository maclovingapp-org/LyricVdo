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
        canvas = Canvas(width: canvas.width, height: canvas.height)
        var seen = Set<UUID>()
        for index in lyrics.indices {
            if !seen.insert(lyrics[index].id).inserted { lyrics[index].id = UUID() }
            lyrics[index].validateWords()
        }
        let known = Set(media.map(\.id))
        background.pictures.removeAll { !known.contains($0.mediaID) }
        for index in background.pictures.indices {
            background.pictures[index].duration = max(Picture.minimumDuration, background.pictures[index].duration)
        }
        if let song, !known.contains(song.mediaID) { self.song = nil }
        style.fontSize = style.fontSize.isFinite ? min(600, max(8, style.fontSize)) : 84
        style.maxWidth = style.maxWidth.isFinite ? min(1, max(0.1, style.maxWidth)) : 0.84
        style.visibleLines = min(11, max(1, style.visibleLines))
    }
}
