import SwiftData
import Testing
import UIKit

@testable import BookShelfPoster

struct PhotoProcessingTests {
    private func solidImage(width: Int, height: Int, scale: CGFloat = 1) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        return UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format).image { context in
            UIColor.systemTeal.setFill()
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        }
    }

    @Test func straighteningAnUprightRegionCropsToIt() throws {
        let image = try #require(solidImage(width: 400, height: 300).cgImage)
        let quad = Quad(topLeft: CGPoint(x: 0.25, y: 0.1), topRight: CGPoint(x: 0.5, y: 0.1),
                        bottomRight: CGPoint(x: 0.5, y: 0.9), bottomLeft: CGPoint(x: 0.25, y: 0.9))

        let result = try #require(PhotoProcessing.straightened(image, quad: quad))
        #expect(abs(result.width - 100) <= 2)
        #expect(abs(result.height - 240) <= 2)
    }

    @Test func straighteningASkewedQuadStillYieldsAnImage() throws {
        let image = try #require(solidImage(width: 400, height: 300).cgImage)
        let quad = Quad(topLeft: CGPoint(x: 0.3, y: 0.1), topRight: CGPoint(x: 0.45, y: 0.15),
                        bottomRight: CGPoint(x: 0.5, y: 0.85), bottomLeft: CGPoint(x: 0.25, y: 0.9))

        let result = try #require(PhotoProcessing.straightened(image, quad: quad))
        #expect(result.height > result.width)
    }

    @Test func normalizingLimitsSizeAndKeepsAspect() {
        let result = PhotoProcessing.normalized(solidImage(width: 4000, height: 2000), maxDimension: 1000)
        #expect(result.size == CGSize(width: 1000, height: 500))
        #expect(result.scale == 1)
    }

    @Test func insetQuadIsCentred() {
        let quad = Quad.inset(0.2)
        #expect(quad.topLeft == CGPoint(x: 0.2, y: 0.2))
        #expect(quad.bottomRight == CGPoint(x: 0.8, y: 0.8))
        #expect(quad.corners.count == 4)
    }
}

@MainActor
struct LibraryFilterTests {
    @Test func filtersFindBooksMissingEachFace() throws {
        let configuration = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let context = ModelContext(try ModelContainer(for: Book.self, Shelf.self, configurations: configuration))
        let bare = Book(title: "Bare", author: "A")
        let covered = Book(title: "Covered", author: "B")
        let complete = Book(title: "Complete", author: "C")
        [bare, covered, complete].forEach(context.insert)
        covered.assetList = [BookAsset(face: .frontCover, source: .catalogue, imageData: Data([1]))]
        complete.assetList = [BookAsset(face: .frontCover, source: .catalogue, imageData: Data([1])),
                           BookAsset(face: .spine, source: .photo, imageData: Data([2]))]

        let all = [bare, covered, complete]
        #expect(all.filter(LibraryFilter.needsSpine.matches).map(\.title) == ["Bare", "Covered"])
        #expect(all.filter(LibraryFilter.needsCover.matches).map(\.title) == ["Bare"])
        #expect(all.filter(LibraryFilter.all.matches).count == 3)
    }
}
