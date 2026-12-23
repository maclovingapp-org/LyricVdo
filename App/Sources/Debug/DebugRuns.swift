#if DEBUG
import AppKit

/// Checks that run inside the real app with every window off screen, then quit. They never activate the app.
///   -LyricVdoSnapshots <folder>  pictures of each screen, light and dark
///   -LyricVdoJourney YES         the acceptance scenario through the real document class; prints PASS or FAIL lines
@MainActor
enum DebugRuns {
    nonisolated static let isActive = CommandLine.arguments.contains { $0 == "-LyricVdoSnapshots" || $0 == "-LyricVdoJourney" }

    static func startIfRequested() -> Bool {
        guard isActive else { return false }
        for window in NSApp.windows { window.orderOut(nil) }
        Task {
            if let path = UserDefaults.standard.string(forKey: "LyricVdoSnapshots") {
                await DebugSnapshots.run(to: URL(filePath: path))
            } else {
                await DebugJourney.run()
            }
            exit(0)
        }
        return true
    }
}
#endif
