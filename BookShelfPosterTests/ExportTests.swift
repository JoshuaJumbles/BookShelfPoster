import CoreGraphics
import Foundation
import ImageIO
import Testing
import UIKit

@testable import BookShelfPoster

@MainActor
struct ExportTests {
    private func scene(_ size: CGSize = CGSize(width: 18, height: 24)) -> ShelfScene {
        let books = (0..<8).map { index in
            let key = "book-\(index)"
            return ShelfScene.Book(
                key: key, title: "Book \(index)", author: "Author",
                dimensions: .estimate(key: key, pageCount: 300),
                display: index == 0 ? .faceOut : .spine,
                cover: nil, spine: nil, palette: .fallback(key: key)
            )
        }
        return ShelfScene(posterSize: size, finish: .walnut, books: books)
    }

    @Test func pdfPageIsThePostersTrueSize() throws {
        let page = try pdfPage(PosterExporter.pdfData(scene: scene(), dpi: 50))
        #expect(page.getBoxRect(.mediaBox).size == CGSize(width: 18 * 72, height: 24 * 72))
    }

    /// Guards against the page coming out blank or solid black.
    @Test func pdfPageShowsThePoster() throws {
        let page = try pdfPage(PosterExporter.pdfData(scene: scene(), dpi: 50))
        let width = 180, height = 240
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let context = try #require(CGContext(
            data: &pixels, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.scaleBy(x: CGFloat(width) / (18 * 72), y: CGFloat(height) / (24 * 72))
        context.drawPDFPage(page)
        func brightness(x: Int, y: Int) -> Int {
            let offset = (y * width + x) * 4
            return Int(pixels[offset]) + Int(pixels[offset + 1]) + Int(pixels[offset + 2])
        }
        // The wall in a corner is pale; the bookcase somewhere is much darker.
        #expect(brightness(x: 5, y: 5) > 500)
        let darkest = (0..<height).flatMap { y in (0..<width).map { brightness(x: $0, y: y) } }.min()
        #expect(try #require(darkest) < 250)
    }

    private func pdfPage(_ data: Data) throws -> CGPDFPage {
        let provider = try #require(CGDataProvider(data: data as CFData))
        let document = try #require(CGPDFDocument(provider))
        #expect(document.numberOfPages == 1)
        return try #require(document.page(at: 1))
    }

    @Test func jpegCarriesPixelSizeAndResolution() throws {
        let data = try PosterExporter.jpegData(scene: scene(), dpi: 50)
        let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
        let properties = try #require(
            CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
        #expect(properties[kCGImagePropertyPixelWidth] as? Int == 900)
        #expect(properties[kCGImagePropertyPixelHeight] as? Int == 1200)
        #expect(properties[kCGImagePropertyDPIWidth] as? Double == 50)
    }

    @Test func imageResolutionStaysWithinThePixelBudget() {
        #expect(PosterExporter.imageDPI(for: CGSize(width: 18, height: 24)) == 300)
        let large = CGSize(width: 24, height: 36)
        let dpi = PosterExporter.imageDPI(for: large)
        #expect(dpi < 300 && dpi >= 200)
        #expect(large.width * dpi * large.height * dpi <= PosterExporter.maxPixels)
    }

    @Test func fileNamesAreSafeAndDescriptive() {
        let size = CGSize(width: 18, height: 24)
        #expect(PosterExporter.fileName(for: "My Shelf!", posterSize: size) == "My-Shelf-18x24in")
        #expect(PosterExporter.fileName(for: "///", posterSize: size) == "Poster-18x24in")
    }

    @Test func exportWritesTheFile() throws {
        let output = try PosterExporter.export(scene(), named: "Favourites", as: .pdf)
        defer { try? FileManager.default.removeItem(at: output.url) }
        #expect(output.url.lastPathComponent == "Favourites-18x24in.pdf")
        #expect(output.dpi == 300)
        #expect(try Data(contentsOf: output.url).count == output.byteCount)
    }

    @Test func downsamplingLimitsTheLongestSide() throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let original = UIGraphicsImageRenderer(size: CGSize(width: 400, height: 800), format: format)
            .image { $0.fill(CGRect(x: 0, y: 0, width: 400, height: 800)) }
        let data = try #require(original.pngData())
        let small = try #require(PrintArtwork.downsampled(data, maxPixelDimension: 200))
        #expect(small.width == 100 && small.height == 200)
    }
}
