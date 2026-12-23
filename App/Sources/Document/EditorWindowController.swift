import AppKit
import SwiftUI

/// The window of one project.
@MainActor
final class EditorWindowController: NSWindowController {
    private unowned let lyricDocument: LyricDocument

    init(document: LyricDocument) {
        lyricDocument = document
        let window = EditorWindow(contentRect: CGRect(origin: .zero, size: Metrics.defaultWindow),
                                  styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isReleasedWhenClosed = false
        window.collectionBehavior.insert(.fullScreenPrimary)
        super.init(window: window)
        showModel()
        window.contentMinSize = Metrics.minimumWindow
        window.center()
        shouldCascadeWindows = true
        windowFrameAutosaveName = "LyricVdo Editor"
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    /// Shows the document's current content, also after a revert replaced it.
    func showModel() {
        guard let window = window as? EditorWindow else { return }
        window.model = lyricDocument.model
        let host = NSHostingView(rootView: EditorView(model: lyricDocument.model, screen: lyricDocument.screen))
        host.sizingOptions = []
        window.contentView = host
        window.initialFirstResponder = nil
    }

    override func windowTitle(forDocumentDisplayName displayName: String) -> String {
        lyricDocument.screen.name = displayName
        return displayName
    }
}
