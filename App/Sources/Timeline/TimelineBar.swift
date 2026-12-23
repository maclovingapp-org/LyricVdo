import Foundation
import LyricCore
import LyricEditor
import SwiftUI

/// Actions for what is selected on the left, zoom on the right.
struct TimelineBar: View {
    let model: EditorModel
    let screen: EditorScreen
    @AppStorage(Preferences.snapping) private var isSnapping = true

    var body: some View {
        @Bindable var timeline = screen.timeline
        HStack(spacing: 4) {
            SelectionActions(model: model)
            Spacer()
            Button("Add Section at Playhead", systemImage: "flag", action: model.addSection)
                .help("Mark a section at the playhead")
            Button("Snapping", systemImage: "arrow.right.and.line.vertical.and.arrow.left") { isSnapping.toggle() }
                .buttonStyle(IconButtonStyle(isOn: isSnapping))
                .help(isSnapping ? "Snapping is on. Hold Command while dragging to turn it off." : "Snapping is off")
                .accessibilityAddTraits(isSnapping ? .isSelected : [])
            Button("Fit", systemImage: "arrow.left.and.right.square", action: timeline.fit)
                .help("Show the whole video")
            Slider(value: $timeline.pointsPerSecond.logarithm, in: log(TimelineGeometry.zoomRange.lowerBound)...log(TimelineGeometry.zoomRange.upperBound)) { Text("Zoom") }
                .labelsHidden()
                .controlSize(.small)
                .frame(width: 120)
                .help("Timeline zoom")
        }
        .buttonStyle(IconButtonStyle(size: 26))
        .frame(height: 28)
    }
}
