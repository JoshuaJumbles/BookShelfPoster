import SwiftUI

struct RootView: View {
    var body: some View {
        TabView {
            Tab("Library", systemImage: "books.vertical") {
                LibraryView()
            }
            Tab("Shelves", systemImage: "square.split.2x2") {
                ShelvesView()
            }
        }
    }
}
