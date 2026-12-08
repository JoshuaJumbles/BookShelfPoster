import SwiftData
import SwiftUI

/// Search the online catalogue and add hits to the library.
struct CatalogueSearchView: View {
    var catalogue: any BookCatalogue = AppleCatalogue()

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Query private var books: [Book]

    @State private var query = ""
    @State private var phase = Phase.idle
    @State private var adding = Set<String>()

    private enum Phase {
        case idle, searching, failed
        case results([CatalogueBook])
    }

    private var savedIDs: Set<String> { Set(books.compactMap(\.catalogueID)) }

    var body: some View {
        NavigationStack {
            content
                .navigationTitle("Add Books")
                .navigationBarTitleDisplayMode(.inline)
                .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always),
                            prompt: "Title or author")
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { dismiss() }
                    }
                }
                .task(id: query) { await search() }
        }
    }

    @ViewBuilder private var content: some View {
        switch phase {
        case .idle:
            ContentUnavailableView("Find a book", systemImage: "magnifyingglass",
                                   description: Text("Search by title or author."))
        case .searching:
            ProgressView()
        case .failed:
            ContentUnavailableView("Search failed", systemImage: "wifi.exclamationmark",
                                   description: Text("Check your connection and try again."))
        case .results(let results) where results.isEmpty:
            ContentUnavailableView.search(text: query)
        case .results(let results):
            List(results) { result in
                ResultRow(result: result, isSaved: savedIDs.contains(result.id),
                          isAdding: adding.contains(result.id)) {
                    add(result)
                }
            }
            .listStyle(.plain)
        }
    }

    private func search() async {
        let term = query.trimmingCharacters(in: .whitespaces)
        guard term.count >= 2 else {
            phase = .idle
            return
        }
        // Debounce: a newer keystroke cancels this task during the sleep.
        guard (try? await Task.sleep(for: .milliseconds(350))) != nil else { return }
        phase = .searching
        do {
            let results = try await catalogue.search(term)
            if !Task.isCancelled { phase = .results(results) }
        } catch {
            if !Task.isCancelled { phase = .failed }
        }
    }

    private func add(_ result: CatalogueBook) {
        adding.insert(result.id)
        Task {
            await LibraryImporter(catalogue: catalogue).add(result, to: modelContext)
            adding.remove(result.id)
        }
    }
}

private struct ResultRow: View {
    let result: CatalogueBook
    let isSaved: Bool
    let isAdding: Bool
    let add: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            AsyncImage(url: result.artworkURL(maxDimension: 200)) { image in
                image.resizable().aspectRatio(contentMode: .fit)
            } placeholder: {
                CoverPlaceholder()
            }
            .frame(width: 44, height: 64)
            .clipShape(.rect(cornerRadius: 3))

            VStack(alignment: .leading, spacing: 2) {
                Text(result.title).font(.headline).lineLimit(2)
                Text(result.author).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                if !result.hasPortraitCover {
                    Text("Audiobook art only").font(.caption).foregroundStyle(.tertiary)
                }
            }
            Spacer()
            if isAdding {
                ProgressView()
            } else if isSaved {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                    .accessibilityLabel("In library")
            } else {
                Button("Add", systemImage: "plus.circle", action: add)
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
            }
        }
        .font(.title3)
    }
}
