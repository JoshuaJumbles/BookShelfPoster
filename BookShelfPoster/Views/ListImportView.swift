import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// Add many books at once from a pasted list or an exported library file.
struct ListImportView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Query private var books: [Book]

    @State private var model = ListImportModel()
    @State private var text = ""
    @State private var isChoosingFile = false
    @State private var fileFailed = false

    private var entries: [ImportEntry] { ListParser.parse(text) }

    var body: some View {
        NavigationStack {
            content
                .navigationTitle("Import List")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { dismiss() }
                    }
                    ToolbarItem(placement: .confirmationAction) { confirmButton }
                }
        }
        .interactiveDismissDisabled(model.phase != .input)
        .onDisappear { model.cancel() }
        .fileImporter(isPresented: $isChoosingFile,
                      allowedContentTypes: [.commaSeparatedText, .tabSeparatedText, .json, .plainText]) { result in
            load(result)
        }
        .alert("Couldn't read that file", isPresented: $fileFailed) {
            Button("OK", role: .cancel) {}
        }
    }

    @ViewBuilder private var confirmButton: some View {
        switch model.phase {
        case .input:
            Button("Find Books") { model.start(entries, library: books) }
                .disabled(entries.isEmpty)
        case .matching:
            EmptyView()
        case .review:
            Button("Add \(model.includedCount)") {
                model.addIncluded(to: modelContext)
                dismiss()
            }
            .disabled(model.includedCount == 0)
        }
    }

    @ViewBuilder private var content: some View {
        switch model.phase {
        case .input:
            input
        case .matching(let done, let total):
            ProgressView(value: Double(done), total: Double(max(total, 1))) {
                Text("Matching \(done) of \(total)")
            }
            .padding(40)
            .frame(maxWidth: 420)
        case .review:
            review
        }
    }

    private var input: some View {
        Form {
            Section {
                TextEditor(text: $text)
                    .frame(minHeight: 220)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .overlay(alignment: .topLeading) {
                        if text.isEmpty {
                            Text("Project Hail Mary by Andy Weir\nPiranesi - Susanna Clarke\nDune")
                                .foregroundStyle(.tertiary)
                                .padding(.top, 8)
                                .padding(.leading, 5)
                                .allowsHitTesting(false)
                        }
                    }
            } header: {
                Text("One book per line")
            } footer: {
                Text(entries.isEmpty
                     ? "Titles, optionally with an author. Audible links and product IDs work too."
                     : "\(entries.count) books found in this list.")
            }
            Section {
                Button("Choose File…", systemImage: "doc") { isChoosingFile = true }
            } footer: {
                Text("CSV or JSON library exports from Libation, OpenAudible or Audible Library Extractor.")
            }
        }
    }

    private var review: some View {
        List {
            Section {
                ForEach($model.rows) { $row in
                    ReviewRow(row: $row)
                }
            } header: {
                Text(summary)
            } footer: {
                Text(coverNote)
            }
        }
    }

    private var summary: String {
        let missing = model.rows.count - model.matchedCount
        return missing == 0 ? "\(model.matchedCount) matched" : "\(model.matchedCount) matched · \(missing) not found"
    }

    private var coverNote: String {
        switch model.coverSearch {
        case .idle, .finished: ""
        case .running(let done, let total):
            "Looking for print covers: \(done) of \(total). You can add the books without waiting."
        case .stopped:
            "The search for print covers was cut short; the remaining books keep their audiobook art."
        }
    }

    private func load(_ result: Result<URL, any Error>) {
        guard case .success(let url) = result else { return }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url),
              let contents = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1)
        else {
            fileFailed = true
            return
        }
        text = contents
    }
}

private struct ReviewRow: View {
    @Binding var row: ListImportModel.Row

    var body: some View {
        HStack(spacing: 12) {
            if let match = row.match {
                AsyncImage(url: match.artworkURL(maxDimension: 200)) { image in
                    image.resizable().aspectRatio(contentMode: .fit)
                } placeholder: {
                    CoverPlaceholder()
                }
                .frame(width: 44, height: 64)
                .clipShape(.rect(cornerRadius: 3))
                VStack(alignment: .leading, spacing: 2) {
                    Text(match.title).font(.headline).lineLimit(2)
                    Text(match.author).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                    Text(note(for: match)).font(.caption).foregroundStyle(.tertiary)
                }
                Spacer()
                Button(row.isIncluded ? "Included" : "Skipped",
                       systemImage: row.isIncluded ? "checkmark.circle.fill" : "circle") {
                    row.isIncluded.toggle()
                }
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .font(.title2)
            } else {
                CoverPlaceholder().frame(width: 44, height: 64).clipShape(.rect(cornerRadius: 3))
                VStack(alignment: .leading, spacing: 2) {
                    Text(row.entry.label).font(.headline).lineLimit(2)
                    Text("No match found").font(.subheadline).foregroundStyle(.orange)
                }
            }
        }
    }

    private func note(for match: CatalogueBook) -> String {
        if row.isInLibrary { return "Already in your library" }
        return match.hasPortraitCover ? "Print cover" : "Audiobook art"
    }
}
