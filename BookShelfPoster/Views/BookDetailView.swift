import PhotosUI
import SwiftData
import SwiftUI

/// One book's details and artwork, with capture for each face.
struct BookDetailView: View {
    @Bindable var book: Book

    @Environment(\.modelContext) private var modelContext
    @State private var cameraFace: BookAsset.Face?
    @State private var pending: PendingPhoto?

    private struct PendingPhoto: Identifiable {
        let id = UUID()
        let face: BookAsset.Face
        let photo: UIImage
    }

    var body: some View {
        Form {
            Section {
                LabeledContent("Author", value: book.author)
                if let pages = book.pageCount {
                    LabeledContent("Pages", value: pages.formatted())
                }
            }
            ForEach(BookAsset.Face.allCases, id: \.self) { face in
                FaceSection(book: book, face: face,
                            takePhoto: { cameraFace = face },
                            picked: { pending = PendingPhoto(face: face, photo: $0) },
                            removePhoto: { removePhoto(for: face) })
            }
        }
        .navigationTitle(book.title)
        .navigationBarTitleDisplayMode(.inline)
        .fullScreenCover(item: $cameraFace) { face in
            CameraPicker { photo in
                cameraFace = nil
                if let photo {
                    pending = PendingPhoto(face: face, photo: PhotoProcessing.normalized(photo))
                }
            }
            .ignoresSafeArea()
        }
        .fullScreenCover(item: $pending) { item in
            StraightenView(photo: item.photo, face: item.face) { result in
                pending = nil
                if let result { save(result, for: item.face) }
            }
        }
    }

    private func save(_ image: UIImage, for face: BookAsset.Face) {
        guard let data = image.jpegData(compressionQuality: 0.85) else { return }
        removePhoto(for: face)
        book.assetList.append(BookAsset(face: face, source: .photo, imageData: data))
    }

    private func removePhoto(for face: BookAsset.Face) {
        for asset in book.assetList where asset.face == face && asset.source == .photo {
            book.assetList.removeAll { $0 === asset }
            modelContext.delete(asset)
        }
    }
}

extension BookAsset.Face: Identifiable {
    var id: Self { self }

    var displayName: String {
        switch self {
        case .spine: "Spine"
        case .frontCover: "Front Cover"
        }
    }
}

private struct FaceSection: View {
    let book: Book
    let face: BookAsset.Face
    let takePhoto: () -> Void
    let picked: (UIImage) -> Void
    let removePhoto: () -> Void

    @State private var pickerItem: PhotosPickerItem?

    private var asset: BookAsset? { book.asset(for: face) }

    var body: some View {
        Section(face.displayName) {
            HStack(spacing: 16) {
                preview
                VStack(alignment: .leading, spacing: 4) {
                    Text(status).font(.headline)
                    Text(hint).font(.footnote).foregroundStyle(.secondary)
                }
            }
            .padding(.vertical, 4)
            if CameraPicker.isAvailable {
                Button("Take Photo", systemImage: "camera", action: takePhoto)
            }
            PhotosPicker(selection: $pickerItem, matching: .images) {
                Label("Choose Photo", systemImage: "photo.on.rectangle")
            }
            if asset?.source == .photo {
                Button("Remove Photo", systemImage: "trash", role: .destructive, action: removePhoto)
            }
        }
        .onChange(of: pickerItem) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) {
                    picked(PhotoProcessing.normalized(image))
                }
                pickerItem = nil
            }
        }
    }

    @ViewBuilder private var preview: some View {
        if let asset, let image = UIImage(data: asset.imageData) {
            Image(uiImage: image)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(maxWidth: 90, maxHeight: 130)
                .clipShape(.rect(cornerRadius: 3))
                .shadow(color: .black.opacity(0.25), radius: 2, y: 1)
        } else {
            CoverPlaceholder()
                .frame(width: face == .spine ? 26 : 86, height: 130)
                .clipShape(.rect(cornerRadius: 3))
        }
    }

    private var status: String {
        switch asset?.source {
        case .photo: "Your photo"
        case .catalogue: "Catalogue art"
        case nil: "Generated"
        }
    }

    private var hint: String {
        switch (face, asset?.source) {
        case (_, .photo): "Used on shelves and in print."
        case (.frontCover, .catalogue): "A photo of your own copy would replace this."
        case (.spine, _): "Drawn from the cover's colours until you photograph a real one."
        case (.frontCover, _): "Drawn from the title until there is artwork."
        }
    }
}
