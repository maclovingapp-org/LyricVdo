import LyricEditor
import SwiftUI

struct ViewCommands: Commands {
    let state: AppState
    @AppStorage(Preferences.safeAreas) private var showsSafeAreas = false
    @AppStorage(Preferences.snapping) private var isSnapping = true

    var body: some Commands {
        CommandGroup(replacing: .sidebar) {}
        CommandGroup(replacing: .toolbar) {
            ForEach(Array(WorkStep.allCases.enumerated()), id: \.element) { index, step in
                Button(step.title) { state.screen?.step = step }
                    .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")))
                    .disabled(state.screen == nil)
            }
            Divider()
            Button("Zoom In Timeline") { zoom(by: 1.5) }.keyboardShortcut("+").disabled(state.screen == nil)
            Button("Zoom Out Timeline") { zoom(by: 1 / 1.5) }.keyboardShortcut("-").disabled(state.screen == nil)
            Button("Show Whole Video in Timeline") { state.screen?.timeline.fit() }.keyboardShortcut("0").disabled(state.screen == nil)
            Divider()
            Toggle("Safe Areas", isOn: $showsSafeAreas)
            Toggle("Snapping", isOn: $isSnapping)
            Divider()
        }
    }

    private func zoom(by factor: Double) {
        guard let timeline = state.screen?.timeline else { return }
        timeline.pointsPerSecond = (timeline.pointsPerSecond * factor)[limitedTo: TimelineGeometry.zoomRange]
    }
}
