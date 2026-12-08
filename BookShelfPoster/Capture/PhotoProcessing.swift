import CoreImage
import CoreImage.CIFilterBuiltins
import UIKit
import Vision

/// Turns a casual photo of a book into a flat, cropped image of one face.
enum PhotoProcessing {
    /// Longest side kept for stored photos: a 9 inch spine at 300 dpi.
    static let maxStoredDimension: CGFloat = 3000

    /// Bakes in the photo's orientation and limits its size.
    static func normalized(_ image: UIImage, maxDimension: CGFloat = maxStoredDimension) -> UIImage {
        let longest = max(image.size.width, image.size.height)
        let scale = min(1, maxDimension / max(longest, 1))
        let size = CGSize(width: (image.size.width * scale).rounded(), height: (image.size.height * scale).rounded())
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
    }

    /// Finds the most prominent rectangle, such as a book lying on a table.
    /// Spines are long and thin, so very narrow rectangles are allowed.
    static func detectRectangle(in image: CGImage) async -> Quad? {
        await Task.detached(priority: .userInitiated) {
            let request = VNDetectRectanglesRequest()
            request.minimumAspectRatio = 0.05
            request.minimumSize = 0.15
            request.quadratureTolerance = 25
            request.maximumObservations = 1
            try? VNImageRequestHandler(cgImage: image).perform([request])
            guard let found = request.results?.first else { return nil }
            // Vision's origin is bottom-left; ours is top-left.
            let flip = { (point: CGPoint) in CGPoint(x: point.x, y: 1 - point.y) }
            return Quad(topLeft: flip(found.topLeft), topRight: flip(found.topRight),
                        bottomRight: flip(found.bottomRight), bottomLeft: flip(found.bottomLeft))
        }.value
    }

    /// Crops to `quad` and removes perspective, so the face becomes a
    /// true rectangle.
    static func straightened(_ image: CGImage, quad: Quad) -> CGImage? {
        let width = CGFloat(image.width), height = CGFloat(image.height)
        // Core Image's origin is bottom-left, in pixels.
        let point = { (unit: CGPoint) in CGPoint(x: unit.x * width, y: (1 - unit.y) * height) }
        let filter = CIFilter.perspectiveCorrection()
        filter.inputImage = CIImage(cgImage: image)
        filter.topLeft = point(quad.topLeft)
        filter.topRight = point(quad.topRight)
        filter.bottomRight = point(quad.bottomRight)
        filter.bottomLeft = point(quad.bottomLeft)
        guard let output = filter.outputImage, !output.extent.isEmpty, !output.extent.isInfinite else { return nil }
        return CIContext().createCGImage(output, from: output.extent)
    }
}
