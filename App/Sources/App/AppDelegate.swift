import AppKit
import MaclovingOnboarding

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationWillFinishLaunching(_ notification: Notification) {
        NSWindow.allowsAutomaticWindowTabbing = false
        #if DEBUG
        if DebugRuns.isActive { NSApp.setActivationPolicy(.prohibited) }
        #endif
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        MediaWorkFolder.removeLeftovers()
        #if DEBUG
        if DebugRuns.startIfRequested() { return }
        #endif
        MaclovingOnboarding.showIfNeeded(pages: Onboarding.pages)
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls { AppState.shared.open(url) }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool { true }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        let documents = NSDocumentController.shared.documents.compactMap { $0 as? LyricDocument }
        if documents.contains(where: \.model.export.isRunning), !ExportInterruption.confirmQuit() { return .terminateCancel }
        // Text still being typed counts as an edit, and needs a save before the app goes.
        let changed = documents.filter { $0.model.commitDrafts() }
        guard !changed.isEmpty else { return .terminateNow }
        Task {
            // The document hears about a change on the next pass of the run loop.
            try? await Task.sleep(for: .milliseconds(50))
            var isSaved = true
            for document in changed where document.hasUnautosavedChanges {
                do { try await document.autosave(withImplicitCancellability: false) } catch { isSaved = false; NSApp.presentError(error) }
            }
            sender.reply(toApplicationShouldTerminate: isSaved)
        }
        return .terminateLater
    }
}
