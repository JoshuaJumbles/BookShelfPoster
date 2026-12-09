import Foundation
import Testing

@testable import BookShelfPoster

struct ListParserTests {
    @Test func plainLinesWithBulletsNumbersAndAuthors() {
        let entries = ListParser.parse("""
        1. Project Hail Mary by Andy Weir
        - Piranesi - Susanna Clarke
        • Dune

        2) Circe — Madeline Miller
        """)
        #expect(entries.map(\.title) == ["Project Hail Mary", "Piranesi", "Dune", "Circe"])
        #expect(entries.map(\.author) == ["Andy Weir", "Susanna Clarke", nil, "Madeline Miller"])
    }

    @Test func splitLinesKeepTheWholeLineAsAFallback() {
        let entry = ListParser.parseLine("Stand by Me")
        #expect(entry?.title == "Stand")
        #expect(entry?.wholeLine == "Stand by Me")
    }

    @Test func audibleLinksAndIdentifiers() {
        let entries = ListParser.parse("""
        https://www.audible.com/pd/Project-Hail-Mary-Audiobook/B08G9PRS1K?ref=a_library
        B082BHJMFF
        The Fifth Season B00YJ4HQTQ
        """)
        #expect(entries.map(\.asin) == ["B08G9PRS1K", "B082BHJMFF", "B00YJ4HQTQ"])
        #expect(entries.map(\.title) == ["", "", "The Fifth Season"])
    }

    @Test func duplicatesAreDropped() {
        #expect(ListParser.parse("Dune\ndune\nDune by Frank Herbert").count == 2)
    }

    @Test func csvWithQuotedFieldsAndVariedHeaders() {
        let entries = ListParser.parse("""
        Account,Date Added,Audible Product Id,Title,Author Names
        me,2024-01-01,B08G9PRS1K,Project Hail Mary,Andy Weir
        me,2024-01-02,B00B5HZGUG,"Good Omens, the Novel","Neil Gaiman, Terry Pratchett"
        me,2024-01-03,B0030000AA,"A ""Quoted"" Title",Someone
        """)
        #expect(entries.count == 3)
        #expect(entries[1].title == "Good Omens, the Novel")
        #expect(entries[1].author == "Neil Gaiman, Terry Pratchett")
        #expect(entries[1].asin == "B00B5HZGUG")
        #expect(entries[2].title == "A \"Quoted\" Title")
    }

    @Test func tabSeparatedExport() {
        let entries = ListParser.parse("Title\tAuthor\tASIN\nDune\tFrank Herbert\tB002V1OF70")
        #expect(entries == [ImportEntry(title: "Dune", author: "Frank Herbert", asin: "B002V1OF70", wholeLine: nil)])
    }

    @Test func jsonArrayWithAuthorsAsStringsOrObjects() {
        let entries = ListParser.parse("""
        [{"title": "Dune", "authors": [{"name": "Frank Herbert"}], "asin": "B002V1OF70"},
         {"Title": "Circe", "Author": "Madeline Miller"},
         {"title": "Piranesi", "authors": ["Susanna Clarke"]},
         {"unrelated": true}]
        """)
        #expect(entries.map(\.title) == ["Dune", "Circe", "Piranesi"])
        #expect(entries.map(\.author) == ["Frank Herbert", "Madeline Miller", "Susanna Clarke"])
        #expect(entries.first?.asin == "B002V1OF70")
    }

    @Test func aCommaInAPlainLineIsNotATable() {
        #expect(ListParser.parse("Eats, Shoots & Leaves\nDune").map(\.title) == ["Eats, Shoots & Leaves", "Dune"])
    }
}

struct TitleMatchingTests {
    private func book(_ title: String, _ author: String, format: CatalogueBook.Format = .audiobook) -> CatalogueBook {
        CatalogueBook(id: "\(format.rawValue)-\(title)", title: title, author: author, format: format,
                      artworkTemplate: URL(string: "https://example.com/a.jpg/100x100bb.jpg")!)
    }

    @Test func subtitlesAndNotesAreIgnored() {
        let candidate = book("Dune (Unabridged): Book One", "Frank Herbert")
        #expect(TitleMatching.score(candidate, title: "Dune", author: "Frank Herbert") == 5)
        #expect(TitleMatching.score(candidate, title: "Dune", author: nil) == 4)
    }

    @Test func aDifferentAuthorOrTitleIsRejected() {
        #expect(TitleMatching.score(book("Dune", "Frank Herbert"), title: "Dune", author: "Brian Herbertson") == 0)
        #expect(TitleMatching.score(book("Dune Messiah", "Frank Herbert"), title: "Children of Dune", author: nil) == 0)
    }

    @Test func exactTitleBeatsAnEarlierPartialOne() {
        let candidates = [book("The Martian Chronicles", "Ray Bradbury"), book("The Martian", "Andy Weir")]
        #expect(TitleMatching.best(in: candidates, title: "The Martian", author: nil)?.author == "Andy Weir")
    }
}

struct AudibleCatalogueTests {
    private let searchJSON = Data("""
    {"products": [
      {"asin": "B08G9PRS1K", "title": "Project Hail Mary",
       "authors": [{"asin": "X", "name": "Andy Weir"}],
       "product_images": {"2400": "https://m.media-amazon.com/images/I/81Nzlrfud+L._SL2400_.jpg"}},
      {"asin": "B000000000"}
    ], "total_results": 2}
    """.utf8)

    @Test func parsesProductsAndSkipsUnavailableOnes() throws {
        let books = try AudibleCatalogue.parseSearch(searchJSON)
        #expect(books.map(\.id) == ["audible-B08G9PRS1K"])
        #expect(books.first?.author == "Andy Weir")
        #expect(books.first?.hasPortraitCover == false)
    }

    @Test func artworkSizesAreDerivedFromTheTemplate() throws {
        let book = try #require(try AudibleCatalogue.parseSearch(searchJSON).first)
        #expect(book.artworkURL(maxDimension: 200).absoluteString.hasSuffix("81Nzlrfud+L._SL200_.jpg"))
        #expect(book.artworkURL(maxDimension: 10_000).absoluteString.hasSuffix("81Nzlrfud+L.jpg"))
    }
}

struct ListMatcherTests {
    private struct FakeAudible: AudibleLookup {
        var products: [String: CatalogueBook] = [:]
        var results: [String: [CatalogueBook]] = [:]

        func product(asin: String) async throws -> CatalogueBook? { products[asin] }
        func search(_ term: String) async throws -> [CatalogueBook] { results[term] ?? [] }
        func imageData(from url: URL) async throws -> Data { Data() }
        func pageCount(title: String, author: String) async -> Int? { nil }
    }

    private struct FakePrint: PortraitCoverSource {
        var editions: [CatalogueBook]
        func portraitEditions(matching term: String) async throws -> [CatalogueBook] { editions }
    }

    private func book(_ id: String, _ title: String, _ author: String,
                      format: CatalogueBook.Format = .audiobook) -> CatalogueBook {
        CatalogueBook(id: id, title: title, author: author, format: format,
                      artworkTemplate: URL(string: "https://example.com/a.jpg/100x100bb.jpg")!)
    }

    @Test func anIdentifierWinsOverTheTitle() async {
        let hailMary = book("audible-B08G9PRS1K", "Project Hail Mary", "Andy Weir")
        let matcher = ListMatcher(audible: FakeAudible(products: ["B08G9PRS1K": hailMary]))
        let entry = ImportEntry(title: "", author: nil, asin: "B08G9PRS1K", wholeLine: nil)
        #expect(await matcher.match(entry) == hailMary)
    }

    @Test func fallsBackToTheWholeLineWhenTheSplitWasWrong() async {
        let standByMe = book("audible-1", "Stand by Me", "Stephen King")
        let matcher = ListMatcher(audible: FakeAudible(results: ["Stand by Me": [standByMe]]))
        let entry = ImportEntry(title: "Stand", author: "Me", asin: nil, wholeLine: "Stand by Me")
        #expect(await matcher.match(entry) == standByMe)
    }

    @Test func unknownTitlesStayUnmatched() async {
        let matcher = ListMatcher(audible: FakeAudible(results: ["Nothing": [book("audible-2", "Else", "X")]]))
        #expect(await matcher.match(ImportEntry(title: "Nothing", author: nil, asin: nil, wholeLine: nil)) == nil)
    }

    @Test func printEditionNeedsTheSameTitleAndAuthor() async throws {
        let matcher = ListMatcher(audible: FakeAudible())
        let audio = book("audible-3", "The Martian", "Andy Weir, Someone Else")
        let print = book("ebook-9", "The Martian", "Andy Weir", format: .ebook)
        let other = book("ebook-8", "The Martian Chronicles", "Ray Bradbury", format: .ebook)
        #expect(try await matcher.portraitEdition(of: audio, in: FakePrint(editions: [other, print])) == print)
        #expect(try await matcher.portraitEdition(of: audio, in: FakePrint(editions: [other])) == nil)
    }
}
