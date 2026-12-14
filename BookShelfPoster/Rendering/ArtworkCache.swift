import SwiftData
import UIKit

/// Decoded covers and their palettes, kept so redraws stay cheap.
@MainActor
final class ArtworkCache {
    struct Art {
        var cover: UIImage?
        var spine: UIImage?
        var palette: SpinePalette?
    }

    private var cache: [PersistentIdentifier: (stamp: [Date?], art: Art)] = [:]

    func art(for book: Book) -> Art {
        let coverAsset = book.asset(for: .frontCover), spineAsset = book.asset(for: .spine)
        let stamp = [coverAsset?.createdAt, spineAsset?.createdAt]
        if let cached = cache[book.persistentModelID], cached.stamp == stamp {
            return cached.art
        }
        let cover = coverAsset.flatMap { UIImage(data: $0.imageData) }
        let spine = spineAsset.flatMap { UIImage(data: $0.imageData) }
        let art = Art(cover: cover, spine: spine, palette: cover?.cgImage.flatMap(SpinePalette.extract))
        cache[book.persistentModelID] = (stamp, art)
        return art
    }
}

extension ShelfScene {
    /// Builds the drawable scene for a saved shelf. `books` lines up with
    /// `shelf.shelvedPlacements`. `printCovers` swaps in sharper cover art
    /// for the books it names.
    @MainActor
    init(shelf: Shelf, artwork: ArtworkCache, printCovers: [PersistentIdentifier: UIImage] = [:]) {
        let sections = shelf.orderedSections
        var sectionIndex: [ObjectIdentifier: Int] = [:]
        for (index, section) in sections.enumerated() {
            for placement in section.placementList { sectionIndex[ObjectIdentifier(placement)] = index }
        }
        self.init(
            posterSize: CGSize(width: shelf.posterWidthInches, height: shelf.posterHeightInches),
            finish: shelf.finish,
            books: shelf.shelvedPlacements.compactMap { placement in
                guard let book = placement.book else { return nil }
                // Books not yet filed in a section share a group of their own.
                let section = sectionIndex[ObjectIdentifier(placement)] ?? -1
                let key = book.title + "|" + book.author
                let art = artwork.art(for: book)
                // Only portrait art says anything about the book's proportions.
                let aspect = art.cover.map { Double($0.size.width / $0.size.height) }
                    .flatMap { $0 < 0.9 ? $0 : nil }
                var dimensions = BookDimensions.estimate(
                    key: key, pageCount: book.pageCount, knownHeight: book.heightInches,
                    knownThickness: book.thicknessInches, coverAspect: aspect
                )
                // A photographed spine shows the book's true proportions.
                if book.thicknessInches == nil, let spine = art.spine, spine.size.height > 0 {
                    let spineAspect = Double(spine.size.width / spine.size.height)
                    dimensions.thickness = min(3, max(0.3, dimensions.height * spineAspect))
                }
                return ShelfScene.Book(
                    key: key, title: book.title, author: book.author,
                    dimensions: dimensions,
                    display: placement.display,
                    cover: printCovers[book.persistentModelID] ?? art.cover,
                    spine: art.spine,
                    palette: art.palette ?? .fallback(key: key),
                    section: section
                )
            },
            sectionNames: sections.map(\.name),
            showsSectionLabels: shelf.showsSectionLabels
        )
    }
}

extension Shelf {
    /// Placements in shelf order, skipping any whose book has gone.
    var shelvedPlacements: [ShelfPlacement] {
        orderedPlacements.filter { $0.book != nil }
    }
}
