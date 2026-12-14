import SwiftData
import SwiftUI

/// The user's saved shelf designs.
struct ShelvesView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Shelf.createdAt) private var shelves: [Shelf]
    @State private var path: [Shelf] = []

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if shelves.isEmpty {
                    ContentUnavailableView {
                        Label("No shelves yet", systemImage: "square.split.2x2")
                    } description: {
                        Text("A shelf is one poster: a bookcase and the books you place on it.")
                    } actions: {
                        Button("New shelf", action: addShelf).buttonStyle(.borderedProminent)
                    }
                } else {
                    List {
                        ForEach(shelves) { shelf in
                            NavigationLink(value: shelf) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(shelf.name).font(.headline)
                                    Text("\(shelf.shelvedPlacements.count) books · \(shelf.posterSize.rawValue)")
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                        .onDelete { offsets in
                            for index in offsets { modelContext.delete(shelves[index]) }
                        }
                    }
                }
            }
            .navigationTitle("Shelves")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { SyncStatusButton() }
                ToolbarItem(placement: .primaryAction) {
                    Button("New shelf", systemImage: "plus", action: addShelf)
                }
            }
            .navigationDestination(for: Shelf.self) { shelf in
                ShelfEditorView(shelf: shelf)
            }
        }
    }

    private func addShelf() {
        let shelf = Shelf(name: shelves.isEmpty ? "Favourites" : "Shelf \(shelves.count + 1)")
        modelContext.insert(shelf)
        path = [shelf]
    }
}

#Preview {
    ShelvesView()
        .modelContainer(for: [Book.self, Shelf.self], inMemory: true)
}
