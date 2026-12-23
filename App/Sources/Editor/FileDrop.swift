import AppKit
import LyricEditor
import SwiftUI

/// Takes songs, pictures and lyrics dropped anywhere on the window. Other files get no drop outline.
struct FileDrop: DropDelegate {
    let model: EditorModel
    @Binding var isTargeted: Bool

    static func files(on pasteboard: NSPasteboard) -> [URL] {
        pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
    }
    private var files: [URL] { Self.files(on: NSPasteboard(name: .drag)) }

    func validateDrop(info: DropInfo) -> Bool { MediaPanels.canAdd(files) }
    func dropEntered(info: DropInfo) { isTargeted = true }
    func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .copy) }
    func dropExited(info: DropInfo) { isTargeted = false }
    func performDrop(info: DropInfo) -> Bool {
        isTargeted = false
        return MediaPanels.add(files, to: model)
    }
}
