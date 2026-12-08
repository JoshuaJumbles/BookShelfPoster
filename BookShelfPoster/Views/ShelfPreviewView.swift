import SwiftData
import SwiftUI

/// Renders the whole library on a bookcase. A stand-in for the shelf
/// editor: every book is included, with a default pose.
struct ShelfPreviewView: View {
    @Query(sort: \Book.addedAt) private var books: [Book]
    @State private var finish = Shelf.Finish.walnut
    @State private var posterSize = PosterSize.medium
    @State private var artwork = ArtworkCache()

    enum PosterSize: String, CaseIterable, Identifiable {
        case medium = "18 × 24 in"
        case large = "24 × 36 in"
        case landscape = "36 × 24 in"

        var id: Self { self }

        var inches: CGSize {
            switch self {
            case .medium: CGSize(width: 18, height: 24)
            case .large: CGSize(width: 24, height: 36)
            case .landscape: CGSize(width: 36, height: 24)
            }
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if books.isEmpty {
                    ContentUnavailableView("Nothing to shelve", systemImage: "books.vertical",
                                           description: Text("Add books in the Library tab."))
                } else {
                    GeometryReader { geometry in
                        poster(fitting: geometry.size)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                    .padding()
                }
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Shelf")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Menu("Options", systemImage: "slider.horizontal.3") {
                        Picker("Finish", selection: $finish) {
                            ForEach(Shelf.Finish.allCases, id: \.self) { Text($0.displayName) }
                        }
                        Picker("Poster size", selection: $posterSize) {
                            ForEach(PosterSize.allCases) { Text($0.rawValue) }
                        }
                    }
                }
            }
        }
    }

    private func poster(fitting available: CGSize) -> some View {
        let scene = makeScene()
        let ppi = min(available.width / scene.posterSize.width, available.height / scene.posterSize.height)
        let image = ShelfRenderer(scene: scene).image(pointsPerInch: max(ppi, 1), screenScale: displayScale)
        return Image(uiImage: image)
            .shadow(color: .black.opacity(0.3), radius: 12, y: 6)
            .accessibilityLabel("Bookshelf poster with \(books.count) books")
    }

    @Environment(\.displayScale) private var displayScale

    private func makeScene() -> ShelfScene {
        ShelfScene(posterSize: posterSize.inches, finish: finish, books: books.map { book in
            let key = book.title + "|" + book.author
            let art = artwork.art(for: book)
            // Only portrait art says anything about the book's proportions.
            let aspect = art.cover.map { Double($0.size.width / $0.size.height) }.flatMap { $0 < 0.9 ? $0 : nil }
            return ShelfScene.Book(
                key: key, title: book.title, author: book.author,
                dimensions: .estimate(key: key, pageCount: book.pageCount, knownHeight: book.heightInches,
                                      knownThickness: book.thicknessInches, coverAspect: aspect),
                // Show off real cover art on roughly a third of the books that have it.
                display: art.cover != nil && StableRandom.hash(key + "#pose") % 3 == 0 ? .faceOut : .spine,
                cover: art.cover,
                palette: art.palette ?? .fallback(key: key)
            )
        })
    }
}

/// Decoded covers and their palettes, kept so redraws stay cheap.
@MainActor
final class ArtworkCache {
    struct Art {
        var cover: UIImage?
        var palette: SpinePalette?
    }

    private var cache: [PersistentIdentifier: (assetDate: Date?, art: Art)] = [:]

    func art(for book: Book) -> Art {
        let asset = book.asset(for: .frontCover)
        if let cached = cache[book.persistentModelID], cached.assetDate == asset?.createdAt {
            return cached.art
        }
        let cover = asset.flatMap { UIImage(data: $0.imageData) }
        let art = Art(cover: cover, palette: cover?.cgImage.flatMap(SpinePalette.extract))
        cache[book.persistentModelID] = (asset?.createdAt, art)
        return art
    }
}

#Preview {
    ShelfPreviewView()
        .modelContainer(for: [Book.self, Shelf.self], inMemory: true)
}
