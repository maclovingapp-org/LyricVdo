import LyricCore
import LyricEditor
import SwiftUI

struct TimingCommands: Commands {
    let state: AppState

    var body: some Commands {
        CommandMenu("Timing") {
            let model = state.model
            Group {
                Button(model?.transport.isPlaying == true ? "Pause" : "Play") { state.model?.transport.toggle() }.keyboardShortcut("p", modifiers: [.command, .option])
                    .disabled(model == nil)
                Button(model?.transport.loop == nil ? "Loop Selected Lines" : "Stop Looping") { state.model?.toggleLoop() }.keyboardShortcut("l", modifiers: [.command, .option])
                    .disabled(model?.canLoop != true)
            }
            Divider()
            Group {
                Button("Tap to Sync Lines") { begin(.line) }.keyboardShortcut("t")
                Button("Tap to Sync Words") { begin(.word) }.keyboardShortcut("t", modifiers: [.command, .shift])
            }
            .disabled(model?.canSync != true)
            Button("Show Auto Sync", action: showAutoSync).disabled(model?.project.song == nil)
            Button("Next Line to Check") { state.model?.selectNextToReview() }.keyboardShortcut("r")
                .disabled(model?.project.lyrics.contains(where: \.needsReview) != true)
            Divider()
            Group {
                Button("Set Start to Playhead") { if let model = state.model { model.setEdge(.start, to: model.transport.time) } }.disabled(model?.canSetStart != true)
                Button("Set End to Playhead") { if let model = state.model { model.setEdge(.end, to: model.transport.time) } }.disabled(model?.canSetEnd != true)
                Button("Nudge Earlier") { if let model = state.model { model.nudge(by: .zero - model.settings.nudge) } }.disabled(model?.canNudge != true)
                Button("Nudge Later") { if let model = state.model { model.nudge(by: model.settings.nudge) } }.disabled(model?.canNudge != true)
                Button("Clear Timing") { state.model?.clearTiming() }.disabled(model?.canClearTiming != true)
            }
            Divider()
            Button("Find Beats") { state.model?.findBeats() }.disabled(model?.waveform.waveform == nil)
            Button("Add Section at Playhead") { state.model?.addSection() }.disabled(model == nil)
        }
    }

    private func begin(_ unit: TapSync.Unit) {
        state.screen?.step = .sync
        state.screen?.tapUnit = unit
        state.model?.beginSync(unit: unit)
    }
    private func showAutoSync() { state.screen?.step = .sync }
}
