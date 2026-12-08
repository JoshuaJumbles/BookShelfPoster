import Foundation

/// A search hit from an online catalogue, not yet saved to the library.
struct CatalogueBook: Identifiable, Hashable, Sendable {
    enum Format: String, Sendable {
        case ebook, audiobook
    }

    /// Which catalogue the hit came from; each sizes its artwork differently.
    enum Provider: String, Sendable {
        case apple, audible
    }

    /// Stable across searches, e.g. `ebook-1513567816` or `audible-B08G9PRS1K`.
    let id: String
    let title: String
    let author: String
    let format: Format
    /// One artwork URL from the catalogue; other sizes are derived from it.
    let artworkTemplate: URL
    var provider: Provider = .apple

    /// Artwork scaled to fit a square of `maxDimension` pixels. A value
    /// larger than the original means "full resolution".
    func artworkURL(maxDimension: Int) -> URL {
        switch provider {
        case .apple:
            // .../cover.jpg/100x100bb.jpg: Apple serves the original when
            // the request exceeds it.
            let ext = artworkTemplate.pathExtension.isEmpty ? "jpg" : artworkTemplate.pathExtension
            return artworkTemplate
                .deletingLastPathComponent()
                .appendingPathComponent("\(maxDimension)x\(maxDimension)bb.\(ext)")
        case .audible:
            // .../I/81Nzlrfud+L._SL2400_.jpg: the size sits in a modifier,
            // and leaving it out returns the original.
            let modifier = maxDimension > Self.audibleMaxScaledDimension ? "" : "._SL\(maxDimension)_"
            let resized = artworkTemplate.absoluteString.replacingOccurrences(
                of: #"\._SL\d+_"#, with: modifier, options: .regularExpression)
            return URL(string: resized) ?? artworkTemplate
        }
    }

    private static let audibleMaxScaledDimension = 2400

    /// Print-book covers are portrait, which is what a shelf wants;
    /// audiobook art is square.
    var hasPortraitCover: Bool { format == .ebook }
}
