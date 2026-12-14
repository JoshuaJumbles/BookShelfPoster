import Foundation
import SwiftData
import Testing

@testable import BookShelfPoster

struct CatalogueParsingTests {
    private let ebookJSON = Data("""
    {"resultCount": 2, "results": [
      {"trackId": 42, "trackName": "Dune", "artistName": "Frank Herbert",
       "artworkUrl100": "https://example.com/art/v4/aa/bb/cover.jpg/100x100bb.jpg"},
      {"trackId": 43, "trackName": "No Artwork", "artistName": "Nobody"}
    ]}
    """.utf8)

    private let audiobookJSON = Data("""
    {"resultCount": 2, "results": [
      {"collectionId": 7, "collectionName": "Dune (Unabridged)", "artistName": "Frank Herbert",
       "artworkUrl100": "https://example.com/art/v4/cc/dd/rm_image.jpg/100x100bb.jpg"},
      {"collectionId": 8, "collectionName": "An Audio Original", "artistName": "Some Author",
       "artworkUrl100": "https://example.com/art/v4/ee/ff/rm_image.jpg/100x100bb.jpg"}
    ]}
    """.utf8)

    @Test func parsesEbooksAndSkipsIncompleteItems() throws {
        let books = try AppleCatalogue.parseSearch(ebookJSON, format: .ebook)
        #expect(books.map(\.id) == ["ebook-42"])
        #expect(books.first?.title == "Dune")
        #expect(books.first?.hasPortraitCover == true)
    }

    @Test func stripsUnabridgedSuffixFromAudiobooks() throws {
        let books = try AppleCatalogue.parseSearch(audiobookJSON, format: .audiobook)
        #expect(books.map(\.title) == ["Dune", "An Audio Original"])
    }

    @Test func mergePrefersEbookAndKeepsAudioOnlyTitles() throws {
        let merged = AppleCatalogue.merge(
            ebooks: try AppleCatalogue.parseSearch(ebookJSON, format: .ebook),
            audiobooks: try AppleCatalogue.parseSearch(audiobookJSON, format: .audiobook)
        )
        #expect(merged.map(\.id) == ["ebook-42", "audiobook-8"])
    }

    @Test func artworkURLSwapsRequestedSize() throws {
        let book = try #require(try AppleCatalogue.parseSearch(ebookJSON, format: .ebook).first)
        #expect(book.artworkURL(maxDimension: 1200).absoluteString
                == "https://example.com/art/v4/aa/bb/cover.jpg/1200x1200bb.jpg")
    }

    @Test func parsesPageCount() {
        let json = Data(#"{"docs": [{"number_of_pages_median": 604}]}"#.utf8)
        #expect(AppleCatalogue.parsePageCount(json) == 604)
        #expect(AppleCatalogue.parsePageCount(Data(#"{"docs": []}"#.utf8)) == nil)
    }
}

@MainActor
struct LibraryImporterTests {
    private struct StubCatalogue: BookCatalogue {
        var coverFails = false

        func search(_ term: String) async throws -> [CatalogueBook] { [] }

        func imageData(from url: URL) async throws -> Data {
            if coverFails { throw URLError(.notConnectedToInternet) }
            return Data(url.lastPathComponent.utf8)
        }

        func pageCount(title: String, author: String) async -> Int? { 604 }
    }

    private let item = CatalogueBook(
        id: "ebook-42", title: "Dune", author: "Frank Herbert", format: .ebook,
        artworkTemplate: URL(string: "https://example.com/cover.jpg/100x100bb.jpg")!
    )

    private func makeContext() throws -> ModelContext {
        let configuration = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        return ModelContext(try ModelContainer(for: Book.self, Shelf.self, configurations: configuration))
    }

    @Test func addStoresBookWithCoverAndPageCount() async throws {
        let context = try makeContext()
        let book = await LibraryImporter(catalogue: StubCatalogue()).add(item, to: context)

        #expect(book.catalogueID == "ebook-42")
        #expect(book.pageCount == 604)
        #expect(book.hiResCoverURL?.lastPathComponent == "10000x10000bb.jpg")
        let cover = try #require(book.asset(for: .frontCover))
        #expect(cover.source == .catalogue)
        #expect(String(decoding: cover.imageData, as: UTF8.self) == "1200x1200bb.jpg")
        #expect(try context.fetch(FetchDescriptor<Book>()).count == 1)
    }

    @Test func addKeepsBookWhenCoverDownloadFails() async throws {
        let context = try makeContext()
        let book = await LibraryImporter(catalogue: StubCatalogue(coverFails: true)).add(item, to: context)

        #expect(book.asset(for: .frontCover) == nil)
        #expect(try context.fetch(FetchDescriptor<Book>()).count == 1)
    }
}
