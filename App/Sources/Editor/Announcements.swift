import Accessibility
import LyricEditor
import SwiftUI

/// Tells VoiceOver once when long work ends. Progress stays silent.
struct Announcements: ViewModifier {
    let model: EditorModel

    func body(content: Content) -> some View {
        content
            .onChange(of: export) { _, text in announce(text) }
            .onChange(of: autoSync) { _, text in announce(text) }
    }

    private var export: String? {
        switch model.export.state {
        case .idle, .running: nil
        case .finished(let url, _): "Export finished. \(url.lastPathComponent) is ready."
        case .failed(let title, _): "Export failed. \(title)"
        case .cancelled: "Export cancelled."
        }
    }
    private var autoSync: String? {
        switch model.autoSync.state {
        case .idle, .downloading, .listening: nil
        case .suggested(let found, let count): CountText.found(found.count, of: count)
        case .drafted(let lines, _): CountText.heard(lines.count)
        case .failed(let title, _): title
        }
    }
    private func announce(_ text: String?) { if let text { AccessibilityNotification.Announcement(text).post() } }
}
