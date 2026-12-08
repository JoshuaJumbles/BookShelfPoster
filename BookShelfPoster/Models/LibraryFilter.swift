/// Narrows the library to books that still need artwork.
enum LibraryFilter: String, CaseIterable, Identifiable {
    case all = "All Books"
    case needsSpine = "Needs Spine Photo"
    case needsCover = "Needs Cover"

    var id: Self { self }

    func matches(_ book: Book) -> Bool {
        switch self {
        case .all: true
        case .needsSpine: book.asset(for: .spine) == nil
        case .needsCover: book.asset(for: .frontCover) == nil
        }
    }
}
