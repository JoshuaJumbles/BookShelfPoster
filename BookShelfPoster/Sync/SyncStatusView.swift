import SwiftData
import SwiftUI

/// The cloud icon in a toolbar. Its symbol follows the sync state, and
/// tapping it opens the details.
struct SyncStatusButton: View {
    @State private var isShowing = false

    private var monitor: SyncMonitor { .shared }

    var body: some View {
        Button("iCloud Sync: \(monitor.summary)", systemImage: monitor.symbolName) { isShowing = true }
            .sheet(isPresented: $isShowing) { SyncStatusView() }
    }
}

struct SyncStatusView: View {
    @Environment(\.dismiss) private var dismiss
    @Query private var books: [Book]
    @Query private var shelves: [Shelf]

    private var monitor: SyncMonitor { .shared }

    var body: some View {
        NavigationStack {
            List {
                Section("This device") {
                    LabeledContent("Status", value: monitor.summary)
                    LabeledContent("Store", value: monitor.localOnlyReason == nil ? "iCloud" : "This device only")
                    if let reason = monitor.localOnlyReason {
                        Text(reason).font(.footnote).foregroundStyle(.secondary).textSelection(.enabled)
                    }
                    LabeledContent("iCloud account", value: monitor.account)
                    LabeledContent("Books here", value: "\(books.count)")
                    LabeledContent("Shelves here", value: "\(shelves.count)")
                }
                Section {
                    ForEach([SyncMonitor.Kind.setup, .export, .import], id: \.self) { kind in
                        row(kind, entry: monitor.latest(kind))
                    }
                } header: {
                    Text("Latest activity")
                } footer: {
                    Text("Screens last refreshed for imported changes: \(monitor.lastScreenRefresh.map { $0.formatted(date: .omitted, time: .standard) } ?? "not yet"). Export sends this device's changes up. Import brings other devices' changes down. Covers and spine photos can take a few minutes on first sync.")
                }
                Section {
                    ShareLink("Share Report",
                              item: monitor.report(bookCount: books.count, shelfCount: shelves.count))
                }
            }
            .navigationTitle("iCloud Sync")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .task { await monitor.refreshAccount() }
        }
    }

    @ViewBuilder
    private func row(_ kind: SyncMonitor.Kind, entry: SyncMonitor.Entry?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(kind.rawValue)
                Spacer()
                if let entry {
                    if entry.isRunning {
                        ProgressView()
                    } else {
                        Label(entry.succeeded ? "Done" : "Failed",
                              systemImage: entry.succeeded ? "checkmark.circle.fill" : "xmark.octagon.fill")
                            .foregroundStyle(entry.succeeded ? .green : .red)
                        Text((entry.ended ?? entry.started).formatted(date: .omitted, time: .shortened))
                            .foregroundStyle(.secondary)
                    }
                } else {
                    Text("Nothing yet").foregroundStyle(.secondary)
                }
            }
            if let error = entry?.error {
                Text(error).font(.footnote).foregroundStyle(.secondary).textSelection(.enabled)
            }
        }
    }
}
