import CoreGraphics

/// The print sizes a shelf can be designed for.
enum PosterSize: String, CaseIterable, Identifiable {
    case medium = "18 × 24 in"
    case large = "24 × 36 in"
    case landscape = "36 × 24 in"

    var id: Self { self }

    var inches: CGSize {
        switch self {
        case .medium: CGSize(width: 18, height: 24)
        case .large: CGSize(width: 24, height: 36)
        case .landscape: CGSize(width: 36, height: 24)
        }
    }
}

extension Shelf {
    var posterSize: PosterSize {
        get {
            PosterSize.allCases.first {
                $0.inches == CGSize(width: posterWidthInches, height: posterHeightInches)
            } ?? .medium
        }
        set {
            posterWidthInches = newValue.inches.width
            posterHeightInches = newValue.inches.height
        }
    }
}

extension ShelfPlacement.Display {
    var displayName: String {
        switch self {
        case .spine: "Spine"
        case .faceOut: "Face-out"
        case .leaning: "Leaning"
        }
    }
}
