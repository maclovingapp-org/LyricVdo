import LyricEditor
import SwiftUI

struct PlayControls: View {
    let model: EditorModel

    var body: some View {
        let transport = model.transport
        HStack(spacing: 4) {
            Button("Go to Start", systemImage: "backward.end.fill") { transport.seek(to: .zero) }
                .help("Go to start (Home)")
            Button("Previous Frame", systemImage: "backward.frame.fill") { _ = model.handle(.left) }
                .help("Back one frame (Left Arrow)")
            Button(transport.isPlaying ? "Pause" : "Play", systemImage: transport.isPlaying ? "pause.fill" : "play.fill", action: transport.toggle)
                .font(.title3)
                .buttonStyle(IconButtonStyle(size: 36))
                .help(transport.isPlaying ? "Pause (Space)" : "Play (Space)")
            Button("Next Frame", systemImage: "forward.frame.fill") { _ = model.handle(.right) }
                .help("Forward one frame (Right Arrow)")
            Button("Loop Selected Lines", systemImage: "repeat", action: model.toggleLoop)
                .buttonStyle(IconButtonStyle(isOn: transport.loop != nil))
                .disabled(!model.canLoop)
                .help(transport.loop == nil ? "Loop the selected lines" : "Stop looping")
                .accessibilityAddTraits(transport.loop != nil ? .isSelected : [])
        }
    }
}
