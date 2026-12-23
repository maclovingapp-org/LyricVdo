import CoreImage
import CoreImage.CIFilterBuiltins
import CoreVideo
import Foundation
import LyricCore
import Metal

/// Draws a project at a moment in time. Preview and export both use it; only the size differs.
/// Calls are serialised, so one renderer can be shared, but give a long export its own.
public final class FrameRenderer: @unchecked Sendable {
    private let context: CIContext
    private let lock = NSLock()
    private var mediaURLs: [UUID: URL] = [:]
    private var pictures = MemoryCache<PictureKey, PixelImage?>(limit: 700_000_000)
    private var texts = MemoryCache<TextKey, TextSprites>(limit: 300_000_000)
    private var fills = MemoryCache<FillKey, PixelImage?>(limit: 80_000_000)

    public init() {
        FontLibrary.registerBundledFonts()
        // No colour matching anywhere: values stay sRGB from bitmap to frame, so a frame is the same wherever it is drawn.
        let options: [CIContextOption: Any] = [.workingColorSpace: NSNull(), .outputColorSpace: NSNull(), .cacheIntermediates: false, .name: "LyricVdo"]
        if let device = MTLCreateSystemDefaultDevice() { context = CIContext(mtlDevice: device, options: options) }
        else { context = CIContext(options: options) }
    }

    /// Tells the renderer where each media file is. Changed files are read again.
    public func setMedia(_ urls: [UUID: URL]) {
        lock.withLock {
            if urls != mediaURLs { mediaURLs = urls; pictures.removeAll() }
        }
    }

    public enum Content: Sendable { case full, lyricsOnly }

    /// Draws a frame into a 32BGRA pixel buffer, filling it.
    public func render(_ project: Project, at time: MediaTime, content: Content = .full, into buffer: CVPixelBuffer) {
        let size = CGSize(width: CVPixelBufferGetWidth(buffer), height: CVPixelBufferGetHeight(buffer))
        lock.withLock {
            let image = compose(project, Stage(project: project, at: time), size: size, content: content)
            context.render(image, to: buffer, bounds: CGRect(origin: .zero, size: size), colorSpace: nil)
        }
    }

    /// Draws a frame into a Metal texture for on-screen preview.
    public func render(_ project: Project, at time: MediaTime, into texture: any MTLTexture, commandBuffer: any MTLCommandBuffer) {
        let size = CGSize(width: texture.width, height: texture.height)
        lock.withLock {
            let image = compose(project, Stage(project: project, at: time), size: size, content: .full)
            let destination = CIRenderDestination(mtlTexture: texture, commandBuffer: commandBuffer)
            destination.colorSpace = nil
            destination.isFlipped = true
            _ = try? context.startTask(toRender: image, from: CGRect(origin: .zero, size: size), to: destination, at: .zero)
        }
    }

    public func cgImage(_ project: Project, at time: MediaTime, width: Int, height: Int, content: Content = .full) -> CGImage? {
        guard let buffer = PixelImage.makeBuffer(width: width, height: height) else { return nil }
        render(project, at: time, content: content, into: buffer)
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        let info = CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        return CGContext(data: CVPixelBufferGetBaseAddress(buffer), width: width, height: height, bitsPerComponent: 8,
                         bytesPerRow: CVPixelBufferGetBytesPerRow(buffer), space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: info)?.makeImage()
    }

    /// Where the lyrics are at a moment, in 0 to 1 canvas coordinates from the top left. Nil when none show.
    public func lyricBounds(_ project: Project, at time: MediaTime) -> CGRect? {
        lock.withLock {
            let size = CGSize(width: 960 * project.canvas.aspect, height: 960)
            let stage = Stage(project: project, at: time)
            let frames = placements(project, stage, size).map(\.contentFrame)
            guard var union = frames.first else { return nil }
            for frame in frames.dropFirst() { union = union.union(frame) }
            return CGRect(x: union.minX / size.width, y: 1 - union.maxY / size.height, width: union.width / size.width, height: union.height / size.height)
        }
    }

    // MARK: Composition

    private func compose(_ project: Project, _ stage: Stage, size: CGSize, content: Content) -> CIImage {
        let bounds = CGRect(origin: .zero, size: size)
        var frame = content == .full ? background(project, stage, size) : CIImage(color: .clear).cropped(to: bounds)
        for layer in stage.cards { frame = card(layer, project, size).composited(over: frame) }
        for placement in placements(project, stage, size) { frame = lyric(placement, project, size).composited(over: frame) }
        return frame.cropped(to: bounds)
    }

    private func background(_ project: Project, _ stage: Stage, _ size: CGSize) -> CIImage {
        let bounds = CGRect(origin: .zero, size: size)
        var frame: CIImage
        switch project.background.fill {
        case .solid(let color): frame = flat(color.opacity(1 / max(color.alpha, 0.0001)), bounds)
        case .gradient(let a, let b, let angle):
            let key = FillKey(a: a, b: b, angle: angle, width: Int(size.width), height: Int(size.height))
            let fill = fills.value(key, cost: { $0?.bytes ?? 0 }) {
                PixelImage.gradient(width: key.width, height: key.height, from: [a.red, a.green, a.blue], to: [b.red, b.green, b.blue], angle: angle)
            }
            frame = fill?.image ?? flat(a, bounds)
        }
        var showsPicture = false
        for layer in stage.pictures {
            guard let image = picture(layer, size) else { continue }
            frame = image.faded(layer.opacity).composited(over: frame)
            showsPicture = true
        }
        if stage.blackout > 0 { frame = flat(RGBA(0, alpha: stage.blackout), bounds).composited(over: frame) }
        if showsPicture, project.background.tintOpacity > 0 {
            frame = flat(project.background.tint.opacity(project.background.tintOpacity), bounds).composited(over: frame)
        }
        return frame
    }

    private func flat(_ color: RGBA, _ bounds: CGRect) -> CIImage {
        CIImage(color: CIColor(red: color.red, green: color.green, blue: color.blue, alpha: color.alpha)).cropped(to: bounds)
    }

    private func picture(_ layer: Stage.PictureLayer, _ size: CGSize) -> CIImage? {
        let picture = layer.picture
        guard let url = mediaURLs[picture.mediaID] else { return nil }
        let amount = picture.motion == .none ? 0 : max(0, picture.motionAmount)
        func baseScale(_ source: CGSize) -> CGFloat {
            let (x, y) = (size.width / source.width, size.height / source.height)
            return (picture.scaling == .fill ? max(x, y) : min(x, y)) * max(0.1, picture.zoom)
        }
        let blur = picture.blur * min(size.width, size.height) / 1080
        let key = PictureKey(id: picture.mediaID, width: Int(size.width), height: Int(size.height), scaling: picture.scaling,
                             zoom: (max(1, picture.zoom) * 4).rounded(.up) / 4, blur: blur)
        let loaded = pictures.value(key, cost: { $0?.bytes ?? 0 }) { () -> PixelImage? in
            let plain = PixelImage.picture(at: url) { source in
                let (x, y) = (size.width / source.width, size.height / source.height)
                return max(source.width, source.height) * (picture.scaling == .fill ? max(x, y) : min(x, y)) * key.zoom * 1.15
            }
            guard let plain, blur > 0.2 else { return plain }
            let scale = baseScale(CGSize(width: plain.width, height: plain.height))
            let extent = CGRect(x: 0, y: 0, width: plain.width, height: plain.height)
            let soft = plain.image.clampedToExtent().applyingGaussianBlur(sigma: blur / scale).cropped(to: extent)
            guard let result = PixelImage(width: plain.width, height: plain.height, draw: { _ in }) else { return plain }
            context.render(soft, to: result.buffer, bounds: extent, colorSpace: nil)
            return result
        }
        guard let loaded else { return nil }

        let source = CGSize(width: loaded.width, height: loaded.height)
        let t = layer.progress
        let zoom: CGFloat = switch picture.motion {
        case .none: 1
        case .zoomIn: 1 + amount * t
        case .zoomOut: 1 + amount * (1 - t)
        default: 1 + amount
        }
        let scale = baseScale(source) * zoom
        let shown = CGSize(width: source.width * scale, height: source.height * scale)
        let slack = CGSize(width: max(0, shown.width - size.width) / 2, height: max(0, shown.height - size.height) / 2)
        var x = -picture.focusX * slack.width, y = -picture.focusY * slack.height
        let travel = (t * 2 - 1) * amount / 2
        switch picture.motion {
        case .panLeft: x -= travel * size.width
        case .panRight: x += travel * size.width
        case .panUp: y += travel * size.height
        case .panDown: y -= travel * size.height
        default: break
        }
        if picture.scaling == .fill { // Never uncover an edge.
            x = min(slack.width, max(-slack.width, x)); y = min(slack.height, max(-slack.height, y))
        }
        let transform = CGAffineTransform(translationX: size.width / 2 + x - shown.width / 2, y: size.height / 2 + y - shown.height / 2).scaledBy(x: scale, y: scale)
        let bounds = CGRect(origin: .zero, size: size)
        let image = picture.scaling == .fill && picture.zoom >= 1 ? loaded.image.clampedToExtent() : loaded.image
        return image.samplingLinear().transformed(by: transform).cropped(to: bounds)
    }

    // MARK: Lyrics

    private struct Placement {
        var line: Stage.Line
        var sprites: TextSprites
        /// Bottom left of the sprite image on the canvas, in whole pixels when still.
        var origin: CGPoint
        var contentFrame: CGRect
    }

    private func sprites(_ text: String, _ words: [LyricWord], _ language: String?, _ style: LyricStyle, _ size: CGSize, width: CGFloat) -> TextSprites {
        let scale = min(size.width, size.height) / 1080
        let key = TextKey(text: Array(text.utf8), ranges: words.map(\.range), language: language, look: TextKey.Look(style), scale: scale, width: width)
        return texts.value(key, cost: \.estimatedBytes) {
            TextSprites(TextBlock(text: text, words: words, language: language, style: style, scale: scale, maxWidth: width))
        }
    }

    private func placements(_ project: Project, _ stage: Stage, _ size: CGSize) -> [Placement] {
        let style = project.style
        let scale = min(size.width, size.height) / 1080
        let width = max(8, size.width * style.maxWidth)
        let centre = CGPoint(x: size.width * style.positionX, y: size.height * (1 - style.positionY))
        let all = stage.lines.map { line -> (Stage.Line, TextSprites) in
            let lyric = project.lyrics[line.index]
            return (line, sprites(lyric.text, lyric.words, lyric.language, style, size, width: width))
        }
        let gap = style.fontSize * scale * 0.55
        var offsets = [CGFloat](repeating: 0, count: all.count)
        if style.layout == .scrolling {
            // Distance between neighbours depends on how many rows each one wraps to.
            var tops: [CGFloat] = []
            var cursor: CGFloat = 0
            for (index, item) in all.enumerated() {
                if index > 0 { cursor += (all[index - 1].1.block.contentSize.height + item.1.block.contentSize.height) / 2 + gap }
                tops.append(cursor)
            }
            let first = all.first?.0.scrollOffset ?? 0
            let place = min(Double(max(0, all.count - 1)), max(0, -first))
            let low = Int(place), high = min(all.count - 1, low + 1)
            if !all.isEmpty {
                let focus = tops[low] + (tops[high] - tops[low]) * (place - Double(low))
                for index in all.indices { offsets[index] = focus - tops[index] }
            }
        } else if all.contains(where: { $0.0.slot > 0 }) {
            for index in all.indices where all[index].0.slot > 0 {
                offsets[index] = -CGFloat(all[index].0.slot) * (all[index].1.block.contentSize.height + gap * 0.6)
            }
        }
        return zip(all, offsets).map { item, offset in
            let block = item.1.block
            let content = block.contentSize
            var leading = style.alignment == .leading
            if block.isRightToLeft, style.alignment != .center { leading.toggle() }
            let x: CGFloat = style.alignment == .center ? centre.x - content.width / 2
                : leading ? centre.x - width / 2 : centre.x + width / 2 - content.width
            let y = centre.y - content.height / 2 + offset + item.0.lift * style.fontSize * scale
            let isStill = item.0.lift == 0 && (item.0.scrollOffset.map { $0 == $0.rounded() } ?? true)
            let origin = CGPoint(x: (x - block.inset).rounded(), y: isStill ? (y - block.inset).rounded() : y - block.inset)
            return Placement(line: item.0, sprites: item.1, origin: origin, contentFrame: CGRect(x: x, y: y, width: content.width, height: content.height))
        }
    }

    private func lyric(_ placement: Placement, _ project: Project, _ size: CGSize) -> CIImage {
        let (line, block, sprites) = (placement.line, placement.sprites.block, placement.sprites)
        let style = project.style
        let byCharacter = style.highlight == .character
        func mask() -> CIImage {
            var result = CIImage(color: .clear).cropped(to: CGRect(origin: .zero, size: block.imageSize))
            for piece in block.pieces where line.wordActive.indices.contains(piece.word) {
                // A word that wraps fills its first row, then the next.
                let all = block.pieces.filter { $0.word == piece.word }
                let total = all.map(\.width).reduce(0, +)
                let before = all.filter { $0.row < piece.row }.map(\.width).reduce(0, +)
                let progress = all.count == 1 ? line.wordActive[piece.word] : min(1, max(0, (line.wordActive[piece.word] * total - before) / max(1, piece.width)))
                if let rect = block.coloured(piece, progress: progress, byCharacter: byCharacter) {
                    result = CIImage(color: .white).cropped(to: rect).composited(over: result)
                }
            }
            return result
        }
        func tinted(_ base: CIImage, _ active: CIImage) -> CIImage {
            if line.wordActive.isEmpty {
                if line.lineActive <= 0 { return base }
                if line.lineActive >= 1 { return active }
                let mix = CIFilter.dissolveTransition()
                mix.inputImage = base; mix.targetImage = active; mix.time = Float(line.lineActive)
                return mix.outputImage ?? active
            }
            if line.wordActive.allSatisfy({ $0 <= 0 }) { return base }
            if line.wordActive.allSatisfy({ $0 >= 1 }) { return active }
            let blend = CIFilter.blendWithAlphaMask()
            blend.inputImage = active; blend.backgroundImage = base; blend.maskImage = mask()
            return blend.outputImage ?? active
        }

        var image: CIImage
        if line.wordOpacity.isEmpty {
            image = tinted(sprites.whole(style.upcomingColor), sprites.whole(style.activeColor))
        } else {
            image = CIImage(color: .clear).cropped(to: CGRect(origin: .zero, size: block.imageSize))
            for word in line.wordOpacity.indices where line.wordOpacity[word] > 0 {
                var sprite = tinted(sprites.word(word, style.upcomingColor), sprites.word(word, style.activeColor))
                let centre = block.centre(ofWord: word)
                let grow = line.wordScale[word]
                if grow != 1 {
                    sprite = sprite.transformed(by: CGAffineTransform(translationX: centre.x, y: centre.y).scaledBy(x: grow, y: grow).translatedBy(x: -centre.x, y: -centre.y))
                }
                if style.layout == .wordSolo {
                    let middle = CGPoint(x: block.imageSize.width / 2, y: block.imageSize.height / 2)
                    sprite = sprite.transformed(by: CGAffineTransform(translationX: (middle.x - centre.x).rounded(), y: (middle.y - centre.y).rounded()))
                }
                image = sprite.faded(line.wordOpacity[word]).composited(over: image)
            }
        }
        if style.pillEnabled, style.pillOpacity > 0, style.layout != .wordSolo {
            image = image.composited(over: sprites.pill(style))
        }
        if line.blur > 0 {
            image = image.applyingGaussianBlur(sigma: line.blur * style.fontSize * min(size.width, size.height) / 1080)
        }
        var transform = CGAffineTransform(translationX: placement.origin.x, y: placement.origin.y)
        if line.scale != 1 {
            // Scrolling lines shrink towards the edge they are aligned to.
            let x: CGFloat = style.alignment == .center ? block.imageSize.width / 2
                : (style.alignment == .leading) != block.isRightToLeft ? block.inset : block.imageSize.width - block.inset
            let y = block.imageSize.height / 2
            transform = transform.translatedBy(x: x, y: y).scaledBy(x: line.scale, y: line.scale).translatedBy(x: -x, y: -y)
        }
        return image.transformed(by: transform).faded(line.opacity)
    }

    private func card(_ layer: Stage.CardLayer, _ project: Project, _ size: CGSize) -> CIImage {
        let bounds = CGRect(origin: .zero, size: size)
        var result = CIImage(color: .clear).cropped(to: bounds)
        var style = project.style
        style.alignment = .center; style.pillEnabled = false
        let sizes = [(layer.card.heading, 96.0), (layer.card.detail, 46.0)].filter { !$0.0.allSatisfy(\.isWhitespace) }
        let blocks = sizes.map { text, points -> TextSprites in
            style.fontSize = points
            return sprites(text, WordTokenizer.words(in: text), nil, style, size, width: size.width * 0.84)
        }
        let gap = 28 * min(size.width, size.height) / 1080
        let total = blocks.map(\.block.contentSize.height).reduce(0, +) + gap * CGFloat(max(0, blocks.count - 1))
        var top = size.height / 2 + total / 2
        for sprites in blocks {
            let block = sprites.block
            let origin = CGPoint(x: (size.width / 2 - block.imageSize.width / 2).rounded(), y: (top - block.contentSize.height - block.inset).rounded())
            result = sprites.whole(project.style.upcomingColor).transformed(by: CGAffineTransform(translationX: origin.x, y: origin.y)).composited(over: result)
            top -= block.contentSize.height + gap
        }
        return result.faded(layer.opacity)
    }

    private struct PictureKey: Hashable { var id: UUID; var width, height: Int; var scaling: Picture.Scaling; var zoom, blur: Double }
    private struct FillKey: Hashable { var a, b: RGBA; var angle: Double; var width, height: Int }
}

private struct TextKey: Hashable {
    /// The parts of a style that change how text is drawn, apart from its colour.
    struct Look: Hashable {
        var family: String, weight: Int, scripts: [ScriptGroup: String], alignment: LyricStyle.Alignment
        var numbers: [Double], outline, shadow: RGBA
        init(_ s: LyricStyle) {
            family = s.fontFamily; weight = s.fontWeight; scripts = s.scriptFonts; alignment = s.alignment
            numbers = [s.fontSize, s.tracking, s.lineSpacing, s.outlineWidth, s.shadowOpacity, s.shadowRadius, s.shadowOffset]
            outline = s.outlineColor; shadow = s.shadowColor
        }
    }
    /// Bytes, because Swift treats differently encoded but equivalent strings as equal.
    var text: [UInt8]
    var ranges: [Range<Int>]
    var language: String?
    var look: Look
    var scale, width: Double
}

/// Bitmaps of one laid-out line, drawn when first needed.
private final class TextSprites {
    let block: TextBlock
    private struct Key: Hashable { var word: Int; var color: RGBA }
    private struct PillKey: Hashable { var color: RGBA; var padding, radius: Double }
    private var images: [Key: PixelImage?] = [:]
    private var pills: [PillKey: PixelImage?] = [:]
    init(_ block: TextBlock) { self.block = block }

    /// Two colours of the whole line, or of its words, plus a pill.
    var estimatedBytes: Int { Int(block.imageSize.width * block.imageSize.height) * 4 * 3 }

    func whole(_ color: RGBA) -> CIImage { sprite(-1, color, CGRect(origin: .zero, size: block.imageSize)) { [block] in block.draw(in: $0, color: color) } }
    func word(_ word: Int, _ color: RGBA) -> CIImage { sprite(word, color, block.frame(ofWord: word)) { [block] in block.draw(in: $0, color: color, word: word) } }

    private func sprite(_ word: Int, _ color: RGBA, _ frame: CGRect, draw: (CGContext) -> Void) -> CIImage {
        let key = Key(word: word, color: color)
        if images[key] == nil {
            // Dragging in a colour picker makes many colours; keep only the latest few.
            if images.count > max(8, block.words.count * 3) { images = [:] }
            images[key] = .some(PixelImage(width: Int(ceil(frame.width)), height: Int(ceil(frame.height))) { context in
                context.translateBy(x: -frame.minX, y: -frame.minY)
                draw(context)
            })
        }
        guard let image = images[key] ?? nil else { return CIImage.empty() }
        return image.image.transformed(by: CGAffineTransform(translationX: frame.minX, y: frame.minY))
    }

    func pill(_ style: LyricStyle) -> CIImage {
        let padding = style.pillPadding * block.scale
        let size = CGSize(width: ceil(block.contentSize.width + padding * 2), height: ceil(block.contentSize.height + padding))
        let key = PillKey(color: style.pillColor.opacity(style.pillOpacity), padding: style.pillPadding, radius: style.pillRadius)
        if pills[key] == nil {
            pills = [key: PixelImage(width: Int(size.width), height: Int(size.height)) { context in
                let radius = min(style.pillRadius * block.scale, size.width / 2, size.height / 2)
                context.setFillColor(key.color.cgColor)
                context.addPath(CGPath(roundedRect: CGRect(origin: .zero, size: size), cornerWidth: radius, cornerHeight: radius, transform: nil))
                context.fillPath()
            }]
        }
        guard let image = pills[key] ?? nil else { return CIImage.empty() }
        return image.image.transformed(by: CGAffineTransform(translationX: (block.inset - padding).rounded(), y: (block.inset - padding / 2).rounded()))
    }
}

extension CIImage {
    fileprivate func faded(_ opacity: Double) -> CIImage {
        guard opacity < 1 else { return self }
        let filter = CIFilter.colorMatrix()
        filter.inputImage = self
        filter.aVector = CIVector(x: 0, y: 0, z: 0, w: max(0, opacity))
        return filter.outputImage ?? self
    }
}
