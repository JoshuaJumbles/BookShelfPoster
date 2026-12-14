import SwiftData
import SwiftUI

@main
struct BookShelfPosterApp: App {
    /// The iCloud container that carries the library between devices.
    static let cloudContainer = "iCloud.com.joshuajumbles.BookShelfPoster"

    let container: ModelContainer = {
        let schema = Schema([Book.self, BookAsset.self, Shelf.self, ShelfSection.self, ShelfPlacement.self])
        // Sync through the user's private iCloud database. If that can't be
        // set up (for example a build without the iCloud entitlement), keep
        // working from the same store on this device only.
        SyncMonitor.shared.start()
        let synced = ModelConfiguration(schema: schema, cloudKitDatabase: .private(cloudContainer))
        do {
            return try ModelContainer(for: schema, configurations: synced)
        } catch {
            SyncMonitor.shared.localOnlyReason = SyncMonitor.describe(error)
        }
        let local = ModelConfiguration(schema: schema, cloudKitDatabase: .none)
        do {
            return try ModelContainer(for: schema, configurations: local)
        } catch {
            fatalError("Could not open the Shelf Poster store: \(error)")
        }
    }()

    var body: some Scene {
        WindowGroup {
            ContextHost(container: container)
        }
        .modelContainer(container)
    }
}
