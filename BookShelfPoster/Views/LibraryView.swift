import SwiftData
import SwiftUI

/// The user's collected books, with the state of each book's artwork.
struct LibraryView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Book.addedAt) private var books: [Book]
    @State private var isSearching = false

    var body: some View {
        NavigationStack {
            Group {
                if books.isEmpty {
                    ContentUnavailableView {
                        Label("No books yet", systemImage: "books.vertical")
                    } description: {
                        Text("Books you add will appear here, ready to place on a shelf.")
                    } actions: {
                        Button("Add books") { isSearching = true }
                            .buttonStyle(.borderedProminent)
                    }
                } else {
                    List {
                        ForEach(books) { book in
                            BookRow(book: book)
                        }
                        .onDelete(perform: delete)
                    }
                }
            }
            .navigationTitle("Library")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button("Add books", systemImage: "plus") { isSearching = true }
                }
            }
            .sheet(isPresented: $isSearching) {
                CatalogueSearchView()
            }
        }
    }

    private func delete(at offsets: IndexSet) {
        for index in offsets {
            modelContext.delete(books[index])
        }
    }
}

private struct BookRow: View {
    let book: Book

    var body: some View {
        HStack(spacing: 12) {
            CoverThumbnail(imageData: book.asset(for: .frontCover)?.imageData)
            VStack(alignment: .leading, spacing: 4) {
                Text(book.title).font(.headline)
                Text(book.author).font(.subheadline).foregroundStyle(.secondary)
                HStack(spacing: 6) {
                    ForEach(BookAsset.Face.allCases, id: \.self) { face in
                        AssetChip(face: face, source: book.asset(for: face)?.source)
                    }
                }
            }
        }
        .padding(.vertical, 2)
    }
}

/// Shows where a face's artwork comes from, so missing assets are easy to spot.
private struct AssetChip: View {
    let face: BookAsset.Face
    let source: BookAsset.Source?

    private var label: String {
        let name = face == .spine ? "Spine" : "Cover"
        switch source {
        case .photo: return "\(name): photo"
        case .catalogue: return "\(name): catalogue"
        case nil: return "\(name): generated"
        }
    }

    var body: some View {
        Text(label)
            .font(.caption)
            .padding(.horizontal, 8)
            .padding(.vertical, 2)
            .background(source == nil ? Color.orange.opacity(0.2) : Color.green.opacity(0.2), in: Capsule())
    }
}

#Preview {
    LibraryView()
        .modelContainer(for: [Book.self, Shelf.self], inMemory: true)
}
