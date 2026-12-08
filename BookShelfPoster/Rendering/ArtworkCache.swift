import SwiftData
import UIKit

/// Decoded covers and their palettes, kept so redraws stay cheap.
@MainActor
final class ArtworkCache {
    struct Art {
        var cover: UIImage?
        var palette: SpinePalette?
    }

    private var cache: [PersistentIdentifier: (assetDate: Date?, art: Art)] = [:]

    func art(for book: Book) -> Art {
        let asset = book.asset(for: .frontCover)
        if let cached = cache[book.persistentModelID], cached.assetDate == asset?.createdAt {
            return cached.art
        }
        let cover = asset.flatMap { UIImage(data: $0.imageData) }
        let art = Art(cover: cover, palette: cover?.cgImage.flatMap(SpinePalette.extract))
        cache[book.persistentModelID] = (asset?.createdAt, art)
        return art
    }
}

extension ShelfScene {
    /// Builds the drawable scene for a saved shelf. `books` lines up with
    /// `shelf.shelvedPlacements`.
    @MainActor
    init(shelf: Shelf, artwork: ArtworkCache) {
        self.init(
            posterSize: CGSize(width: shelf.posterWidthInches, height: shelf.posterHeightInches),
            finish: shelf.finish,
            books: shelf.shelvedPlacements.compactMap { placement in
                guard let book = placement.book else { return nil }
                let key = book.title + "|" + book.author
                let art = artwork.art(for: book)
                // Only portrait art says anything about the book's proportions.
                let aspect = art.cover.map { Double($0.size.width / $0.size.height) }
                    .flatMap { $0 < 0.9 ? $0 : nil }
                return ShelfScene.Book(
                    key: key, title: book.title, author: book.author,
                    dimensions: .estimate(key: key, pageCount: book.pageCount, knownHeight: book.heightInches,
                                          knownThickness: book.thicknessInches, coverAspect: aspect),
                    display: placement.display,
                    cover: art.cover,
                    palette: art.palette ?? .fallback(key: key)
                )
            }
        )
    }
}

extension Shelf {
    /// Placements in shelf order, skipping any whose book has gone.
    var shelvedPlacements: [ShelfPlacement] {
        orderedPlacements.filter { $0.book != nil }
    }
}
