import AppKit
import LyricCore
import LyricEditor
import Observation

/// What the menus need to know: which project is in front and what can be undone.
@MainActor @Observable
final class AppState {
    static let shared = AppState()

    private(set) var document: LyricDocument?
    private(set) var undoTitle: String?
    private(set) var redoTitle: String?
    private(set) var recents: [URL] = []
    var openError: EditorAlert?
    @ObservationIgnored private var observers: [any NSObjectProtocol] = []

    var model: EditorModel? { document?.model }
    var screen: EditorScreen? { document?.screen }

    private init() {
        observe(NSWindow.didBecomeMainNotification) { state, note in
            guard let window = note.object as? NSWindow, window.sheetParent == nil else { return }
            // Nil while Settings or another window is in front, so menus never change a project behind it.
            state.document = window.windowController?.document as? LyricDocument
            state.refreshUndo()
            state.refreshRecents()
        }
        observe(NSWindow.willCloseNotification) { state, note in
            if let window = note.object as? NSWindow, window.windowController?.document === state.document { state.document = nil; state.refreshUndo() }
        }
        observe(NSWindow.didBecomeKeyNotification) { state, _ in state.refreshUndo() }
        for name in [Notification.Name.NSUndoManagerDidUndoChange, .NSUndoManagerDidRedoChange, .NSUndoManagerDidCloseUndoGroup] {
            observe(name) { state, _ in state.refreshUndo() }
        }
        refreshRecents()
    }

    private func observe(_ name: Notification.Name, _ action: @escaping @MainActor (AppState, Notification) -> Void) {
        observers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
            nonisolated(unsafe) let note = note
            MainActor.assumeIsolated { if let self { action(self, note) } }
        })
    }

    private func refreshUndo() {
        // A sheet or Settings has its own history for text.
        let manager = NSApp.keyWindow?.firstResponder?.undoManager ?? document?.undoManager
        let undo = manager?.canUndo == true ? manager?.undoMenuItemTitle : nil
        let redo = manager?.canRedo == true ? manager?.redoMenuItemTitle : nil
        if undo != undoTitle { undoTitle = undo }
        if redo != redoTitle { redoTitle = redo }
    }

    func refreshRecents() { recents = NSDocumentController.shared.recentDocumentURLs }
    func clearRecents() { NSDocumentController.shared.clearRecentDocuments(nil); refreshRecents() }

    func newProject(canvas: Canvas) {
        show(LyricDocument(project: Project(canvas: canvas)))
    }

    func openExample() {
        do { show(try LyricDocument.example()) } catch { report(error) }
    }

    private func show(_ document: LyricDocument) {
        NSDocumentController.shared.addDocument(document)
        document.makeWindowControllers()
        document.showWindows()
        StartView.close()
    }

    func openPanel() {
        NSDocumentController.shared.openDocument(nil)
    }

    func open(_ url: URL) {
        NSDocumentController.shared.openDocument(withContentsOf: url, display: true) { [weak self] document, _, error in
            if document != nil { StartView.close() }
            if let error { self?.report(error) }
            self?.refreshRecents()
        }
    }

    private func report(_ error: any Error) {
        if StartView.window?.isVisible == true { openError = EditorAlert(error) } else { NSApp.presentError(error) }
    }

    /// Sends a standard document action, such as Save, to the project in front.
    func send(_ action: Selector) { NSApp.sendAction(action, to: nil, from: nil) }
}
