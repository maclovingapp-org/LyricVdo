import SwiftUI

struct GeneralSettings: View {
    let found: String?
    @AppStorage(Preferences.copiesMedia) private var copiesMedia = true
    @AppStorage(Preferences.safeAreas) private var showsSafeAreas = false

    var body: some View {
        Section("Projects") {
            Toggle(isOn: $copiesMedia) {
                Text("Copy media into projects").bold(found == "Copy media into projects")
                Text("Projects keep their own copies, so you can move them to another Mac. When this is off, projects use your files where they are.")
            }
        }
        Section("Canvas") {
            Toggle(isOn: $showsSafeAreas) {
                Text("Show safe areas").bold(found == "Show safe areas")
                Text("Lines that show where words stay clear of the edges and of buttons in phone apps.")
            }
        }
    }
}
