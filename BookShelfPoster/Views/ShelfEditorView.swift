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
    @State private var zoom: CGFloat = 1
    @Environment(\.displayScale) private var displayScale
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    var catalogue: any BookCatalogue = AppleCatalogue()

    var body: some View {
        // A short screen (a phone on its side) has no height to spare, so
        // the selection controls go beside the poster instead of under it.
        let isShort = verticalSizeClass == .compact
        let layout = isShort ? AnyLayout(HStackLayout(spacing: 0)) : AnyLayout(VStackLayout(spacing: 0))
        return layout {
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
                    let fitted = fittedPointsPerInch(in: geometry.size)
                    ZoomableView(contentSize: paddedSize(pointsPerInch: fitted), zoom: $zoom) {
                        poster(pointsPerInch: fitted).padding(Self.previewPadding)
                    }
                }
                if let selection, selection.shelf === shelf {
                    SelectionBar(shelf: shelf, placement: selection, isAtSide: isShort) { remove(selection) }
                        .transition(.move(edge: isShort ? .trailing : .bottom).combined(with: .opacity))
                }
            }
        }
        .background(Color(.systemGroupedBackground))
        .animation(.snappy, value: selection)
        .navigationTitle($shelf.name)
        .navigationBarTitleDisplayMode(.inline)
        // On a phone the tab bar would sit on top of the poster and its controls.
        .toolbarVisibility(sizeClass == .compact ? .hidden : .automatic, for: .tabBar)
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
                    Toggle("Section labels", isOn: $shelf.showsSectionLabels)
                }
            }
        }
        .onAppear { shelf.adoptUnsectioned() }
        .sheet(isPresented: $isChoosingBooks) {
            ShelfBooksView(shelf: shelf)
                .presentationSizing(.page)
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

    private static let previewPadding: CGFloat = 16

    /// Points per inch at which the whole poster fits the available space.
    private func fittedPointsPerInch(in available: CGSize) -> CGFloat {
        let size = shelf.posterSize.inches
        let inset = Self.previewPadding * 2
        return max(1, min((available.width - inset) / size.width,
                          (available.height - inset) / size.height))
    }

    private func paddedSize(pointsPerInch ppi: CGFloat) -> CGSize {
        let size = shelf.posterSize.inches
        let inset = Self.previewPadding * 2
        return CGSize(width: size.width * ppi + inset, height: size.height * ppi + inset)
    }

    /// The poster laid out at `ppi` points per inch. Its bitmap is drawn
    /// more finely than that while the preview is zoomed in.
    private func poster(pointsPerInch ppi: CGFloat) -> some View {
        let scene = ShelfScene(shelf: shelf, artwork: artwork)
        let layout = scene.layout
        let placements = shelf.shelvedPlacements
        let slots = layout.rows.flatMap(\.slots)
        let renderPPI = PreviewZoom.renderPointsPerInch(
            fitted: ppi, zoom: zoom, posterSize: scene.posterSize, displayScale: displayScale)

        return ZStack(alignment: .topLeading) {
            PosterImage(scene: scene, pointsPerInch: renderPPI, renderKey: renderKey(ppi: renderPPI))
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
                + ":\(placement.book?.assetList.count ?? 0):\(placement.book?.pageCount ?? 0)"
        }
        // A separator between sections, so moving a book across one redraws.
        let sections = shelf.orderedSections.map { section in
            "\(section.name):\(section.placementList.count)"
        }
        return ([shelf.finish.rawValue, shelf.posterSize.rawValue, "\(Int(ppi * 100))",
                 "\(shelf.showsSectionLabels)"] + sections + books)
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
    /// Shown as a column beside the poster instead of a bar beneath it.
    var isAtSide = false
    let remove: () -> Void

    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        VStack(spacing: 10) {
            Text(placement.book?.title ?? "")
                .font(.headline)
                .lineLimit(1)
            if shelf.sectionList.count > 1, let section = shelf.section(of: placement) {
                Text(section.sort == .manual ? section.name : "\(section.name) · sorted by \(section.sort.displayName.lowercased())")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Group {
                if sizeClass == .compact || isAtSide {
                    // Too narrow for everything on one line.
                    posePicker
                    HStack(spacing: 16) {
                        moveLeft
                        moveRight
                        Spacer()
                        sectionMenu
                        removeButton
                    }
                } else {
                    HStack(spacing: 16) {
                        moveLeft
                        posePicker.frame(maxWidth: 360)
                        moveRight
                        sectionMenu
                        removeButton
                    }
                }
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.bordered)
        }
        .padding()
        .frame(maxWidth: isAtSide ? 280 : .infinity, maxHeight: isAtSide ? .infinity : nil)
        .background(.bar)
    }

    private var moveLeft: some View {
        Button("Move left", systemImage: "arrow.left") { shelf.move(placement, by: -1) }
            .disabled(!shelf.canMove(placement, by: -1))
    }

    private var moveRight: some View {
        Button("Move right", systemImage: "arrow.right") { shelf.move(placement, by: 1) }
            .disabled(!shelf.canMove(placement, by: 1))
    }

    private var posePicker: some View {
        Picker("Pose", selection: $placement.display) {
            ForEach(ShelfPlacement.Display.allCases, id: \.self) { Text($0.displayName) }
        }
        .pickerStyle(.segmented)
    }

    @ViewBuilder
    private var sectionMenu: some View {
        if shelf.sectionList.count > 1 {
            Menu("Move to section", systemImage: "folder") {
                let current = shelf.section(of: placement)
                ForEach(shelf.orderedSections) { section in
                    Button {
                        shelf.move(placement, to: section)
                    } label: {
                        if section === current {
                            Label(section.name, systemImage: "checkmark")
                        } else {
                            Text(section.name)
                        }
                    }
                }
            }
        }
    }

    private var removeButton: some View {
        Button("Remove from shelf", systemImage: "trash", role: .destructive, action: remove)
    }
}
