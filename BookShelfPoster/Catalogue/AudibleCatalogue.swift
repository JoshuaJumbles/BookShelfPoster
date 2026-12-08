import Foundation

/// Audible's public catalogue: search and product lookup work without an
/// account. The endpoint is undocumented, so every failure is survivable.
struct AudibleCatalogue: AudibleLookup {
    var session: URLSession = .shared

    func search(_ term: String) async throws -> [CatalogueBook] {
        let data = try await get("products", [
            URLQueryItem(name: "keywords", value: term),
            URLQueryItem(name: "num_results", value: "10"),
        ])
        return try Self.parseSearch(data)
    }

    func product(asin: String) async throws -> CatalogueBook? {
        try Self.parseProduct(await get("products/\(asin)", []))
    }

    func imageData(from url: URL) async throws -> Data {
        let (data, response) = try await session.data(from: url)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            throw URLError(.badServerResponse)
        }
        return data
    }

    /// Audiobooks have no pages.
    func pageCount(title: String, author: String) async -> Int? { nil }

    private func get(_ path: String, _ query: [URLQueryItem]) async throws -> Data {
        var components = URLComponents(string: "https://api.audible.com/1.0/catalog/\(path)")!
        components.queryItems = query + [
            URLQueryItem(name: "response_groups", value: "contributors,media,product_attrs"),
            URLQueryItem(name: "image_sizes", value: "2400"),
        ]
        var request = URLRequest(url: components.url!)
        request.timeoutInterval = 15
        let (data, response) = try await session.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            throw URLError(.badServerResponse)
        }
        return data
    }
}

// MARK: - Parsing

extension AudibleCatalogue {
    private struct Product: Decodable {
        struct Person: Decodable { let name: String }
        let asin: String?
        let title: String?
        let authors: [Person]?
        let product_images: [String: URL]?

        var book: CatalogueBook? {
            guard let asin, let title, let artwork = product_images?.values.first else { return nil }
            return CatalogueBook(
                id: "audible-\(asin)", title: title,
                author: (authors ?? []).map(\.name).joined(separator: ", "),
                format: .audiobook, artworkTemplate: artwork, provider: .audible
            )
        }
    }

    private struct SearchResponse: Decodable { let products: [Product] }
    private struct ProductResponse: Decodable { let product: Product }

    /// Titles no longer for sale come back without details and are skipped.
    static func parseSearch(_ data: Data) throws -> [CatalogueBook] {
        try JSONDecoder().decode(SearchResponse.self, from: data).products.compactMap(\.book)
    }

    static func parseProduct(_ data: Data) throws -> CatalogueBook? {
        try JSONDecoder().decode(ProductResponse.self, from: data).product.book
    }
}
