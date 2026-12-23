import LyricMedia

public enum WaveformState: Equatable, Sendable {
    case none, loading(Double), ready(Waveform), failed(String)
    public var waveform: Waveform? { if case .ready(let value) = self { value } else { nil } }
}
