import AppKit
import LyricCore
import LyricEditor
import SwiftUI

struct ExportStatus: View {
    let model: EditorModel
    let screen: EditorScreen

    var body: some View {
        let job = model.export
        VStack(alignment: .leading, spacing: 10) {
            switch job.state {
            case .running(let value):
                ProgressView(value: value) { Text("Exporting") } currentValueLabel: {
                    HStack {
                        Text(value, format: .percent.precision(.fractionLength(0)))
                        Spacer()
                        if let left = job.remaining(now: .now) {
                            Text("About \(Duration.seconds(max(1, left.rounded())).formatted(.units(allowed: [.hours, .minutes, .seconds], width: .wide, maximumUnitCount: 1))) left")
                        }
                    }
                    .monospacedDigit()
                }
                Button("Cancel Export", role: .cancel, action: job.cancel)
            case .finished(let url, let report):
                Notice(.success, "“\(url.lastPathComponent)” is ready. It was opened and checked: \(report.width) × \(report.height), \(MediaTime(seconds: report.duration).shown), \(report.bytes.formatted(.byteCount(style: .file))).")
                HStack {
                    Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
                    Button("Open") { NSWorkspace.shared.open(url) }
                }
            case .failed(let title, let advice): Notice(.warning, "\(title) \(advice)")
            case .cancelled: Notice(.info, "The export was cancelled. No file was changed.")
            case .idle: EmptyView()
            }
            if !job.isRunning {
                Button { ExportActions.export(model, name: screen.name) } label: { Text("Export Video…").frame(maxWidth: .infinity) }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .disabled(!model.canExport)
            }
        }
    }
}
