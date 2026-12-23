import AppKit

/// Asks before something would stop a video that is being made.
@MainActor
enum ExportInterruption {
    static func confirm(action: String, in window: NSWindow?) async -> Bool {
        let alert = alert(action)
        guard let window else { return alert.runModal() == .alertSecondButtonReturn }
        return await alert.beginSheetModal(for: window) == .alertSecondButtonReturn
    }
    /// Quitting concerns every window, so this one stands alone.
    static func confirmQuit() -> Bool { alert("Quit").runModal() == .alertSecondButtonReturn }

    private static func alert(_ action: String) -> NSAlert {
        let alert = NSAlert()
        alert.messageText = "A video is still being exported."
        alert.informativeText = "If you continue, the export stops and no video is saved. Your project is not affected."
        alert.addButton(withTitle: "Keep Exporting")
        alert.addButton(withTitle: "Stop and \(action)").hasDestructiveAction = true
        return alert
    }
}
