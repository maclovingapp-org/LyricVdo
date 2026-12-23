import Foundation

/// A problem to show the person, with what to do about it.
public struct EditorAlert: Identifiable, Equatable, Sendable {
    public let id = UUID()
    public var title: String
    public var message: String
    public init(title: String, message: String) { self.title = title; self.message = message }
    public init(_ error: any Error) {
        let local = error as? any LocalizedError
        title = local?.errorDescription ?? error.localizedDescription
        message = local?.recoverySuggestion ?? ""
    }
}
