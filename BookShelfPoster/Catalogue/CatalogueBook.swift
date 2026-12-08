import Foundation

/// A search hit from an online catalogue, not yet saved to the library.
struct CatalogueBook: Identifiable, Hashable, Sendable {
    enum Format: String, Sendable {
        case ebook, audiobook
    }

    /// Stable across searches, e.g. `ebook-1513567816`.
    let id: String
    let title: String
    let author: String
    let format: Format
    /// Apple's 100-pixel artwork URL; other sizes are derived from it.
    let artworkTemplate: URL

    /// Artwork scaled to fit a square of `maxDimension` pixels. Apple serves
    /// the original when the request exceeds it, so a large value means
    /// "full resolution".
    func artworkURL(maxDimension: Int) -> URL {
        let ext = artworkTemplate.pathExtension.isEmpty ? "jpg" : artworkTemplate.pathExtension
        return artworkTemplate
            .deletingLastPathComponent()
            .appendingPathComponent("\(maxDimension)x\(maxDimension)bb.\(ext)")
    }

    /// Print-book covers are portrait, which is what a shelf wants;
    /// audiobook art is square.
    var hasPortraitCover: Bool { format == .ebook }
}
