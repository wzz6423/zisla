import CoreGraphics
import Testing

@testable import Zisla

@MainActor
struct ImageComparisonZoomTests {
    @Test
    func zoomButtonsChangeScaleInVisibleSteps() {
        var zoom = ImageComparisonZoom()
        zoom.zoomIn()
        #expect(zoom.scale == 1.25)
        zoom.zoomOut()
        #expect(zoom.scale == 1)
        zoom.zoomOut()
        #expect(zoom.scale == 0.75)
    }

    @Test
    func sliderAndMagnificationValuesStayWithinTheSupportedRange() {
        var zoom = ImageComparisonZoom()
        zoom.setScale(-1)
        #expect(zoom.scale == ImageComparisonZoom.range.lowerBound)
        zoom.setScale(8)
        #expect(zoom.scale == ImageComparisonZoom.range.upperBound)
    }

    @Test
    func resetRestoresTheFitScaleAndCanvasSize() {
        var zoom = ImageComparisonZoom()
        zoom.setScale(2.5)
        zoom.reset()
        #expect(zoom.scale == 1)
        #expect(zoom.imageSize(in: CGSize(width: 600, height: 320)) == CGSize(width: 600, height: 320))
    }

    @Test
    func zoomScalesScrollableCanvasInBothDimensions() {
        var zoom = ImageComparisonZoom()
        zoom.setScale(2)
        #expect(zoom.imageSize(in: CGSize(width: 600, height: 320)) == CGSize(width: 1200, height: 640))
    }
}
