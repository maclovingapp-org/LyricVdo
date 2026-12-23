import LyricCore
import LyricRender

extension LyricStyle {
    var weightValue: Double {
        get { Double(fontWeight) }
        set { fontWeight = Int((newValue / 100).rounded()) * 100 }
    }
    /// A script with no font of its own uses the system's.
    subscript(font script: ScriptGroup) -> String {
        get { scriptFonts[script] ?? FontLibrary.systemFamily }
        set { scriptFonts[script] = newValue }
    }
}

extension Background {
    enum FillKind: Hashable { case solid, gradient }

    var fillKind: FillKind {
        get { if case .solid = fill { .solid } else { .gradient } }
        set {
            guard newValue != fillKind else { return }
            fill = newValue == .solid ? .solid(firstColor) : .gradient(firstColor, secondColor, angle: 270)
        }
    }
    var firstColor: RGBA {
        get { switch fill { case .solid(let color), .gradient(let color, _, _): color } }
        set {
            switch fill {
            case .solid: fill = .solid(newValue)
            case .gradient(_, let second, let angle): fill = .gradient(newValue, second, angle: angle)
            }
        }
    }
    var secondColor: RGBA {
        get { if case .gradient(_, let color, _) = fill { color } else { firstColor.mixed(with: RGBA(0x000000), amount: 0.6) } }
        set { if case .gradient(let first, _, let angle) = fill { fill = .gradient(first, newValue, angle: angle) } }
    }
    var angle: Double {
        get { if case .gradient(_, _, let angle) = fill { angle } else { 270 } }
        set { if case .gradient(let first, let second, _) = fill { fill = .gradient(first, second, angle: newValue) } }
    }
}
