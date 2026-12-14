import Foundation
import SwiftData
import Testing

@testable import BookShelfPoster

@MainActor
struct ModelTests {
    private func makeContext() throws -> ModelContext {
        let configuration = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(for: Book.self, Shelf.self, configurations: configuration)
        return ModelContext(container)
    }

    @Test func photoAssetWinsOverCatalogueArt() throws {
        let context = try makeContext()
        let book = Book(title: "Dune", author: "Frank Herbert")
        context.insert(book)

        let catalogue = BookAsset(face: .frontCover, source: .catalogue, imageData: Data([1]))
        let photo = BookAsset(face: .frontCover, source: .photo, imageData: Data([2]))
        book.assetList = [photo, catalogue]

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

    private func shelf(with titles: [String], in context: ModelContext) -> Shelf {
        let shelf = Shelf(name: "Favourites")
        context.insert(shelf)
        for title in titles {
            let book = Book(title: title, author: "Author")
            context.insert(book)
            shelf.add(book)
        }
        return shelf
    }

    private func titles(on shelf: Shelf) -> [String?] {
        shelf.orderedPlacements.map { $0.book?.title }
    }

    @Test func movingABookByOneSwapsNeighboursAndStopsAtTheEnds() throws {
        let shelf = shelf(with: ["A", "B", "C"], in: try makeContext())
        let first = try #require(shelf.orderedPlacements.first)

        shelf.move(first, by: 1)
        #expect(titles(on: shelf) == ["B", "A", "C"])
        shelf.move(first, by: 5)
        #expect(titles(on: shelf) == ["B", "C", "A"])
        shelf.move(first, by: -9)
        #expect(titles(on: shelf) == ["A", "B", "C"])
        #expect(shelf.orderedPlacements.map(\.order) == [0, 1, 2])
    }

    @Test func listStyleMoveMatchesOnMoveSemantics() throws {
        let shelf = shelf(with: ["A", "B", "C", "D"], in: try makeContext())

        let section = try #require(shelf.orderedSections.first)

        section.move(fromOffsets: IndexSet(integer: 0), toOffset: 3)
        #expect(titles(on: shelf) == ["B", "C", "A", "D"])
        section.move(fromOffsets: IndexSet(integer: 3), toOffset: 0)
        #expect(titles(on: shelf) == ["D", "B", "C", "A"])
    }

    @Test func removingABookClosesTheGap() throws {
        let shelf = shelf(with: ["A", "B", "C"], in: try makeContext())
        let middle = shelf.orderedPlacements[1]

        shelf.remove(middle)
        #expect(titles(on: shelf) == ["A", "C"])
        #expect(shelf.orderedPlacements.map(\.order) == [0, 1])
        #expect(shelf.contains(try #require(middle.book)) == false)
    }

    @Test func posterSizeRoundTripsThroughStoredInches() throws {
        let shelf = Shelf(name: "Wide")
        shelf.posterSize = .landscape
        #expect(shelf.posterWidthInches == 36)
        #expect(shelf.posterSize == .landscape)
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
