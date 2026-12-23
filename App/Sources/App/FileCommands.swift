import AppKit
import LyricCore
import LyricEditor
import SwiftUI

struct FileCommands: Commands {
    let state: AppState
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("New Project…") { openWindow(id: StartView.windowID) }.keyboardShortcut("n")
            Button("Open…", action: state.openPanel).keyboardShortcut("o")
            Menu("Open Recent") {
                ForEach(state.recents, id: \.self) { url in Button(url.deletingPathExtension().lastPathComponent) { state.open(url) } }
                if !state.recents.isEmpty { Divider() }
                Button("Clear Menu", action: state.clearRecents).disabled(state.recents.isEmpty)
            }
            Button("Open Example Project", action: state.openExample)
        }
        CommandGroup(replacing: .saveItem) {
            Button("Close") { NSApp.keyWindow?.performClose(nil) }.keyboardShortcut("w")
            Group {
                Button(state.screen?.saveStatus == .unsaved ? "Save…" : "Save") { state.send(#selector(NSDocument.save(_:))) }.keyboardShortcut("s")
                Button("Duplicate") { state.send(#selector(NSDocument.duplicate(_:))) }.keyboardShortcut("s", modifiers: [.command, .shift])
                Button("Rename…") { state.send(#selector(NSDocument.rename(_:))) }
                Button("Move To…") { state.send(#selector(NSDocument.move(_:))) }
                Button("Browse All Versions…") { state.send(#selector(NSDocument.browseVersions(_:))) }
            }
            .disabled(state.document == nil)
        }
        CommandGroup(replacing: .importExport) {
            Group {
                Button("Add Song…") { withModel(MediaPanels.addSong) }.keyboardShortcut("i")
                Button("Add Pictures…") { withModel(MediaPanels.addPictures) }.keyboardShortcut("i", modifiers: [.command, .shift])
                Button("Import Lyrics…") { withModel(MediaPanels.importLyrics) }.keyboardShortcut("l", modifiers: [.command, .shift])
                Button("Copy All Media into Project") { state.model?.collectMedia() }.disabled(state.model?.hasLinkedMedia != true)
                Divider()
                Button("Export Video…", action: exportVideo).keyboardShortcut("e").disabled(state.model?.canExport != true)
                Button("Save Frame as Picture…") { withModel { ExportActions.saveFrame($0, name: state.screen?.name ?? "") } }
                Menu("Export Lyrics") {
                    ForEach(LyricFormat.allCases, id: \.self) { format in
                        Button("\(format.rawValue.uppercased())…") { withModel { MediaPanels.exportLyrics(format, from: $0, name: state.screen?.name ?? "") } }
                    }
                }
                .disabled(state.model?.project.lyrics.isEmpty != false)
            }
            .disabled(state.model == nil)
        }
        CommandGroup(replacing: .printItem) {}
    }

    private func withModel(_ action: (EditorModel) -> Void) { if let model = state.model { action(model) } }
    private func exportVideo() {
        state.screen?.step = .export
        withModel { ExportActions.export($0, name: state.screen?.name ?? "") }
    }
}
