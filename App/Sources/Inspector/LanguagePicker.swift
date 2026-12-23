import LyricCore
import LyricEditor
import SwiftUI

/// The language of lines, for voices reading the app aloud and for automatic sync. The words never change.
struct LanguagePicker: View {
    static let codes = ["bn", "hi", "en", "ur", "ar", "ta", "te", "mr", "pa", "gu", "ne", "es", "fr", "pt", "de", "ja", "ko", "zh"]
    let model: EditorModel
    let lines: [LyricLine]

    var body: some View {
        InspectorRow("Language") {
            Menu(current) {
                Button("Automatic") { set(nil) }
                Divider()
                ForEach(Self.codes, id: \.self) { code in Button(Self.name(code)) { set(code) } }
            }
            .fixedSize()
            .accessibilityLabel("Language")
            .accessibilityValue(current)
        }
    }

    private var current: String {
        let used = Set(lines.map(\.language))
        return used.count > 1 ? "Mixed" : used.first.flatMap(\.self).map(Self.name) ?? "Automatic"
    }
    private func set(_ code: String?) { model.setLanguage(code, ofLines: Set(lines.map(\.id))) }
    static func name(_ code: String) -> String { Locale.current.localizedString(forLanguageCode: code) ?? code }
}
