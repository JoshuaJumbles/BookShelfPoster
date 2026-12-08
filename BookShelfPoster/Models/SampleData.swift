import SwiftData

/// Placeholder books for development until catalogue search exists.
enum SampleData {
    static let books: [(title: String, author: String, pages: Int)] = [
        ("Project Hail Mary", "Andy Weir", 497),
        ("Dune", "Frank Herbert", 604),
        ("Piranesi", "Susanna Clarke", 272),
        ("Circe", "Madeline Miller", 393),
        ("The Fifth Season", "N.K. Jemisin", 468),
        ("A Gentleman in Moscow", "Amor Towles", 462),
    ]

    static func insert(into context: ModelContext) {
        for sample in books {
            context.insert(Book(title: sample.title, author: sample.author, pageCount: sample.pages))
        }
    }
}
