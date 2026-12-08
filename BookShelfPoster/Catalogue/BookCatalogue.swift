import Foundation

/// A source of book metadata and cover art.
protocol BookCatalogue: Sendable {
    func search(_ term: String) async throws -> [CatalogueBook]
    func imageData(from url: URL) async throws -> Data
    /// Best-effort page count, used to estimate spine thickness.
    func pageCount(title: String, author: String) async -> Int?
}

/// A catalogue that can look for the print edition of a book, whose
/// portrait cover suits a shelf better than square audiobook art.
protocol PortraitCoverSource: Sendable {
    func portraitEditions(matching term: String) async throws -> [CatalogueBook]
}

/// A catalogue that can resolve Audible's product identifiers.
protocol AudibleLookup: BookCatalogue {
    func product(asin: String) async throws -> CatalogueBook?
}
