import CoreGraphics
import Foundation

/// Where everything sits on the poster, in inches from the top-left corner.
/// Pure geometry: no drawing, no images.
struct ShelfLayout: Equatable, Sendable {
    struct Item: Equatable, Sendable {
        var dimensions: BookDimensions
        var display: ShelfPlacement.Display
        /// Which section the book belongs to. A change of group between
        /// neighbours leaves a gap on the shelf.
        var group: Int = 0
    }

    /// An unbroken run of one section's books along a row.
    struct Span: Equatable, Sendable {
        var group: Int
        var minX: Double
        var maxX: Double
        /// Whether this is where the section begins.
        var startsGroup: Bool
        /// Right-hand limit for a label under this run: the start of the
        /// next section on the row, or the end of the row.
        var labelLimit: Double
    }

    struct Slot: Equatable, Sendable {
        /// Index into the items the layout was computed from.
        var index: Int
        /// Left edge of the slot; the book stands on the row's `floorY`.
        var x: Double
        /// The space the book occupies, for hit testing and highlights.
        var frame: CGRect = .zero
    }

    struct Row: Equatable, Sendable {
        /// The open space books stand in.
        var cubby: CGRect
        /// The shelf board beneath it.
        var board: CGRect
        var slots: [Slot]
        var spans: [Span] = []

        var floorY: Double { cubby.maxY }
    }

    enum Metrics {
        static let margin = 1.5
        static let panel = 0.6
        static let board = 0.45
        static let clearance = 0.7
        static let gap = 0.02
        static let faceOutGap = 0.25
        /// Space between sections at real size, and the least it shrinks to.
        static let sectionGap = 1.4
        static let minimumSectionGap = 0.3
        static let leanAngle = 9 * Double.pi / 180
    }

    var posterSize: CGSize
    /// Books are drawn at this fraction of real size.
    var scale: Double
    /// Outer bounds of the bookcase.
    var caseFrame: CGRect
    var rows: [Row]

    /// Horizontal space a book occupies at real size.
    static func footprint(of item: Item) -> Double {
        let size = item.dimensions
        switch item.display {
        case .spine:
            return size.thickness + Metrics.gap
        case .faceOut:
            return size.coverWidth + Metrics.faceOutGap
        case .leaning:
            return size.height * sin(Metrics.leanAngle) + size.thickness * cos(Metrics.leanAngle) + 0.05
        }
    }

    /// Packs books left to right onto as many shelves as needed, at the
    /// largest scale (up to real size) for which the case fits the poster.
    static func compute(items: [Item], posterSize: CGSize) -> ShelfLayout {
        let innerWidth = posterSize.width - 2 * (Metrics.margin + Metrics.panel)
        let innerHeight = posterSize.height - 2 * Metrics.margin - Metrics.panel
        let tallest = items.map(\.dimensions.height).max() ?? 9
        let rowHeight = { (scale: Double) in tallest * scale + Metrics.clearance + Metrics.board }

        func pack(_ scale: Double) -> [[Slot]] {
            var rows: [[Slot]] = [[]]
            var x = 0.0
            let sectionGap = max(Metrics.sectionGap * scale, Metrics.minimumSectionGap)
            for (index, item) in items.enumerated() {
                let width = footprint(of: item) * scale
                let startsSection = index > 0 && items[index - 1].group != item.group
                var lead = startsSection && !rows[rows.count - 1].isEmpty ? sectionGap : 0
                if x + lead + width > innerWidth, !rows[rows.count - 1].isEmpty {
                    rows.append([])
                    x = 0
                    lead = 0
                }
                rows[rows.count - 1].append(Slot(index: index, x: x + lead))
                x += lead + width
            }
            return rows
        }

        // Never draw books larger than life, however empty the poster is.
        var low = 0.05, high = 1.0
        for _ in 0..<30 {
            let mid = (low + high) / 2
            if Double(pack(mid).count) * rowHeight(mid) <= innerHeight { low = mid } else { high = mid }
        }
        let scale = low
        let packed = pack(scale)

        let totalHeight = Double(packed.count) * rowHeight(scale)
        let left = Metrics.margin + Metrics.panel
        let top = Metrics.margin + Metrics.panel + (innerHeight - totalHeight) / 2
        let cubbyHeight = tallest * scale + Metrics.clearance

        let rows = packed.enumerated().map { rowIndex, slots in
            let y = top + Double(rowIndex) * rowHeight(scale)
            let placed = slots.map { slot in
                let item = items[slot.index]
                let height = item.dimensions.height * scale
                return Slot(index: slot.index, x: left + slot.x,
                            frame: CGRect(x: left + slot.x, y: y + cubbyHeight - height,
                                          width: footprint(of: item) * scale, height: height))
            }
            var spans: [Span] = []
            for slot in placed {
                let group = items[slot.index].group
                if let last = spans.indices.last, spans[last].group == group {
                    spans[last].maxX = slot.frame.maxX
                } else {
                    if let last = spans.indices.last { spans[last].labelLimit = slot.frame.minX }
                    let startsGroup = slot.index == 0 || items[slot.index - 1].group != group
                    spans.append(Span(group: group, minX: slot.frame.minX, maxX: slot.frame.maxX,
                                      startsGroup: startsGroup, labelLimit: left + innerWidth))
                }
            }
            return Row(
                cubby: CGRect(x: left, y: y, width: innerWidth, height: cubbyHeight),
                board: CGRect(x: left, y: y + cubbyHeight, width: innerWidth, height: Metrics.board),
                slots: placed,
                spans: spans
            )
        }
        return ShelfLayout(
            posterSize: posterSize,
            scale: scale,
            caseFrame: CGRect(x: Metrics.margin, y: top - Metrics.panel,
                              width: innerWidth + 2 * Metrics.panel, height: totalHeight + Metrics.panel),
            rows: rows
        )
    }
}
