import ImageIO
import UIKit
import UniformTypeIdentifiers

/// Writes a poster to a file a print shop can take: a PDF page at the
/// poster's true size, or a JPEG tagged with its print resolution.
@MainActor
enum PosterExporter {
    enum Format: String, CaseIterable, Identifiable {
        case pdf, image

        var id: Self { self }
        var displayName: String { self == .pdf ? "PDF" : "JPEG image" }
        var fileExtension: String { self == .pdf ? "pdf" : "jpg" }
    }

    struct Output: Identifiable {
        let id = UUID()
        var url: URL
        var format: Format
        var posterSize: CGSize
        /// Pixels per printed inch.
        var dpi: Int
        var byteCount: Int
    }

    enum ExportError: Error { case encodingFailed }

    /// PDF points per inch.
    static let pdfPointsPerInch: CGFloat = 72
    /// Keeps the bitmap within what a phone can hold in memory.
    static let maxPixels: CGFloat = 40_000_000
    static let preferredDPI: CGFloat = 300

    /// The sharpest whole-number resolution that fits the pixel budget.
    static func imageDPI(for posterSize: CGSize) -> CGFloat {
        let fitting = (maxPixels / (posterSize.width * posterSize.height)).squareRoot()
        return min(preferredDPI, fitting.rounded(.down))
    }

    /// A one-page PDF at the poster's true size, holding the rendered
    /// poster. The page is a bitmap rather than vector drawing because PDF
    /// contexts drop the transparency in gradients, which the shading and
    /// shadows depend on.
    static func pdfData(scene: ShelfScene, dpi: CGFloat) throws -> Data {
        let jpeg = try jpegData(scene: scene, dpi: dpi)
        // An image decoded from JPEG data is embedded as-is, not recompressed.
        guard let provider = CGDataProvider(data: jpeg as CFData),
              let image = CGImage(jpegDataProviderSource: provider, decode: nil,
                                  shouldInterpolate: true, intent: .defaultIntent)
        else { throw ExportError.encodingFailed }
        let bounds = CGRect(x: 0, y: 0, width: scene.posterSize.width * pdfPointsPerInch,
                            height: scene.posterSize.height * pdfPointsPerInch)
        return UIGraphicsPDFRenderer(bounds: bounds).pdfData { context in
            context.beginPage()
            UIImage(cgImage: image).draw(in: bounds)
        }
    }

    static func jpegData(scene: ShelfScene, dpi: CGFloat) throws -> Data {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        format.preferredRange = .standard
        let size = CGSize(width: (scene.posterSize.width * dpi).rounded(),
                          height: (scene.posterSize.height * dpi).rounded())
        let renderer = ShelfRenderer(scene: scene)
        let image = UIGraphicsImageRenderer(size: size, format: format).image { context in
            renderer.draw(in: context.cgContext, pointsPerInch: dpi)
        }
        let data = NSMutableData()
        guard let cgImage = image.cgImage,
              let destination = CGImageDestinationCreateWithData(
                data, UTType.jpeg.identifier as CFString, 1, nil)
        else { throw ExportError.encodingFailed }
        // Tagging the resolution makes the file open at the poster's size.
        CGImageDestinationAddImage(destination, cgImage, [
            kCGImageDestinationLossyCompressionQuality: 0.92,
            kCGImagePropertyDPIWidth: dpi,
            kCGImagePropertyDPIHeight: dpi,
        ] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw ExportError.encodingFailed }
        return data as Data
    }

    /// Renders the poster into the temporary directory.
    static func export(_ scene: ShelfScene, named name: String, as format: Format) throws -> Output {
        let dpi = imageDPI(for: scene.posterSize)
        let data = switch format {
        case .pdf: try pdfData(scene: scene, dpi: dpi)
        case .image: try jpegData(scene: scene, dpi: dpi)
        }
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(fileName(for: name, posterSize: scene.posterSize))
            .appendingPathExtension(format.fileExtension)
        try data.write(to: url, options: .atomic)
        return Output(url: url, format: format, posterSize: scene.posterSize,
                      dpi: Int(dpi), byteCount: data.count)
    }

    /// "My Shelf!" at 18 × 24 becomes "My-Shelf-18x24in".
    static func fileName(for name: String, posterSize: CGSize) -> String {
        let words = name.components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
        let base = words.isEmpty ? "Poster" : words.joined(separator: "-")
        return "\(base)-\(Int(posterSize.width))x\(Int(posterSize.height))in"
    }
}
