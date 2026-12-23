/// A word a speech model heard in the song, at its place in the song file.
public struct HeardWord: Equatable, Sendable {
    /// As the model wrote it, with any white space around it.
    public var text: String
    public var start: MediaTime
    public var end: MediaTime
    /// 0 to 1.
    public var confidence: Double
    public init(text: String, start: MediaTime, end: MediaTime, confidence: Double) {
        self.text = text; self.start = start; self.end = end; self.confidence = confidence
    }
}
