import LyricEditor
import SwiftUI

/// Things worth knowing before a long export.
struct ExportChecks: View {
    let model: EditorModel
    var body: some View {
        let lyrics = model.project.lyrics
        let untimed = lyrics.count { !$0.isTimed }
        let unchecked = lyrics.count(where: \.needsReview)
        if !model.missingMedia.isEmpty || untimed > 0 || unchecked > 0 || model.project.song == nil {
            InspectorSection("Before You Export") {
                if !model.missingMedia.isEmpty { Notice(.warning, "Some files are missing. Find them in the Import step.") }
                if untimed > 0 { Notice(.warning, untimed == 1 ? "1 line has no timing and won’t show." : "\(untimed) lines have no timing and won’t show.") }
                if unchecked > 0 { Notice(.warning, unchecked == 1 ? "1 line has suggested timing you haven’t checked." : "\(unchecked) lines have suggested timing you haven’t checked.") }
                if model.project.song == nil { Notice(.info, "There is no song, so the video is silent.") }
            }
        }
    }
}
