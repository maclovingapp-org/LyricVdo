import Foundation
import LyricCore
import LyricRender

/// Compares the lyrics with what is behind them at one moment.
public enum ReadabilityCheck {
    /// Large text needs at least this contrast to be read comfortably.
    public static let minimum = 3.0

    /// The weakest contrast of the lyrics at a time, or nil when none show. An outline counts as separation.
    public static func contrast(in project: Project, at time: MediaTime, renderer: FrameRenderer) -> Double? {
        guard let area = renderer.lyricBounds(project, at: time) else { return nil }
        var bare = project
        bare.lyrics = []
        bare.cards = []
        let size = project.canvas.scaled(shortSide: 120)
        guard let image = renderer.cgImage(bare, at: time, width: size.width, height: size.height),
              var behind = ImageColors.average(of: image, in: area) else { return nil }
        let style = project.style
        if style.pillEnabled { behind = behind.mixed(with: style.pillColor, amount: style.pillOpacity) }
        let contrasts = [style.activeColor, style.upcomingColor].map { color in
            let plain = color.contrast(with: behind)
            return style.outlineWidth >= 2 ? max(plain, color.contrast(with: style.outlineColor)) : plain
        }
        return contrasts.min()
    }
}
