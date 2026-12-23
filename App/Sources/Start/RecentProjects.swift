import SwiftUI

struct RecentProjects: View {
    let urls: [URL]
    @Environment(AppState.self) private var state

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Recent").font(.subheadline).bold().foregroundStyle(.secondary).padding(.bottom, 4)
            ForEach(urls, id: \.self) { url in
                Button { state.open(url) } label: {
                    HStack {
                        Label(url.deletingPathExtension().lastPathComponent, systemImage: "film")
                        Spacer()
                        Text(url.deletingLastPathComponent().lastPathComponent).font(.subheadline).foregroundStyle(.secondary)
                    }
                    .lineLimit(1)
                    .frame(height: Metrics.rowHeight)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .help(url.path(percentEncoded: false))
            }
        }
    }
}
