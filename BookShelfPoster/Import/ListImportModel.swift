import Foundation
import Observation
import SwiftData

/// Drives a list import: match every entry, look for print covers, then
/// add the books the user keeps.
@MainActor
@Observable
final class ListImportModel {
    struct Row: Identifiable {
        let id: Int
        let entry: ImportEntry
        var match: CatalogueBook?
        var isIncluded = false
        var isInLibrary = false
    }

    enum Phase: Equatable {
        case input
        case matching(done: Int, total: Int)
        case review
    }

    /// Progress of the search for print covers, which is slow by design.
    enum CoverSearch: Equatable {
        case idle, finished, stopped
        case running(done: Int, total: Int)
    }

    private(set) var phase = Phase.input
    private(set) var coverSearch = CoverSearch.idle
    var rows: [Row] = []

    var matcher = ListMatcher()
    var portraitSource: any PortraitCoverSource = AppleCatalogue()
    /// Apple allows roughly twenty searches a minute.
    var portraitSearchInterval = Duration.seconds(3.2)

    private var work: Task<Void, Never>?

    var includedCount: Int { rows.filter(\.isIncluded).count }
    var matchedCount: Int { rows.filter { $0.match != nil }.count }

    /// Matches `entries`, skipping books the library already holds.
    func start(_ entries: [ImportEntry], library: [Book]) {
        rows = entries.enumerated().map { Row(id: $0.offset, entry: $0.element) }
        phase = .matching(done: 0, total: rows.count)
        let savedIDs = Set(library.compactMap(\.catalogueID))
        let savedKeys = Set(library.map { Self.key(title: $0.title, author: $0.author) })
        work = Task {
            await matchAll(savedIDs: savedIDs, savedKeys: savedKeys)
            guard !Task.isCancelled else { return }
            phase = .review
            await findPortraitCovers()
        }
    }

    func cancel() {
        work?.cancel()
    }

    private static func key(title: String, author: String) -> String {
        let firstAuthor = author.components(separatedBy: ",").first ?? author
        return TitleMatching.mainTitle(title) + "|" + TitleMatching.normalised(firstAuthor)
    }

    private func matchAll(savedIDs: Set<String>, savedKeys: Set<String>) async {
        let matcher = matcher
        var done = 0
        // A few at a time keeps a long list quick without flooding the catalogue.
        for chunk in stride(from: 0, to: rows.count, by: 4) {
            let slice = rows[chunk..<min(chunk + 4, rows.count)]
            await withTaskGroup(of: (Int, CatalogueBook?).self) { group in
                for row in slice {
                    group.addTask { (row.id, await matcher.match(row.entry)) }
                }
                for await (id, match) in group {
                    guard let index = rows.firstIndex(where: { $0.id == id }) else { continue }
                    rows[index].match = match
                    if let match {
                        let inLibrary = savedIDs.contains(match.id)
                            || savedKeys.contains(Self.key(title: match.title, author: match.author))
                        rows[index].isInLibrary = inLibrary
                        rows[index].isIncluded = !inLibrary
                    }
                    done += 1
                    phase = .matching(done: done, total: rows.count)
                }
            }
            if Task.isCancelled { return }
        }
    }

    /// Swaps square audiobook art for the print edition's cover where one
    /// is found. Paced to respect the source, and safe to interrupt.
    private func findPortraitCovers() async {
        let ids = rows.filter { $0.match?.hasPortraitCover == false && !$0.isInLibrary }.map(\.id)
        guard !ids.isEmpty else {
            coverSearch = .finished
            return
        }
        for (count, id) in ids.enumerated() {
            coverSearch = .running(done: count, total: ids.count)
            guard let index = rows.firstIndex(where: { $0.id == id }), let match = rows[index].match else { continue }
            do {
                if let edition = try await matcher.portraitEdition(of: match, in: portraitSource),
                   let current = rows.firstIndex(where: { $0.id == id }) {
                    rows[current].match = edition
                }
                try await Task.sleep(for: portraitSearchInterval)
            } catch {
                coverSearch = Task.isCancelled ? .idle : .stopped
                return
            }
        }
        coverSearch = .finished
    }

    /// Starts adding the kept books and returns at once; each appears in
    /// the library straight away and its artwork fills in as it arrives.
    func addIncluded(to context: ModelContext, catalogue: any BookCatalogue = AppleCatalogue()) {
        cancel()
        let books = rows.filter(\.isIncluded).compactMap(\.match)
        Task {
            let importer = LibraryImporter(catalogue: catalogue)
            for chunk in stride(from: 0, to: books.count, by: 4) {
                // A few downloads at a time, all on the main actor with the context.
                let downloads = books[chunk..<min(chunk + 4, books.count)].map { book in
                    Task { @MainActor in _ = await importer.add(book, to: context) }
                }
                for download in downloads { await download.value }
            }
        }
    }
}
