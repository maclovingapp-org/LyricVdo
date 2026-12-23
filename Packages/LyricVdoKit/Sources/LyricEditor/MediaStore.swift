import Foundation
import LyricCore

/// Finds a project's files and brings new ones in. Originals are only ever read.
@MainActor
public final class MediaStore {
    /// Copies live here until the project is saved, and stay for the session so playback never loses its file.
    public let stagingFolder: URL
    public var packageURL: URL?
    private var scoped: [URL] = []

    public init(base: URL = .temporaryDirectory) {
        stagingFolder = base.appending(path: "Media-\(UUID().uuidString)", directoryHint: .isDirectory)
    }

    /// Ends access to linked files and removes the working copies. Call when the project closes.
    public func close() {
        for url in scoped { url.stopAccessingSecurityScopedResource() }
        scoped = []
        try? FileManager.default.removeItem(at: stagingFolder)
    }

    public var folders: [URL] { [stagingFolder, packageURL.map(ProjectPackage.mediaFolder(in:))].compactMap(\.self) }

    /// Puts files that the next save leaves out of the package in the working folder, so Undo can still bring them back.
    public func keepForUndo(leavingOutOf project: Project) throws {
        guard let packageURL else { return }
        let files = FileManager.default
        for name in ProjectPackage.mediaNames(in: packageURL).subtracting(ProjectPackage.embeddedNames(in: project)) {
            let target = stagingFolder.appending(path: name)
            guard !files.fileExists(atPath: target.path(percentEncoded: false)) else { continue }
            try files.createDirectory(at: stagingFolder, withIntermediateDirectories: true)
            let source = ProjectPackage.mediaFolder(in: packageURL).appending(path: name)
            do { try files.linkItem(at: source, to: target) } catch { try files.copyItem(at: source, to: target) }
        }
    }

    public func url(for item: MediaItem) -> URL? {
        switch item.storage {
        case .embedded(let name):
            guard ProjectPackage.isSafe(name) else { return nil }
            return folders.map { $0.appending(path: name) }.first { FileManager.default.isReadableFile(atPath: $0.path(percentEncoded: false)) }
        case .linked(let bookmark, _):
            var stale = false
            let found = (try? URL(resolvingBookmarkData: bookmark, options: [.withSecurityScope, .withoutUI], bookmarkDataIsStale: &stale))
                ?? (try? URL(resolvingBookmarkData: bookmark, options: .withoutUI, bookmarkDataIsStale: &stale))
            guard let found else { return nil }
            if !scoped.contains(found), found.startAccessingSecurityScopedResource() { scoped.append(found) }
            return FileManager.default.isReadableFile(atPath: found.path(percentEncoded: false)) ? found : nil
        }
    }

    public func add(_ source: URL, kind: MediaItem.Kind, copying: Bool, id: UUID = UUID()) throws -> MediaItem {
        let access = source.startAccessingSecurityScopedResource()
        defer { if access { source.stopAccessingSecurityScopedResource() } }
        let storage: MediaItem.Storage
        if copying {
            try FileManager.default.createDirectory(at: stagingFolder, withIntermediateDirectories: true)
            // A fresh name each time, so undo can bring back a file that was replaced.
            let name = "\(UUID().uuidString.prefix(8))-\(source.lastPathComponent)"
            try FileManager.default.copyItem(at: source, to: stagingFolder.appending(path: name))
            storage = .embedded(fileName: name)
        } else {
            let scopedBookmark = try? source.bookmarkData(options: [.withSecurityScope, .securityScopeAllowOnlyReadAccess])
            let bookmark = try scopedBookmark ?? source.bookmarkData()
            storage = .linked(bookmark: bookmark, lastPath: source.path(percentEncoded: false))
        }
        return MediaItem(id: id, kind: kind, name: source.lastPathComponent, storage: storage)
    }
}
