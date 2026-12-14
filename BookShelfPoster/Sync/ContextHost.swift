import SwiftData
import SwiftUI

/// Owns the model context the screens read from, and replaces it when iCloud
/// brings in changes the current one has not picked up.
///
/// SwiftData saves imported changes to the store, but a context that already
/// holds those objects can keep showing their old values until relaunch. So
/// after each import the store is read through a fresh context and compared;
/// if anything differs, the screens are rebuilt on the fresh one.
struct ContextHost: View {
    let container: ModelContainer

    @State private var context: ModelContext
    @State private var generation = 0
    @Environment(\.scenePhase) private var scenePhase

    init(container: ModelContainer) {
        self.container = container
        _context = State(initialValue: container.mainContext)
    }

    var body: some View {
        RootView()
            .id(generation)
            .modelContext(context)
            .onChange(of: SyncMonitor.shared.importCount) {
                adoptImportedChanges()
            }
            .onChange(of: scenePhase) {
                if scenePhase != .active { try? context.save() }
                // Signing in or out of iCloud happens outside the app.
                if scenePhase == .active { Task { await SyncMonitor.shared.refreshAccount() } }
            }
            .task { await SyncMonitor.shared.refreshAccount() }
            .task { await simulateImportIfAsked() }
    }

    /// Development aid: `-debugSimulateImport YES` renames a book from
    /// another context a few seconds after launch and rebuilds the screens.
    private func simulateImportIfAsked() async {
        #if DEBUG
        guard UserDefaults.standard.bool(forKey: "debugSimulateImport") else { return }
        try? await Task.sleep(for: .seconds(5))
        let other = ModelContext(container)
        guard let first = try? other.fetch(FetchDescriptor<Book>(sortBy: [SortDescriptor(\.addedAt)])).first else { return }
        first.title = "Renamed \(Int.random(in: 100...999))"
        try? other.save()
        print("[sync] simulated import renamed a book to \(first.title)")
        // A save made inside the app reaches the current context by itself,
        // unlike a real import, so the rebuild has to be forced to test it.
        adoptImportedChanges(force: true)
        #endif
    }

    private func adoptImportedChanges(force: Bool = false) {
        try? context.save()
        let fresh = ModelContext(container)
        fresh.autosaveEnabled = true
        guard force || LibrarySnapshot.take(from: fresh) != LibrarySnapshot.take(from: context) else { return }
        context = fresh
        generation += 1
        SyncMonitor.shared.lastScreenRefresh = .now
        print("[sync] import changed the library; screens refreshed")
    }
}

/// Everything a screen shows about the library, cheap enough to compare
/// after every import. Image data itself is not read.
enum LibrarySnapshot {
    static func take(from context: ModelContext) -> [PersistentIdentifier: String] {
        var result: [PersistentIdentifier: String] = [:]
        for book in (try? context.fetch(FetchDescriptor<Book>())) ?? [] {
            let assets = book.assetList
                .map { "\($0.face.rawValue):\($0.source.rawValue):\($0.createdAt.timeIntervalSinceReferenceDate)" }
                .sorted()
            result[book.persistentModelID] = "\(book.title)|\(book.author)|\(String(describing: book.pageCount))|\(assets)"
        }
        for shelf in (try? context.fetch(FetchDescriptor<Shelf>())) ?? [] {
            result[shelf.persistentModelID] = "\(shelf.name)|\(shelf.posterWidthInches)|\(shelf.posterHeightInches)|\(shelf.finish.rawValue)|\(shelf.showsSectionLabels)"
        }
        for section in (try? context.fetch(FetchDescriptor<ShelfSection>())) ?? [] {
            result[section.persistentModelID] = "\(section.name)|\(section.order)|\(section.sort.rawValue)|\(String(describing: section.shelf?.persistentModelID))"
        }
        for placement in (try? context.fetch(FetchDescriptor<ShelfPlacement>())) ?? [] {
            result[placement.persistentModelID] = "\(placement.order)|\(placement.display.rawValue)|\(String(describing: placement.book?.persistentModelID))|\(String(describing: placement.shelf?.persistentModelID))|\(String(describing: placement.section?.persistentModelID))"
        }
        return result
    }
}
