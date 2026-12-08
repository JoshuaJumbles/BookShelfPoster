import Foundation
import SwiftData
import Testing

@testable import BookShelfPoster

@MainActor
struct ModelTests {
    private func makeContext() throws -> ModelContext {
        let configuration = ModelConfiguration(isStoredInMemoryOnly: true)
        let container = try ModelContainer(for: Book.self, Shelf.self, configurations: configuration)
        return ModelContext(container)
    }

    @Test func photoAssetWinsOverCatalogueArt() throws {
        let context = try makeContext()
        let book = Book(title: "Dune", author: "Frank Herbert")
        context.insert(book)

        let catalogue = BookAsset(face: .frontCover, source: .catalogue, imageData: Data([1]))
        let photo = BookAsset(face: .frontCover, source: .photo, imageData: Data([2]))
        book.assets = [photo, catalogue]

        #expect(book.asset(for: .frontCover)?.source == .photo)
        #expect(book.asset(for: .spine) == nil)
    }

    @Test func addingBooksKeepsShelfOrder() throws {
        let context = try makeContext()
        let shelf = Shelf(name: "Favourites")
        context.insert(shelf)

        for title in ["First", "Second", "Third"] {
            let book = Book(title: title, author: "Author")
            context.insert(book)
            shelf.add(book)
        }

        #expect(shelf.orderedPlacements.map { $0.book?.title } == ["First", "Second", "Third"])
    }

    @Test func deletingBookRemovesItsPlacements() throws {
        let context = try makeContext()
        let shelf = Shelf(name: "Favourites")
        let book = Book(title: "Circe", author: "Madeline Miller")
        context.insert(shelf)
        context.insert(book)
        shelf.add(book, display: .faceOut)
        try context.save()

        context.delete(book)
        try context.save()

        #expect(try context.fetch(FetchDescriptor<ShelfPlacement>()).isEmpty)
    }
}
