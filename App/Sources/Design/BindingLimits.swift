import SwiftUI

extension Binding where Value: Comparable & Hashable & Sendable {
    /// Keeps typed and dragged values in range.
    func limited(to range: ClosedRange<Value>) -> Binding<Value> { self[limitedTo: range] }
}
