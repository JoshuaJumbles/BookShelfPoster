import SwiftUI

/// A small book cover with a placeholder for books that have no artwork yet.
struct CoverThumbnail: View {
    let imageData: Data?
    var height: CGFloat = 72

    var body: some View {
        Group {
            if let imageData, let image = UIImage(data: imageData) {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
            } else {
                CoverPlaceholder()
            }
        }
        .frame(width: height * 0.68, height: height)
        .clipShape(.rect(cornerRadius: 3))
        .shadow(color: .black.opacity(0.25), radius: 2, y: 1)
    }
}

struct CoverPlaceholder: View {
    var body: some View {
        Rectangle()
            .fill(.quaternary)
            .overlay { Image(systemName: "book.closed").foregroundStyle(.secondary) }
    }
}
