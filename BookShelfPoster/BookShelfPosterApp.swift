import SwiftData
import SwiftUI

@main
struct BookShelfPosterApp: App {
    var body: some Scene {
        WindowGroup {
            LibraryView()
        }
        .modelContainer(for: [Book.self, Shelf.self])
    }
}
