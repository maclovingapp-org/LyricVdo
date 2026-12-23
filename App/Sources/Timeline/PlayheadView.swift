import AppKit

/// Moves over the timeline without redrawing it.
final class PlayheadView: NSView {
    static let width = 11.0
    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override func draw(_ dirtyRect: NSRect) {
        NSColor.systemRed.setFill()
        CGRect(x: bounds.midX - 0.75, y: 10, width: 1.5, height: bounds.height - 10).fill()
        let head = NSBezierPath()
        head.move(to: CGPoint(x: 0.5, y: 2))
        head.line(to: CGPoint(x: bounds.width - 0.5, y: 2))
        head.line(to: CGPoint(x: bounds.width - 0.5, y: 8))
        head.line(to: CGPoint(x: bounds.midX, y: 14))
        head.line(to: CGPoint(x: 0.5, y: 8))
        head.close()
        head.fill()
    }
}
