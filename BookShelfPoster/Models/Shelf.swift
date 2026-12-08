import Foundation
import SwiftData

/// One poster design: a bookcase, its finish, and an ordered set of books.
@Model
final class Shelf {
    enum Finish: String, Codable, CaseIterable {
        case walnut, oak, white, black
    }

    var name: String
    var posterWidthInches: Double
    var posterHeightInches: Double
    var finish: Finish
    var createdAt: Date

    @Relationship(deleteRule: .cascade, inverse: \ShelfPlacement.shelf)
    var placements: [ShelfPlacement] = []

    init(name: String, posterWidthInches: Double = 18, posterHeightInches: Double = 24,
         finish: Finish = .walnut, createdAt: Date = .now) {
        self.name = name
        self.posterWidthInches = posterWidthInches
        self.posterHeightInches = posterHeightInches
        self.finish = finish
        self.createdAt = createdAt
    }

    var orderedPlacements: [ShelfPlacement] {
        placements.sorted { $0.order < $1.order }
    }

    /// Appends a book at the end of the shelf.
    @discardableResult
    func add(_ book: Book, display: ShelfPlacement.Display = .spine) -> ShelfPlacement {
        let placement = ShelfPlacement(order: (placements.map(\.order).max() ?? -1) + 1, display: display)
        placement.book = book
        placements.append(placement)
        return placement
    }

    func contains(_ book: Book) -> Bool {
        placements.contains { $0.book === book }
    }

    /// Moves a book `delta` places along the shelf, stopping at either end.
    func move(_ placement: ShelfPlacement, by delta: Int) {
        var ordered = orderedPlacements
        guard let index = ordered.firstIndex(where: { $0 === placement }) else { return }
        let target = min(max(index + delta, 0), ordered.count - 1)
        ordered.insert(ordered.remove(at: index), at: target)
        renumber(ordered)
    }

    /// List-style reordering, with the same semantics as `onMove`.
    func move(fromOffsets offsets: IndexSet, toOffset destination: Int) {
        let ordered = orderedPlacements
        let moving = offsets.map { ordered[$0] }
        var remaining = ordered.enumerated().filter { !offsets.contains($0.offset) }.map(\.element)
        remaining.insert(contentsOf: moving, at: destination - offsets.filter { $0 < destination }.count)
        renumber(remaining)
    }

    /// Takes a book off the shelf. The caller deletes the placement from
    /// its model context.
    func remove(_ placement: ShelfPlacement) {
        placements.removeAll { $0 === placement }
        renumber(orderedPlacements)
    }

    private func renumber(_ ordered: [ShelfPlacement]) {
        for (index, placement) in ordered.enumerated() {
            placement.order = index
        }
    }
}
