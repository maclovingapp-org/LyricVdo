import LyricCore
import LyricEditor
import SwiftUI

/// Speed, video shape and guides.
struct CanvasOptions: View {
    @Bindable var model: EditorModel
    @AppStorage(Preferences.safeAreas) private var showsSafeAreas = false
    @State private var isChoosingSize = false

    var body: some View {
        @Bindable var transport = model.transport
        HStack(spacing: 4) {
            Menu {
                Picker("Speed", selection: $transport.rate) {
                    ForEach(Transport.rates, id: \.self) { Text("\($0, format: .number)×").tag($0) }
                }
                .pickerStyle(.inline)
            } label: { Text("\(transport.rate, format: .number)×").monospacedDigit() }
                .help("Playback speed")
                .accessibilityLabel("Playback speed")
            Menu {
                Picker("Shape", selection: $model.canvas) {
                    Text("Landscape 16:9").tag(LyricCore.Canvas.landscape)
                    Text("Portrait 9:16").tag(LyricCore.Canvas.portrait)
                    Text("Square 1:1").tag(LyricCore.Canvas.square)
                }
                .pickerStyle(.inline)
                Button("Custom…") { isChoosingSize = true }
            } label: { Text(shapeName) }
                .help("Video shape")
                .accessibilityLabel("Video shape")
                .popover(isPresented: $isChoosingSize) { CustomSizeForm(actionTitle: "Use") { model.canvas = $0 } }
            Button("Safe Areas", systemImage: "rectangle.dashed") { showsSafeAreas.toggle() }
                .buttonStyle(IconButtonStyle(isOn: showsSafeAreas))
                .help(showsSafeAreas ? "Hide safe areas" : "Show safe areas")
                .accessibilityAddTraits(showsSafeAreas ? .isSelected : [])
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
    }

    private var shapeName: String {
        switch model.canvas {
        case .landscape: "16:9"
        case .portrait: "9:16"
        case .square: "1:1"
        default: "\(model.canvas.width)×\(model.canvas.height)"
        }
    }
}
