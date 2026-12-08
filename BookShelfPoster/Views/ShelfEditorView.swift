import SwiftData
import SwiftUI

/// Arrange one shelf: choose its books, their order and how each is posed.
struct ShelfEditorView: View {
    @Bindable var shelf: Shelf

    @Environment(\.modelContext) private var modelContext
    @State private var selection: ShelfPlacement?
    @State private var isChoosingBooks = false
    @State private var artwork = ArtworkCache()
    @State private var isExporting = false
    @State private var exported: PosterExporter.Output?
    @State private var exportFailed = false

    var catalogue: any BookCatalogue = AppleCatalogue()

    var body: some View {
        VStack(spacing: 0) {
            if shelf.shelvedPlacements.isEmpty {
                ContentUnavailableView {
                    Label("Empty shelf", systemImage: "books.vertical")
                } description: {
                    Text("Pick the books that belong on this poster.")
                } actions: {
                    Button("Choose books") { isChoosingBooks = true }.buttonStyle(.borderedProminent)
                }
            } else {
                GeometryReader { geometry in
                    poster(fitting: geometry.size)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .padding()
                if let selection, selection.shelf === shelf {
                    SelectionBar(shelf: shelf, placement: selection) { remove(selection) }
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
        }
        .background(Color(.systemGroupedBackground))
        .animation(.snappy, value: selection)
        .navigationTitle($shelf.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button("Books", systemImage: "books.vertical") { isChoosingBooks = true }
                Menu("Export", systemImage: "square.and.arrow.up") {
                    ForEach(PosterExporter.Format.allCases) { format in
                        Button("Export \(format.displayName)") { export(format) }
                    }
                }
                .disabled(shelf.shelvedPlacements.isEmpty || isExporting)
                Menu("Options", systemImage: "slider.horizontal.3") {
                    Picker("Finish", selection: $shelf.finish) {
                        ForEach(Shelf.Finish.allCases, id: \.self) { Text($0.displayName) }
                    }
                    Picker("Poster size", selection: $shelf.posterSize) {
                        ForEach(PosterSize.allCases) { Text($0.rawValue) }
                    }
                }
            }
        }
        .sheet(isPresented: $isChoosingBooks) {
            ShelfBooksView(shelf: shelf)
        }
        .sheet(item: $exported) { ExportResultView(output: $0) }
        .overlay {
            if isExporting {
                ProgressView("Preparing poster…")
                    .padding(24)
                    .background(.regularMaterial, in: .rect(cornerRadius: 16))
            }
        }
        .alert("Couldn't export the poster", isPresented: $exportFailed) {
            Button("OK", role: .cancel) {}
        }
    }

    private func poster(fitting available: CGSize) -> some View {
        let scene = ShelfScene(shelf: shelf, artwork: artwork)
        let layout = scene.layout
        let placements = shelf.shelvedPlacements
        let ppi = max(1, min(available.width / scene.posterSize.width,
                             available.height / scene.posterSize.height))
        let slots = layout.rows.flatMap(\.slots)

        return ZStack(alignment: .topLeading) {
            PosterImage(scene: scene, pointsPerInch: ppi, renderKey: renderKey(ppi: ppi))
            ForEach(slots, id: \.index) { slot in
                let placement = placements[slot.index]
                let isSelected = placement === selection
                RoundedRectangle(cornerRadius: 3)
                    .strokeBorder(Color.accentColor, lineWidth: isSelected ? 3 : 0)
                    .background(isSelected ? Color.accentColor.opacity(0.15) : .clear)
                    .contentShape(.rect)
                    .frame(width: slot.frame.width * ppi, height: slot.frame.height * ppi)
                    .offset(x: slot.frame.minX * ppi, y: slot.frame.minY * ppi)
                    .onTapGesture { selection = isSelected ? nil : placement }
                    .accessibilityLabel(placement.book?.title ?? "Book")
                    .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
            }
        }
        .frame(width: scene.posterSize.width * ppi, height: scene.posterSize.height * ppi)
        .shadow(color: .black.opacity(0.3), radius: 12, y: 6)
    }

    /// Changes whenever the drawn poster would, so selection changes alone
    /// don't trigger a redraw.
    private func renderKey(ppi: CGFloat) -> String {
        let books = shelf.shelvedPlacements.map { placement in
            "\(placement.book?.persistentModelID.hashValue ?? 0):\(placement.display.rawValue)"
                + ":\(placement.book?.assets.count ?? 0):\(placement.book?.pageCount ?? 0)"
        }
        return ([shelf.finish.rawValue, shelf.posterSize.rawValue, "\(Int(ppi * 100))"] + books)
            .joined(separator: "|")
    }

    /// Fetches full-resolution covers where they help, then renders the file.
    private func export(_ format: PosterExporter.Format) {
        isExporting = true
        Task {
            let covers = await PrintArtwork.hiResCovers(for: shelf, catalogue: catalogue)
            let scene = ShelfScene(shelf: shelf, artwork: artwork, printCovers: covers)
            do {
                exported = try PosterExporter.export(scene, named: shelf.name, as: format)
            } catch {
                exportFailed = true
            }
            isExporting = false
        }
    }

    private func remove(_ placement: ShelfPlacement) {
        selection = nil
        shelf.remove(placement)
        modelContext.delete(placement)
    }
}

/// The rendered poster, redrawn only when `renderKey` changes.
private struct PosterImage: View {
    let scene: ShelfScene
    let pointsPerInch: CGFloat
    let renderKey: String

    @Environment(\.displayScale) private var displayScale
    @State private var image: UIImage?

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image).resizable()
            } else {
                Color(uiColor: UIColor(hex: 0xe9e1d2))
            }
        }
        .task(id: renderKey) {
            image = ShelfRenderer(scene: scene).image(pointsPerInch: pointsPerInch, screenScale: displayScale)
        }
        .accessibilityHidden(true)
    }
}

/// Controls for the selected book.
private struct SelectionBar: View {
    @Bindable var shelf: Shelf
    @Bindable var placement: ShelfPlacement
    let remove: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            Text(placement.book?.title ?? "")
                .font(.headline)
                .lineLimit(1)
            HStack(spacing: 16) {
                Button("Move left", systemImage: "arrow.left") { shelf.move(placement, by: -1) }
                    .disabled(placement.order == 0)
                Picker("Pose", selection: $placement.display) {
                    ForEach(ShelfPlacement.Display.allCases, id: \.self) { Text($0.displayName) }
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 360)
                Button("Move right", systemImage: "arrow.right") { shelf.move(placement, by: 1) }
                    .disabled(placement.order >= shelf.placements.count - 1)
                Button("Remove from shelf", systemImage: "trash", role: .destructive, action: remove)
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.bordered)
        }
        .padding()
        .frame(maxWidth: .infinity)
        .background(.bar)
    }
}
