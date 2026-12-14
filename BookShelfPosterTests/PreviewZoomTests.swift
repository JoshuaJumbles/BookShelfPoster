import CoreGraphics
import Testing
@testable import BookShelfPoster

struct PreviewZoomTests {
    private let poster = CGSize(width: 18, height: 24)

    @Test func rendersFinerAsTheZoomGrows() {
        let fitted = PreviewZoom.renderPointsPerInch(fitted: 40, zoom: 1, posterSize: poster, displayScale: 2)
        let zoomed = PreviewZoom.renderPointsPerInch(fitted: 40, zoom: 2, posterSize: poster, displayScale: 2)
        #expect(fitted == 40)
        #expect(zoomed == 80)
    }

    @Test func staysWithinThePixelBudget() {
        let ppi = PreviewZoom.renderPointsPerInch(fitted: 40, zoom: 6, posterSize: poster, displayScale: 2)
        let pixels = poster.width * ppi * 2 * poster.height * ppi * 2
        #expect(ppi < 240)
        #expect(pixels <= PreviewZoom.maxPixels * 1.001)
    }

    @Test func neverRendersBelowTheFittedSize() {
        let huge = CGSize(width: 240, height: 360)
        let ppi = PreviewZoom.renderPointsPerInch(fitted: 40, zoom: 0.5, posterSize: huge, displayScale: 3)
        #expect(ppi == 40)
    }
}
