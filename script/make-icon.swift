// Draws LyricVdo's app icon: three lines of a lyric, the middle one filling with colour as it is sung, cut by a
// playhead. Original artwork. Writes the light, dark and tinted PNGs for App/Resources/AppIcon.icon.
// Run: swift script/make-icon.swift
import AppKit

func rgb(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
}
struct Palette { var ground, quiet, words, sung, head: CGColor }
let palettes = [
    "light": Palette(ground: rgb(0x14515C), quiet: rgb(0x3F7C85), words: rgb(0xF4F1E6), sung: rgb(0xFFC145), head: rgb(0xFF6B4A)),
    "dark": Palette(ground: rgb(0x10191C), quiet: rgb(0x2C4146), words: rgb(0xE9E6DA), sung: rgb(0xFFC145), head: rgb(0xFF6B4A)),
    "tinted": Palette(ground: rgb(0x141414), quiet: rgb(0x3C3C3C), words: rgb(0x8C8C8C), sung: rgb(0xF2F2F2), head: rgb(0xFFFFFF)),
]
func draw(_ c: CGContext, _ p: Palette) {
    c.setFillColor(p.ground)
    c.fill(CGRect(x: 0, y: 0, width: 1024, height: 1024))
    func bar(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, _ color: CGColor) {
        c.addPath(CGPath(roundedRect: CGRect(x: x, y: y - height / 2, width: width, height: height), cornerWidth: height / 2, cornerHeight: height / 2, transform: nil))
        c.setFillColor(color); c.fillPath()
    }
    // The lines before and after, as words.
    bar(282, 748, 190, 70, p.quiet); bar(504, 748, 238, 70, p.quiet)
    bar(312, 276, 262, 70, p.quiet); bar(606, 276, 106, 70, p.quiet)
    // The line being sung: three words, coloured up to the playhead.
    let words: [(CGFloat, CGFloat)] = [(152, 232), (420, 296), (752, 120)]
    let head: CGFloat = 590
    for (color, clip) in [(p.words, CGRect(x: 0, y: 0, width: 1024, height: 1024)), (p.sung, CGRect(x: 0, y: 0, width: head, height: 1024))] {
        c.saveGState(); c.clip(to: clip)
        for word in words { bar(word.0, 512, word.1, 132, color) }
        c.restoreGState()
    }
    c.setFillColor(p.ground); c.fill(CGRect(x: head - 26, y: 372, width: 52, height: 280))
    bar(head - 13, 512, 26, 316, p.head)
}
let folder = URL(filePath: "App/Resources/AppIcon.icon/Assets")
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
for (name, palette) in palettes {
    let context = CGContext(data: nil, width: 1024, height: 1024, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    draw(context, palette)
    try NSBitmapImageRep(cgImage: context.makeImage()!).representation(using: .png, properties: [:])!.write(to: folder.appending(path: "\(name).png"))
}
