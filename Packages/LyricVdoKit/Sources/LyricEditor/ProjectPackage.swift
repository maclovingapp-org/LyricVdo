import Foundation
import LyricCore

/// Reads and writes the `.lyricvdo` folder. Media that didn't change is hard-linked, so saving stays quick.
public enum ProjectPackage {
    public static let fileExtension = "lyricvdo"

    public struct Opened: Sendable {
        public var project: Project
        /// True when the newest file was damaged and the one saved before it was used.
        public var usedPreviousSave: Bool
        /// The manifest before an upgrade, to keep as a backup.
        public var upgradeBackup: Backup?
    }
    public struct Backup: Sendable {
        public var name: String
        public var data: Data
    }
    public struct Contents: Sendable {
        public var project: Project
        /// Folders to look in for embedded media, most recent first.
        public var mediaFolders: [URL]
        public var caches: [String: Data]
        public var upgradeBackup: Backup?
        /// Keeps files the project no longer uses, while something such as an export still reads them.
        public var keepsAllMedia: Bool
        public init(project: Project, mediaFolders: [URL], caches: [String: Data] = [:], upgradeBackup: Backup? = nil, keepsAllMedia: Bool = false) {
            self.project = project; self.mediaFolders = mediaFolders; self.caches = caches; self.upgradeBackup = upgradeBackup
            self.keepsAllMedia = keepsAllMedia
        }
    }

    public static func mediaFolder(in package: URL) -> URL { package.appending(path: ProjectFile.mediaFolder, directoryHint: .isDirectory) }

    public static func read(_ package: URL) throws -> Opened {
        func load(_ name: String) throws -> Opened {
            let data = try Data(contentsOf: package.appending(path: name))
            let loaded = try ProjectFile.decode(data)
            let backup = loaded.upgradedFrom.map { Backup(name: "project-v\($0.version).json", data: $0.data) }
            return Opened(project: loaded.project, usedPreviousSave: name == ProjectFile.previousName, upgradeBackup: backup)
        }
        do { return try load(ProjectFile.manifestName) }
        catch ProjectFileError.newerVersion { throw ProjectFileError.newerVersion }
        catch {
            if let previous = try? load(ProjectFile.previousName) { return previous }
            throw ProjectFileError.damaged
        }
    }

    /// Writes a complete package at `url`, which must not exist yet. `previous` is the last saved package.
    public static func write(_ contents: Contents, to url: URL, previous: URL?) throws {
        let files = FileManager.default
        let mediaTarget = mediaFolder(in: url)
        try files.createDirectory(at: mediaTarget, withIntermediateDirectories: true)
        try ProjectFile.encode(contents.project).write(to: url.appending(path: ProjectFile.manifestName))

        if let previous {
            let last = previous.appending(path: ProjectFile.manifestName)
            if let data = try? Data(contentsOf: last), (try? ProjectFile.decode(data)) != nil {
                try data.write(to: url.appending(path: ProjectFile.previousName))
            }
            let backups = previous.appending(path: ProjectFile.backupFolder)
            if files.fileExists(atPath: backups.path(percentEncoded: false)) {
                try files.copyItem(at: backups, to: url.appending(path: ProjectFile.backupFolder))
            }
        }
        if let backup = contents.upgradeBackup {
            let folder = url.appending(path: ProjectFile.backupFolder)
            try files.createDirectory(at: folder, withIntermediateDirectories: true)
            let target = folder.appending(path: backup.name)
            if !files.fileExists(atPath: target.path(percentEncoded: false)) { try backup.data.write(to: target) }
        }
        // The saved project's own copy first: it is on the same disk, so it can be linked. A file in the working folder
        // would be copied in full again at every save of a project on another disk.
        let folders = [previous.map(mediaFolder(in:))].compactMap(\.self) + contents.mediaFolders
        var names = embeddedNames(in: contents.project)
        if contents.keepsAllMedia, let previous { names.formUnion(mediaNames(in: previous)) }
        for name in names where isSafe(name) {
            guard let source = folders.lazy.map({ $0.appending(path: name) }).first(where: { files.fileExists(atPath: $0.path(percentEncoded: false)) }) else { continue }
            let target = mediaTarget.appending(path: name)
            do { try files.linkItem(at: source, to: target) } catch { try files.copyItem(at: source, to: target) }
        }
        if !contents.caches.isEmpty {
            let folder = url.appending(path: ProjectFile.cacheFolder)
            try files.createDirectory(at: folder, withIntermediateDirectories: true)
            for (name, data) in contents.caches where isSafe(name) { try data.write(to: folder.appending(path: name)) }
        }
    }

    static func embeddedNames(in project: Project) -> Set<String> {
        Set(project.media.compactMap { if case .embedded(let name) = $0.storage { name } else { nil } })
    }
    static func mediaNames(in package: URL) -> Set<String> {
        Set((try? FileManager.default.contentsOfDirectory(atPath: mediaFolder(in: package).path(percentEncoded: false))) ?? [])
    }

    /// A name from a project file must stay inside its folder.
    static func isSafe(_ name: String) -> Bool { !name.isEmpty && name != "." && name != ".." && !name.contains("/") && !name.contains("\0") }
}
