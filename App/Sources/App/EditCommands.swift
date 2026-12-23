import AppKit
import SwiftUI

struct EditCommands: Commands {
    let state: AppState

    var body: some Commands {
        CommandGroup(replacing: .undoRedo) {
            Button(state.undoTitle ?? "Undo") { state.send(Selector(("undo:"))) }.keyboardShortcut("z").disabled(state.undoTitle == nil)
            Button(state.redoTitle ?? "Redo") { state.send(Selector(("redo:"))) }.keyboardShortcut("z", modifiers: [.command, .shift]).disabled(state.redoTitle == nil)
        }
        CommandGroup(after: .textEditing) {
            Button("Edit All Lyrics…") { state.screen?.isEditingAllLyrics = true }
                .keyboardShortcut("l")
                .disabled(state.model == nil)
        }
    }
}
