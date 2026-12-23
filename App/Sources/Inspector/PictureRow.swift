import LyricCore
import LyricEditor
import SwiftUI

struct PictureRow: View {
    let picture: LyricCore.Picture
    let isSelected: Bool
    let model: EditorModel
    @State private var isHovered = false

    var body: some View {
        Button { model.selection = .picture(picture.id) } label: {
            HStack(spacing: 8) {
                Thumbnail(url: model.mediaURLs[picture.mediaID]).frame(width: 44, height: 28)
                Text(model.project.mediaItem(picture.mediaID)?.name ?? "Picture").lineLimit(1).truncationMode(.middle)
                Spacer(minLength: 0)
            }
            .padding(6)
            .background(isSelected ? Palette.quiet : isHovered ? Palette.quiet.opacity(0.5) : .clear, in: .rect(cornerRadius: Metrics.rowRadius))
            .contentShape(.rect(cornerRadius: Metrics.rowRadius))
        }
        .buttonStyle(.plain)
        .help(model.project.mediaItem(picture.mediaID)?.name ?? "Picture")
        .onHover { isHovered = $0 }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
