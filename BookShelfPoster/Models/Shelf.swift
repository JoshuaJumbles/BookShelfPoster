import Foundation
import SwiftData

/// One poster design: a bookcase, its finish, and an ordered set of books.
@Model
final class Shelf {
    enum Finish: String, Codable, CaseIterable {
        case walnut, oak, white, black
    }

    var name: String
    var posterWidthInches: Double
    var posterHeightInches: Double
    var finish: Finish
    var createdAt: Date

    @Relationship(deleteRule: .cascade, inverse: \ShelfPlacement.shelf)
    var placements: [ShelfPlacement] = []

    init(name: String, posterWidthInches: Double = 18, posterHeightInches: Double = 24,
         finish: Finish = .walnut, createdAt: Date = .now) {
        self.name = name
        self.posterWidthInches = posterWidthInches
        self.posterHeightInches = posterHeightInches
        self.finish = finish
        self.createdAt = createdAt
    }

    var orderedPlacements: [ShelfPlacement] {
        placements.sorted { $0.order < $1.order }
    }

    /// Appends a book at the end of the shelf.
    @discardableResult
    func add(_ book: Book, display: ShelfPlacement.Display = .spine) -> ShelfPlacement {
        let placement = ShelfPlacement(order: (placements.map(\.order).max() ?? -1) + 1, display: display)
        placement.book = book
        placements.append(placement)
        return placement
    }
}
