import CoreGraphics
import Foundation
import SwiftData
import Testing

@testable import BookShelfPoster

struct SectionSortingTests {
    @Test func surnameComesFromTheFirstAuthor() {
        #expect(SectionSorting.surname("Ursula K. Le Guin") == "guin")
        #expect(SectionSorting.surname("Terry Pratchett & Neil Gaiman") == "pratchett")
        #expect(SectionSorting.surname("Kurt Vonnegut Jr.") == "vonnegut")
        #expect(SectionSorting.surname("Daniel Abraham and Ty Franck") == "abraham")
        #expect(SectionSorting.surname("Plato") == "plato")
    }

    @Test func titleKeyDropsALeadingArticle() {
        #expect(SectionSorting.titleKey("The Name of the Wind") == "name of the wind")
        #expect(SectionSorting.titleKey("A Gentleman in Moscow") == "gentleman in moscow")
        #expect(SectionSorting.titleKey("Dune") == "dune")
        #expect(SectionSorting.titleKey("A") == "a")
    }
}

@MainActor
struct SectionTests {
    private func makeContext() throws -> ModelContext {
        let configuration = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(for: Book.self, Shelf.self, configurations: configuration)
        return ModelContext(container)
    }

    private func book(_ title: String, _ author: String = "Author", in context: ModelContext) -> Book {
        let book = Book(title: title, author: author)
        context.insert(book)
        return book
    }

    private func titles(_ placements: [ShelfPlacement]) -> [String?] {
        placements.map { $0.book?.title }
    }

    @Test func firstBookCreatesADefaultSection() throws {
        let context = try makeContext()
        let shelf = Shelf(name: "Favourites")
        context.insert(shelf)
        shelf.add(book("Dune", in: context))

        #expect(shelf.orderedSections.map(\.name) == [Shelf.defaultSectionName])
        #expect(shelf.orderedSections.first?.placementList.count == 1)
    }

    @Test func shelvesSavedBeforeSectionsKeepTheirOrder() throws {
        let context = try makeContext()
        let shelf = Shelf(name: "Old")
        context.insert(shelf)
        // The shape of a shelf saved by an earlier version: no sections.
        for (order, title) in ["C", "A", "B"].enumerated() {
            let placement = ShelfPlacement(order: order)
            placement.book = book(title, in: context)
            shelf.placementList.append(placement)
        }
        #expect(titles(shelf.orderedPlacements) == ["C", "A", "B"])

        shelf.adoptUnsectioned()
        #expect(shelf.sectionList.count == 1)
        #expect(titles(shelf.orderedPlacements) == ["C", "A", "B"])
        #expect(shelf.orderedSections.first?.placementList.count == 3)

        shelf.adoptUnsectioned()
        #expect(shelf.sectionList.count == 1)
    }

    @Test func sectionsAppearInOrderAndCanBeReordered() throws {
        let context = try makeContext()
        let shelf = Shelf(name: "Favourites")
        context.insert(shelf)
        let fantasy = shelf.addSection(named: "Fantasy")
        let scifi = shelf.addSection(named: "Sci-Fi")
        shelf.add(book("Mistborn", in: context), to: fantasy)
        shelf.add(book("Dune", in: context), to: scifi)
        shelf.add(book("Elantris", in: context), to: fantasy)

        #expect(titles(shelf.orderedPlacements) == ["Mistborn", "Elantris", "Dune"])
        shelf.move(scifi, by: -1)
        #expect(titles(shelf.orderedPlacements) == ["Dune", "Mistborn", "Elantris"])
        #expect(shelf.orderedSections.map(\.order) == [0, 1])
    }

    @Test func sortModesFileBooksWithoutLosingTheManualOrder() throws {
        let context = try makeContext()
        let shelf = Shelf(name: "Favourites")
        context.insert(shelf)
        let section = shelf.addSection(named: "Fiction")
        shelf.add(book("The Martian", "Andy Weir", in: context), to: section)
        shelf.add(book("Dune", "Frank Herbert", in: context), to: section)
        shelf.add(book("Artemis", "Andy Weir", in: context), to: section)
        shelf.add(book("A Wizard of Earthsea", "Ursula K. Le Guin", in: context), to: section)

        section.sort = .author
        #expect(titles(section.orderedPlacements) == ["A Wizard of Earthsea", "Dune", "Artemis", "The Martian"])
        section.sort = .title
        #expect(titles(section.orderedPlacements) == ["Artemis", "Dune", "The Martian", "A Wizard of Earthsea"])
        section.sort = .manual
        #expect(titles(section.orderedPlacements) == ["The Martian", "Dune", "Artemis", "A Wizard of Earthsea"])
    }

    @Test func steppingPastTheEndOfASectionEntersTheNextOne() throws {
        let context = try makeContext()
        let shelf = Shelf(name: "Favourites")
        context.insert(shelf)
        let first = shelf.addSection(named: "One")
        let second = shelf.addSection(named: "Two")
        shelf.add(book("A", in: context), to: first)
        let b = shelf.add(book("B", in: context), to: first)
        shelf.add(book("C", in: context), to: second)

        #expect(shelf.canMove(b, by: 1))
        shelf.move(b, by: 1)
        #expect(titles(first.orderedPlacements) == ["A"])
        #expect(titles(second.orderedPlacements) == ["B", "C"])
        shelf.move(b, by: -1)
        #expect(titles(first.orderedPlacements) == ["A", "B"])

        let c = try #require(second.orderedPlacements.first)
        #expect(shelf.canMove(c, by: 1) == false)
        #expect(shelf.canMove(c, by: -1))
    }

    @Test func deletingASectionHandsItsBooksToTheNeighbour() throws {
        let context = try makeContext()
        let shelf = Shelf(name: "Favourites")
        context.insert(shelf)
        let first = shelf.addSection(named: "One")
        let second = shelf.addSection(named: "Two")
        shelf.add(book("A", in: context), to: first)
        shelf.add(book("B", in: context), to: second)
        shelf.add(book("C", in: context), to: second)

        shelf.remove(second)
        #expect(shelf.sectionList.count == 1)
        #expect(titles(shelf.orderedPlacements) == ["A", "B", "C"])
        #expect(shelf.placementList.count == 3)

        shelf.remove(first)
        #expect(shelf.sectionList.count == 1)
    }

    @Test func removingABookTakesItOutOfItsSection() throws {
        let context = try makeContext()
        let shelf = Shelf(name: "Favourites")
        context.insert(shelf)
        let placement = shelf.add(book("A", in: context))
        shelf.add(book("B", in: context))

        shelf.remove(placement)
        #expect(titles(shelf.orderedPlacements) == ["B"])
        #expect(shelf.orderedSections.first?.placementList.count == 1)
    }
}

struct SectionLayoutTests {
    private let poster = CGSize(width: 18, height: 24)

    private func items(groups: [Int]) -> [ShelfLayout.Item] {
        groups.enumerated().map { index, group in
            ShelfLayout.Item(dimensions: .estimate(key: "book-\(index)", pageCount: 320),
                             display: .spine, group: group)
        }
    }

    @Test func aChangeOfSectionLeavesAGap() {
        let together = ShelfLayout.compute(items: items(groups: [0, 0, 0, 0]), posterSize: poster)
        let split = ShelfLayout.compute(items: items(groups: [0, 0, 1, 1]), posterSize: poster)
        let joined = together.rows[0].slots, parted = split.rows[0].slots

        let ordinary = joined[2].frame.minX - joined[1].frame.maxX
        let gap = parted[2].frame.minX - parted[1].frame.maxX
        #expect(abs(ordinary) < 0.001)
        #expect(gap >= ShelfLayout.Metrics.minimumSectionGap - 0.001)
        #expect(abs(parted[1].frame.minX - joined[1].frame.minX) < 0.001)
    }

    @Test func spansMarkWhereEachSectionStarts() {
        let layout = ShelfLayout.compute(items: items(groups: [0, 0, 1, 1, 1]), posterSize: poster)
        let spans = layout.rows[0].spans

        #expect(spans.map(\.group) == [0, 1])
        #expect(spans.map(\.startsGroup) == [true, true])
        #expect(abs(spans[0].labelLimit - spans[1].minX) < 0.001)
        #expect(abs(spans[1].labelLimit - layout.rows[0].cubby.maxX) < 0.001)
    }

    @Test func aSectionContinuingOntoTheNextRowIsNotASecondStart() {
        let layout = ShelfLayout.compute(items: items(groups: Array(repeating: 0, count: 60)), posterSize: poster)
        #expect(layout.rows.count > 1)
        #expect(layout.rows[0].spans.first?.startsGroup == true)
        #expect(layout.rows[1].spans.first?.startsGroup == false)
        // No gap is spent at the start of a row.
        #expect(layout.rows[1].slots[0].frame.minX == layout.rows[0].slots[0].frame.minX)
    }

    @Test func everyBookStaysInsideTheCase() {
        let groups = (0..<90).map { $0 / 9 }
        let layout = ShelfLayout.compute(items: items(groups: groups), posterSize: poster)
        for row in layout.rows {
            for slot in row.slots {
                #expect(slot.frame.maxX <= row.cubby.maxX + 0.001)
            }
        }
        #expect(layout.rows.flatMap(\.slots).count == 90)
    }
}

@MainActor
struct SyncTests {
    private func entry(_ kind: SyncMonitor.Kind, ended: Date? = .now, succeeded: Bool = true) -> SyncMonitor.Entry {
        SyncMonitor.Entry(id: UUID(), kind: kind, started: .now, ended: ended, succeeded: succeeded, error: nil)
    }

    @Test func snapshotSeesChangesMadeInAnotherContext() throws {
        let configuration = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(for: Book.self, Shelf.self, configurations: configuration)
        let first = ModelContext(container)
        let book = Book(title: "Dune", author: "Frank Herbert")
        first.insert(book)
        let shelf = Shelf(name: "Favourites")
        first.insert(shelf)
        shelf.add(book)
        try first.save()

        let before = LibrarySnapshot.take(from: first)
        #expect(before.count == 4)   // book, shelf, section, placement

        let second = ModelContext(container)
        let copy = try #require(try second.fetch(FetchDescriptor<Book>()).first)
        copy.title = "Dune Messiah"
        try second.save()

        #expect(LibrarySnapshot.take(from: ModelContext(container)) != before)
    }

    @Test func monitorSymbolFollowsTheLatestEvents() {
        let monitor = SyncMonitor.shared
        let saved = (monitor.entries, monitor.importCount, monitor.localOnlyReason, monitor.hasAccount)
        defer { (monitor.entries, monitor.importCount, monitor.localOnlyReason, monitor.hasAccount) = saved }
        monitor.entries = []
        monitor.hasAccount = true
        monitor.localOnlyReason = nil
        monitor.importCount = 0

        #expect(monitor.symbolName == "icloud")
        monitor.record(entry(.setup))
        #expect(monitor.symbolName == "checkmark.icloud")
        monitor.record(entry(.export, ended: nil))
        #expect(monitor.symbolName == "arrow.triangle.2.circlepath.icloud")

        monitor.entries = []
        monitor.record(entry(.import))
        #expect(monitor.importCount == 1)
        monitor.record(entry(.export, succeeded: false))
        #expect(monitor.symbolName == "exclamationmark.icloud")

        monitor.hasAccount = false
        #expect(monitor.symbolName == "icloud.slash")
        #expect(monitor.summary == "Not signed in to iCloud")

        monitor.localOnlyReason = "No entitlement"
        #expect(monitor.summary == "Not syncing")
    }
}
