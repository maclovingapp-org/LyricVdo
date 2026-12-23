import ImageIO
import SwiftUI

struct Thumbnail: View {
    let url: URL?
    @State private var image: CGImage?

    var body: some View {
        Color.clear
            .overlay {
                if let image { Image(decorative: image, scale: 2).resizable().scaledToFill() } else { Image(systemName: "photo").foregroundStyle(.secondary) }
            }
            .background(Palette.quiet)
            .clipShape(.rect(cornerRadius: 4))
            .task(id: url) { image = await Self.load(url) }
            .accessibilityHidden(true)
    }

    @concurrent private static func load(_ url: URL?) async -> CGImage? {
        guard let url, let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 160, kCGImageSourceCreateThumbnailWithTransform: true]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }
}
