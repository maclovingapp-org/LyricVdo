import Foundation

/// A point or length on the timeline, as a whole number of microseconds, so saving and shifting never drift.
public struct MediaTime: Hashable, Comparable, Codable, Sendable {
    public var microseconds: Int64

    /// About three years. Times from files stay inside it, so sums and frame counts can't overflow.
    static let limit: Int64 = 100_000_000_000_000

    public init(microseconds: Int64) { self.microseconds = microseconds }
    public init(milliseconds: Int64) { microseconds = max(-Self.limit / 1_000, min(Self.limit / 1_000, milliseconds)) * 1_000 }
    public init(seconds: Double) {
        let value = (seconds * 1_000_000).rounded()
        microseconds = value.isFinite ? Int64(max(-Double(Self.limit), min(Double(Self.limit), value))) : 0
    }
    public init(from decoder: any Decoder) throws {
        microseconds = max(-Self.limit, min(Self.limit, try decoder.singleValueContainer().decode(Int64.self)))
    }
    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(microseconds)
    }

    public static let zero = MediaTime(microseconds: 0)
    public var seconds: Double { Double(microseconds) / 1_000_000 }

    public static func < (a: Self, b: Self) -> Bool { a.microseconds < b.microseconds }
    public static func + (a: Self, b: Self) -> Self { .init(microseconds: a.microseconds + b.microseconds) }
    public static func - (a: Self, b: Self) -> Self { .init(microseconds: a.microseconds - b.microseconds) }
    public static func += (a: inout Self, b: Self) { a = a + b }

    public func clamped(_ low: MediaTime, _ high: MediaTime) -> MediaTime { max(low, min(self, max(low, high))) }

    /// `1:02.345`, or `1:01:02.345` from one hour.
    public var display: String {
        let total = abs(microseconds) / 1_000
        let (hours, minutes, seconds, millis) = (total / 3_600_000, total / 60_000 % 60, total / 1_000 % 60, total % 1_000)
        let sign = microseconds < 0 ? "-" : ""
        return hours > 0
            ? String(format: "%@%lld:%02lld:%02lld.%03lld", sign, hours, minutes, seconds, millis)
            : String(format: "%@%lld:%02lld.%03lld", sign, minutes, seconds, millis)
    }

    /// Reads `83.5`, `1:23.5` or `1:01:02.345`, with a decimal point or comma. Returns nil for anything else.
    public init?(display text: String) {
        let parts = text.trimmingCharacters(in: .whitespaces).replacing(",", with: ".").split(separator: ":", omittingEmptySubsequences: false)
        guard (1...3).contains(parts.count) else { return nil }
        var total = 0.0
        for (index, part) in parts.enumerated() {
            guard let value = Double(part), value >= 0, value.isFinite, index == 0 || value < 60 else { return nil }
            total = total * 60 + value
        }
        self.init(seconds: total)
    }
}

public enum FrameRate: Int, Codable, CaseIterable, Sendable, Identifiable {
    case fps24 = 24, fps25 = 25, fps30 = 30, fps50 = 50, fps60 = 60
    public var id: Int { rawValue }

    /// The time of a frame, rounded to the nearest microsecond from the exact fraction.
    public func time(ofFrame frame: Int) -> MediaTime {
        let fps = Int64(rawValue)
        return MediaTime(microseconds: (Int64(frame) * 1_000_000 + fps / 2) / fps)
    }
    public func nearestFrame(to time: MediaTime) -> Int {
        Int((Double(time.microseconds) * Double(rawValue) / 1_000_000).rounded())
    }
    /// Frames needed to cover a length, rounding up, at least one.
    public func frameCount(for duration: MediaTime) -> Int {
        let fps = Int64(rawValue)
        return Int(max(1, (duration.microseconds * fps + 999_999) / 1_000_000))
    }
}
