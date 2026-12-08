import Foundation

/// A source of book metadata and cover art.
protocol BookCatalogue: Sendable {
    func search(_ term: String) async throws -> [CatalogueBook]
    func imageData(from url: URL) async throws -> Data
    /// Best-effort page count, used to estimate spine thickness.
    func pageCount(title: String, author: String) async -> Int?
}
