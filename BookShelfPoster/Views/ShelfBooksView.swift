import SwiftData
import SwiftUI

/// Choose which library books are on a shelf, and in what order.
struct ShelfBooksView: View {
    @Bindable var shelf: Shelf

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Book.addedAt) private var library: [Book]

    private var available: [Book] { library.filter { !shelf.contains($0) } }

    var body: some View {
        NavigationStack {
            List {
                Section("On this shelf") {
                    ForEach(shelf.shelvedPlacements) { placement in
                        if let book = placement.book {
                            BookLine(book: book)
                        }
                    }
                    .onMove { shelf.move(fromOffsets: $0, toOffset: $1) }
                    .onDelete(perform: remove)
                    if shelf.shelvedPlacements.isEmpty {
                        Text("No books yet").foregroundStyle(.secondary)
                    }
                }
                Section("Library") {
                    ForEach(available) { book in
                        Button {
                            shelf.add(book)
                        } label: {
                            HStack {
                                BookLine(book: book)
                                Spacer()
                                Image(systemName: "plus.circle").foregroundStyle(.tint)
                            }
                        }
                        .foregroundStyle(.primary)
                    }
                    if available.isEmpty {
                        Text(library.isEmpty ? "Add books in the Library tab first." : "Every book is on this shelf.")
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle("Books")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Add All") { available.forEach { shelf.add($0) } }
                        .disabled(available.isEmpty)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private func remove(at offsets: IndexSet) {
        let placements = shelf.shelvedPlacements
        for placement in offsets.map({ placements[$0] }) {
            shelf.remove(placement)
            modelContext.delete(placement)
        }
    }
}

private struct BookLine: View {
    let book: Book

    var body: some View {
        HStack(spacing: 12) {
            CoverThumbnail(imageData: book.asset(for: .frontCover)?.imageData, height: 44)
            VStack(alignment: .leading) {
                Text(book.title).lineLimit(1)
                Text(book.author).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
        }
    }
}
