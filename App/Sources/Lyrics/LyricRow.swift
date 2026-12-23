import AppKit
import LyricCore
import LyricEditor
import SwiftUI

struct LyricRow: View {
    let line: LyricLine
    let isSelected: Bool
    let model: EditorModel
    let screen: EditorScreen
    @State private var isHovered = false

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            if screen.editingLine == line.id {
                LyricRowEditor(line: line, model: model, screen: screen)
            } else {
                Text(line.text).lineLimit(3).frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack(spacing: 4) {
                Text(line.start?.shown ?? "Not timed").monospacedDigit()
                if line.needsReview {
                    Label("Check timing", systemImage: "exclamationmark.circle").foregroundStyle(.orange)
                }
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(isSelected ? Palette.quiet : isHovered ? Palette.quiet.opacity(0.5) : .clear, in: .rect(cornerRadius: Metrics.rowRadius))
        .contentShape(.rect(cornerRadius: Metrics.rowRadius))
        .onHover { isHovered = $0 }
        .gesture(TapGesture(count: 2).onEnded(beginEditing))
        .simultaneousGesture(TapGesture().onEnded(select))
        .contextMenu { LyricRowMenu(line: line, model: model, screen: screen) }
        .accessibilityElement(children: screen.editingLine == line.id ? .contain : .combine)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { model.select(line: line.id, toggling: false, extending: false) }
        .accessibilityAction(named: "Edit", beginEditing)
    }

    private func beginEditing() { screen.editingLine = line.id }

    private func select() {
        let flags = NSEvent.modifierFlags
        if screen.editingLine != line.id {
            screen.editingLine = nil
            // Keys go to the lines, not to a field that was used before.
            NSApp.keyWindow?.makeFirstResponder(nil)
        }
        model.select(line: line.id, toggling: flags.contains(.command), extending: flags.contains(.shift))
    }
}
