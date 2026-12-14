import SwiftData
import SwiftUI

/// Choose which library books are on a shelf, and how they are grouped
/// into sections and ordered within them.
struct ShelfBooksView: View {
    @Bindable var shelf: Shelf

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Book.addedAt) private var library: [Book]

    /// Where books picked from the library go; the last section if unset.
    @State private var target: ShelfSection?
    @State private var renaming: ShelfSection?
    @State private var draftName = ""

    private var available: [Book] { library.filter { !shelf.contains($0) } }
    private var sections: [ShelfSection] { shelf.orderedSections }
    private var destination: ShelfSection? {
        target.flatMap { target in sections.first { $0 === target } } ?? sections.last
    }

    var body: some View {
        NavigationStack {
            List {
                ForEach(sections) { section in
                    shelfSection(section)
                }
                librarySection
            }
            .navigationTitle("Books")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Add All") { available.forEach { shelf.add($0, to: destination) } }
                        .disabled(available.isEmpty)
                }
                ToolbarItem(placement: .topBarLeading) {
                    Button("Add Section", systemImage: "rectangle.stack.badge.plus", action: addSection)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .alert("Section Name", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
                TextField("Name", text: $draftName)
                Button("Cancel", role: .cancel) {}
                Button("Save") {
                    let name = draftName.trimmingCharacters(in: .whitespaces)
                    if !name.isEmpty { renaming?.name = name }
                }
            }
            .onAppear {
                shelf.adoptUnsectioned()
                if shelf.sectionList.isEmpty { shelf.addSection(named: Shelf.defaultSectionName) }
            }
        }
    }

    private func shelfSection(_ section: ShelfSection) -> some View {
        Section {
            ForEach(section.orderedPlacements) { placement in
                if let book = placement.book {
                    BookLine(book: book)
                        .contextMenu { moveMenu(for: placement, in: section) }
                }
            }
            // Dragging only makes sense while the order is the user's own.
            .onMove(perform: section.sort == .manual ? { section.move(fromOffsets: $0, toOffset: $1) } : nil)
            .onDelete { remove(at: $0, in: section) }
            if section.placementList.isEmpty {
                Text("No books yet").foregroundStyle(.secondary)
            }
        } header: {
            header(for: section)
        }
    }

    private var librarySection: some View {
        Section {
            ForEach(available) { book in
                Button {
                    shelf.add(book, to: destination)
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
        } header: {
            HStack {
                Text("Library")
                Spacer()
                if sections.count > 1, let destination {
                    destinationMenu(current: destination)
                }
            }
            .textCase(nil)
        }
    }

    private func destinationMenu(current: ShelfSection) -> some View {
        let selection = Binding<ShelfSection>(get: { current }, set: { target = $0 })
        return Menu {
            Picker("Add to", selection: selection) {
                ForEach(sections) { section in
                    Text(section.name).tag(section)
                }
            }
        } label: {
            Text("Adding to \(current.name)")
        }
    }

    private func header(for section: ShelfSection) -> some View {
        let index = sections.firstIndex { $0 === section } ?? 0
        return HStack {
            Text(section.name)
            if section.sort != .manual {
                Text("· by \(section.sort.displayName.lowercased())").foregroundStyle(.secondary)
            }
            Spacer()
            Menu("Section options", systemImage: "ellipsis.circle") {
                Button("Rename", systemImage: "pencil") {
                    draftName = section.name
                    renaming = section
                }
                Picker("Sort", selection: Binding(get: { section.sort }, set: { section.sort = $0 })) {
                    ForEach(ShelfSection.Sort.allCases, id: \.self) { Text($0.displayName) }
                }
                .pickerStyle(.menu)
                Button("Move Up", systemImage: "arrow.up") { shelf.move(section, by: -1) }
                    .disabled(index == 0)
                Button("Move Down", systemImage: "arrow.down") { shelf.move(section, by: 1) }
                    .disabled(index >= sections.count - 1)
                Button("Delete Section", systemImage: "trash", role: .destructive) { delete(section) }
                    .disabled(sections.count < 2)
            }
            .labelStyle(.iconOnly)
        }
        .textCase(nil)
    }

    @ViewBuilder
    private func moveMenu(for placement: ShelfPlacement, in section: ShelfSection) -> some View {
        ForEach(sections.filter { $0 !== section }) { other in
            Button("Move to \(other.name)", systemImage: "folder") { shelf.move(placement, to: other) }
        }
        Button("Remove from Shelf", systemImage: "trash", role: .destructive) {
            shelf.remove(placement)
            modelContext.delete(placement)
        }
    }

    private func addSection() {
        let section = shelf.addSection(named: "New Section")
        target = section
        draftName = ""
        renaming = section
    }

    /// Deleting a section keeps its books: they join the neighbouring one.
    private func delete(_ section: ShelfSection) {
        if target === section { target = nil }
        shelf.remove(section)
        modelContext.delete(section)
    }

    private func remove(at offsets: IndexSet, in section: ShelfSection) {
        let placements = section.orderedPlacements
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
