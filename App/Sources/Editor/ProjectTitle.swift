import SwiftUI

struct ProjectTitle: View {
    let screen: EditorScreen

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(screen.name).font(.headline).truncationMode(.middle).help(screen.name).accessibilityAddTraits(.isHeader)
            Text(status).font(.subheadline).foregroundStyle(screen.saveStatus == .failed ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary))
        }
        .lineLimit(1)
        .padding(.leading, 6)
        .accessibilityElement(children: .combine)
    }

    private var status: String {
        switch screen.saveStatus {
        case .unsaved: "Not saved yet"
        case .edited: "Edited"
        case .saving: "Saving…"
        case .saved: "Saved"
        case .failed: "Couldn’t save"
        }
    }
}
