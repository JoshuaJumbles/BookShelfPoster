import Foundation

/// A book's physical size in inches.
struct BookDimensions: Equatable, Sendable {
    var height: Double
    var thickness: Double
    var coverWidth: Double

    /// Uses catalogue data where it exists and plausible, stable guesses
    /// where it does not.
    /// - Parameter coverAspect: width / height of portrait cover art, if any.
    static func estimate(key: String, pageCount: Int?, knownHeight: Double? = nil,
                         knownThickness: Double? = nil, coverAspect: Double? = nil) -> BookDimensions {
        let height = knownHeight ?? 7.6 + StableRandom.unit(key, salt: "height") * 1.8
        let thickness = knownThickness
            ?? pageCount.map { min(2.4, max(0.6, Double($0) / 380 + 0.25)) }
            ?? 0.8 + StableRandom.unit(key, salt: "thickness") * 0.7
        let aspect = coverAspect.map { min(0.75, max(0.58, $0)) } ?? 0.66
        return BookDimensions(height: height, thickness: thickness, coverWidth: height * aspect)
    }
}
