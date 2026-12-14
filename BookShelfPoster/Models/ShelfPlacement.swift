import Foundation
import SwiftData

/// A book's position and pose on a particular shelf.
@Model
final class ShelfPlacement {
    enum Display: String, Codable, CaseIterable {
        case spine, faceOut, leaning
    }

    /// Position within the placement's section when arranged by hand.
    var order: Int = 0
    var display: Display = Display.spine
    var book: Book?
    var shelf: Shelf?
    var section: ShelfSection?

    init(order: Int, display: Display = .spine) {
        self.order = order
        self.display = display
    }
}
