import SwiftUI

/// Shown once a poster file is ready: what was made, and where to send it.
struct ExportResultView: View {
    let output: PosterExporter.Output

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent("File", value: output.url.lastPathComponent)
                    LabeledContent("Format", value: output.format.displayName)
                    LabeledContent("Print size", value: printSize)
                    LabeledContent("Resolution", value: resolution)
                    LabeledContent("File size", value: Int64(output.byteCount)
                        .formatted(.byteCount(style: .file)))
                } footer: {
                    Text("Print at 100% scale, with no fit-to-page, to keep the books life-size.")
                }
                Section {
                    ShareLink(item: output.url) {
                        Label("Share or Save", systemImage: "square.and.arrow.up")
                    }
                }
            }
            .navigationTitle("Poster Ready")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
    }

    private var printSize: String {
        "\(Int(output.posterSize.width)) × \(Int(output.posterSize.height)) in"
    }

    private var resolution: String {
        let dpi = output.dpi
        let width = Int((output.posterSize.width * CGFloat(dpi)).rounded())
        let height = Int((output.posterSize.height * CGFloat(dpi)).rounded())
        return "\(dpi) dpi · \(width) × \(height) px"
    }
}
