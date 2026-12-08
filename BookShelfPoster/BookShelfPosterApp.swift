import SwiftData
import SwiftUI

@main
struct BookShelfPosterApp: App {
    var body: some Scene {
        WindowGroup {
            RootView()
        }
        .modelContainer(for: [Book.self, Shelf.self])
    }
}
