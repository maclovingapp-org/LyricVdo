import AppKit
import LyricCore
import LyricEditor
import SwiftUI

/// Asks for the shape of a new video, and offers recent projects.
struct StartView: View {
    static let windowID = "start"
    static var window: NSWindow? { NSApp.windows.first { $0.identifier?.rawValue.hasPrefix(windowID) == true } }
    static func close() { window?.close() }

    @Environment(AppState.self) private var state
    @State private var isChoosingSize = false

    var body: some View {
        @Bindable var state = state
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 4) {
                Text("New lyric video").font(.title).bold()
                Text("Pick the shape. You can change it later.").foregroundStyle(.secondary)
            }
            HStack(alignment: .bottom, spacing: 12) {
                FormatCard(canvas: .landscape, name: "Landscape", detail: "16:9 for YouTube and TV")
                FormatCard(canvas: .portrait, name: "Portrait", detail: "9:16 for Reels and Shorts")
                FormatCard(canvas: .square, name: "Square", detail: "1:1 for feeds")
            }
            HStack {
                Button("Custom Size…") { isChoosingSize = true }
                    .popover(isPresented: $isChoosingSize) { CustomSizeForm(actionTitle: "Create", action: state.newProject) }
                Button("Open Example", action: state.openExample)
                Spacer()
                Button("Open…", action: state.openPanel)
            }
            if !state.recents.isEmpty { RecentProjects(urls: Array(state.recents.prefix(4))) }
        }
        .padding(24)
        .padding(.top, 20)
        .frame(width: 600)
        .fixedSize()
        .ignoresSafeArea()
        .containerBackground(for: .window) { WindowMaterial() }
        .alert(item: $state.openError)
        .onAppear(perform: state.refreshRecents)
    }
}
