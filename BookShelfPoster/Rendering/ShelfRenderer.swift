import UIKit

/// Draws a `ShelfScene` with Core Graphics. The same code path serves the
/// screen and print export: callers choose how many points make an inch.
///
/// Must be called with a current UIKit bitmap context (top-left origin),
/// as provided by `UIGraphicsImageRenderer`. Drawing straight into a PDF
/// context loses the translucent gradients, so PDF export embeds a bitmap.
@MainActor
struct ShelfRenderer {
    let scene: ShelfScene
    let layout: ShelfLayout
    /// Points per inch of the pass in progress.
    private var ppi: CGFloat = 1

    init(scene: ShelfScene) {
        self.scene = scene
        self.layout = scene.layout
    }

    private typealias Metrics = ShelfLayout.Metrics

    /// A bitmap of the poster, `pointsPerInch` points to the inch.
    func image(pointsPerInch ppi: CGFloat, screenScale: CGFloat) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = screenScale
        format.opaque = true
        let size = CGSize(width: scene.posterSize.width * ppi, height: scene.posterSize.height * ppi)
        return UIGraphicsImageRenderer(size: size, format: format).image { rendererContext in
            draw(in: rendererContext.cgContext, pointsPerInch: ppi)
        }
    }

    func draw(in ctx: CGContext, pointsPerInch ppi: CGFloat) {
        var pass = self
        pass.ppi = ppi
        pass.render(in: ctx)
    }

    private func render(in ctx: CGContext) {
        ctx.saveGState()
        ctx.scaleBy(x: ppi, y: ppi)          // from here on, one unit is one inch
        drawWall(ctx)
        guard !layout.rows.isEmpty else {
            ctx.restoreGState()
            return
        }
        drawCase(ctx)
        for row in layout.rows {
            drawCubby(row.cubby, ctx)
            ctx.saveGState()
            ctx.clip(to: row.cubby)
            for slot in row.slots {
                drawBook(scene.books[slot.index], x: slot.x, floorY: row.floorY, ctx)
            }
            // Shadow cast by the shelf above, and contact shadow at the floor.
            fill(row.cubby, vertical: true, ctx,
                 stops: [(0, 0.42), (0.24, 0), (0.93, 0), (1, 0.35)])
            ctx.restoreGState()
            drawWood(row.board, horizontalGrain: true, ctx)
            if scene.showsSectionLabels {
                for span in row.spans where span.startsGroup {
                    drawLabel(for: span, on: row.board, ctx)
                }
            }
        }
        ctx.restoreGState()
    }

    /// A small card on the shelf edge naming the section that starts above it.
    private func drawLabel(for span: ShelfLayout.Span, on board: CGRect, _ ctx: CGContext) {
        guard scene.sectionNames.indices.contains(span.group) else { return }
        let name = scene.sectionNames[span.group].trimmingCharacters(in: .whitespaces)
        let padding = 0.12, inset = 0.06
        let available = span.labelLimit - span.minX - 0.1
        guard !name.isEmpty, available > 0.6 else { return }

        let height = board.height - 2 * inset
        let text = fitted(name.uppercased(), fontName: "AvenirNext-DemiBold", color: UIColor(hex: 0x3a332b),
                          maxSize: height * 0.62, maxWidth: available - 2 * padding)
        let plate = CGRect(x: span.minX, y: board.minY + inset,
                           width: text.size().width + 2 * padding, height: height)
        let path = UIBezierPath(roundedRect: plate, cornerRadius: 0.035).cgPath

        ctx.saveGState()
        ctx.setShadow(offset: scaled(CGSize(width: 0, height: 0.012), ctx), blur: scaledLength(0.03, ctx),
                      color: UIColor.black.withAlphaComponent(0.45).cgColor)
        ctx.addPath(path)
        ctx.setFillColor(UIColor(hex: 0xefe6d2).cgColor)
        ctx.fillPath()
        ctx.restoreGState()

        ctx.addPath(path)
        ctx.setStrokeColor(UIColor(hex: 0x8a7a5c).cgColor)
        ctx.setLineWidth(0.012)
        ctx.strokePath()
        draw(text, centeredAt: CGPoint(x: plate.midX, y: plate.midY))
    }

    // MARK: Furniture

    private func drawWall(_ ctx: CGContext) {
        let bounds = CGRect(origin: .zero, size: scene.posterSize)
        ctx.setFillColor(UIColor(hex: 0xe9e1d2).cgColor)
        ctx.fill(bounds)
        let glow = CGGradient(colorsSpace: nil, colors: [
            UIColor.white.withAlphaComponent(0.4).cgColor, UIColor.white.withAlphaComponent(0).cgColor,
        ] as CFArray, locations: [0, 1])!
        ctx.drawRadialGradient(
            glow, startCenter: CGPoint(x: bounds.width * 0.3, y: bounds.height * 0.15), startRadius: 0,
            endCenter: CGPoint(x: bounds.width * 0.3, y: bounds.height * 0.15),
            endRadius: bounds.height * 0.7, options: []
        )
        fill(bounds, vertical: true, ctx, stops: [(0.6, 0), (1, 0.12)])
    }

    private func drawCase(_ ctx: CGContext) {
        let frame = layout.caseFrame
        // The case's shadow on the wall.
        ctx.saveGState()
        ctx.setShadow(offset: scaled(CGSize(width: 0.25, height: 0.45), ctx),
                      blur: scaledLength(1.1, ctx), color: UIColor.black.withAlphaComponent(0.45).cgColor)
        ctx.setFillColor(scene.finish.woodColor.cgColor)
        ctx.fill(frame)
        ctx.restoreGState()

        let panel = Metrics.panel
        drawWood(CGRect(x: frame.minX, y: frame.minY, width: panel, height: frame.height),
                 horizontalGrain: false, ctx)
        drawWood(CGRect(x: frame.maxX - panel, y: frame.minY, width: panel, height: frame.height),
                 horizontalGrain: false, ctx)
        drawWood(CGRect(x: frame.minX, y: frame.minY, width: frame.width, height: panel),
                 horizontalGrain: true, ctx)
    }

    private func drawCubby(_ rect: CGRect, _ ctx: CGContext) {
        drawWood(rect, horizontalGrain: false, ctx, shaded: false)
        fill(rect, vertical: true, ctx, stops: [(0, 0.66), (0.3, 0.42), (1, 0.3)])
        fill(rect, vertical: false, ctx, stops: [(0, 0.5), (0.06, 0), (0.94, 0), (1, 0.5)])
    }

    /// A wood surface: base colour, procedural grain, and edge shading.
    private func drawWood(_ rect: CGRect, horizontalGrain: Bool, _ ctx: CGContext, shaded: Bool = true) {
        ctx.saveGState()
        ctx.clip(to: rect)
        ctx.setFillColor(scene.finish.woodColor.cgColor)
        ctx.fill(rect)

        var random = SeededGenerator(seed: UInt64(abs(rect.minX * 977 + rect.minY * 131)) &+ 7)
        let across = horizontalGrain ? rect.height : rect.width
        for _ in 0..<Int(across * 45) {
            let position = Double.random(in: 0...1, using: &random)
            let dark = Double.random(in: 0...1, using: &random) < 0.8
            let alpha = Double.random(in: 0.03...0.13, using: &random)
            ctx.setStrokeColor((dark ? UIColor.black : UIColor.white).withAlphaComponent(alpha).cgColor)
            ctx.setLineWidth(Double.random(in: 0.008...0.035, using: &random))
            if horizontalGrain {
                let y = rect.minY + position * rect.height
                ctx.move(to: CGPoint(x: rect.minX, y: y))
                ctx.addLine(to: CGPoint(x: rect.maxX, y: y))
            } else {
                let x = rect.minX + position * rect.width
                ctx.move(to: CGPoint(x: x, y: rect.minY))
                ctx.addLine(to: CGPoint(x: x, y: rect.maxY))
            }
            ctx.strokePath()
        }
        ctx.restoreGState()

        guard shaded else { return }
        fill(rect, vertical: horizontalGrain, ctx, color: .white, stops: [(0, 0.2), (0.14, 0)])
        fill(rect, vertical: horizontalGrain, ctx, stops: [(0.65, 0), (1, 0.33)])
    }

    // MARK: Books

    private func drawBook(_ book: ShelfScene.Book, x: Double, floorY: Double, _ ctx: CGContext) {
        let scale = layout.scale
        let height = book.dimensions.height * scale
        ctx.saveGState()
        switch book.display {
        case .spine:
            ctx.translateBy(x: x, y: floorY)
            drawSpine(book, width: book.dimensions.thickness * scale, height: height, ctx)
        case .leaning:
            // Pivot on the bottom-left corner so the top rests to the left.
            ctx.translateBy(x: x + height * sin(Metrics.leanAngle), y: floorY)
            ctx.rotate(by: -Metrics.leanAngle)
            drawSpine(book, width: book.dimensions.thickness * scale, height: height, ctx)
        case .faceOut:
            ctx.translateBy(x: x + 0.1 * scale, y: floorY)
            drawFront(book, width: book.dimensions.coverWidth * scale, height: height, ctx)
        }
        ctx.restoreGState()
    }

    /// Fills the book's silhouette with a shadow falling on the back panel.
    /// The origin is the book's bottom-left corner.
    private func drawBody(_ rect: CGRect, color: UIColor, _ ctx: CGContext) {
        ctx.saveGState()
        ctx.setShadow(offset: scaled(CGSize(width: 0.12, height: 0.03), ctx),
                      blur: scaledLength(0.16, ctx), color: UIColor.black.withAlphaComponent(0.65).cgColor)
        ctx.setFillColor(color.cgColor)
        ctx.fill(rect)
        ctx.restoreGState()
    }

    private func drawSpine(_ book: ShelfScene.Book, width: Double, height: Double, _ ctx: CGContext) {
        let rect = CGRect(x: 0, y: -height, width: width, height: height)
        drawBody(rect, color: book.palette.background, ctx)

        if let photo = book.spine, photo.size.width > 0, photo.size.height > 0 {
            ctx.saveGState()
            ctx.clip(to: rect)
            let fillScale = max(width / photo.size.width, height / photo.size.height)
            let size = CGSize(width: photo.size.width * fillScale, height: photo.size.height * fillScale)
            photo.draw(in: CGRect(x: rect.midX - size.width / 2, y: rect.midY - size.height / 2,
                                  width: size.width, height: size.height))
            ctx.restoreGState()
            // A photo already carries its own lighting; just seat it on the shelf.
            fill(rect, vertical: false, ctx, stops: [(0, 0.18), (0.1, 0), (0.9, 0), (1, 0.2)])
            return
        }

        if StableRandom.unit(book.key, salt: "band") > 0.4 {
            ctx.setFillColor(book.palette.foreground.withAlphaComponent(0.8).cgColor)
            for fraction in [0.04, 0.95] {
                ctx.fill(CGRect(x: 0, y: -height + height * fraction, width: width, height: height * 0.012))
            }
        }

        // Lettering runs top to bottom: rotate so +x points down the spine.
        ctx.saveGState()
        ctx.translateBy(x: width / 2, y: -height / 2)
        ctx.rotate(by: .pi / 2)
        let fontName = Self.fonts[Int(StableRandom.hash(book.key + "#font") % UInt64(Self.fonts.count))]
        let title = StableRandom.unit(book.key, salt: "upper") > 0.5 ? book.title.uppercased() : book.title
        let titleText = fitted(title, fontName: fontName.bold, color: book.palette.foreground,
                               maxSize: width * 0.5, maxWidth: height * 0.6)
        let authorText = fitted(book.author, fontName: fontName.regular,
                                color: book.palette.foreground.withAlphaComponent(0.85),
                                maxSize: titleText.size().height * 0.55, maxWidth: height * 0.22)
        draw(titleText, centeredAt: CGPoint(x: -height * 0.12, y: 0))
        let authorSize = authorText.size()
        draw(authorText, centeredAt: CGPoint(x: height * 0.44 - authorSize.width / 2, y: 0))
        ctx.restoreGState()

        // Rounded-spine shading.
        fill(rect, vertical: false, ctx, stops: [(0, 0.28), (0.18, 0), (0.8, 0.08), (1, 0.3)])
        fill(rect, vertical: false, ctx, color: .white, stops: [(0.05, 0), (0.18, 0.12), (0.45, 0)])
    }

    private func drawFront(_ book: ShelfScene.Book, width: Double, height: Double, _ ctx: CGContext) {
        let rect = CGRect(x: 0, y: -height, width: width, height: height)
        drawBody(rect, color: book.palette.background, ctx)

        ctx.saveGState()
        ctx.clip(to: rect)
        if let cover = book.cover, cover.size.width > 0, cover.size.height > 0 {
            // Aspect-fill the cover into the book's face.
            let fillScale = max(width / cover.size.width, height / cover.size.height)
            let size = CGSize(width: cover.size.width * fillScale, height: cover.size.height * fillScale)
            cover.draw(in: CGRect(x: rect.midX - size.width / 2, y: rect.midY - size.height / 2,
                                  width: size.width, height: size.height))
        } else {
            let fontName = Self.fonts[Int(StableRandom.hash(book.key + "#font") % UInt64(Self.fonts.count))]
            let inset = rect.insetBy(dx: width * 0.1, dy: height * 0.08)
            let paragraph = NSMutableParagraphStyle()
            paragraph.lineBreakMode = .byWordWrapping
            NSAttributedString(string: book.title, attributes: [
                .font: UIFont(name: fontName.bold, size: width * 0.13) ?? .boldSystemFont(ofSize: width * 0.13),
                .foregroundColor: book.palette.foreground, .paragraphStyle: paragraph,
            ]).draw(with: inset, options: .usesLineFragmentOrigin, context: nil)
            let author = fitted(book.author, fontName: fontName.regular, color: book.palette.foreground,
                                maxSize: width * 0.07, maxWidth: inset.width)
            author.draw(at: CGPoint(x: inset.minX, y: inset.maxY - author.size().height))
        }
        ctx.restoreGState()
        fill(rect, vertical: false, ctx, stops: [(0, 0.25), (0.04, 0), (0.96, 0), (1, 0.15)])
    }

    // MARK: Helpers

    private static let fonts: [(regular: String, bold: String)] = [
        ("Georgia", "Georgia-Bold"),
        ("HelveticaNeue", "HelveticaNeue-Bold"),
        ("Futura-Medium", "Futura-Bold"),
        ("Baskerville", "Baskerville-SemiBold"),
        ("GillSans", "GillSans-SemiBold"),
        ("Didot", "Didot-Bold"),
    ]

    /// The largest text no bigger than `maxSize` that fits in `maxWidth`.
    private func fitted(_ string: String, fontName: String, color: UIColor,
                        maxSize: Double, maxWidth: Double) -> NSAttributedString {
        func make(_ size: Double) -> NSAttributedString {
            NSAttributedString(string: string, attributes: [
                .font: UIFont(name: fontName, size: size) ?? .systemFont(ofSize: size),
                .foregroundColor: color,
                .kern: size * 0.02,
            ])
        }
        let text = make(maxSize)
        let width = text.size().width
        return width > maxWidth ? make(maxSize * maxWidth / width) : text
    }

    private func draw(_ text: NSAttributedString, centeredAt point: CGPoint) {
        let size = text.size()
        text.draw(at: CGPoint(x: point.x - size.width / 2, y: point.y - size.height / 2))
    }

    /// Shades `rect` with a black (or `color`) gradient; stops are
    /// `(location, alpha)` along the vertical or horizontal axis.
    private func fill(_ rect: CGRect, vertical: Bool, _ ctx: CGContext, color: UIColor = .black,
                      stops: [(Double, Double)]) {
        guard let gradient = CGGradient(
            colorsSpace: nil,
            colors: stops.map { color.withAlphaComponent($0.1).cgColor } as CFArray,
            locations: stops.map { CGFloat($0.0) }
        ) else { return }
        ctx.saveGState()
        ctx.clip(to: rect)
        ctx.drawLinearGradient(
            gradient, start: CGPoint(x: rect.minX, y: rect.minY),
            end: vertical ? CGPoint(x: rect.minX, y: rect.maxY) : CGPoint(x: rect.maxX, y: rect.minY),
            options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
        )
        ctx.restoreGState()
    }

    /// Shadow parameters ignore the current transform, so inches have to be
    /// converted to points by hand.
    private func scaledLength(_ inches: Double, _ ctx: CGContext) -> CGFloat {
        inches * ppi
    }

    private func scaled(_ size: CGSize, _ ctx: CGContext) -> CGSize {
        CGSize(width: size.width * ppi, height: size.height * ppi)
    }
}
