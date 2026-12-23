import AppKit
import LyricCore
import LyricEditor

/// A project on disk. macOS handles autosave, versions, recovery after a crash, renaming and moving.
@objc(LyricDocument)
@MainActor
final class LyricDocument: NSDocument {
    static let typeName = "com.macloving.lyricvdo.project"

    let screen = EditorScreen(model: EditorModel(project: Project(), media: MediaStore(base: MediaWorkFolder.current)))
    /// Kept on the screen, so menus and windows notice when a revert replaces it.
    var model: EditorModel { screen.model }
    private var upgradeBackup: ProjectPackage.Backup?
    private var settingsObserver: (any NSObjectProtocol)?

    override init() {
        super.init()
        connect()
    }

    convenience init(project: Project, media: MediaStore? = nil) {
        self.init()
        use(project, media: media ?? MediaStore(base: MediaWorkFolder.current))
    }

    /// A new, unsaved copy of the example.
    static func example() throws -> LyricDocument {
        let media = MediaStore(base: MediaWorkFolder.current)
        let made = try ExampleProject.make(in: media.stagingFolder)
        let document = LyricDocument(project: made.project, media: media)
        document.displayName = "River Morning"
        return document
    }

    private func use(_ project: Project, media: MediaStore) {
        model.close()
        screen.model = EditorModel(project: project, media: media)
        connect()
    }

    private func connect() {
        model.undoManager = undoManager
        model.settings = Preferences.editorSettings
        if settingsObserver == nil {
            settingsObserver = NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.model.settings = Preferences.editorSettings }
            }
        }
    }

    override nonisolated class var autosavesInPlace: Bool { true }
    override nonisolated class var preservesVersions: Bool { true }

    override func makeWindowControllers() {
        let controller = EditorWindowController(document: self)
        addWindowController(controller)
        screen.name = displayName
        showSaveStatus()
    }

    private func showSaveStatus() { screen.saveStatus = fileURL == nil ? .unsaved : isDocumentEdited ? .edited : .saved }

    // MARK: Reading and writing. AppKit calls these on the main thread, as neither concurrent mode is turned on.

    override nonisolated func read(from url: URL, ofType typeName: String) throws {
        try MainActor.assumeIsolated {
            let opened = try ProjectPackage.read(url)
            let media = MediaStore(base: MediaWorkFolder.current)
            media.packageURL = url
            upgradeBackup = opened.upgradeBackup
            undoManager?.removeAllActions()
            let controllers = windowControllers.compactMap { $0 as? EditorWindowController }
            use(opened.project, media: media)
            for controller in controllers { controller.showModel() }
            if opened.usedPreviousSave {
                model.alert = EditorAlert(title: "The last save of this project was damaged.", message: "LyricVdo opened the save before it. Check your latest changes, then save.")
            }
        }
    }

    override nonisolated func write(to url: URL, ofType typeName: String, for operation: NSDocument.SaveOperationType, originalContentsURL: URL?) throws {
        try MainActor.assumeIsolated {
            // The next change must count as new, or a slider still moving would leave the document marked as saved.
            model.endJoining()
            // Undo may bring back a picture or song this save leaves out.
            try model.media.keepForUndo(leavingOutOf: model.project)
            let contents = ProjectPackage.Contents(project: model.project, mediaFolders: model.media.folders, caches: model.caches, upgradeBackup: upgradeBackup,
                                                   keepsAllMedia: model.export.isRunning)
            try ProjectPackage.write(contents, to: url, previous: originalContentsURL)
        }
    }

    override func save(to url: URL, ofType typeName: String, for operation: NSDocument.SaveOperationType, completionHandler: @escaping ((any Error)?) -> Void) {
        // Autosave can run while someone is typing, so it leaves unfinished text alone.
        if [.saveOperation, .saveAsOperation, .saveToOperation].contains(operation) { model.commitDrafts() }
        screen.saveStatus = .saving
        super.save(to: url, ofType: typeName, for: operation) { [weak self] error in
            if let self {
                if error == nil, operation != .saveToOperation { model.packageMoved(to: fileURL ?? autosavedContentsFileURL) }
                if error == nil { showSaveStatus() } else { screen.saveStatus = .failed }
                screen.name = displayName
            }
            completionHandler(error)
        }
    }

    override nonisolated var fileURL: URL? {
        didSet {
            // Also called when the file is renamed or moved in the Finder.
            Task { @MainActor in
                if let fileURL { model.packageMoved(to: fileURL) }
                screen.name = displayName
            }
        }
    }

    override func updateChangeCount(_ change: NSDocument.ChangeType) {
        super.updateChangeCount(change)
        if screen.saveStatus != .saving { showSaveStatus() }
    }

    override func canClose(withDelegate delegate: Any, shouldClose shouldCloseSelector: Selector?, contextInfo: UnsafeMutableRawPointer?) {
        model.commitDrafts()
        guard model.export.isRunning else {
            super.canClose(withDelegate: delegate, shouldClose: shouldCloseSelector, contextInfo: contextInfo)
            return
        }
        Task {
            if await ExportInterruption.confirm(action: "Close", in: windowForSheet) {
                model.export.cancel()
                super.canClose(withDelegate: delegate, shouldClose: shouldCloseSelector, contextInfo: contextInfo)
            } else { refuseToClose(delegate as AnyObject, shouldCloseSelector, contextInfo) }
        }
    }

    /// AppKit always waits for an answer, also when it is no.
    private func refuseToClose(_ delegate: AnyObject, _ selector: Selector?, _ contextInfo: UnsafeMutableRawPointer?) {
        guard let selector, let method = delegate.method(for: selector) else { return }
        typealias Reply = @convention(c) (AnyObject, Selector, NSDocument, Bool, UnsafeMutableRawPointer?) -> Void
        unsafeBitCast(method, to: Reply.self)(delegate, selector, self, false, contextInfo)
    }

    override func close() {
        model.close()
        if let settingsObserver { NotificationCenter.default.removeObserver(settingsObserver) }
        settingsObserver = nil
        super.close()
    }
}
