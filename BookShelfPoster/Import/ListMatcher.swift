import Foundation

/// Comparing titles and authors that different sources spell differently.
enum TitleMatching {
    static func normalised(_ text: String) -> String {
        text.lowercased().filter { $0.isLetter || $0.isNumber }
    }

    /// The title without bracketed notes or a subtitle:
    /// "Dune (Unabridged): Book One" becomes "dune".
    static func mainTitle(_ title: String) -> String {
        let withoutNotes = title.replacingOccurrences(
            of: #"\s*[\(\[][^\)\]]*[\)\]]"#, with: "", options: .regularExpression)
        let main = withoutNotes.components(separatedBy: ":").first ?? withoutNotes
        return normalised(main)
    }

    static func nameWords(_ author: String) -> Set<String> {
        Set(author.lowercased()
            .components(separatedBy: CharacterSet.letters.inverted)
            .filter { $0.count > 2 })
    }

    /// Zero means "not the same book". An author, when given, has to share
    /// a name with the candidate's.
    static func score(_ candidate: CatalogueBook, title: String, author: String?) -> Int {
        let wanted = mainTitle(title), found = mainTitle(candidate.title)
        guard !wanted.isEmpty, !found.isEmpty else { return 0 }
        var score: Int
        if wanted == found {
            score = 4
        } else if wanted.count >= 4, found.count >= 4, wanted.hasPrefix(found) || found.hasPrefix(wanted) {
            score = 2
        } else {
            return 0
        }
        if let author, !nameWords(author).isEmpty {
            guard !nameWords(author).isDisjoint(with: nameWords(candidate.author)) else { return 0 }
            score += 1
        }
        return score
    }

    /// The best-scoring candidate, earliest first among equals.
    static func best(in candidates: [CatalogueBook], title: String, author: String?,
                     minimumScore: Int = 1) -> CatalogueBook? {
        var best: (book: CatalogueBook, score: Int)?
        for candidate in candidates {
            let score = score(candidate, title: title, author: author)
            if score >= minimumScore, score > best?.score ?? 0 { best = (candidate, score) }
        }
        return best?.book
    }
}

/// Finds the catalogue book each list entry means.
struct ListMatcher: Sendable {
    var audible: any AudibleLookup = AudibleCatalogue()

    func match(_ entry: ImportEntry) async -> CatalogueBook? {
        if let asin = entry.asin, let product = try? await audible.product(asin: asin) {
            return product
        }
        guard !entry.title.isEmpty else { return nil }
        var attempts: [(title: String, author: String?)] = [(entry.title, entry.author)]
        if let wholeLine = entry.wholeLine { attempts.append((wholeLine, nil)) }
        for attempt in attempts {
            let firstAuthor = attempt.author?.components(separatedBy: ",").first ?? ""
            let term = "\(attempt.title) \(firstAuthor)".trimmingCharacters(in: .whitespaces)
            guard let results = try? await audible.search(term) else { continue }
            if let hit = TitleMatching.best(in: results, title: attempt.title, author: attempt.author) {
                return hit
            }
        }
        return nil
    }

    /// The print edition of an audiobook match, if the source has one with
    /// the same title and author. Throws when the source can't be reached.
    func portraitEdition(of match: CatalogueBook, in source: any PortraitCoverSource) async throws -> CatalogueBook? {
        let withoutNotes = match.title.replacingOccurrences(
            of: #"\s*[\(\[][^\)\]]*[\)\]]"#, with: "", options: .regularExpression)
        let title = withoutNotes.components(separatedBy: ":").first ?? withoutNotes
        let firstAuthor = match.author.components(separatedBy: ",").first ?? ""
        let results = try await source.portraitEditions(matching: "\(title) \(firstAuthor)")
        return TitleMatching.best(in: results.filter(\.hasPortraitCover), title: match.title,
                                  author: firstAuthor, minimumScore: 5)
    }
}
