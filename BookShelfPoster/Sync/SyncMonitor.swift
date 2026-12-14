import CloudKit
import CoreData
import Observation

/// Watches what iCloud sync is doing so it can be shown in the app. SwiftData
/// syncs through Core Data's CloudKit mirroring, which reports each setup,
/// import and export as a notification.
@MainActor
@Observable
final class SyncMonitor {
    static let shared = SyncMonitor()

    enum Kind: String, CaseIterable {
        case setup = "Setup", export = "Export", `import` = "Import", other = "Other"
    }

    struct Entry: Identifiable {
        let id: UUID
        var kind: Kind
        var started: Date
        var ended: Date?
        var succeeded: Bool
        var error: String?

        var isRunning: Bool { ended == nil }
    }

    /// Nil while the store syncs through iCloud; otherwise why it could not.
    var localOnlyReason: String?
    var account = "Checking…"
    /// False once iCloud has said there is no usable account; nil until asked.
    var hasAccount: Bool?
    /// Newest first.
    var entries: [Entry] = []
    /// Counts finished imports, so screens can check for changes after each.
    var importCount = 0
    /// When the screens were last rebuilt to show imported changes.
    var lastScreenRefresh: Date?

    private var observer: NSObjectProtocol?

    private init() {}

    func start() {
        guard observer == nil else { return }
        observer = NotificationCenter.default.addObserver(
            forName: NSPersistentCloudKitContainer.eventChangedNotification,
            object: nil,
            queue: .main
        ) { note in
            guard let event = note.userInfo?[NSPersistentCloudKitContainer.eventNotificationUserInfoKey]
                    as? NSPersistentCloudKitContainer.Event else { return }
            let entry = Entry(
                id: event.identifier,
                kind: Self.kind(of: event.type),
                started: event.startDate,
                ended: event.endDate,
                succeeded: event.succeeded,
                error: event.error.map(Self.describe)
            )
            MainActor.assumeIsolated { SyncMonitor.shared.record(entry) }
        }
    }

    func record(_ entry: Entry) {
        if let index = entries.firstIndex(where: { $0.id == entry.id }) {
            entries[index] = entry
        } else {
            entries.insert(entry, at: 0)
            if entries.count > 40 { entries.removeLast() }
        }
        if !entry.isRunning, entry.kind == .import, entry.succeeded {
            importCount += 1
        }
        if !entry.isRunning {
            print("[sync] \(entry.kind.rawValue) \(entry.succeeded ? "ok" : "FAILED") \(entry.error ?? "")")
        }
    }

    func refreshAccount() async {
        do {
            let status = try await CKContainer(identifier: BookShelfPosterApp.cloudContainer).accountStatus()
            hasAccount = status == .available
            switch status {
            case .available: account = "Signed in"
            case .noAccount: account = "Not signed in to iCloud"
            case .restricted: account = "iCloud is restricted on this device"
            case .temporarilyUnavailable: account = "iCloud is temporarily unavailable"
            case .couldNotDetermine: account = "Could not determine"
            @unknown default: account = "Unknown"
            }
        } catch {
            account = "Could not check: \(Self.describe(error))"
        }
        print("[sync] account: \(account)")
    }

    func latest(_ kind: Kind) -> Entry? {
        entries.first { $0.kind == kind }
    }

    var symbolName: String {
        // Without an account every setup fails; that is not worth a warning.
        if localOnlyReason != nil || hasAccount == false { return "icloud.slash" }
        if entries.contains(where: \.isRunning) { return "arrow.triangle.2.circlepath.icloud" }
        let failed = [Kind.setup, .import, .export].contains { kind in
            latest(kind).map { !$0.succeeded } ?? false
        }
        if failed { return "exclamationmark.icloud" }
        return entries.isEmpty ? "icloud" : "checkmark.icloud"
    }

    /// One line for VoiceOver and the status sheet.
    var summary: String {
        switch symbolName {
        case "icloud.slash": localOnlyReason == nil ? "Not signed in to iCloud" : "Not syncing"
        case "arrow.triangle.2.circlepath.icloud": "Syncing"
        case "exclamationmark.icloud": "Sync problem"
        case "checkmark.icloud": "Up to date"
        default: "Waiting for iCloud"
        }
    }

    /// Plain text for pasting into a bug report.
    func report(bookCount: Int, shelfCount: Int) -> String {
        let format = Date.FormatStyle(date: .omitted, time: .standard)
        var lines = [
            "Shelf Poster sync report",
            "Store: \(localOnlyReason.map { "this device only (\($0))" } ?? "iCloud")",
            "Account: \(account)",
            "On this device: \(bookCount) books, \(shelfCount) shelves",
            "Screens last refreshed after an import: \(lastScreenRefresh.map { $0.formatted(format) } ?? "never")",
            "Events (newest first):",
        ]
        for entry in entries {
            let state = entry.isRunning ? "running" : (entry.succeeded ? "ok" : "FAILED")
            lines.append("- \(entry.started.formatted(format)) \(entry.kind.rawValue) \(state)\(entry.error.map { ": \($0)" } ?? "")")
        }
        if entries.isEmpty { lines.append("- none yet") }
        return lines.joined(separator: "\n")
    }

    private nonisolated static func kind(of type: NSPersistentCloudKitContainer.EventType) -> Kind {
        switch type {
        case .setup: .setup
        case .import: .import
        case .export: .export
        @unknown default: .other
        }
    }

    /// Unpacks CloudKit's nested errors, which hide the useful part.
    nonisolated static func describe(_ error: Error) -> String {
        let nsError = error as NSError
        var text = "\(nsError.domain) \(nsError.code): \(nsError.localizedFailureReason ?? nsError.localizedDescription)"
        if let partial = nsError.userInfo[CKPartialErrorsByItemIDKey] as? [AnyHashable: Error] {
            let details = Set(partial.values.map { item -> String in
                let inner = item as NSError
                return "\(inner.domain) \(inner.code): \(inner.localizedDescription)"
            })
            text += " | " + details.sorted().prefix(4).joined(separator: " | ")
        }
        if let underlying = nsError.userInfo[NSUnderlyingErrorKey] as? NSError {
            text += " | underlying: \(underlying.domain) \(underlying.code): \(underlying.localizedDescription)"
        }
        return text
    }
}
