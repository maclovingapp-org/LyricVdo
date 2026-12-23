import LyricEditor
import SwiftUI

/// The studio: lyrics on the left, canvas and inspector in the main card, timeline across the window.
struct EditorView: View {
    @Bindable var model: EditorModel
    let screen: EditorScreen
    @State private var isDropTarget = false

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                LyricsPanel(model: model, screen: screen)
                    .frame(width: Metrics.lyricsWidth)
                VStack(spacing: 0) {
                    EditorTopBar(model: model, screen: screen)
                    HStack(spacing: Metrics.margin) {
                        CanvasArea(model: model, screen: screen)
                        InspectorPanel(model: model, screen: screen)
                            .frame(width: Metrics.inspectorWidth)
                    }
                    .padding([.horizontal, .bottom], Metrics.margin)
                }
                .containerSurface()
                .padding([.top, .trailing, .bottom], Metrics.margin)
            }
            TimelinePanel(model: model, screen: screen)
                .containerSurface()
                .padding([.horizontal, .bottom], Metrics.margin)
        }
        .background { WindowMaterial() }
        .ignoresSafeArea()
        .onDrop(of: [.fileURL], delegate: FileDrop(model: model, isTargeted: $isDropTarget))
        .overlay {
            if isDropTarget { RoundedRectangle(cornerRadius: Metrics.containerRadius).strokeBorder(.tint, lineWidth: 3).padding(4).allowsHitTesting(false) }
        }
        .environment(model)
        // Space must tap, not type in a field that still has the cursor.
        .onChange(of: model.sync != nil) { _, isSyncing in if isSyncing { NSApp.keyWindow?.makeFirstResponder(nil) } }
        .onChange(of: model.selection) { _, selection in
            switch selection {
            case .picture where screen.step != .style, .card: screen.step = .add
            default: break
            }
        }
        .sheet(isPresented: Bindable(screen).isEditingAllLyrics) { AllLyricsSheet(model: model) }
        .alert(item: $model.alert)
        .modifier(Announcements(model: model))
        .replaceLyricsDialog($model.lyricsToConfirm, message: "The words and timing you have now are replaced. You can undo this.", replace: model.useLyrics)
    }
}
