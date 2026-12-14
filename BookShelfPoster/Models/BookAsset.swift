import Foundation
import SwiftData

/// An image of one face of a book. Faces without an asset are drawn
/// procedurally from the book's metadata.
@Model
final class BookAsset {
    enum Face: String, Codable, CaseIterable {
        case spine, frontCover
    }

    enum Source: String, Codable {
        case catalogue, photo

        /// Higher wins when several assets exist for the same face.
        var priority: Int {
            switch self {
            case .catalogue: 0
            case .photo: 1
            }
        }
    }

    var face: Face = Face.frontCover
    var source: Source = Source.catalogue
    @Attribute(.externalStorage) var imageData: Data = Data()
    var createdAt: Date = Date.now
    var book: Book?

    init(face: Face, source: Source, imageData: Data, createdAt: Date = .now) {
        self.face = face
        self.source = source
        self.imageData = imageData
        self.createdAt = createdAt
    }
}
