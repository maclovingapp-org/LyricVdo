import CoreImage
import CoreText
import Foundation
import LyricCore

/// One lyric line laid out at a pixel size: rows, word positions and drawing. Origin is bottom left, in pixels.
final class TextBlock {
    /// Part of a word on one row. Edges already split the gap to its neighbours.
    struct Piece {
        var word: Int
        var row: Int
        var left, right: CGFloat
        var isRightToLeft: Bool
        /// Where whole characters end, as a share of the piece from its reading start.
        var characterStops: [CGFloat]
        var width: CGFloat { right - left }
    }
    private struct Row { var line: CTLine; var x, baseline, bottom, top: CGFloat; var textOffset: Int }

    let text: String
    let words: [LyricWord]
    let style: LyricStyle
    let scale: CGFloat
    /// The text itself, without room for shadow and outline.
    let contentSize: CGSize
    let inset: CGFloat
    let isRightToLeft: Bool
    private(set) var pieces: [Piece] = []
    private var rows: [Row] = []

    init(text: String, words: [LyricWord], language: String?, style: LyricStyle, scale: CGFloat, maxWidth: CGFloat) {
        self.text = text; self.words = words; self.style = style; self.scale = scale
        var size = max(1, style.fontSize * scale)
        var string = StyledText.attributed(text, style: style, size: size, language: language)
        // A word wider than the space would be cut in two, so the line gets smaller instead.
        let widest = words.map { CGFloat(CTLineGetTypographicBounds(CTLineCreateWithAttributedString(string.attributedSubstring(from: NSRange($0.range))), nil, nil, nil)) }.max() ?? 0
        if widest > maxWidth {
            size *= maxWidth / widest * 0.995
            string = StyledText.attributed(text, style: style, size: size, language: language)
        }
        inset = ceil(max(style.shadowOpacity > 0 ? (style.shadowRadius * 1.5 + abs(style.shadowOffset)) * scale : 0, style.outlineWidth * scale) + size * 0.45)

        var laid: [(line: CTLine, offset: Int, width: CGFloat, ascent: CGFloat, descent: CGFloat, rtl: Bool)] = []
        let source = text as NSString
        var start = 0
        while start <= source.length {
            var contentsEnd = 0, end = 0
            if start < source.length { source.getLineStart(nil, end: &end, contentsEnd: &contentsEnd, for: NSRange(location: start, length: 0)) }
            else if start == 0 || laid.isEmpty { contentsEnd = start; end = start } else { break }
            let paragraph = string.attributedSubstring(from: NSRange(start..<contentsEnd))
            let rtl = Self.startsRightToLeft(paragraph.string)
            for range in Self.breaks(paragraph, width: maxWidth) {
                let line = CTTypesetterCreateLine(CTTypesetterCreateWithAttributedString(paragraph), range)
                var ascent: CGFloat = 0, descent: CGFloat = 0
                let width = CGFloat(CTLineGetTypographicBounds(line, &ascent, &descent, nil)) - CGFloat(CTLineGetTrailingWhitespaceWidth(line))
                laid.append((line, start, max(0, width), max(ascent, size * 0.7), max(descent, size * 0.2), rtl))
            }
            if end <= start { break }
            start = end
        }
        isRightToLeft = laid.first?.rtl ?? false

        let width = ceil(laid.map(\.width).max() ?? 0)
        let advance = laid.map { max(($0.ascent + $0.descent), size * 1.2) * style.lineSpacing }
        var height = laid.last.map { $0.ascent + $0.descent } ?? 0
        height = ceil(height + advance.dropLast().reduce(0, +))
        contentSize = CGSize(width: width, height: height)
        var top = height
        for (index, item) in laid.enumerated() {
            let free = width - item.width
            let x: CGFloat = switch style.alignment {
            case .center: free / 2
            case .leading: item.rtl ? free : 0
            case .trailing: item.rtl ? 0 : free
            }
            // Trailing spaces sit on the left of right-to-left rows; shift so the ink lines up.
            let hang = item.rtl ? CGFloat(CTLineGetTrailingWhitespaceWidth(item.line)) : 0
            let bottom = index == laid.count - 1 ? 0 : top - advance[index]
            rows.append(Row(line: item.line, x: inset + x - hang, baseline: inset + top - item.ascent, bottom: inset + bottom, top: inset + top, textOffset: item.offset))
            top = bottom
        }
        measureWords()
    }

    var imageSize: CGSize { CGSize(width: contentSize.width + inset * 2, height: contentSize.height + inset * 2) }

    private static func startsRightToLeft(_ text: String) -> Bool {
        for scalar in text.unicodeScalars where scalar.properties.isAlphabetic {
            return (0x0590...0x08FF).contains(scalar.value) || (0xFB1D...0xFDFF).contains(scalar.value) || (0xFE70...0xFEFE).contains(scalar.value)
        }
        return false
    }

    /// Breaks a paragraph into rows of similar length, instead of one full row and one leftover word.
    private static func breaks(_ paragraph: NSAttributedString, width: CGFloat) -> [CFRange] {
        guard paragraph.length > 0 else { return [CFRange(location: 0, length: 0)] }
        let typesetter = CTTypesetterCreateWithAttributedString(paragraph)
        func ranges(_ width: CGFloat) -> [CFRange] {
            var result: [CFRange] = []
            var location = 0
            while location < paragraph.length {
                let count = max(1, CTTypesetterSuggestLineBreak(typesetter, location, Double(width)))
                result.append(CFRange(location: location, length: count))
                location += count
            }
            return result
        }
        let natural = ranges(width)
        guard natural.count > 1, natural.count < 8 else { return natural }
        var (low, high) = (width / 3, width)
        for _ in 0..<12 {
            let middle = (low + high) / 2
            let test = ranges(middle)
            let fits = test.count <= natural.count && test.allSatisfy { range in
                let line = CTTypesetterCreateLine(typesetter, range)
                return CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil)) - CGFloat(CTLineGetTrailingWhitespaceWidth(line)) <= middle + 0.5
                    && (range.location == 0 || paragraph.string.utf16.isBreakable(at: range.location))
            }
            if fits { high = middle } else { low = middle }
        }
        return ranges(high)
    }

    private func word(at index: Int) -> Int? { words.firstIndex { $0.range.contains(index) } }

    private func measureWords() {
        for (rowIndex, row) in rows.enumerated() {
            var found: [Int: (left: CGFloat, right: CGFloat, rtl: Bool, lower: Int, upper: Int)] = [:]
            for run in CTLineGetGlyphRuns(row.line) as? [CTRun] ?? [] {
                let count = CTRunGetGlyphCount(run)
                var positions = [CGPoint](repeating: .zero, count: count)
                var advances = [CGSize](repeating: .zero, count: count)
                var indices = [CFIndex](repeating: 0, count: count)
                CTRunGetPositions(run, CFRange(), &positions)
                CTRunGetAdvances(run, CFRange(), &advances)
                CTRunGetStringIndices(run, CFRange(), &indices)
                let rtl = CTRunGetStatus(run).contains(.rightToLeft)
                for i in 0..<count {
                    let index = indices[i] + row.textOffset
                    guard let word = word(at: index) else { continue }
                    let left = row.x + positions[i].x, right = left + max(0, advances[i].width)
                    if var entry = found[word] {
                        entry.left = min(entry.left, left); entry.right = max(entry.right, right)
                        entry.lower = min(entry.lower, index); entry.upper = max(entry.upper, index)
                        found[word] = entry
                    } else { found[word] = (left, right, rtl, index, index) }
                }
            }
            let ordered = found.sorted { $0.value.left < $1.value.left }
            for (position, (word, entry)) in ordered.enumerated() {
                let left = position == 0 ? 0 : ((ordered[position - 1].value.right + entry.left) / 2).rounded()
                let right = position == ordered.count - 1 ? imageSize.width : ((entry.right + ordered[position + 1].value.left) / 2).rounded()
                var piece = Piece(word: word, row: rowIndex, left: left, right: max(left, right), isRightToLeft: entry.rtl, characterStops: [])
                piece.characterStops = stops(for: piece, row: row, inkLeft: entry.left, inkRight: entry.right)
                pieces.append(piece)
                inkSpans[key(word, rowIndex)] = (entry.left, entry.right)
            }
        }
        pieces.sort { ($0.word, $0.row) < ($1.word, $1.row) }
    }
    private var inkSpans: [Int: (left: CGFloat, right: CGFloat)] = [:]
    private func key(_ word: Int, _ row: Int) -> Int { word * 1_000 + row }

    private func stops(for piece: Piece, row: Row, inkLeft: CGFloat, inkRight: CGFloat) -> [CGFloat] {
        let string = text as NSString
        let lineRange = CTLineGetStringRange(row.line)
        let word = words[piece.word]
        let upper = min(word.upper, lineRange.location + lineRange.length + row.textOffset)
        var index = max(word.lower, lineRange.location + row.textOffset)
        var result: [CGFloat] = []
        while index < upper {
            index = NSMaxRange(string.rangeOfComposedCharacterSequence(at: index))
            let x = row.x + CTLineGetOffsetForStringIndex(row.line, index - row.textOffset, nil)
            let share = piece.isRightToLeft ? (inkRight - x) : (x - inkLeft)
            result.append(min(1, max(0, share / max(1, inkRight - inkLeft))))
        }
        if !result.isEmpty { result[result.count - 1] = 1 }
        return result.sorted()
    }

    /// Where the colour has reached in a piece, for a share of the word sung. Nil when nothing is coloured.
    func coloured(_ piece: Piece, progress: Double, byCharacter: Bool) -> CGRect? {
        guard progress > 0, let ink = inkSpans[key(piece.word, piece.row)] else { return nil }
        let row = rows[piece.row]
        let bottom = piece.row == rows.count - 1 ? 0 : row.bottom.rounded()
        let top = piece.row == 0 ? imageSize.height : row.top.rounded()
        var (left, right) = (piece.left, piece.right)
        if progress < 1 {
            let count = piece.characterStops.count
            let share: CGFloat = byCharacter && count > 0
                ? piece.characterStops[min(count - 1, Int(progress * Double(count)))]
                : CGFloat(progress)
            let reach = (ink.right - ink.left) * share
            if piece.isRightToLeft { left = max(left, ink.right - reach) } else { right = min(right, ink.left + reach) }
        }
        return right > left ? CGRect(x: left, y: bottom, width: right - left, height: top - bottom) : nil
    }

    /// Centre of a word, for scaling it in place.
    func centre(ofWord word: Int) -> CGPoint {
        guard let piece = pieces.first(where: { $0.word == word }), let ink = inkSpans[key(word, piece.row)] else {
            return CGPoint(x: imageSize.width / 2, y: imageSize.height / 2)
        }
        let row = rows[piece.row]
        return CGPoint(x: (ink.left + ink.right) / 2, y: (row.top + row.bottom) / 2)
    }

    /// Area that holds one word with its shadow and outline.
    func frame(ofWord word: Int) -> CGRect {
        var result = CGRect.null
        for piece in pieces where piece.word == word {
            guard let ink = inkSpans[key(word, piece.row)] else { continue }
            let row = rows[piece.row]
            result = result.union(CGRect(x: ink.left, y: row.bottom, width: ink.right - ink.left, height: row.top - row.bottom))
        }
        guard !result.isNull else { return .zero }
        return result.insetBy(dx: -inset, dy: -inset).integral.intersection(CGRect(origin: .zero, size: imageSize))
    }

    /// Draws all the text, or one word, in a colour with the style's outline and shadow.
    func draw(in context: CGContext, color: RGBA, word: Int? = nil) {
        context.saveGState()
        if style.shadowOpacity > 0 {
            context.setShadow(offset: CGSize(width: 0, height: -style.shadowOffset * scale), blur: style.shadowRadius * scale,
                              color: style.shadowColor.opacity(style.shadowOpacity).cgColor)
        }
        context.beginTransparencyLayer(auxiliaryInfo: nil)
        if style.outlineWidth > 0 {
            context.setTextDrawingMode(.stroke)
            context.setLineJoin(.round)
            context.setLineCap(.round)
            context.setLineWidth(style.outlineWidth * 2 * scale)
            context.setStrokeColor(style.outlineColor.cgColor)
            drawGlyphs(in: context, word: word, skipColorFonts: true)
        }
        context.setTextDrawingMode(.fill)
        context.setFillColor(color.cgColor)
        drawGlyphs(in: context, word: word, skipColorFonts: false)
        context.endTransparencyLayer()
        context.restoreGState()
    }

    private func drawGlyphs(in context: CGContext, word: Int?, skipColorFonts: Bool) {
        for row in rows {
            for run in CTLineGetGlyphRuns(row.line) as? [CTRun] ?? [] {
                let font = StyledText.font(of: run)
                if skipColorFonts, CTFontGetSymbolicTraits(font).contains(.traitColorGlyphs) { continue }
                let count = CTRunGetGlyphCount(run)
                var glyphs = [CGGlyph](repeating: 0, count: count)
                var positions = [CGPoint](repeating: .zero, count: count)
                CTRunGetGlyphs(run, CFRange(), &glyphs)
                CTRunGetPositions(run, CFRange(), &positions)
                if let word {
                    var indices = [CFIndex](repeating: 0, count: count)
                    CTRunGetStringIndices(run, CFRange(), &indices)
                    let keep = (0..<count).filter { words[word].range.contains(indices[$0] + row.textOffset) }
                    glyphs = keep.map { glyphs[$0] }
                    positions = keep.map { positions[$0] }
                }
                guard !glyphs.isEmpty else { continue }
                context.textMatrix = .identity
                context.saveGState()
                context.translateBy(x: row.x, y: row.baseline)
                CTFontDrawGlyphs(font, glyphs, positions, glyphs.count, context)
                context.restoreGState()
            }
        }
    }
}

extension RGBA {
    public var cgColor: CGColor { CGColor(srgbRed: red, green: green, blue: blue, alpha: alpha) }
}

extension String.UTF16View {
    /// True when the unit before `offset` is white space, or the text has no spaces to break at.
    fileprivate func isBreakable(at offset: Int) -> Bool {
        guard offset > 0, offset < count else { return true }
        let previous = self[index(startIndex, offsetBy: offset - 1)]
        return Unicode.Scalar(previous)?.properties.isWhitespace == true || !contains(32)
    }
}
