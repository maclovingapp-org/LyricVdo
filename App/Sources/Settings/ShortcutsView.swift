import SwiftUI

struct ShortcutsView: View {
    static let windowID = "shortcuts"
    private static let groups: [(title: String, keys: [(keys: String, action: String)])] = [
        ("Playing", [("Space", "Play or pause"), ("← →", "One frame back or forward"), ("⇧← ⇧→", "One second back or forward"), ("Home End", "Start or end of the video")]),
        ("Timing", [("↑ ↓", "Previous or next line"), ("[ ]", "Start or end the line at the playhead"), ("⌥← ⌥→", "Nudge earlier or later"), ("⌥⇧← ⌥⇧→", "Nudge by the larger step"), ("⌘ while dragging", "Don’t snap")]),
        ("Tapping along", [("Space", "The next line or word starts now"), ("↓", "The line ends now"), ("Delete", "Take back the last tap"), ("Esc", "Finish")]),
        ("Timeline", [("Pinch or ⌘ scroll", "Zoom at the pointer"), ("⌘+ ⌘−", "Zoom at the playhead"), ("⌘0", "Show the whole video")]),
    ]

    var body: some View {
        Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 20, verticalSpacing: 8) {
            ForEach(Self.groups, id: \.title) { group in
                Text(group.title).font(.headline).accessibilityAddTraits(.isHeader).padding(.top, 8)
                ForEach(group.keys, id: \.action) { item in
                    GridRow {
                        Text(item.keys).foregroundStyle(.secondary).gridColumnAlignment(.trailing)
                        Text(item.action)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .padding(24)
        .fixedSize()
    }
}
