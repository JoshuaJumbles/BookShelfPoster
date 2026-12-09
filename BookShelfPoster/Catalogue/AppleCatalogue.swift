import Foundation

/// Searches Apple's public catalogue for both ebooks and audiobooks, and
/// asks Open Library for page counts.
struct AppleCatalogue: BookCatalogue, PortraitCoverSource {
    var session: URLSession = .shared

    func search(_ term: String) async throws -> [CatalogueBook] {
        async let ebooks = results(for: term, format: .ebook)
        async let audiobooks = results(for: term, format: .audiobook)
        return try await Self.merge(ebooks: ebooks, audiobooks: audiobooks)
    }

    func imageData(from url: URL) async throws -> Data {
        let (data, response) = try await session.data(from: url)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            throw URLError(.badServerResponse)
        }
        return data
    }

    func pageCount(title: String, author: String) async -> Int? {
        var components = URLComponents(string: "https://openlibrary.org/search.json")!
        components.queryItems = [
            URLQueryItem(name: "title", value: title),
            URLQueryItem(name: "author", value: author),
            URLQueryItem(name: "limit", value: "1"),
            URLQueryItem(name: "fields", value: "number_of_pages_median"),
        ]
        var request = URLRequest(url: components.url!)
        request.timeoutInterval = 12
        guard let (data, _) = try? await session.data(for: request) else { return nil }
        return Self.parsePageCount(data)
    }

    /// Print editions only: one request, where `search` makes two.
    func portraitEditions(matching term: String) async throws -> [CatalogueBook] {
        try await results(for: term, format: .ebook)
    }

    private func results(for term: String, format: CatalogueBook.Format) async throws -> [CatalogueBook] {
        var components = URLComponents(string: "https://itunes.apple.com/search")!
        components.queryItems = [
            URLQueryItem(name: "term", value: term),
            URLQueryItem(name: "media", value: format.rawValue),
            URLQueryItem(name: "limit", value: "25"),
        ]
        let (data, response) = try await session.data(from: components.url!)
        // Apple answers 403 or 429 once its per-minute allowance is used up.
        guard (response as? HTTPURLResponse)?.statusCode ?? 200 == 200 else {
            throw URLError(.badServerResponse)
        }
        return try Self.parseSearch(data, format: format)
    }
}

// MARK: - Parsing

extension AppleCatalogue {
    private struct SearchResponse: Decodable {
        struct Item: Decodable {
            let trackId: Int?
            let collectionId: Int?
            let trackName: String?
            let collectionName: String?
            let artistName: String?
            let artworkUrl100: URL?
        }
        let results: [Item]
    }

    private struct PageCountResponse: Decodable {
        struct Doc: Decodable {
            let number_of_pages_median: Int?
        }
        let docs: [Doc]
    }

    static func parseSearch(_ data: Data, format: CatalogueBook.Format) throws -> [CatalogueBook] {
        try JSONDecoder().decode(SearchResponse.self, from: data).results.compactMap { item in
            guard let identifier = item.trackId ?? item.collectionId,
                  let title = item.trackName ?? item.collectionName,
                  let author = item.artistName,
                  let artwork = item.artworkUrl100 else { return nil }
            return CatalogueBook(
                id: "\(format.rawValue)-\(identifier)",
                title: title.replacingOccurrences(of: " (Unabridged)", with: ""),
                author: author,
                format: format,
                artworkTemplate: artwork
            )
        }
    }

    static func parsePageCount(_ data: Data) -> Int? {
        (try? JSONDecoder().decode(PageCountResponse.self, from: data))?.docs.first?.number_of_pages_median
    }

    /// Ebooks first, then audiobooks that have no ebook counterpart, so each
    /// title appears once and with a portrait cover where one exists.
    static func merge(ebooks: [CatalogueBook], audiobooks: [CatalogueBook]) -> [CatalogueBook] {
        var seen = Set<String>()
        return (ebooks + audiobooks).filter { seen.insert(matchKey(for: $0)).inserted }
    }

    private static func matchKey(for book: CatalogueBook) -> String {
        let normalise = { (text: String) in
            text.lowercased().filter { $0.isLetter || $0.isNumber }
        }
        return normalise(book.title) + "|" + normalise(book.author)
    }
}
