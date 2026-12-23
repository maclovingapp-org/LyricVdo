import LyricEditor
import SwiftUI

extension View {
    /// Shows a problem and clears it when the person has read it.
    func alert(item: Binding<EditorAlert?>) -> some View {
        alert(item.wrappedValue?.title ?? "", isPresented: item.isPresent, presenting: item.wrappedValue) { _ in
            Button("OK") {}
        } message: { Text($0.message) }
    }
}

extension Optional {
    /// Whether there is a value. Setting it to false clears the value, so `$item.isPresent` can show an alert.
    var isPresent: Bool {
        get { self != nil }
        set { if !newValue { self = nil } }
    }
}
