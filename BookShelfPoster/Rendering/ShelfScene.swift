import UIKit

/// Everything needed to draw one poster, detached from the data store.
struct ShelfScene {
    struct Book {
        /// Seeds the book's stable random choices (typeface, bands, size).
        var key: String
        var title: String
        var author: String
        var dimensions: BookDimensions
        var display: ShelfPlacement.Display
        var cover: UIImage?
        /// A straightened photo of the real spine, if the user took one.
        var spine: UIImage?
        var palette: SpinePalette
        /// Index into `sectionNames`.
        var section: Int = 0
    }

    var posterSize: CGSize
    var finish: Shelf.Finish
    var books: [Book]
    /// Names of the shelf's sections, indexed by `Book.section`.
    var sectionNames: [String] = []
    /// Whether section names are drawn on the shelf edge.
    var showsSectionLabels = false

    var layout: ShelfLayout {
        ShelfLayout.compute(
            items: books.map { ShelfLayout.Item(dimensions: $0.dimensions, display: $0.display, group: $0.section) },
            posterSize: posterSize
        )
    }
}

extension Shelf.Finish {
    var woodColor: UIColor {
        switch self {
        case .walnut: UIColor(hex: 0x6b4a2f)
        case .oak: UIColor(hex: 0xb08a5a)
        case .white: UIColor(hex: 0xe6e1d8)
        case .black: UIColor(hex: 0x2b2927)
        }
    }

    var displayName: String { rawValue.capitalized }
}
