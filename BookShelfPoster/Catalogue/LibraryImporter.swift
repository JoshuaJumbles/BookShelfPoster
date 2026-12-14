import Foundation
import SwiftData

/// Turns a catalogue hit into a saved `Book` with its cover art.
@MainActor
struct LibraryImporter {
    /// Large enough for on-screen use on any device; print export fetches
    /// the full-resolution original via `Book.hiResCoverURL`.
    static let storedCoverDimension = 1200

    let catalogue: any BookCatalogue

    /// The book is inserted straight away; its cover and page count are
    /// filled in as they arrive and are simply left empty on failure.
    @discardableResult
    func add(_ item: CatalogueBook, to context: ModelContext) async -> Book {
        let book = Book(title: item.title, author: item.author,
                        hiResCoverURL: item.artworkURL(maxDimension: 10_000))
        book.catalogueID = item.id
        context.insert(book)

        let coverURL = item.artworkURL(maxDimension: Self.storedCoverDimension)
        if let data = try? await catalogue.imageData(from: coverURL) {
            book.assetList.append(BookAsset(face: .frontCover, source: .catalogue, imageData: data))
        }
        book.pageCount = await catalogue.pageCount(title: item.title, author: item.author)
        return book
    }
}
