import Foundation
import SwiftData

/// A book the user has chosen to keep, independent of any shelf it appears on.
@Model
final class Book {
    var title: String = ""
    var author: String = ""
    var pageCount: Int?
    var publishedYear: Int?
    /// Physical size in inches when the catalogue knows it; the renderer
    /// estimates anything that is missing.
    var heightInches: Double?
    var thicknessInches: Double?
    /// Identifier of the catalogue entry this book was added from.
    var catalogueID: String?
    /// Full-resolution cover location, used at print time.
    var hiResCoverURL: URL?
    var addedAt: Date = Date.now

    @Relationship(deleteRule: .cascade, inverse: \BookAsset.book)
    var assets: [BookAsset]? = []

    @Relationship(deleteRule: .cascade, inverse: \ShelfPlacement.book)
    var placements: [ShelfPlacement]? = []

    // iCloud sync needs every relationship to be optional; these keep the
    // rest of the app working with plain arrays.
    var assetList: [BookAsset] {
        get { assets ?? [] }
        set { assets = newValue }
    }

    var placementList: [ShelfPlacement] {
        get { placements ?? [] }
        set { placements = newValue }
    }

    init(title: String, author: String, pageCount: Int? = nil, publishedYear: Int? = nil,
         hiResCoverURL: URL? = nil, addedAt: Date = .now) {
        self.title = title
        self.author = author
        self.pageCount = pageCount
        self.publishedYear = publishedYear
        self.hiResCoverURL = hiResCoverURL
        self.addedAt = addedAt
    }

    /// The preferred image for one face of the book: the user's own photo
    /// wins over catalogue art. `nil` means the renderer should generate it.
    func asset(for face: BookAsset.Face) -> BookAsset? {
        assetList
            .filter { $0.face == face }
            .max { ($0.source.priority, $0.createdAt) < ($1.source.priority, $1.createdAt) }
    }
}
