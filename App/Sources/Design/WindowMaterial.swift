import AppKit
import SwiftUI

/// The translucent surface behind a window's content.
struct WindowMaterial: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .sidebar
        view.blendingMode = .behindWindow
        #if DEBUG
        // Offscreen pictures can't see the desktop behind the window.
        if DebugRuns.isActive { view.blendingMode = .withinWindow }
        #endif
        view.state = .followsWindowActiveState
        return view
    }
    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}
