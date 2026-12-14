import SwiftUI
import UIKit

/// Rules for the shelf preview's zoom.
enum PreviewZoom {
    static let maximumScale: CGFloat = 6
    static let doubleTapScale: CGFloat = 2.5
    /// Upper bound on the preview bitmap, so a deep zoom into a large
    /// poster can't ask for hundreds of megabytes.
    static let maxPixels: Double = 16_000_000

    /// Points per inch to render at so the poster looks sharp at `zoom`,
    /// kept within the pixel budget. Never drops below the fitted size.
    static func renderPointsPerInch(fitted: CGFloat, zoom: CGFloat, posterSize: CGSize,
                                    displayScale: CGFloat) -> CGFloat {
        let wanted = fitted * max(1, zoom)
        let area = max(posterSize.width * posterSize.height, 1)
        let budget = (maxPixels / area).squareRoot() / max(displayScale, 1)
        return max(fitted, min(wanted, budget))
    }
}

/// Hosts SwiftUI content in a scroll view for native pinch, pan and
/// double-tap zoom. `zoom` reports the scale once a gesture settles.
struct ZoomableView<Content: View>: UIViewRepresentable {
    /// Size of the content at a zoom of 1.
    var contentSize: CGSize
    @Binding var zoom: CGFloat
    @ViewBuilder var content: Content

    func makeCoordinator() -> Coordinator {
        Coordinator(content: content, zoom: $zoom)
    }

    func makeUIView(context: Context) -> UIScrollView {
        let scrollView = CenteringScrollView()
        scrollView.delegate = context.coordinator
        scrollView.minimumZoomScale = 1
        scrollView.maximumZoomScale = PreviewZoom.maximumScale
        scrollView.bouncesZoom = true
        scrollView.showsVerticalScrollIndicator = false
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.contentInsetAdjustmentBehavior = .never
        scrollView.backgroundColor = .clear

        let hosted = context.coordinator.hosting.view!
        hosted.backgroundColor = .clear
        scrollView.addSubview(hosted)
        scrollView.contentView = hosted

        let doubleTap = UITapGestureRecognizer(target: context.coordinator,
                                               action: #selector(Coordinator.doubleTapped(_:)))
        doubleTap.numberOfTapsRequired = 2
        scrollView.addGestureRecognizer(doubleTap)
        return scrollView
    }

    func updateUIView(_ scrollView: UIScrollView, context: Context) {
        let coordinator = context.coordinator
        coordinator.zoom = $zoom
        coordinator.hosting.rootView = content
        guard coordinator.contentSize != contentSize else { return }

        // The fitted size changed (rotation, the selection bar appearing, a
        // new poster size). Keep the zoom and the spot being looked at.
        let scale = scrollView.zoomScale
        let old = scrollView.contentSize
        let centre = old.width > 0 && old.height > 0
            ? CGPoint(x: (scrollView.contentOffset.x + scrollView.bounds.width / 2) / old.width,
                      y: (scrollView.contentOffset.y + scrollView.bounds.height / 2) / old.height)
            : CGPoint(x: 0.5, y: 0.5)

        coordinator.contentSize = contentSize
        scrollView.zoomScale = 1
        coordinator.hosting.view.frame = CGRect(origin: .zero, size: contentSize)
        scrollView.contentSize = contentSize
        scrollView.zoomScale = scale
        scrollView.layoutIfNeeded()

        let zoomed = scrollView.contentSize
        let visible = scrollView.bounds.size
        scrollView.contentOffset = CGPoint(
            x: min(max(centre.x * zoomed.width - visible.width / 2, 0), max(zoomed.width - visible.width, 0)),
            y: min(max(centre.y * zoomed.height - visible.height / 2, 0), max(zoomed.height - visible.height, 0)))
        scrollView.setNeedsLayout()
    }

    @MainActor
    final class Coordinator: NSObject, UIScrollViewDelegate {
        let hosting: UIHostingController<Content>
        var zoom: Binding<CGFloat>
        var contentSize: CGSize = .zero

        init(content: Content, zoom: Binding<CGFloat>) {
            hosting = UIHostingController(rootView: content)
            hosting.safeAreaRegions = []
            self.zoom = zoom
        }

        func viewForZooming(in scrollView: UIScrollView) -> UIView? {
            hosting.view
        }

        func scrollViewDidZoom(_ scrollView: UIScrollView) {
            scrollView.setNeedsLayout()
        }

        func scrollViewDidEndZooming(_ scrollView: UIScrollView, with view: UIView?, atScale scale: CGFloat) {
            zoom.wrappedValue = scale
        }

        @objc func doubleTapped(_ recognizer: UITapGestureRecognizer) {
            guard let scrollView = recognizer.view as? UIScrollView else { return }
            if scrollView.zoomScale > 1.01 {
                scrollView.setZoomScale(1, animated: true)
            } else {
                let point = recognizer.location(in: hosting.view)
                let size = CGSize(width: scrollView.bounds.width / PreviewZoom.doubleTapScale,
                                  height: scrollView.bounds.height / PreviewZoom.doubleTapScale)
                let target = CGRect(x: point.x - size.width / 2, y: point.y - size.height / 2,
                                    width: size.width, height: size.height)
                scrollView.zoom(to: target, animated: true)
            }
        }
    }
}

/// Keeps content centred while it is smaller than the visible area.
private final class CenteringScrollView: UIScrollView {
    weak var contentView: UIView?

    override func layoutSubviews() {
        super.layoutSubviews()
        guard let contentView else { return }
        var frame = contentView.frame
        frame.origin.x = frame.width < bounds.width ? (bounds.width - frame.width) / 2 : 0
        frame.origin.y = frame.height < bounds.height ? (bounds.height - frame.height) / 2 : 0
        contentView.frame = frame
    }
}
