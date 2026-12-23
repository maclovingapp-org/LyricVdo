import LyricEditor
import SwiftUI

struct TimelinePanel: View {
    let model: EditorModel
    let screen: EditorScreen

    var body: some View {
        let lanes = TimelineLanes(project: model.project)
        VStack(spacing: 4) {
            TimelineBar(model: model, screen: screen)
            HStack(alignment: .top, spacing: 0) {
                VStack(alignment: .leading, spacing: TimelineLanes.gap) {
                    ForEach(lanes.lanes, id: \.self) { lane in
                        Text(TimelineLanes.title(lane))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .frame(height: TimelineLanes.height(lane))
                    }
                }
                .frame(width: TimelineLanes.labelWidth, alignment: .leading)
                .accessibilityHidden(true)
                TimelineSurface(model: model, state: screen.timeline)
                    .overlay(alignment: .topLeading) { SongLaneStatus(model: model).offset(y: lanes.top(of: .song)) }
            }
            .frame(height: lanes.totalHeight + TimelineLanes.scrollerSpace)
        }
        .padding(.top, 6)
        .padding(.leading, 14)
        .padding(.trailing, 14)
        .padding(.bottom, 4)
    }
}
