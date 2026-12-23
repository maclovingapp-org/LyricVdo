import SwiftUI

struct HelpCommands: Commands {
    @Environment(\.openWindow) private var openWindow
    var body: some Commands {
        CommandGroup(after: .help) {
            Button("Keyboard Shortcuts") { openWindow(id: ShortcutsView.windowID) }.keyboardShortcut("/")
        }
    }
}
