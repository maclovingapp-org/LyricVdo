import Foundation
import LyricMedia
import Observation

/// Runs one export at a time and reports how it goes.
@MainActor @Observable
public final class ExportJob {
    public enum State: Equatable, Sendable {
        case idle
        case running(Double)
        case finished(URL, ExportReport)
        case failed(title: String, advice: String)
        case cancelled
    }
    public private(set) var state = State.idle
    public private(set) var startedAt: Date?
    @ObservationIgnored private var task: Task<Void, Never>?
    public init() {}

    public var isRunning: Bool { if case .running = state { true } else { false } }

    public func start(_ request: ExportRequest) {
        guard !isRunning else { return }
        state = .running(0)
        startedAt = .now
        task = Task { [weak self] in
            let activity = ProcessInfo.processInfo.beginActivity(options: [.userInitiated, .idleSystemSleepDisabled], reason: "Exporting a video")
            defer { ProcessInfo.processInfo.endActivity(activity) }
            let access = request.destination.startAccessingSecurityScopedResource()
            defer { if access { request.destination.stopAccessingSecurityScopedResource() } }
            do {
                let report = try await VideoExporter.export(request) { [weak self] value in
                    Task { @MainActor in self?.advance(to: value) }
                }
                self?.state = .finished(request.destination, report)
            } catch is CancellationError {
                self?.state = .cancelled
            } catch {
                let alert = EditorAlert(error)
                self?.state = .failed(title: alert.title, advice: alert.message)
            }
        }
    }
    private func advance(to value: Double) {
        if case .running(let shown) = state, value > shown { state = .running(value) }
    }

    public func cancel() { task?.cancel() }
    public func dismiss() { if !isRunning { state = .idle } }
    /// Waits for the current export to end.
    public func wait() async { await task?.value }

    /// Seconds left, once there is enough progress to judge by.
    public func remaining(now: Date) -> Double? {
        guard case .running(let value) = state, let startedAt, value > 0.03 else { return nil }
        return now.timeIntervalSince(startedAt) / value * (1 - value)
    }
}
