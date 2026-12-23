import SwiftUI

struct TimingSettings: View {
    let found: String?
    @AppStorage(Preferences.snapping) private var isSnapping = true
    @AppStorage(Preferences.followsPlayhead) private var followsPlayhead = true
    @AppStorage(Preferences.nudge) private var nudge = 10
    @AppStorage(Preferences.largeNudge) private var largeNudge = 100
    @AppStorage(Preferences.tapDelay) private var tapDelay = 0

    var body: some View {
        Section("Timeline") {
            Toggle(isOn: $isSnapping) { Text("Snap while dragging").bold(found == "Snap while dragging") }
            Toggle(isOn: $followsPlayhead) { Text("Follow the playhead").bold(found == "Follow the playhead") }
        }
        Section("Nudge") {
            MillisecondsField(title: "Nudge by", value: $nudge, range: 1...1000, isFound: found == "Nudge by")
            MillisecondsField(title: "Larger nudge by", value: $largeNudge, range: 1...5000, isFound: found == "Larger nudge by")
        }
        Section {
            MillisecondsField(title: "Tap correction", value: $tapDelay, range: -500...1000, isFound: found == "Tap correction")
        } header: { Text("Tap to Sync") } footer: {
            Text("Taken off every tap. If lines come in late after tapping, raise it. Wireless headphones often need 150 or more.")
                .font(.subheadline).foregroundStyle(.secondary)
        }
    }
}
