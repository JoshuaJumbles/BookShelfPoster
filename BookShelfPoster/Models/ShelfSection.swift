import Foundation
import SwiftData

/// A named group of books on a shelf, such as a genre. Sections appear on
/// the poster in order, separated by a gap.
@Model
final class ShelfSection {
    enum Sort: String, Codable, CaseIterable {
        /// The order the user arranged by hand.
        case manual
        case author, title
    }

    var name: String = ""
    var order: Int = 0
    var sort: Sort = Sort.manual
    var shelf: Shelf?

    @Relationship(deleteRule: .nullify, inverse: \ShelfPlacement.section)
    var placements: [ShelfPlacement]? = []

    /// The relationship as a plain array; iCloud sync needs it optional.
    var placementList: [ShelfPlacement] {
        get { placements ?? [] }
        set { placements = newValue }
    }

    init(name: String, order: Int, sort: Sort = .manual) {
        self.name = name
        self.order = order
        self.sort = sort
    }

    /// The section's books as they appear on the shelf. A sorted section
    /// keeps its hand-arranged order underneath, ready for switching back.
    var orderedPlacements: [ShelfPlacement] {
        let manual = placementList.sorted { $0.order < $1.order }
        switch sort {
        case .manual:
            return manual
        case .author:
            return SectionSorting.sorted(manual) { SectionSorting.authorKey(author: $0.author, title: $0.title) }
        case .title:
            return SectionSorting.sorted(manual) { [SectionSorting.titleKey($0.title), SectionSorting.fold($0.author)] }
        }
    }

    /// List-style reordering, with the same semantics as `onMove`. Only
    /// meaningful while the section is sorted by hand.
    func move(fromOffsets offsets: IndexSet, toOffset destination: Int) {
        let ordered = placementList.sorted { $0.order < $1.order }
        let moving = offsets.map { ordered[$0] }
        var remaining = ordered.enumerated().filter { !offsets.contains($0.offset) }.map(\.element)
        remaining.insert(contentsOf: moving, at: destination - offsets.filter { $0 < destination }.count)
        renumber(remaining)
    }

    func renumber(_ ordered: [ShelfPlacement]) {
        for (index, placement) in ordered.enumerated() {
            placement.order = index
        }
    }
}

extension ShelfSection.Sort {
    var displayName: String {
        switch self {
        case .manual: "Manual"
        case .author: "Author"
        case .title: "Title"
        }
    }
}

/// Sort keys for filing books the way a bookshop would.
enum SectionSorting {
    private static let articles: Set<String> = ["the", "a", "an"]
    private static let suffixes: Set<String> = ["jr", "sr", "ii", "iii", "iv", "phd", "md"]

    /// Lowercased, without accents or punctuation.
    static func fold(_ string: String) -> String {
        string.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
            .lowercased()
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    /// The title without a leading "The", "A" or "An".
    static func titleKey(_ title: String) -> String {
        var words = fold(title).split(separator: " ").map(String.init)
        if words.count > 1, let first = words.first, articles.contains(first) {
            words.removeFirst()
        }
        return words.joined(separator: " ")
    }

    /// The surname of the first author named.
    static func surname(_ author: String) -> String {
        let first = author
            .replacingOccurrences(of: " and ", with: ",", options: .caseInsensitive)
            .split(whereSeparator: { ",&;".contains($0) })
            .first.map(String.init) ?? author
        var words = fold(first).split(separator: " ").map(String.init)
        while words.count > 1, let last = words.last, suffixes.contains(last) {
            words.removeLast()
        }
        return words.last ?? ""
    }

    /// Surname, then the full name, then the title.
    static func authorKey(author: String, title: String) -> [String] {
        [surname(author), fold(author), titleKey(title)]
    }

    /// Stable sort by key; books that have gone keep their place at the end.
    static func sorted(_ placements: [ShelfPlacement], by key: (Book) -> [String]) -> [ShelfPlacement] {
        placements.enumerated()
            .map { (offset: $0.offset, placement: $0.element, key: $0.element.book.map(key)) }
            .sorted { lhs, rhs in
                switch (lhs.key, rhs.key) {
                case let (left?, right?):
                    left == right ? lhs.offset < rhs.offset : left.lexicographicallyPrecedes(right)
                case (nil, nil): lhs.offset < rhs.offset
                case (nil, _): false
                case (_, nil): true
                }
            }
            .map(\.placement)
    }
}
