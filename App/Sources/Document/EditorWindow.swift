import AppKit
import LyricEditor

/// Receives the keys no text field or control wanted, so Space types a space in a field and plays everywhere else.
final class EditorWindow: NSWindow {
    weak var model: EditorModel?

    override func keyDown(with event: NSEvent) {
        let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        guard let model, modifiers.isDisjoint(with: [.command, .control]), let key = Self.key(for: event) else {
            super.keyDown(with: event)
            return
        }
        // Holding a key down must not tap, play or delete again and again.
        if event.isARepeat, model.sync != nil || [.space, .returnKey, .delete].contains(key) { return }
        guard model.handle(key, shift: modifiers.contains(.shift), option: modifiers.contains(.option)) else {
            super.keyDown(with: event)
            return
        }
    }

    /// Escape arrives here when nothing else used it.
    override func cancelOperation(_ sender: Any?) { _ = model?.handle(.escape) }

    static func key(for event: NSEvent) -> EditorKey? {
        // By position, as Bangla, Hindi and other layouts type letters with these keys.
        switch event.keyCode {
        case 33: return .character("[")
        case 30: return .character("]")
        default: break
        }
        return switch event.specialKey {
        case .leftArrow: .left
        case .rightArrow: .right
        case .upArrow: .up
        case .downArrow: .down
        case .home: .home
        case .end: .end
        case .delete, .deleteForward, .backspace: .delete
        case .carriageReturn, .enter: .returnKey
        default:
            switch event.charactersIgnoringModifiers {
            case " ": .space
            case "\u{1B}": .escape
            case let text?: text.first.map { .character($0) }
            case nil: nil
            }
        }
    }
}
