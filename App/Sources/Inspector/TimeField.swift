import Accessibility
import LyricCore
import LyricEditor
import SwiftUI

/// A time typed as seconds or minutes and seconds. Text that isn't a time stays, with a hint, and changes nothing.
struct TimeField: View {
    let title: String
    let time: MediaTime?
    let change: (MediaTime) -> Void
    @Environment(EditorModel.self) private var model
    @State private var draft = ""
    @State private var isInvalid = false
    @State private var isShowingHint = false
    @State private var key = "time-\(UUID())"
    @FocusState private var isFocused: Bool

    var body: some View {
        TextField(title, text: $draft, prompt: Text("Not set"))
            .labelsHidden()
            .monospacedDigit()
            .multilineTextAlignment(.trailing)
            .frame(width: 92)
            .focused($isFocused)
            .onSubmit(finish)
            .onExitCommand(perform: reset)
            .padding(.trailing, Metrics.unitWidth + 4)
            .overlay(alignment: .trailing) {
                if isInvalid {
                    Button("\(title) is not a time", systemImage: "exclamationmark.triangle.fill") { isShowingHint = true }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.plain)
                        .foregroundStyle(.orange)
                        .frame(width: Metrics.unitWidth)
                        .help(hint)
                        .popover(isPresented: $isShowingHint, arrowEdge: .leading) { Text(hint).padding(12) }
                }
            }
            .onChange(of: isInvalid) { _, invalid in
                isShowingHint = invalid
                if invalid { AccessibilityNotification.Announcement("\(title): \(hint)").post() }
            }
        .onChange(of: time, initial: true, reset)
        .onChange(of: draft, hold)
        .onChange(of: isFocused) { _, focused in if !focused { finish() } }
        .onDisappear { model.commitDraft(key) }
    }

    private var hint: String { "Use a time like \(MediaTime(milliseconds: 83_500).shown)" }
    private func reset() { model.dropDraft(key); draft = time?.shown ?? ""; isInvalid = false }
    private func hold() {
        isInvalid = false
        guard draft != (time?.shown ?? ""), let typed = MediaTime(display: draft) else { model.dropDraft(key); return }
        model.holdDraft(key) { [change] in change(typed) }
    }
    private func finish() {
        isInvalid = draft != (time?.shown ?? "") && MediaTime(display: draft) == nil && !(draft.isEmpty && time == nil)
        model.commitDraft(key)
        // Shows what was used, as limits may have changed it.
        if !isInvalid { Task { reset() } }
    }
}
