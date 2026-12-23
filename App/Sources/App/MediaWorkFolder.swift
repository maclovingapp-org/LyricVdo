import Foundation

/// Where copies of media wait until a project is saved.
enum MediaWorkFolder {
    static let base = URL.temporaryDirectory.appending(path: "LyricVdo Media", directoryHint: .isDirectory)
    /// This run's folder. Others belong to earlier runs.
    static let current = base.appending(path: "\(ProcessInfo.processInfo.processIdentifier)", directoryHint: .isDirectory)

    /// Clears what a run that ended early left behind. Autosaved projects hold their own copies.
    static func removeLeftovers() {
        let folders = (try? FileManager.default.contentsOfDirectory(at: base, includingPropertiesForKeys: nil)) ?? []
        for folder in folders where folder.lastPathComponent != current.lastPathComponent {
            let isRunning = Int32(folder.lastPathComponent).map { kill($0, 0) == 0 } ?? false
            if !isRunning { try? FileManager.default.removeItem(at: folder) }
        }
    }
}
