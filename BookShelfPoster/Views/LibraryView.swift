import SwiftData
import SwiftUI

/// The user's collected books, with the state of each book's artwork.
struct LibraryView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Book.addedAt) private var books: [Book]
    @State private var isSearching = false
    @State private var isImporting = false
    @State private var filter = LibraryFilter.all

    private var visibleBooks: [Book] { books.filter(filter.matches) }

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
                        ForEach(visibleBooks) { book in
                            NavigationLink(value: book) {
                                BookRow(book: book)
                            }
                        }
                        .onDelete(perform: delete)
                    }
                    .overlay {
                        if visibleBooks.isEmpty {
                            ContentUnavailableView("Nothing missing", systemImage: "checkmark.circle",
                                                   description: Text("Every book has this artwork."))
                        }
                    }
                }
            }
            .navigationTitle("Library")
            .navigationDestination(for: Book.self) { book in
                BookDetailView(book: book)
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { SyncStatusButton() }
                ToolbarItemGroup(placement: .primaryAction) {
                    Menu("Filter", systemImage: filter == .all
                         ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill") {
                        Picker("Show", selection: $filter) {
                            ForEach(LibraryFilter.allCases) { Text($0.rawValue) }
                        }
                    }
                    Menu("Add books", systemImage: "plus") {
                        Button("Search Catalogue", systemImage: "magnifyingglass") { isSearching = true }
                        Button("Import List", systemImage: "list.bullet.rectangle") { isImporting = true }
                    }
                }
            }
            .sheet(isPresented: $isSearching) {
                CatalogueSearchView()
            }
            .sheet(isPresented: $isImporting) {
                ListImportView()
            }
        }
    }

    private func delete(at offsets: IndexSet) {
        for index in offsets {
            modelContext.delete(visibleBooks[index])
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
