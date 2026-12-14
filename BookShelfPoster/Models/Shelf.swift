import Foundation
import SwiftData

/// One poster design: a bookcase, its finish, and its books, grouped into
/// ordered sections.
@Model
final class Shelf {
    enum Finish: String, Codable, CaseIterable {
        case walnut, oak, white, black
    }

    var name: String = ""
    var posterWidthInches: Double = 18
    var posterHeightInches: Double = 24
    var finish: Finish = Finish.walnut
    var createdAt: Date = Date.now

    /// Whether each section's name is shown on the shelf edge beneath it.
    var showsSectionLabels: Bool = false

    @Relationship(deleteRule: .cascade, inverse: \ShelfPlacement.shelf)
    var placements: [ShelfPlacement]? = []

    @Relationship(deleteRule: .cascade, inverse: \ShelfSection.shelf)
    var sections: [ShelfSection]? = []

    // iCloud sync needs every relationship to be optional; these keep the
    // rest of the app working with plain arrays.
    var placementList: [ShelfPlacement] {
        get { placements ?? [] }
        set { placements = newValue }
    }

    var sectionList: [ShelfSection] {
        get { sections ?? [] }
        set { sections = newValue }
    }

    init(name: String, posterWidthInches: Double = 18, posterHeightInches: Double = 24,
         finish: Finish = .walnut, createdAt: Date = .now) {
        self.name = name
        self.posterWidthInches = posterWidthInches
        self.posterHeightInches = posterHeightInches
        self.finish = finish
        self.createdAt = createdAt
    }

    static let defaultSectionName = "Books"

    var orderedSections: [ShelfSection] {
        sectionList.sorted { $0.order < $1.order }
    }

    /// Placements that belong to no section: shelves saved before sections
    /// existed. `adoptUnsectioned()` files them.
    private var unsectioned: [ShelfPlacement] {
        let filed = Set(sectionList.flatMap(\.placementList).map(ObjectIdentifier.init))
        return placementList.filter { !filed.contains(ObjectIdentifier($0)) }.sorted { $0.order < $1.order }
    }

    /// Every placement in the order it appears on the poster.
    var orderedPlacements: [ShelfPlacement] {
        unsectioned + orderedSections.flatMap(\.orderedPlacements)
    }

    func section(of placement: ShelfPlacement) -> ShelfSection? {
        sectionList.first { section in section.placementList.contains { $0 === placement } }
    }

    /// Files any placement without a section at the front of the first
    /// section, creating one if the shelf has none. Keeps their order.
    func adoptUnsectioned() {
        let loose = unsectioned
        guard !loose.isEmpty else { return }
        let section = orderedSections.first ?? addSection(named: Self.defaultSectionName)
        let existing = section.placementList.sorted { $0.order < $1.order }
        section.placementList.append(contentsOf: loose)
        section.renumber(loose + existing)
    }

    @discardableResult
    func addSection(named name: String) -> ShelfSection {
        let section = ShelfSection(name: name, order: (sectionList.map(\.order).max() ?? -1) + 1)
        sectionList.append(section)
        return section
    }

    /// Moves a section `delta` places along the shelf, stopping at either end.
    func move(_ section: ShelfSection, by delta: Int) {
        var ordered = orderedSections
        guard let index = ordered.firstIndex(where: { $0 === section }) else { return }
        let target = min(max(index + delta, 0), ordered.count - 1)
        ordered.insert(ordered.remove(at: index), at: target)
        for (order, section) in ordered.enumerated() { section.order = order }
    }

    /// Takes a section off the shelf, handing its books to the section
    /// before it (or after, for the first). The last section can't go.
    /// The caller deletes the section from its model context.
    func remove(_ section: ShelfSection) {
        let ordered = orderedSections
        guard ordered.count > 1, let index = ordered.firstIndex(where: { $0 === section }) else { return }
        let heir = index > 0 ? ordered[index - 1] : ordered[1]
        let books = section.placementList.sorted { $0.order < $1.order }
        let kept = heir.placementList.sorted { $0.order < $1.order }
        section.placementList.removeAll()
        heir.placementList.append(contentsOf: books)
        heir.renumber(index > 0 ? kept + books : books + kept)
        sectionList.removeAll { $0 === section }
        for (order, section) in orderedSections.enumerated() { section.order = order }
    }

    /// Appends a book to a section: the last one unless told otherwise.
    @discardableResult
    func add(_ book: Book, to section: ShelfSection? = nil,
             display: ShelfPlacement.Display = .spine) -> ShelfPlacement {
        adoptUnsectioned()
        let section = section ?? orderedSections.last ?? addSection(named: Self.defaultSectionName)
        let placement = ShelfPlacement(order: (section.placementList.map(\.order).max() ?? -1) + 1, display: display)
        placement.book = book
        placementList.append(placement)
        section.placementList.append(placement)
        return placement
    }

    func contains(_ book: Book) -> Bool {
        placementList.contains { $0.book === book }
    }

    /// Moves a placement to the end of another section.
    func move(_ placement: ShelfPlacement, to section: ShelfSection, atStart: Bool = false) {
        guard let current = self.section(of: placement), current !== section else { return }
        current.placementList.removeAll { $0 === placement }
        current.renumber(current.placementList.sorted { $0.order < $1.order })
        let existing = section.placementList.sorted { $0.order < $1.order }
        section.placementList.append(placement)
        section.renumber(atStart ? [placement] + existing : existing + [placement])
    }

    /// Whether `move(_:by:)` would change anything for a single step.
    func canMove(_ placement: ShelfPlacement, by delta: Int) -> Bool {
        guard delta != 0, let section = section(of: placement) else { return false }
        let ordered = orderedSections
        guard let sectionIndex = ordered.firstIndex(where: { $0 === section }) else { return false }
        if section.sort == .manual {
            let books = section.orderedPlacements
            if let index = books.firstIndex(where: { $0 === placement }),
               books.indices.contains(index + delta.signum()) {
                return true
            }
        }
        return ordered.indices.contains(sectionIndex + delta.signum())
    }

    /// Moves a book `delta` places along the shelf, stopping at either end
    /// of its section. A book already at the end, or in a sorted section,
    /// steps into the neighbouring section instead.
    func move(_ placement: ShelfPlacement, by delta: Int) {
        guard delta != 0, let section = section(of: placement) else { return }
        var books = section.placementList.sorted { $0.order < $1.order }
        if section.sort == .manual, let index = books.firstIndex(where: { $0 === placement }) {
            let target = min(max(index + delta, 0), books.count - 1)
            if target != index {
                books.insert(books.remove(at: index), at: target)
                section.renumber(books)
                return
            }
        }
        let ordered = orderedSections
        guard let sectionIndex = ordered.firstIndex(where: { $0 === section }),
              ordered.indices.contains(sectionIndex + delta.signum()) else { return }
        move(placement, to: ordered[sectionIndex + delta.signum()], atStart: delta > 0)
    }

    /// Takes a book off the shelf. The caller deletes the placement from
    /// its model context.
    func remove(_ placement: ShelfPlacement) {
        if let section = section(of: placement) {
            section.placementList.removeAll { $0 === placement }
            section.renumber(section.placementList.sorted { $0.order < $1.order })
        }
        placementList.removeAll { $0 === placement }
    }
}
