import CoreGraphics
import CoreText
import Foundation
import ImageIO
import LyricCore
import Testing
import UniformTypeIdentifiers
@testable import LyricRender

private func s(_ value: Double) -> MediaTime { MediaTime(seconds: value) }

/// Original lines written for these tests.
let sampleLines: [(name: String, text: String)] = [
    ("bengali", "নদীর বুকে চাঁদের আলো, ক্ষণিক স্বপ্ন জাগে"),
    ("bengali-marks", "শ্রাবণের বৃষ্টি ঝরে, হৃদয় কাঁপে দুঃখে।"),
    ("hindi", "क्षितिज पर रोशनी है, चलो साथ चलें"),
    ("hindi-marks", "ज़िन्दगी की राह में हर्ष और श्रद्धा।"),
    ("english", "Hold the light until the morning"),
    ("arabic", "ضوء القمر فوق البحر"),
    ("mixed", "আলো मेरे साथ stay with me نور"),
    ("emoji", "চলো dance করি 💃🏽 ❤️"),
]

struct Pixels {
    var width, height: Int
    var data: [UInt8]
    init(_ image: CGImage) {
        width = image.width; height = image.height
        data = [UInt8](repeating: 0, count: width * height * 4)
        let (w, h) = (width, height)
        data.withUnsafeMutableBytes { bytes in
            let context = CGContext(data: bytes.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                    space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        }
    }
    func count(where test: (Int, Int, Int) -> Bool) -> Int {
        stride(from: 0, to: data.count, by: 4).reduce(0) { $0 + (test(Int(data[$1]), Int(data[$1 + 1]), Int(data[$1 + 2])) ? 1 : 0) }
    }
    /// Average horizontal position of matching pixels, 0 to 1.
    func centreX(where test: (Int, Int, Int) -> Bool) -> Double {
        var (sum, n) = (0.0, 0.0)
        for i in stride(from: 0, to: data.count, by: 4) where test(Int(data[i]), Int(data[i + 1]), Int(data[i + 2])) { sum += Double(i / 4 % width); n += 1 }
        return sum / max(1, n) / Double(width)
    }
}

/// Set LYRICVDO_SNAPSHOTS to a folder to look at what the tests draw.
func save(_ image: CGImage, _ name: String) {
    guard let folder = ProcessInfo.processInfo.environment["LYRICVDO_SNAPSHOTS"] else { return }
    let url = URL(filePath: folder).appending(path: "\(name).png")
    if let d = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) {
        CGImageDestinationAddImage(d, image, nil); CGImageDestinationFinalize(d)
    }
}

func testProject(_ texts: [String], _ change: (inout Project) -> Void = { _ in }) -> Project {
    var p = Project()
    p.background.fill = .solid(RGBA(0x102030))
    p.lyrics = texts.enumerated().map { LyricLine(text: $1, start: s(Double($0) * 4 + 1), end: s(Double($0) * 4 + 5)) }
    p.style.activeColor = RGBA(0xFF0000); p.style.upcomingColor = RGBA(0xFFFFFF)
    p.style.shadowOpacity = 0
    change(&p)
    return p
}
let isRed: @Sendable (Int, Int, Int) -> Bool = { $0 > 180 && $1 < 90 && $2 < 90 }
let isWhite: @Sendable (Int, Int, Int) -> Bool = { $0 > 200 && $1 > 200 && $2 > 200 }

@Suite(.serialized) struct RenderTests {
    let renderer = FrameRenderer()

    @Test func bundledFontsLoad() throws {
        for family in FontLibrary.bundledFamilies {
            #expect(FontLibrary.isAvailable(family), "\(family)")
            #expect(CTFontCopyFamilyName(FontLibrary.font(family: family, weight: 600, size: 20)) as String == family)
        }
        #expect(!FontLibrary.isAvailable("No Such Font 123"))
        // Montserrat's letters keep almost the same width at every weight, so compare the ink instead.
        func ink(_ weight: Int) throws -> Int {
            let p = testProject(["mmm"]) { $0.style.fontFamily = "Montserrat"; $0.style.fontWeight = weight; $0.style.highlight = .line }
            return Pixels(try #require(renderer.cgImage(p, at: s(3), width: 960, height: 540))).count(where: isRed)
        }
        #expect(try Double(ink(900)) > Double(ink(300)) * 1.5)
    }

    @Test func noMissingGlyphsInAnyPreset() {
        for preset in StylePreset.all {
            for line in sampleLines { #expect(FontLibrary.missingCharacters(in: line.text, style: preset.style).isEmpty, "\(preset.name) \(line.name)") }
        }
        #expect(FontLibrary.missingCharacters(in: "a\u{10FFFD}", style: LyricStyle()).count == 1)
    }

    /// Conjuncts become fewer glyphs than letters only when the font's shaping rules ran.
    @Test func indicShaping() {
        func glyphs(_ text: String) -> Int { CTLineGetGlyphCount(CTLineCreateWithAttributedString(StyledText.attributed(text, style: LyricStyle(), size: 40, language: nil))) }
        for conjunct in ["ক্ষ", "স্ব", "ন্ত্র", "क्ष", "श्र", "त्र"] { #expect(glyphs(conjunct) < conjunct.unicodeScalars.count, "\(conjunct)") }
        // The Bengali vowel sign e is written before its letter.
        let line = CTLineCreateWithAttributedString(StyledText.attributed("কে", style: LyricStyle(), size: 40, language: nil))
        var indices: [CFIndex] = []
        for run in CTLineGetGlyphRuns(line) as! [CTRun] {
            var part = [CFIndex](repeating: 0, count: CTRunGetGlyphCount(run)); CTRunGetStringIndices(run, CFRange(), &part); indices += part
        }
        #expect(indices.count == 2)
    }

    @Test func everyScriptDrawsAndSweeps() throws {
        for (name, text) in sampleLines {
            let p = testProject([text])
            let before = Pixels(try #require(renderer.cgImage(p, at: s(1.2), width: 960, height: 540)))
            let image = try #require(renderer.cgImage(p, at: s(3), width: 960, height: 540))
            save(image, "script-\(name)")
            let middle = Pixels(image)
            let after = Pixels(try #require(renderer.cgImage(p, at: s(4.8), width: 960, height: 540)))
            #expect(middle.count(where: isRed) > before.count(where: isRed), "\(name)")
            #expect(after.count(where: isRed) > middle.count(where: isRed), "\(name)")
            #expect(middle.count(where: isWhite) > 200, "\(name)")
        }
    }

    @Test func sweepFollowsReadingDirection() throws {
        let ltr = Pixels(try #require(renderer.cgImage(testProject(["Hold the light"]), at: s(2.5), width: 960, height: 540)))
        #expect(ltr.centreX(where: isRed) < ltr.centreX(where: isWhite))
        let rtl = Pixels(try #require(renderer.cgImage(testProject(["ضوء القمر فوق البحر"]), at: s(2.5), width: 960, height: 540)))
        #expect(rtl.centreX(where: isRed) > rtl.centreX(where: isWhite))
    }

    @Test func sameFrameTwiceIsIdentical() throws {
        var p = testProject(sampleLines.map(\.text)); p.style.shadowOpacity = 0.6; p.background = Background()
        let a = Pixels(try #require(renderer.cgImage(p, at: s(2.345), width: 1280, height: 720)))
        let b = Pixels(try #require(FrameRenderer().cgImage(p, at: s(2.345), width: 1280, height: 720)))
        #expect(a.data == b.data)
    }

    /// A preview frame and an export frame show the same picture at different sizes.
    @Test func sizesMatch() throws {
        var p = testProject([sampleLines[0].text]); p.style.outlineWidth = 5
        let small = Pixels(try #require(renderer.cgImage(p, at: s(3), width: 960, height: 540)))
        let large = try #require(renderer.cgImage(p, at: s(3), width: 3840, height: 2160))
        let context = CGContext(data: nil, width: 960, height: 540, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.interpolationQuality = .high
        context.draw(large, in: CGRect(x: 0, y: 0, width: 960, height: 540))
        let reduced = Pixels(context.makeImage()!)
        let difference = zip(small.data, reduced.data).reduce(0) { $0 + abs(Int($1.0) - Int($1.1)) }
        #expect(Double(difference) / Double(small.data.count) < 1.5)
    }

    @Test func longLinesWrapInsideTheCanvas() throws {
        let text = Array(repeating: "নদীর বুকে চাঁদের আলো", count: 6).joined(separator: " ")
        let block = TextBlock(text: text, words: WordTokenizer.words(in: text), language: nil, style: LyricStyle(), scale: 1, maxWidth: 1600)
        #expect(block.contentSize.width <= 1600 && block.contentSize.height > 300)
        #expect(Set(block.pieces.map(\.word)).count == WordTokenizer.words(in: text).count)
        let long = String(repeating: "Supercalifragilistic", count: 6)
        let shrunk = TextBlock(text: long, words: WordTokenizer.words(in: long), language: nil, style: LyricStyle(), scale: 1, maxWidth: 1000)
        #expect(shrunk.contentSize.width <= 1001 && shrunk.pieces.count == 1)
        let breaks = TextBlock(text: "one\ntwo\nthree", words: WordTokenizer.words(in: "one\ntwo\nthree"), language: nil, style: LyricStyle(), scale: 1, maxWidth: 1600)
        #expect(breaks.pieces.map(\.row) == [0, 1, 2])
    }

    @Test func layoutsAndPresets() throws {
        for preset in StylePreset.all {
            var p = testProject(sampleLines.prefix(5).map(\.text)); p.style = preset.style; p.background = Background()
            for (shape, canvas) in [("16x9", Canvas.landscape), ("9x16", .portrait)] {
                p.canvas = canvas
                let image = try #require(renderer.cgImage(p, at: s(7.2), width: canvas.width / 2, height: canvas.height / 2))
                save(image, "preset-\(preset.id)-\(shape)")
                #expect(Pixels(image).count { $0 + $1 + $2 > 480 } > 300, "\(preset.name)")
            }
        }
    }

    @Test(arguments: [UTType.png, .jpeg, .heic]) func picturesCoverTheCanvas(_ type: UTType) throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "\(UUID())").appendingPathExtension(for: type)
        let c = CGContext(data: nil, width: 400, height: 900, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        c.setFillColor(CGColor(srgbRed: 0, green: 1, blue: 0, alpha: 1)); c.fill(CGRect(x: 0, y: 0, width: 400, height: 900))
        let d = CGImageDestinationCreateWithURL(url as CFURL, type.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(d, c.makeImage()!, nil)
        #expect(CGImageDestinationFinalize(d))
        defer { try? FileManager.default.removeItem(at: url) }
        let id = UUID()
        renderer.setMedia([id: url])
        for motion in Picture.Motion.allCases {
            var p = Project(); p.background.fill = .solid(RGBA(0xFF0000)); p.background.tintOpacity = 0
            p.background.pictures = [Picture(mediaID: id, duration: s(30))]; p.background.pictures[0].motion = motion
            p.background.pictures[0].focusX = 1; p.background.pictures[0].focusY = -1
            for t in [0.0, 15, 29.9] {
                let pixels = Pixels(try #require(renderer.cgImage(p, at: s(t), width: 320, height: 180)))
                #expect(pixels.count { r, g, _ in r < 10 && g > 245 } == 320 * 180, "\(motion) \(t)")
            }
        }
    }

    @Test func overlayIsTransparent() throws {
        let image = try #require(renderer.cgImage(testProject(["Light"]), at: s(3), width: 480, height: 270, content: .lyricsOnly))
        let pixels = Pixels(image)
        #expect(pixels.data[3] == 0)
        #expect(stride(from: 3, to: pixels.data.count, by: 4).contains { pixels.data[$0] == 255 })
    }

    @Test func boundsSurroundTheLyrics() throws {
        let p = testProject(["Hold the light"]) { $0.style.positionY = 0.8 }
        let bounds = try #require(renderer.lyricBounds(p, at: s(3)))
        #expect(abs(bounds.midX - 0.5) < 0.01 && abs(bounds.midY - 0.8) < 0.01 && bounds.width < 0.84)
        #expect(renderer.lyricBounds(p, at: s(20)) == nil)
    }
}
