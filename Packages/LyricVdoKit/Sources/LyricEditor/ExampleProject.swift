import AVFoundation
import CoreGraphics
import Foundation
import ImageIO
import LyricCore
import LyricMedia
import LyricRender
import UniformTypeIdentifiers

/// A small finished project to explore. The tune, pictures and words are original and made here, so nothing in it
/// belongs to anyone else.
public enum ExampleProject {
    static let lines: [(text: String, language: String, start: Double, end: Double)] = [
        ("ভোরের আলো ডাকে আমায়", "bn", 2, 5.5),
        ("নদীর গানে মন ভেসে যায়", "bn", 6, 9.5),
        ("चलो साथ चलें उजाले तक", "hi", 10, 13.5),
        ("We follow the river home", "en", 14, 17.5),
    ]

    /// Writes the files into `folder` and returns the project with where its media is.
    public static func make(in folder: URL, canvas: Canvas = .landscape) throws -> (project: Project, song: URL, pictures: [URL]) {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let song = folder.appending(path: "River Morning.wav")
        try writeTune(to: song)
        let pictures = try [false, true].map { night in
            let url = folder.appending(path: night ? "Evening River.png" : "Morning River.png")
            try writePicture(night: night, to: url)
            return url
        }
        var project = Project(canvas: canvas)
        let audio = MediaItem(kind: .audio, name: song.lastPathComponent, storage: .embedded(fileName: song.lastPathComponent))
        let images = pictures.map { MediaItem(kind: .image, name: $0.lastPathComponent, storage: .embedded(fileName: $0.lastPathComponent)) }
        project.media = [audio] + images
        project.song = Song(mediaID: audio.id, sourceDuration: MediaTime(seconds: length))
        project.song?.fadeOut = MediaTime(seconds: 1.5)
        project.background.pictures = images.map { Picture(mediaID: $0.id, duration: MediaTime(seconds: length / 2)) }
        project.background.tint = RGBA(0x0B1B2B)
        project.background.tintOpacity = 0.5
        project.lyrics = lines.map {
            LyricLine(text: $0.text, start: MediaTime(seconds: $0.start), end: MediaTime(seconds: $0.end), language: $0.language)
        }
        project.cards = [TextCard(heading: "River Morning", detail: "An example song", start: .zero, duration: MediaTime(seconds: 1.9))]
        return (project, song, pictures)
    }

    static let length = 20.0

    private static func writeTune(to url: URL) throws {
        let rate = 48_000.0
        let file = try AVAudioFile(forWriting: url, settings: [
            AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: rate, AVNumberOfChannelsKey: 2, AVLinearPCMBitDepthKey: 16,
        ])
        guard let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(length * rate)),
              let channels = buffer.floatChannelData else { throw CocoaError(.fileWriteUnknown) }
        buffer.frameLength = buffer.frameCapacity
        let total = Int(buffer.frameLength)
        func note(_ semitone: Int, at start: Double, lasting: Double, level: Double, pan: Double) {
            let frequency = 220 * pow(2, Double(semitone) / 12)
            let first = Int(start * rate)
            for index in 0..<Int(lasting * rate) where first + index < total {
                let t = Double(index) / rate
                let envelope = min(1, t / 0.01) * exp(-t * 2.4 / lasting) * min(1, (lasting - t) / 0.05)
                let phase = 2 * Double.pi * frequency * t
                let value = (sin(phase) + 0.35 * sin(2 * phase) * exp(-t * 4) + 0.12 * sin(3 * phase) * exp(-t * 7)) * envelope * level
                channels[0][first + index] += Float(value * (1 - pan))
                channels[1][first + index] += Float(value * pan)
            }
        }
        for channel in 0..<2 { for index in 0..<total { channels[channel][index] = 0 } }
        // Half a second a beat: a bass note for each bar, broken chords and a small pentatonic tune.
        let chords = [[0, 4, 7], [-3, 0, 4], [5, 9, 12], [-5, -1, 2]]
        let tune = [12, 14, 16, 19, 16, 14, 12, 9, 12, 14, 16, 14, 12, 9, 7, 9]
        for beat in 0..<Int(length * 2) {
            let time = Double(beat) / 2, chord = chords[beat / 4 % 4]
            if beat % 4 == 0 { note(chord[0] - 12, at: time, lasting: 1.9, level: 0.26, pan: 0.5) }
            note(chord[beat % 3], at: time, lasting: 0.9, level: 0.12, pan: 0.3)
            if beat >= 4, beat < 36 { note(tune[beat % 16], at: time, lasting: 0.7, level: 0.17, pan: 0.62) }
        }
        try file.write(from: buffer)
    }

    private static func writePicture(night: Bool, to url: URL) throws {
        let width = 2400, height = 1600
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { throw CocoaError(.fileWriteUnknown) }
        func color(_ hex: UInt32, _ alpha: Double = 1) -> CGColor { RGBA(hex, alpha: alpha).cgColor }
        let sky = night ? [color(0x141B3C), color(0x5B3A6B), color(0xD9795D)] : [color(0x3E7CA6), color(0xA9CBD0), color(0xF6D9A8)]
        if let gradient = CGGradient(colorsSpace: space, colors: sky as CFArray, locations: [0, 0.55, 1]) {
            context.drawLinearGradient(gradient, start: CGPoint(x: 0, y: height), end: CGPoint(x: 0, y: 560), options: [.drawsAfterEndLocation])
        }
        context.setFillColor(night ? color(0xF7E7C6) : color(0xFFF6DC))
        context.fillEllipse(in: CGRect(x: night ? 1640 : 560, y: 860, width: 210, height: 210))
        // Hills, far to near.
        let hills: [(UInt32, Double, Double, Double)] = night
            ? [(0x4A3560, 760, 90, 0.0031), (0x30274D, 660, 70, 0.0044), (0x1B1A38, 560, 60, 0.0060)]
            : [(0x86A9A8, 760, 90, 0.0031), (0x56837F, 660, 70, 0.0044), (0x2F5D58, 560, 60, 0.0060)]
        for (index, hill) in hills.enumerated() {
            context.move(to: .zero)
            for x in stride(from: 0, through: width, by: 8) {
                let wave = sin(Double(x) * hill.3 + Double(index) * 2.1) + 0.4 * sin(Double(x) * hill.3 * 2.3 + 1)
                context.addLine(to: CGPoint(x: Double(x), y: hill.1 + wave * hill.2))
            }
            context.addLine(to: CGPoint(x: width, y: 0))
            context.closePath()
            context.setFillColor(color(hill.0))
            context.fillPath()
        }
        // The river, with light on it.
        context.setFillColor(night ? color(0x2A2B55) : color(0x7FB0B8))
        context.fill(CGRect(x: 0, y: 0, width: width, height: 430))
        for row in 0..<26 {
            let y = 415 - Double(row) * 16, span = 90 + Double(row) * 34, middle = night ? 1745.0 : 665.0
            let shift = sin(Double(row) * 1.7) * 40
            context.setFillColor(night ? color(0xF0B48A, 0.42) : color(0xFFF3D6, 0.5))
            context.fillEllipse(in: CGRect(x: middle - span / 2 + shift, y: y, width: span, height: 5))
        }
        guard let image = context.makeImage(),
              let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else { throw CocoaError(.fileWriteUnknown) }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { throw CocoaError(.fileWriteUnknown) }
    }
}
