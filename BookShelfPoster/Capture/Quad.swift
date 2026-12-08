import CoreGraphics

/// Four corners of a book face in a photo, in unit coordinates with the
/// origin at the top-left of the image.
struct Quad: Equatable, Sendable {
    var topLeft: CGPoint
    var topRight: CGPoint
    var bottomRight: CGPoint
    var bottomLeft: CGPoint

    /// A centred rectangle, used when nothing is detected.
    static func inset(_ amount: CGFloat) -> Quad {
        Quad(topLeft: CGPoint(x: amount, y: amount), topRight: CGPoint(x: 1 - amount, y: amount),
             bottomRight: CGPoint(x: 1 - amount, y: 1 - amount), bottomLeft: CGPoint(x: amount, y: 1 - amount))
    }

    /// Corners in drawing order, for outlines and handles.
    var corners: [CGPoint] { [topLeft, topRight, bottomRight, bottomLeft] }

    static var cornerKeyPaths: [WritableKeyPath<Quad, CGPoint>] {
        [\.topLeft, \.topRight, \.bottomRight, \.bottomLeft]
    }
}
