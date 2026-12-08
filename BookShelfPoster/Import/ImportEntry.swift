import Foundation

/// One book named in a pasted list or an export file.
struct ImportEntry: Hashable, Sendable {
    /// Empty when only an Audible identifier is known.
    var title: String
    var author: String?
    /// Audible's product identifier, when the source carries one.
    var asin: String?
    /// The whole line, kept for when splitting it into title and author
    /// guessed wrong ("Stand by Me").
    var wholeLine: String?

    /// What to show for the entry before it is matched.
    var label: String {
        if let wholeLine { return wholeLine }
        if title.isEmpty { return asin ?? "" }
        return author.map { "\(title) by \($0)" } ?? title
    }
}
