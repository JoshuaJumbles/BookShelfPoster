import ImageIO
import SwiftData
import UIKit

/// Full-resolution catalogue covers, fetched only when printing.
enum PrintArtwork {
    /// More than a face-out book needs at 300 dpi, without holding originals.
    static let maxPixelDimension = 3000

    /// Covers for books shown cover-out whose art came from the catalogue.
    /// Books whose download fails are left out and print from stored art.
    @MainActor
    static func hiResCovers(for shelf: Shelf, catalogue: any BookCatalogue) async
        -> [PersistentIdentifier: UIImage] {
        var wanted: [PersistentIdentifier: URL] = [:]
        for placement in shelf.shelvedPlacements where placement.display != .spine {
            guard let book = placement.book, let url = book.hiResCoverURL,
                  book.asset(for: .frontCover)?.source == .catalogue else { continue }
            wanted[book.persistentModelID] = url
        }
        return await withTaskGroup(of: (PersistentIdentifier, CGImage?).self) { group in
            for (id, url) in wanted {
                group.addTask {
                    guard let data = try? await catalogue.imageData(from: url) else { return (id, nil) }
                    return (id, downsampled(data, maxPixelDimension: maxPixelDimension))
                }
            }
            var covers: [PersistentIdentifier: UIImage] = [:]
            for await (id, image) in group {
                if let image { covers[id] = UIImage(cgImage: image) }
            }
            return covers
        }
    }

    /// Decodes straight to the target size, never the full original.
    nonisolated static func downsampled(_ data: Data, maxPixelDimension: Int) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelDimension,
        ] as CFDictionary)
    }
}
