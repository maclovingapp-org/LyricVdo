import AppKit
import LyricCore
import LyricEditor
import UniformTypeIdentifiers

/// Open panels, and sorting dropped files by what they are.
@MainActor
enum MediaPanels {
    static let lyricTypes = ["srt", "lrc", "vtt", "txt"].compactMap { UTType(filenameExtension: $0) }

    static func choose(_ types: [UTType], many: Bool = false, message: String, for model: EditorModel) async -> [URL] {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = types
        panel.allowsMultipleSelection = many
        panel.message = message
        let response = await show(panel, for: model)
        return response == .OK ? panel.urls : []
    }

    static func addSong(to model: EditorModel) {
        Task { if let url = await choose([.audio], message: "Choose a song", for: model).first { await model.importSong(url) } }
    }
    static func addPictures(to model: EditorModel) {
        Task { model.importPictures(await choose([.image], many: true, message: "Choose one or more pictures", for: model)) }
    }
    static func importLyrics(to model: EditorModel) {
        Task { if let url = await chooseLyrics(for: model) { model.importLyrics(url) } }
    }
    static func chooseLyrics(for model: EditorModel) async -> URL? {
        await choose(lyricTypes, message: "Choose an SRT, LRC, VTT or text file", for: model).first
    }
    static func relink(_ item: MediaItem, in model: EditorModel) {
        Task {
            if let url = await choose([item.kind == .audio ? .audio : .image], message: "Find “\(item.name)”", for: model).first { await model.relink(item, to: url) }
        }
    }

    /// On the project's own window, over its sheet if it has one.
    private static func show(_ panel: NSSavePanel, for model: EditorModel) async -> NSApplication.ModalResponse {
        let window = NSApp.windows.first { ($0 as? EditorWindow)?.model === model }
        guard let window else { return await panel.begin() }
        return await panel.beginSheetModal(for: window.attachedSheet ?? window)
    }

    private static func isType(_ url: URL, _ type: UTType) -> Bool { UTType(filenameExtension: url.pathExtension)?.conforms(to: type) == true }
    static func canAdd(_ urls: [URL]) -> Bool {
        urls.contains { isType($0, .image) || isType($0, .audio) || LyricFormat(fileExtension: $0.pathExtension) != nil }
    }

    /// Returns false when nothing in the drop can be used.
    @discardableResult
    static func add(_ urls: [URL], to model: EditorModel) -> Bool {
        let pictures = urls.filter { isType($0, .image) }
        let song = urls.first { isType($0, .audio) }
        let lyrics = urls.first { LyricFormat(fileExtension: $0.pathExtension) != nil }
        if !canAdd(urls) {
            model.alert = EditorAlert(title: "LyricVdo can’t use that file.", message: "Drop a song, pictures, or lyrics as SRT, LRC, VTT or plain text.")
            return false
        }
        Task {
            if let song { await model.importSong(song) }
            if !pictures.isEmpty { model.importPictures(pictures) }
            if let lyrics { model.importLyrics(lyrics) }
        }
        return true
    }

    static func save(name: String, type: UTType, for model: EditorModel) async -> URL? {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [type]
        panel.nameFieldStringValue = name
        panel.canCreateDirectories = true
        let response = await show(panel, for: model)
        return response == .OK ? panel.url : nil
    }

    static func exportLyrics(_ format: LyricFormat, from model: EditorModel, name: String) {
        Task {
            guard let url = await save(name: name, type: UTType(filenameExtension: format.rawValue) ?? .plainText, for: model) else { return }
            do { try Data(LyricExporter.text(for: model.project, format: format).utf8).write(to: url, options: .atomic) } catch { model.alert = EditorAlert(error) }
        }
    }
}
