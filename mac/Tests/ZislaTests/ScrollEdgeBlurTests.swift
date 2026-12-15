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
        #expect(scroll.layer?.mask == nil)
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
        scroll.tile()
        effect.update()
        var previousMask: CALayer?
        for (offset, top, bottom) in [(topOffset, false, true), (CGFloat(200), true, true), (bottomOffset, true, false)] {
            scroll.contentView.scroll(to: CGPoint(x: 0, y: offset))
            scroll.reflectScrolledClipView(scroll.contentView)
            let geometry = try #require(effect.geometry)
            #expect(geometry.top == top && geometry.bottom == bottom,
                    "Only an edge with additional content beyond it must blur")
            #expect(abs(scroll.contentView.bounds.minY - offset) < 0.5)
            #expect(scroll.contentSize.width == 128)
            #expect(scroll.contentFilters.isEmpty, "Scrolling must not filter the whole viewport")
            #expect(scroll.layer?.mask != nil)
            if let previousMask {
                #expect(scroll.layer?.mask === previousMask,
                        "Crossing top/bottom scroll boundaries must update edge layers in place without reallocating masks")
            }
            previousMask = scroll.layer?.mask
        }
        #expect(scroll.documentView === document)
        #expect(effect.isHidden, "The rendering observer must not intercept text or scrollbar input")
    }

    @Test(arguments: [CGFloat(0), 112], [false, true])
    func overlappingScrollersProtectOnlyTheirPaintedColumnWithoutResizingTheViewport(x: CGFloat, flipped: Bool) throws {
        let scroll = makeScroll(height: 500, scrollFlipped: flipped)
        ThinScrollChrome.apply(to: scroll, scrollerStyle: .overlay, autohidesScrollers: false, softensEdges: true)
        let effect = try #require(scroll.subviews.compactMap { $0 as? ScrollEdgeBlur }.first)
        let scroller = try #require(scroll.verticalScroller as? ThinScroller)
        scroller.frame = CGRect(x: x, y: 0, width: 16, height: 100)
        effect.update()
        let geometry = try #require(effect.geometry)
        let column = try #require(geometry.scrollerColumn)
        let knob = scroll.convert(scroller.thinKnobRect, from: scroller)
        #expect(geometry.contentRect == CGRect(x: 0, y: 0, width: 128, height: 100))
        #expect(column == CGRect(x: knob.minX, y: 0, width: 3, height: 100))
        #expect(scroll.contentSize == CGSize(width: 128, height: 100))
        #expect(scroll.contentView.bounds.origin == .zero)
        #expect(scroll.documentView?.frame.size == CGSize(width: 128, height: 500))

        let extent = CGRect(origin: .zero, size: geometry.viewSize)
        let rendered = try geometry.makeFilters().reduce(CIImage(color: .white).cropped(to: extent)) { image, filter in
            filter.setValue(image, forKey: kCIInputImageKey)
            return try #require(filter.outputImage)
        }
        let context = CIContext(options: [.workingColorSpace: NSNull(), .outputColorSpace: NSNull()])
        func alpha(at x: CGFloat) -> UInt8 {
            var pixel = [UInt8](repeating: 0, count: 4)
            context.render(rendered, toBitmap: &pixel, rowBytes: 4,
                           bounds: CGRect(x: x, y: 98, width: 1, height: 1), format: .RGBA8, colorSpace: nil)
            return pixel[3]
        }
        #expect(alpha(at: column.midX) == 255, "The painted knob column must retain its opacity")
        for x in [CGFloat(0), column.minX - 1, column.maxX, 127] {
            #expect(alpha(at: x) < 50, "Card backgrounds must fade on both sides of the 3pt knob through the viewport edge")
        }
        for layer in geometry.makeBlurLayers(isFlipped: flipped) {
            let gradient = try #require(layer.mask as? CAGradientLayer)
            let cutout = try #require(gradient.mask as? CAShapeLayer)
            let path = try #require(cutout.path)
            #expect(cutout.fillRule == .evenOdd)
            #expect(!path.contains(CGPoint(x: column.midX - layer.frame.minX, y: layer.bounds.midY), using: .evenOdd))
            for x in [column.minX - 1, column.maxX + 1] {
                #expect(path.contains(CGPoint(x: x - layer.frame.minX, y: layer.bounds.midY), using: .evenOdd),
                        "Backdrop blur must cover the content immediately beside the knob")
            }
        }
        scroll.tile()
        scroll.contentView.scroll(to: CGPoint(x: 0, y: 100))
        scroll.reflectScrolledClipView(scroll.contentView)
        let middleGeometry = effect.geometry
        let mask = scroll.layer?.mask
        let layers = scroll.layer?.sublayers?.filter { $0.backgroundFilters != nil } ?? []
        scroll.contentView.scroll(to: CGPoint(x: 0, y: 200))
        scroll.reflectScrolledClipView(scroll.contentView)
        #expect(effect.geometry == middleGeometry, "Moving the knob must not rebuild the stationary edge masks")
        #expect(scroll.contentFilters.isEmpty)
        #expect(scroll.layer?.mask === mask)
        #expect(layers.allSatisfy { $0.superlayer === scroll.layer })
    }

    @Test(arguments: [false, true])
    func resizingReplacingAndDetachingReleasesOnlyTheOwnedEffect(hasForeignMask: Bool) throws {
        let scroll = makeScroll(height: 500)
        let original = CIFilter.colorControls()
        scroll.contentFilters = [original]
        scroll.wantsLayer = true
        let originalMask = hasForeignMask ? CALayer() : nil
        scroll.layer?.mask = originalMask
        ThinScrollChrome.apply(to: scroll, scrollerStyle: .overlay, softensEdges: true)
        let effect = try #require(scroll.subviews.compactMap { $0 as? ScrollEdgeBlur }.first)
        let originalLayer = CALayer()
        scroll.layer?.addSublayer(originalLayer)
        let edgeLayers = scroll.layer?.sublayers?.filter { $0.backgroundFilters != nil } ?? []
        let first = Array(scroll.contentFilters.dropFirst())
        let firstMask = scroll.layer?.mask
        ThinScrollChrome.apply(to: scroll, scrollerStyle: .overlay, softensEdges: true)
        #expect(zip(scroll.contentFilters.dropFirst(), first).allSatisfy { $0 === $1 },
                "Scrolling within the same edge state must reuse the installed filters")
        #expect(scroll.contentFilters.count == (hasForeignMask ? 2 : 1))
        #expect(scroll.layer?.mask === firstMask)
        #expect(edgeLayers.allSatisfy { $0.superlayer === scroll.layer },
                "Unchanged geometry must reuse its edge layers")
        scroll.contentView.setFrameOrigin(CGPoint(x: 4, y: 6))
        #expect(effect.geometry?.contentRect.origin == CGPoint(x: 4, y: -6),
                "Moving the viewport without resizing must move the blur mask with it")
        scroll.setFrameSize(CGSize(width: 180, height: 140))
        scroll.tile()
        #expect(effect.geometry?.viewSize == scroll.bounds.size)
        #expect(scroll.contentSize == CGSize(width: 180, height: 140))
        scroll.documentView?.setFrameSize(CGSize(width: 180, height: 40))
        scroll.tile()
        #expect(effect.geometry == nil)
        #expect(scroll.contentFilters.count == 1 && scroll.contentFilters.first === original)
        #expect(scroll.layer?.mask === originalMask)
        #expect(edgeLayers.allSatisfy { $0.superlayer == nil })
        #expect(originalLayer.superlayer === scroll.layer)
        scroll.documentView = Document(frame: CGRect(x: 0, y: 0, width: 180, height: 700), flipped: true)
        scroll.tile()
        #expect(effect.geometry != nil, "A replacement document must re-enable and own its edge effect")
        scroll.documentView = nil
        #expect(effect.geometry == nil, "Removing a document must also remove its stale blur")
        scroll.documentView = Document(frame: CGRect(x: 0, y: 0, width: 180, height: 700), flipped: true)
        effect.removeFromSuperview()
        #expect(scroll.contentFilters.count == 1 && scroll.contentFilters.first === original)
        #expect(scroll.layer?.mask === originalMask)
        #expect(scroll.layer?.sublayers?.contains(where: { $0.backgroundFilters != nil }) == false)
        #expect(originalLayer.superlayer === scroll.layer)
        scroll.documentView?.setFrameSize(CGSize(width: 180, height: 900))
        #expect(scroll.contentFilters.count == 1, "Detached observation must not restore the removed filter")
    }

    @Test
    func replacingTheBackingLayerOrItsMaskPreservesExternalOwnership() throws {
        let scroll = makeScroll(height: 500)
        ThinScrollChrome.apply(to: scroll, scrollerStyle: .overlay, softensEdges: true)
        let effect = try #require(scroll.subviews.compactMap { $0 as? ScrollEdgeBlur }.first)
        let oldLayer = try #require(scroll.layer)
        let oldMask = try #require(oldLayer.mask)
        let oldEdges = oldLayer.sublayers?.filter { $0.backgroundFilters != nil } ?? []
        scroll.layer = CALayer()
        effect.update()
        #expect(oldLayer.mask == nil, "Replacing the root layer must release the mask on the old layer")
        #expect(oldEdges.allSatisfy { $0.superlayer == nil })
        #expect(scroll.layer?.mask != nil && scroll.layer?.mask !== oldMask)
        let foreignMask = CALayer()
        scroll.layer?.mask = foreignMask
        effect.update()
        #expect(scroll.layer?.mask === foreignMask, "An external mask must retain ownership during decoration")
        #expect(scroll.contentFilters.count == 1, "Existing masks must use the compatible fade filter")
        scroll.layer?.mask = nil
        effect.update()
        #expect(scroll.layer?.mask != nil && scroll.layer?.mask !== foreignMask)
        #expect(scroll.contentFilters.isEmpty, "Removing an external mask must restore compositor-only fading")
        effect.removeFromSuperview()
        #expect(scroll.layer?.mask == nil && scroll.contentFilters.isEmpty)
    }

    @Test
    func nonzeroBackingBoundsDoNotClipTheViewport() throws {
        let scroll = makeScroll(height: 500)
        scroll.setBoundsOrigin(CGPoint(x: 8, y: 12))
        ThinScrollChrome.apply(to: scroll, scrollerStyle: .overlay, softensEdges: true)
        let effect = try #require(scroll.subviews.compactMap { $0 as? ScrollEdgeBlur }.first)
        let layer = try #require(scroll.layer)
        func pixels(mask: CALayer, bounds: CGRect) throws -> [UInt8] {
            let parent = CALayer()
            parent.bounds = bounds
            parent.backgroundColor = NSColor.white.cgColor
            parent.mask = mask
            defer { parent.mask = nil }
            let bitmap = try #require(CGContext(
                data: nil, width: 128, height: 100, bitsPerComponent: 8, bytesPerRow: 512,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ))
            bitmap.translateBy(x: -bounds.minX, y: -bounds.minY)
            parent.render(in: bitmap)
            return Array(UnsafeBufferPointer(start: try #require(bitmap.data).assumingMemoryBound(to: UInt8.self), count: 512 * 100))
        }
        for origin in [CGPoint(x: 8, y: 12), CGPoint(x: -6, y: 4), .zero] {
            layer.bounds.origin = origin
            effect.update()
            let geometry = try #require(effect.geometry)
            let mask = try #require(layer.mask)
            #expect(mask.frame == layer.bounds)
            layer.mask = nil
            defer { layer.mask = mask }
            let actual = try pixels(mask: mask, bounds: layer.bounds)
            let expected = try pixels(mask: geometry.makeFadeMask(isFlipped: layer.isGeometryFlipped),
                                      bounds: CGRect(origin: .zero, size: layer.bounds.size))
            #expect(actual == expected, "Changing backing bounds must preserve every viewport and scrollbar pixel")
        }
    }

    @Test(arguments: [false, true], [CGFloat(1), 2])
    func compositorMaskPreservesTheFadeAndProtectedPixels(isFlipped: Bool, scale: CGFloat) throws {
        let extent = CGRect(x: 0, y: 0, width: 160, height: 200)
        for height in [CGFloat(32), 128] {
            for (top, bottom) in [(true, true), (false, true), (true, false)] {
                let geometry = ScrollEdgeBlurGeometry(
                    viewSize: extent.size, contentRect: CGRect(x: 8, y: 24, width: 144, height: height),
                    scrollerColumn: CGRect(x: 140, y: 24, width: 3, height: height), top: top, bottom: bottom
                )
                let mask = geometry.makeFadeMask(isFlipped: isFlipped)
                let bitmap = try #require(CGContext(
                    data: nil, width: Int(extent.width * scale), height: Int(extent.height * scale),
                    bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                ))
                bitmap.scaleBy(x: scale, y: scale)
                mask.render(in: bitmap)
                var actual = CIImage(cgImage: try #require(bitmap.makeImage()), options: [.colorSpace: NSNull()])
                    .transformed(by: CGAffineTransform(scaleX: 1 / scale, y: 1 / scale))
                if !isFlipped {
                    actual = actual.transformed(by: CGAffineTransform(translationX: 0, y: -extent.height))
                        .transformed(by: CGAffineTransform(scaleX: 1, y: -1))
                }
                let context = CIContext(options: [.workingColorSpace: NSNull(), .outputColorSpace: NSNull()])
                func alpha(x: CGFloat, y: CGFloat) -> Int {
                    var pixel = [UInt8](repeating: 0, count: 4)
                    context.render(actual, toBitmap: &pixel, rowBytes: 4,
                                   bounds: CGRect(x: x, y: y, width: 1, height: 1), format: .RGBA8, colorSpace: nil)
                    return Int(pixel[3])
                }
                for y in [CGFloat(0), 24, 32, 48, 72, 100, 148, 160, 199] {
                    for x in [CGFloat(0), 140, 142, 159] {
                        #expect(alpha(x: x, y: y) == 255, "Fixed controls and the painted 3pt knob must remain opaque")
                    }
                }
                let depth = min(48, height / 2)
                for x in [CGFloat(8), 139, 143, 151] {
                    #expect(alpha(x: x, y: geometry.contentRect.midY) >= 235)
                    for (enabled, edge, transition) in [
                        (top, geometry.contentRect.minY + 1, geometry.contentRect.minY + depth / 2),
                        (bottom, geometry.contentRect.maxY - 2, geometry.contentRect.maxY - depth / 2),
                    ] {
                        let edgeAlpha = alpha(x: x, y: edge)
                        let transitionAlpha = alpha(x: x, y: transition)
                        if enabled {
                            #expect(edgeAlpha < 50 && transitionAlpha > 80 && transitionAlpha < 180,
                                    "The gradient must span 48pt, or half of a short viewport, on both sides of the knob")
                        } else {
                            #expect(edgeAlpha == 255 && transitionAlpha == 255,
                                    "Reaching an endpoint must restore its original opacity")
                        }
                    }
                }
            }
        }
    }

    @Test(arguments: [CGFloat(32), 128])
    func logicalPointMasksFadeOnlyTheViewportAndConfineBackdropBlurToItsEdges(height: CGFloat) throws {
        let geometry = ScrollEdgeBlurGeometry(
            viewSize: CGSize(width: 256, height: 256),
            contentRect: CGRect(x: 64, y: 128 - height / 2, width: 128, height: height),
            scrollerColumn: nil,
            top: true, bottom: true
        )
        let checker = CIFilter.checkerboardGenerator()
        checker.center = .zero
        checker.color0 = .black
        checker.color1 = .white
        checker.width = 4
        checker.sharpness = 1
        let input = try #require(checker.outputImage).cropped(to: CGRect(origin: .zero, size: geometry.viewSize))
        func output(for geometry: ScrollEdgeBlurGeometry) throws -> CIImage {
            try geometry.makeFilters().reduce(input) { image, filter in
                filter.setValue(image, forKey: kCIInputImageKey)
                return try #require(filter.outputImage)
            }
        }
        let rendered = try output(for: geometry)
        let context = CIContext(options: [.workingColorSpace: NSNull(), .outputColorSpace: NSNull()])
        func row(_ image: CIImage, at y: CGFloat) -> [UInt8] {
            var pixels = [UInt8](repeating: 0, count: 64)
            context.render(image, toBitmap: &pixels, rowBytes: 64, bounds: CGRect(
                x: 100, y: y - 0.5, width: 16, height: 1
            ), format: .RGBA8, colorSpace: nil)
            return pixels
        }
        func contrast(_ pixels: [UInt8]) -> Double {
            let intensities = stride(from: 0, to: pixels.count, by: 4).map {
                Double(pixels[$0]) / max(1, Double(pixels[$0 + 3]))
            }
            return intensities.max()! - intensities.min()!
        }
        let center = row(rendered, at: 128)
        let transition = row(rendered, at: geometry.contentRect.maxY - min(48, height / 2) * 0.75)
        let edge = row(rendered, at: geometry.contentRect.maxY - 2)
        #expect(contrast(center) > 0.9)
        #expect(contrast(transition) > 0.9 && contrast(edge) > 0.9,
                "The content filter must only fade; backdrop blur belongs to the bounded edge layers")
        #expect(center[3] >= 240 && transition[3] < center[3] && transition[3] > edge[3])
        #expect(edge[3] < 50)
        #expect(row(rendered, at: geometry.contentRect.minY + 2)[3] < 50)
        #expect(contrast(row(rendered, at: 32)) > 0.9 && row(rendered, at: 32)[3] >= 250,
                "Fixed controls and scrollers outside the viewport must retain their detail and opacity")
        if height >= 96 {
            #expect(row(rendered, at: geometry.contentRect.maxY - 32)[3] < 210,
                    "The transition must extend beyond the former 24-point strip")
        }
        for (top, bottom) in [(false, true), (true, false)] {
            let endpoint = ScrollEdgeBlurGeometry(
                viewSize: geometry.viewSize, contentRect: geometry.contentRect, scrollerColumn: nil, top: top, bottom: bottom
            )
            let reached = try output(for: endpoint)
            let y = top ? geometry.contentRect.maxY - 2 : geometry.contentRect.minY + 2
            let pixels = row(reached, at: y)
            #expect(pixels[3] >= 240 && contrast(pixels) > 0.9,
                    "Reaching an endpoint must remove both its blur and fade")
            for flipped in [false, true] {
                let layers = endpoint.makeBlurLayers(isFlipped: flipped)
                let layer = try #require(layers.first)
                #expect(layers.count == 1)
                let expected = top ? geometry.contentRect.minY : geometry.contentRect.maxY - min(48, height / 2)
                #expect(layer.frame.minY == (flipped ? expected : geometry.viewSize.height - expected - layer.frame.height))
                #expect(layer.frame.width == geometry.contentRect.width)
                #expect(layer.frame.height == min(48, height / 2))
                #expect(layer.mask is CAGradientLayer)
                #expect((layer.backgroundFilters?.first as? CIFilter)?.name == "CIGaussianBlur")
            }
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
            let effect = try #require(resultScroll.subviews.compactMap { $0 as? ScrollEdgeBlur }.first)
            let geometry = try #require(effect.geometry)
            #expect(resultScroll.contentFilters.isEmpty && resultScroll.layer?.mask != nil)
            #expect(geometry.top == top && geometry.bottom == bottom,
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
        for scroll in scrolls {
            let document = try #require(scroll.documentView)
            let middle = max(0, document.bounds.midY - scroll.contentView.bounds.height / 2)
            scroll.contentView.scroll(to: CGPoint(x: 0, y: middle))
            scroll.reflectScrolledClipView(scroll.contentView)
            let effect = try #require(scroll.subviews.compactMap { $0 as? ScrollEdgeBlur }.first)
            let geometry = try #require(effect.geometry)
            #expect(scroll.contentFilters.isEmpty && scroll.layer?.mask != nil)
            #expect(geometry.top && geometry.bottom,
                    "Both settings content and its independently scrolling sidebar must track both clipped edges")
        }
        #expect(!window.isVisible && !panel.isVisible)
    }

    @Test
    func disablingSoftEdgesRemovesInstalledScrollEdgeBlurAndPreservesScrollState() throws {
        let scroll = makeScroll(height: 500)
        let document = try #require(scroll.documentView)
        ThinScrollChrome.apply(to: scroll, scrollerStyle: .overlay, softensEdges: true)
        scroll.tile()
        scroll.contentView.scroll(to: CGPoint(x: 0, y: 120))
        scroll.reflectScrolledClipView(scroll.contentView)
        #expect(scroll.subviews.contains { $0 is ScrollEdgeBlur })
        #expect(scroll.layer?.mask != nil)
        #expect(scroll.layer?.sublayers?.contains(where: { $0.backgroundFilters != nil }) == true)

        ThinScrollChrome.apply(to: scroll, scrollerStyle: .overlay, softensEdges: false)
        #expect(!scroll.subviews.contains { $0 is ScrollEdgeBlur })
        #expect(scroll.layer?.mask == nil)
        #expect(scroll.layer?.sublayers?.contains(where: { $0.backgroundFilters != nil }) != true)
        #expect(scroll.contentFilters.isEmpty)
        #expect(scroll.documentView === document)
        #expect(scroll.verticalScroller is ThinScroller)
        #expect(abs(scroll.contentView.bounds.minY - 120) < 0.5)
    }

    @Test
    func settingsSearchScrollViewTogglesEdgeBlurWithLiquidGlassStyleWithoutLosingScrollPosition() async throws {
        _ = NSApplication.shared
        let window = NSWindow(
            contentRect: CGRect(x: 0, y: 0, width: 420, height: 240),
            styleMask: .borderless,
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        let state = VisualStyleState()
        let host = NSHostingView(rootView: VisualStyleScrollPage(state: state))
        host.sizingOptions = []
        window.contentView = host
        defer { window.contentView = nil; window.close() }

        func drain() async {
            for _ in 0..<12 {
                host.layoutSubtreeIfNeeded()
                host.displayIfNeeded()
                await withCheckedContinuation { continuation in
                    DispatchQueue.main.async { continuation.resume() }
                }
            }
        }
        func scrollView() throws -> NSScrollView {
            var pending: [NSView] = [host]
            var found: NSScrollView?
            while let view = pending.popLast() {
                if let candidate = view as? NSScrollView {
                    found = candidate
                    break
                }
                pending.append(contentsOf: view.subviews)
            }
            return try #require(found)
        }

        await drain()
        let scroll = try scrollView()
        let document = try #require(scroll.documentView)
        let middle = max(0, document.bounds.midY - scroll.contentView.bounds.height / 2)
        scroll.contentView.scroll(to: CGPoint(x: 0, y: middle))
        scroll.reflectScrolledClipView(scroll.contentView)
        await drain()
        #expect(scroll.subviews.contains { $0 is ScrollEdgeBlur })
        #expect(scroll.layer?.mask != nil)

        state.visualStyle = .transparent
        await drain()
        if #available(macOS 26, *) {
            #expect(!scroll.subviews.contains { $0 is ScrollEdgeBlur })
            #expect(scroll.layer?.mask == nil)
            #expect(scroll.layer?.sublayers?.contains(where: { $0.backgroundFilters != nil }) != true)
        }
        #expect(scroll.verticalScroller is ThinScroller)
        #expect(abs(scroll.contentView.bounds.minY - middle) < 1)

        state.visualStyle = .frosted
        await drain()
        #expect(scroll.subviews.contains { $0 is ScrollEdgeBlur })
        #expect(scroll.layer?.mask != nil)
        #expect(abs(scroll.contentView.bounds.minY - middle) < 1)
        #expect(!window.isVisible)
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

    @MainActor
    private final class VisualStyleState: ObservableObject {
        @Published var visualStyle: IslandVisualStyle = .frosted
    }

    private struct VisualStyleScrollPage: View {
        @ObservedObject var state: VisualStyleState

        var body: some View {
            SettingsSearchScrollView(target: nil, resetID: "visual-style") {
                Text(String(repeating: "Settings detail row\n", count: 80))
            }
            .environment(\._accessibilityReduceTransparency, false)
            .environment(\.islandVisualStyle, state.visualStyle)
        }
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
