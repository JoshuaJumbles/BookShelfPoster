import CoreGraphics
import Foundation
import Testing

@testable import BookShelfPoster

struct ShelfLayoutTests {
    private let poster = CGSize(width: 18, height: 24)

    private func items(_ count: Int, display: ShelfPlacement.Display = .spine) -> [ShelfLayout.Item] {
        (0..<count).map { index in
            ShelfLayout.Item(dimensions: .estimate(key: "book-\(index)", pageCount: 300 + index * 10),
                             display: display)
        }
    }

    @Test func everyBookIsPlacedOnceInOrder() {
        let layout = ShelfLayout.compute(items: items(40), posterSize: poster)
        #expect(layout.rows.flatMap(\.slots).map(\.index) == Array(0..<40))
    }

    @Test func caseAndBooksStayInsideThePoster() throws {
        let source = items(60)
        let layout = ShelfLayout.compute(items: source, posterSize: poster)
        #expect(CGRect(origin: .zero, size: poster).contains(layout.caseFrame))
        for row in layout.rows {
            let last = try #require(row.slots.last)
            let right = last.x + ShelfLayout.footprint(of: source[last.index]) * layout.scale
            #expect(right <= row.cubby.maxX + 0.0001)
            let tallest = try #require(source.map(\.dimensions.height).max())
            #expect(row.cubby.height >= tallest * layout.scale)
        }
    }

    @Test func slotFramesSitOnTheShelfWithoutOverlapping() {
        let layout = ShelfLayout.compute(items: items(30), posterSize: poster)
        for row in layout.rows {
            for (slot, next) in zip(row.slots, row.slots.dropFirst()) {
                #expect(slot.frame.maxX <= next.frame.minX + 0.0001)
            }
            for slot in row.slots {
                #expect(abs(slot.frame.maxY - row.floorY) < 0.0001)
                #expect(slot.frame.minY >= row.cubby.minY)
            }
        }
    }

    @Test func moreBooksAreDrawnSmaller() {
        let few = ShelfLayout.compute(items: items(10), posterSize: poster)
        let many = ShelfLayout.compute(items: items(120), posterSize: poster)
        #expect(many.scale < few.scale)
        #expect(many.rows.count > few.rows.count)
    }

    @Test func faceOutAndLeaningBooksTakeMoreRoomThanSpines() {
        let size = BookDimensions(height: 8, thickness: 1, coverWidth: 5.3)
        let footprint = { ShelfLayout.footprint(of: .init(dimensions: size, display: $0)) }
        #expect(footprint(.faceOut) > footprint(.leaning))
        #expect(footprint(.leaning) > footprint(.spine))
    }

    @Test func emptyShelfHasNoSlots() {
        let layout = ShelfLayout.compute(items: [], posterSize: poster)
        #expect(layout.rows.flatMap(\.slots).isEmpty)
    }

    @Test func dimensionsAreStableAndUsePageCount() {
        let first = BookDimensions.estimate(key: "Dune|Frank Herbert", pageCount: nil)
        #expect(first == BookDimensions.estimate(key: "Dune|Frank Herbert", pageCount: nil))
        let thin = BookDimensions.estimate(key: "a", pageCount: 150)
        let thick = BookDimensions.estimate(key: "a", pageCount: 900)
        #expect(thin.thickness < thick.thickness)
        #expect(thick.thickness <= 2.4)
    }
}
