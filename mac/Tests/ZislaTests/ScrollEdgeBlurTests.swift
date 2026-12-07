import AppKit
import CoreImage.CIFilterBuiltins
import SwiftUI
import Testing
import ZislaCore

@testable import Zisla
@testable import ZislaKit

@MainActor
@Suite(.serialized)
struct ScrollEdgeBlurTests {
    @Test(arguments: [CGFloat(0), 40, 100])
    func blurIsOptInAndFittingContentKeepsItsOriginalRendering(height: CGFloat) {
        let scroll = makeScroll(height: height)
        let document = scroll.documentView
        let clip = scroll.contentView
        let width = scroll.contentSize.width
        ThinScrollChrome.apply(to: scroll, scrollerStyle: .overlay)
        #expect(scroll.subviews.allSatisfy { !($0 is ScrollEdgeBlur) })
        ThinScrollChrome.apply(to: scroll, scrollerStyle: .overlay, softensEdges: true)
        #expect(scroll.contentFilters.isEmpty, "Content that fits must not be rasterized through an unnecessary blur")
        #expect(scroll.documentView === document && scroll.contentView === clip)
        #expect(scroll.contentSize.width == width)
        #expect(scroll.contentView.bounds.origin == .zero)
    }

    @Test(arguments: [false, true], [false, true])
    func scrollBoundariesTrackThePhysicalTopAndBottomWithoutMovingContent(documentFlipped: Bool, scrollFlipped: Bool) throws {
        let scroll = makeScroll(height: 500, documentFlipped: documentFlipped, scrollFlipped: scrollFlipped)
        ThinScrollChrome.apply(to: scroll, scrollerStyle: .overlay, softensEdges: true)
        let effect = try #require(scroll.subviews.compactMap { $0 as? ScrollEdgeBlur }.first)
        let document = try #require(scroll.documentView)
        let height = scroll.contentSize.height
        let topOffset = documentFlipped ? CGFloat(0) : document.bounds.height - height
        let bottomOffset = documentFlipped ? document.bounds.height - height : 0
        for (offset, top, bottom) in [(topOffset, false, true), (CGFloat(200), true, true), (bottomOffset, true, false)] {
            scroll.contentView.scroll(to: CGPoint(x: 0, y: offset))
            scroll.reflectScrolledClipView(scroll.contentView)
            let filter = try #require(effect.filter)
            #expect(filter.geometry.top == top && filter.geometry.bottom == bottom,
                    "Only an edge with additional content beyond it must blur")
            #expect(abs(scroll.contentView.bounds.minY - offset) < 0.5)
            #expect(filter.geometry.contentRect.width == scroll.contentSize.width)
            #expect(scroll.contentFilters.count == 1)
            #expect(scroll.layer?.filters?.contains(where: { $0 as AnyObject === filter }) == true,
                    "The effect must reach the actual rendered layer, not just NSView's stored filter array")
        }
        #expect(scroll.documentView === document)
        #expect(scroll.contentSize.width == 128)
        #expect(effect.isHidden, "The rendering observer must not intercept text or scrollbar input")
    }

    @Test
    func resizingReplacingAndDetachingReleasesOnlyTheOwnedFilter() throws {
        let scroll = makeScroll(height: 500)
        let original = CIFilter.colorControls()
        scroll.contentFilters = [original]
        ThinScrollChrome.apply(to: scroll, scrollerStyle: .overlay, softensEdges: true)
        let effect = try #require(scroll.subviews.compactMap { $0 as? ScrollEdgeBlur }.first)
        let first = try #require(effect.filter)
        ThinScrollChrome.apply(to: scroll, scrollerStyle: .overlay, softensEdges: true)
        #expect(effect.filter === first, "Unchanged geometry must reuse the same immutable filter")
        #expect(scroll.contentFilters.count == 2)
        scroll.contentView.setFrameOrigin(CGPoint(x: 4, y: 6))
        #expect(effect.filter?.geometry.contentRect.origin == CGPoint(x: 4, y: 6),
                "Moving the viewport without resizing must move the blur mask with it")
        scroll.setFrameSize(CGSize(width: 180, height: 140))
        scroll.tile()
        #expect(effect.filter?.geometry.viewSize == scroll.bounds.size)
        #expect(effect.filter?.geometry.contentRect.size == scroll.contentSize)
        scroll.documentView?.setFrameSize(CGSize(width: 180, height: 40))
        scroll.tile()
        #expect(effect.filter == nil)
        #expect(scroll.contentFilters.count == 1 && scroll.contentFilters.first === original)
        scroll.documentView = Document(frame: CGRect(x: 0, y: 0, width: 180, height: 700), flipped: true)
        scroll.tile()
        #expect(effect.filter != nil, "A replacement document must re-enable and own its edge effect")
        scroll.documentView = nil
        #expect(effect.filter == nil, "Removing a document must also remove its stale blur")
        scroll.documentView = Document(frame: CGRect(x: 0, y: 0, width: 180, height: 700), flipped: true)
        effect.removeFromSuperview()
        #expect(scroll.contentFilters.count == 1 && scroll.contentFilters.first === original)
        scroll.documentView?.setFrameSize(CGSize(width: 180, height: 900))
        #expect(scroll.contentFilters.count == 1, "Detached observation must not restore the removed filter")
    }

    @Test(arguments: [CGFloat(1), 2], [CGPoint.zero, CGPoint(x: 37, y: 53)])
    func theFilterProgressivelyBlursPixelsAtEitherScaleAndImageOrigin(scale: CGFloat, origin: CGPoint) throws {
        for height: CGFloat in [32, 128] {
            let geometry = ScrollEdgeBlurFilter.Geometry(
                viewSize: CGSize(width: 256, height: 256), contentRect: CGRect(x: 64, y: 128 - height / 2, width: 128, height: height),
                top: true, bottom: true
            )
            let filter = ScrollEdgeBlurFilter(geometry: geometry)
            #expect(filter.outputImage == nil)
            let checker = CIFilter.checkerboardGenerator()
            checker.center = origin
            checker.color0 = .black
            checker.color1 = .white
            checker.width = Float(4 * scale)
            checker.sharpness = 1
            filter.inputImage = try #require(checker.outputImage).cropped(to: CGRect(
                origin: origin, size: CGSize(width: 256 * scale, height: 256 * scale)
            ))
            let output = try #require(filter.outputImage)
            let context = CIContext(options: [.workingColorSpace: NSNull(), .outputColorSpace: NSNull()])
            func row(at height: CGFloat) -> [UInt8] {
                var pixels = [UInt8](repeating: 0, count: Int(16 * scale) * 4)
                let rowBytes = pixels.count
                context.render(output, toBitmap: &pixels, rowBytes: rowBytes, bounds: CGRect(
                    x: origin.x + 100 * scale, y: origin.y + height * scale - 0.5, width: 16 * scale, height: 1
                ), format: .RGBA8, colorSpace: nil)
                return pixels
            }
            func contrast(_ pixels: [UInt8]) -> Double {
                let intensities = stride(from: 0, to: pixels.count, by: 4).map {
                    Double(pixels[$0]) / max(1, Double(pixels[$0 + 3]))
                }
                return intensities.max()! - intensities.min()!
            }
            let center = row(at: 128)
            let transition = row(at: 128 + height / 2 - min(48, height / 2) * 0.75)
            let edge = row(at: 128 + height / 2 - 2)
            #expect(contrast(center) > 0.9, "The center must retain its original detail")
            #expect(contrast(transition) < contrast(center) - 0.1)
            #expect(contrast(edge) < contrast(transition) - 0.02,
                    "Detail must blur progressively even after accounting for the edge fade")
            #expect(contrast(row(at: 32)) > 0.9, "Pixels outside the content viewport must not blur")
            if height >= 96 {
                #expect(row(at: 128 + height / 2 - 32)[3] < 210,
                        "The transition must extend beyond the former 24-point strip")
            }
            #expect(center[3] >= 240, "The center must remain fully visible")
            #expect(transition[3] < center[3] && transition[3] > edge[3])
            #expect(edge[3] < 50, "Clipped text and row backgrounds must disappear before the viewport boundary")
            #expect(row(at: 32)[3] >= 250, "The fade must not affect pixels outside the viewport")
            let oppositeEdge = row(at: 128 - height / 2 + 2)
            #expect(oppositeEdge[3] < 50, "The bottom edge must blend out as smoothly as the top edge")
            let topOnly = ScrollEdgeBlurFilter(geometry: .init(
                viewSize: geometry.viewSize, contentRect: geometry.contentRect, top: false, bottom: true
            ))
            topOnly.inputImage = filter.inputImage
            let clearTop = try #require(topOnly.outputImage)
            func alpha(_ image: CIImage, at y: CGFloat) -> UInt8 {
                var pixel = [UInt8](repeating: 0, count: 4)
                context.render(image, toBitmap: &pixel, rowBytes: 4, bounds: CGRect(
                    x: origin.x + 100 * scale, y: origin.y + y * scale - 0.5, width: 1, height: 1
                ), format: .RGBA8, colorSpace: nil)
                return pixel[3]
            }
            #expect(alpha(clearTop, at: 128 + height / 2 - 2) >= 240,
                    "The top must become fully clear when scrolling reaches it")
            #expect(alpha(clearTop, at: 128 + height / 2 - min(24, height / 2) / 2) >= 240,
                    "Reaching the top must remove its fade band without changing center opacity")
            let bottomOnly = ScrollEdgeBlurFilter(geometry: .init(
                viewSize: geometry.viewSize, contentRect: geometry.contentRect, top: true, bottom: false
            ))
            bottomOnly.inputImage = filter.inputImage
            let clearBottom = try #require(bottomOnly.outputImage)
            #expect(alpha(clearBottom, at: 128 - height / 2 + 2) >= 240,
                    "The bottom must become fully clear when scrolling reaches it")
            let copy = try #require(filter.copy() as? ScrollEdgeBlurFilter)
            #expect(copy.geometry == geometry && copy.inputImage?.extent == filter.inputImage?.extent)
        }
    }

    @Test
    func theSettingsContentAndOCRResultActuallyOptIntoSoftEdges() async throws {
        _ = NSApplication.shared
        let panel = ScreenshotRecognitionResultPanel(
            text: String(repeating: "A complete selectable result\n", count: 120), title: "OCR", viewport: CGSize(width: 900, height: 900)
        )
        defer { panel.close() }
        panel.resultView.layoutSubtreeIfNeeded()
        let resultScroll = panel.resultView.scrollView
        let resultText = try #require(resultScroll.documentView as? NSTextView)
        let selection = NSRange(location: 2, length: 8)
        resultText.setSelectedRange(selection)
        let lastOffset = resultText.bounds.height - resultScroll.contentView.bounds.height
        #expect(lastOffset > 0)
        for (offset, top, bottom) in [(CGFloat.zero, false, true), (lastOffset / 2, true, true), (lastOffset, true, false)] {
            resultScroll.contentView.scroll(to: CGPoint(x: 0, y: offset))
            resultScroll.reflectScrolledClipView(resultScroll.contentView)
            let filter = try #require(resultScroll.contentFilters.compactMap { $0 as? ScrollEdgeBlurFilter }.first)
            #expect(resultScroll.layer?.filters?.contains(where: { $0 as AnyObject === filter }) == true,
                    "The OCR text must reach the native layer's Core Image rendering path")
            #expect(filter.geometry.top == top && filter.geometry.bottom == bottom,
                    "The actual OCR result must soften only the clipped edge and clear its reached endpoint")
            #expect(resultText.selectedRange() == selection)
            #expect(resultText.string == String(repeating: "A complete selectable result\n", count: 120))
        }
        let host = NSHostingView(rootView: HStack {
            Sidebar().frame(width: 250)
            SettingsSearchScrollView(target: nil, resetID: "fixture") {
                Text(String(repeating: "A complete settings row\n", count: 120))
            }
        })
        host.sizingOptions = []
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 600, height: 240),
                              styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        defer { window.contentView = nil; window.close() }
        for _ in 0..<20 {
            host.layoutSubtreeIfNeeded()
            await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
        }
        var pending = [host as NSView]
        var scrolls: [NSScrollView] = []
        while let view = pending.popLast() {
            if let candidate = view as? NSScrollView { scrolls.append(candidate) }
            pending.append(contentsOf: view.subviews)
        }
        #expect(scrolls.count == 2)
        let context = CIContext(options: [.workingColorSpace: NSNull(), .outputColorSpace: NSNull()])
        for scroll in scrolls {
            let document = try #require(scroll.documentView)
            let middle = max(0, document.bounds.midY - scroll.contentView.bounds.height / 2)
            scroll.contentView.scroll(to: CGPoint(x: 0, y: middle))
            scroll.reflectScrolledClipView(scroll.contentView)
            let installed = try #require(scroll.contentFilters.compactMap { $0 as? ScrollEdgeBlurFilter }.first)
            let geometry = installed.geometry
            #expect(scroll.layer?.filters?.contains(where: { $0 as AnyObject === installed }) == true,
                    "Both settings columns must install the effect in their native rendering layer")
            #expect(geometry.top && geometry.bottom,
                    "Both settings content and its independently scrolling sidebar must track both clipped edges")
            let checker = CIFilter.checkerboardGenerator()
            checker.center = .zero
            checker.color0 = .black
            checker.color1 = .white
            checker.width = 4
            checker.sharpness = 1
            let filter = ScrollEdgeBlurFilter(geometry: geometry)
            filter.inputImage = try #require(checker.outputImage).cropped(to: CGRect(origin: .zero, size: geometry.viewSize))
            let output = try #require(filter.outputImage)
            let sourceExtent = try #require(filter.inputImage).extent
            #expect(output.extent == sourceExtent, "The softened content must keep its original viewport bounds")
            let scale = sourceExtent.width / geometry.viewSize.width
            func alpha(at y: CGFloat) -> Double {
                let pixelWidth = Int(16 * scale)
                var pixels = [UInt8](repeating: 0, count: pixelWidth * 4)
                context.render(output, toBitmap: &pixels, rowBytes: pixelWidth * 4, bounds: CGRect(
                    x: sourceExtent.minX + (geometry.contentRect.midX - 8) * scale,
                    y: sourceExtent.minY + y * scale - 0.5,
                    width: CGFloat(pixelWidth),
                    height: 1
                ), format: .RGBA8, colorSpace: nil)
                return stride(from: 3, to: pixels.count, by: 4).map { Double(pixels[$0]) }.reduce(0, +)
                    / Double(pixelWidth * 255)
            }
            let fadeDepth = min(48, geometry.contentRect.height / 2)
            let topEdge = alpha(at: geometry.contentRect.maxY - 2)
            let topMiddle = alpha(at: geometry.contentRect.maxY - fadeDepth / 2)
            let center = alpha(at: geometry.contentRect.midY)
            let bottomMiddle = alpha(at: geometry.contentRect.minY + fadeDepth / 2)
            let bottomEdge = alpha(at: geometry.contentRect.minY + 2)
            #expect(topEdge + 0.05 < topMiddle && topMiddle + 0.05 < center,
                    "Settings top fade must increase progressively: \(topEdge), \(topMiddle), \(center), \(output.extent), \(geometry)")
            #expect(bottomEdge + 0.05 < bottomMiddle && bottomMiddle + 0.05 < center,
                    "Settings bottom fade must increase progressively: \(bottomEdge), \(bottomMiddle), \(center), \(output.extent), \(geometry)")
        }
        #expect(!window.isVisible && !panel.isVisible)
    }

    @Test
    func detachingDoesNotRetainTheObserverOrNativeScrollView() {
        weak var releasedScroll: NSScrollView?
        weak var releasedEffect: ScrollEdgeBlur?
        autoreleasepool {
            let scroll = makeScroll(height: 500)
            ThinScrollChrome.apply(to: scroll, scrollerStyle: .overlay, softensEdges: true)
            let effect = scroll.subviews.compactMap { $0 as? ScrollEdgeBlur }.first
            releasedScroll = scroll
            releasedEffect = effect
            effect?.removeFromSuperview()
        }
        #expect(releasedEffect == nil && releasedScroll == nil)
    }

    private struct Sidebar: View {
        @StateObject private var input = SettingsInput()
        @FocusState private var searchFocused: Bool

        var body: some View {
            SettingsSidebar(input: input, settings: FeatureSettings(), appVersion: "fixture",
                            settingsSearchFieldFocused: $searchFocused, onSelect: { _ in }, onSubmitSearch: {})
        }
    }

    private func makeScroll(height: CGFloat, documentFlipped: Bool = true, scrollFlipped: Bool = false) -> NSScrollView {
        let scroll = Scroll(frame: CGRect(x: 0, y: 0, width: 128, height: 100), flipped: scrollFlipped)
        scroll.scrollerStyle = .overlay
        scroll.hasVerticalScroller = true
        scroll.documentView = Document(frame: CGRect(x: 0, y: 0, width: 128, height: height), flipped: documentFlipped)
        scroll.tile()
        scroll.contentView.postsBoundsChangedNotifications = false
        scroll.contentView.postsFrameChangedNotifications = false
        scroll.documentView?.postsFrameChangedNotifications = false
        return scroll
    }

    private final class Document: NSView {
        let flipsCoordinates: Bool
        override var isFlipped: Bool { flipsCoordinates }

        init(frame: CGRect, flipped: Bool) {
            flipsCoordinates = flipped
            super.init(frame: frame)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    }

    private final class Scroll: NSScrollView {
        let flipsCoordinates: Bool
        override var isFlipped: Bool { flipsCoordinates }

        init(frame: CGRect, flipped: Bool) {
            flipsCoordinates = flipped
            super.init(frame: frame)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    }
}
