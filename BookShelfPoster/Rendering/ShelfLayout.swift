import CoreGraphics
import Foundation

/// Where everything sits on the poster, in inches from the top-left corner.
/// Pure geometry: no drawing, no images.
struct ShelfLayout: Equatable, Sendable {
    struct Item: Equatable, Sendable {
        var dimensions: BookDimensions
        var display: ShelfPlacement.Display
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

        var floorY: Double { cubby.maxY }
    }

    enum Metrics {
        static let margin = 1.5
        static let panel = 0.6
        static let board = 0.45
        static let clearance = 0.7
        static let gap = 0.02
        static let faceOutGap = 0.25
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
            for (index, item) in items.enumerated() {
                let width = footprint(of: item) * scale
                if x + width > innerWidth, !rows[rows.count - 1].isEmpty {
                    rows.append([])
                    x = 0
                }
                rows[rows.count - 1].append(Slot(index: index, x: x))
                x += width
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
            return Row(
                cubby: CGRect(x: left, y: y, width: innerWidth, height: cubbyHeight),
                board: CGRect(x: left, y: y + cubbyHeight, width: innerWidth, height: Metrics.board),
                slots: slots.map { slot in
                    let item = items[slot.index]
                    let height = item.dimensions.height * scale
                    return Slot(index: slot.index, x: left + slot.x,
                                frame: CGRect(x: left + slot.x, y: y + cubbyHeight - height,
                                              width: footprint(of: item) * scale, height: height))
                }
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
