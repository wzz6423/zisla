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
                    x: origin.x + 100 * scale, y: origin.y + height * scale, width: 16 * scale, height: 1
                ), format: .RGBA8, colorSpace: nil)
                return pixels
            }
            func contrast(_ pixels: [UInt8]) -> Double {
                let intensities = stride(from: 0, to: pixels.count, by: 4).map { Double(pixels[$0]) / 255 }
                return intensities.max()! - intensities.min()!
            }
            let center = row(at: 128)
            let transition = row(at: 128 + height / 2 - min(24, height / 2) * 0.75)
            let edge = row(at: 128 + height / 2 - 2)
            #expect(contrast(center) > 0.9, "The center must retain its original detail")
            #expect(contrast(transition) < contrast(center) - 0.1)
            #expect(contrast(edge) < contrast(transition) - 0.02,
                    "The edge must become more blurred, not merely change opacity")
            #expect(contrast(row(at: 32)) > 0.9, "Pixels outside the content viewport must not blur")
            for pixels in [center, transition, edge] {
                #expect(stride(from: 3, to: pixels.count, by: 4).allSatisfy { pixels[$0] >= 250 },
                        "The detail loss must come from blur rather than a transparency mask")
            }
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
        #expect(panel.resultView.scrollView.contentFilters.contains { $0 is ScrollEdgeBlurFilter })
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
        for scroll in scrolls {
            #expect(scroll.contentFilters.contains { $0 is ScrollEdgeBlurFilter },
                    "Both settings content and its independently scrolling sidebar must opt in")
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
