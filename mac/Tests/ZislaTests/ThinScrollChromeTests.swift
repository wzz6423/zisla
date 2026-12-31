import AppKit
import SwiftUI
import Testing
import WebKit
import XCTest

@testable import Zisla
@testable import ZislaKit
@testable import KeyboardKit

@Suite(.serialized)
struct ThinScrollChromeTests {
    @Test(arguments: [CGFloat(40), 400], [NSScroller.Style.legacy, .overlay]) @MainActor
    func requestedScrollerStyleKeepsTheExpectedContentWidth(
        documentHeight: CGFloat, style: NSScroller.Style
    ) throws {
        let scroll = NSScrollView(frame: CGRect(x: 0, y: 0, width: 160, height: 80))
        let document = NSView(frame: CGRect(x: 0, y: 0, width: 160, height: documentHeight))
        scroll.documentView = document

        ThinScrollChrome.apply(to: scroll, scrollerStyle: style)
        scroll.tile()

        #expect(scroll.scrollerStyle == style)
        #expect(scroll.verticalScroller is ThinScroller)
        #expect(scroll.documentView === document)
        if style == .overlay || documentHeight <= 80 {
            #expect(scroll.contentView.frame.width == 160,
                    "Overlay or hidden scrollbars must not reserve a horizontal gutter")
        } else {
            #expect(scroll.contentView.frame.width < 160,
                    "Existing legacy scrollbars must retain their reserved gutter")
        }
    }

    @Test @MainActor
    func nativeStyleChangesRestoreOverlayChromeAndPreserveScrollPosition() async throws {
        let scroll = NSScrollView(frame: CGRect(x: 0, y: 0, width: 160, height: 80))
        let document = NSView(frame: CGRect(x: 0, y: 0, width: 160, height: 400))
        scroll.documentView = document
        let host = ThinScrollChromeHost(visibleWhenScrollable: true, scrollerStyle: .overlay)
        document.addSubview(host)
        host.applyIfNeeded()
        scroll.tile()
        try #require(scroll.scrollerStyle == .overlay)
        scroll.contentView.scroll(to: CGPoint(x: 0, y: 120))
        let offset = scroll.contentView.bounds.origin

        scroll.scrollerStyle = .legacy
        scroll.tile()
        try #require(scroll.scrollerStyle == .legacy)
        let deadline = ContinuousClock.now + .seconds(2)
        while scroll.scrollerStyle != .overlay, ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        scroll.tile()

        #expect(scroll.scrollerStyle == .overlay)
        #expect(scroll.contentView.frame.width == 160)
        #expect(scroll.contentView.bounds.origin == offset)
        #expect(scroll.documentView === document)
        #expect(scroll.verticalScroller is ThinScroller)
    }

    @Test(arguments: [false, true]) @MainActor
    func replacingOverlayScrollerRestoresThinKnobWithoutAStyleOrLayoutChange(horizontal: Bool) async throws {
        _ = NSApplication.shared
        let window = NSWindow(contentRect: NSRect(x: -10_000, y: -10_000, width: 160, height: 80),
                              styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.contentView = nil; window.close() }
        let scroll = NSScrollView(frame: CGRect(x: 0, y: 0, width: 160, height: 80))
        let document = NSView(frame: CGRect(x: 0, y: 0, width: horizontal ? 800 : 160, height: horizontal ? 80 : 400))
        scroll.scrollerStyle = .overlay
        scroll.hasHorizontalScroller = horizontal
        scroll.documentView = document
        window.contentView = scroll
        let host = ThinScrollChromeHost(visibleWhenScrollable: !horizontal, scrollerStyle: .overlay, softensEdges: true)
        let axis = horizontal ? \NSScrollView.horizontalScroller : \NSScrollView.verticalScroller
        func drainMainQueue() async {
            await withCheckedContinuation { continuation in
                DispatchQueue.main.async { continuation.resume() }
            }
        }
        func settleOverlayScroller() async {
            let deadline = ContinuousClock.now + .seconds(2)
            while ContinuousClock.now < deadline {
                await drainMainQueue()
                if scroll.scrollerStyle == .overlay,
                   let scroller = scroll[keyPath: axis] as? ThinScroller,
                   scroller.controlSize == .mini {
                    return
                }
            }
        }
        document.addSubview(host)
        await settleOverlayScroller()
        scroll.tile()
        try #require(scroll.scrollerStyle == .overlay)
        scroll.contentView.scroll(to: CGPoint(x: horizontal ? 120 : 0, y: horizontal ? 0 : 120))
        scroll.reflectScrolledClipView(scroll.contentView)
        let original = try #require(scroll[keyPath: axis] as? ThinScroller)
        let offset = scroll.contentView.bounds.origin
        let knob = original.thinKnobRect
        let position = original.doubleValue
        try #require((horizontal ? knob.height : knob.width) == 3)

        let replacement = NSScroller(frame: original.frame)
        replacement.controlSize = .mini
        scroll[keyPath: axis] = replacement
        await settleOverlayScroller()

        let restored = try #require(scroll[keyPath: axis] as? ThinScroller)
        #expect(restored.thinKnobRect == knob)
        #expect(restored.knobProportion == 0.2)
        #expect(restored.doubleValue == position)

        await drainMainQueue()
        restored.controlSize = .regular
        await settleOverlayScroller()
        #expect(restored.controlSize == .mini)
        #expect(restored.thinKnobRect == knob)
        #expect(scroll.contentView.bounds.origin == offset)
        #expect(scroll.contentSize == CGSize(width: 160, height: 80))
        #expect(scroll.scrollerStyle == .overlay)
    }

    @Test @MainActor
    func horizontalOverlayChromeRestoresOverlayStyleWithoutEnablingVerticalScroller() async throws {
        let scroll = NSScrollView(frame: CGRect(x: 0, y: 0, width: 160, height: 80))
        let document = NSView(frame: CGRect(x: 0, y: 0, width: 800, height: 80))
        scroll.scrollerStyle = .overlay
        scroll.hasHorizontalScroller = true
        scroll.hasVerticalScroller = false
        scroll.documentView = document
        let host = ThinScrollChromeHost(visibleWhenScrollable: false, scrollerStyle: .overlay)
        document.addSubview(host)
        host.applyIfNeeded()
        scroll.tile()
        try #require(scroll.scrollerStyle == .overlay)

        scroll.scrollerStyle = .legacy
        scroll.tile()
        try #require(scroll.scrollerStyle == .legacy)
        let deadline = ContinuousClock.now + .seconds(2)
        while scroll.scrollerStyle != .overlay, ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        scroll.tile()

        #expect(scroll.scrollerStyle == .overlay)
        #expect(scroll.contentSize == CGSize(width: 160, height: 80))
        #expect(!scroll.hasVerticalScroller)
        #expect(scroll.horizontalScroller is ThinScroller)
    }

    @Test(arguments: [
        (false, NSScroller.Style.legacy), (true, .legacy),
        (false, .overlay), (true, .overlay),
    ], [NSAppearance.Name.aqua, .darkAqua]) @MainActor
    func thinKnobPaintsThreePointsAcrossAppearancesAndStyles(
        configuration: (horizontal: Bool, style: NSScroller.Style), appearanceName: NSAppearance.Name
    ) throws {
        let horizontal = configuration.horizontal
        let scrollView = NSScrollView(frame: NSRect(x: 0, y: 0, width: 160, height: 160))
        scrollView.appearance = NSAppearance(named: appearanceName)
        scrollView.documentView = NSView(frame: NSRect(
            x: 0, y: 0, width: horizontal ? 800 : 140, height: horizontal ? 140 : 800
        ))
        scrollView.scrollerStyle = configuration.style
        scrollView.hasVerticalScroller = !horizontal
        scrollView.hasHorizontalScroller = horizontal
        ThinScrollChrome.apply(to: scrollView, visibleWhenScrollable: false)
        scrollView.tile()

        let scroller = try #require(horizontal ? scrollView.horizontalScroller : scrollView.verticalScroller)
        scroller.doubleValue = 0.5
        let knob = scroller.rect(for: .knob)
        #expect(scroller.bounds.contains(knob), "The thin knob must remain inside the scroller's clipping bounds")
        if configuration.style == .legacy {
            // Overlay knobs do not accept hits while their native fade state is hidden.
            let hitPoint = scroller.convert(NSPoint(x: knob.midX, y: knob.midY), to: nil)
            #expect(scroller.testPart(hitPoint) == .knob)
        }
        #expect(scroller.rect(for: .noPart) == .zero)

        let bitmap = try #require(NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: Int(scroller.bounds.width),
            pixelsHigh: Int(scroller.bounds.height),
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ))
        let context = try #require(NSGraphicsContext(bitmapImageRep: bitmap))
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        NSColor.clear.setFill()
        scroller.bounds.fill(using: .copy)
        scroller.effectiveAppearance.performAsCurrentDrawingAppearance {
            scroller.drawKnob()
        }
        NSGraphicsContext.restoreGraphicsState()

        var visibleCrossAxisPixels = Set<Int>()
        for y in 0..<bitmap.pixelsHigh {
            for x in 0..<bitmap.pixelsWide {
                let color = try #require(bitmap.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB))
                let contrast = appearanceName == .darkAqua ? color.redComponent : 1 - color.redComponent
                if color.alphaComponent * contrast > 0.1 {
                    visibleCrossAxisPixels.insert(horizontal ? y : x)
                }
            }
        }
        #expect(visibleCrossAxisPixels.count == 3, "All three points of the knob must visibly contrast with the background")
    }

    @Test(arguments: [NSAppearance.Name.aqua, .darkAqua], [LayoutDirection.leftToRight, .rightToLeft]) @MainActor
    func swiftUIOverflowingGridRendersAThreePointKnob(appearanceName: NSAppearance.Name, direction: LayoutDirection) async throws {
        _ = NSApplication.shared
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 320, height: 160),
            styleMask: .borderless, backing: .buffered, defer: false
        )
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: appearanceName)
        defer { window.close() }
        let host = NSHostingView(rootView:
            ScrollView(.vertical) {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                    ForEach(0..<20) { _ in Color.gray.frame(height: 80) }
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 7)
                .frame(maxWidth: .infinity)
            }
            .scrollIndicators(.visible)
            .thinScrollChrome()
            .background(appearanceName == .darkAqua ? Color.black : Color.white)
            .environment(\.colorScheme, appearanceName == .darkAqua ? .dark : .light)
            .environment(\.layoutDirection, direction))
        host.sizingOptions = []
        window.contentView = host

        var scrollView: NSScrollView?
        // Parallel rendering must not consume a wall-clock deadline before layout can run.
        for _ in 0..<20 {
            host.layoutSubtreeIfNeeded()
            host.displayIfNeeded()
            var pending = [host as NSView]
            while let view = pending.popLast() {
                if let scroll = view as? NSScrollView { scrollView = scroll }
                pending.append(contentsOf: view.subviews)
            }
            scrollView?.tile()
            if let scrollView {
                scrollView.reflectScrolledClipView(scrollView.contentView)
            }
            if let scroller = scrollView?.verticalScroller as? ThinScroller,
               scroller.knobProportion > 0, scroller.knobProportion < 1,
               scroller.bounds.contains(scroller.rect(for: .knob)) { break }
            await withCheckedContinuation { continuation in
                DispatchQueue.main.async { continuation.resume() }
            }
        }

        let scroller = try #require(scrollView?.verticalScroller as? ThinScroller)
        #expect(!scroller.isHidden)
        #expect(scroller.knobProportion > 0 && scroller.knobProportion < 1)
        #expect(scroller.bounds.contains(scroller.rect(for: .knob)))

        host.displayIfNeeded()
        let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: bitmap)
        let track = scroller.convert(scroller.bounds, to: host)
        let scale = CGFloat(bitmap.pixelsWide) / host.bounds.width
        var visibleColumns = Set<Int>()
        for y in 0..<bitmap.pixelsHigh {
            for x in Int(track.minX * scale)..<Int(track.maxX * scale) {
                let color = try #require(bitmap.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB))
                let contrast = appearanceName == .darkAqua ? color.redComponent : 1 - color.redComponent
                if contrast * color.alphaComponent > 0.1 { visibleColumns.insert(x) }
            }
        }
        #expect(visibleColumns.count == Int(3 * scale), "The hosted grid must render a visible 3pt knob, not just report an unhidden scroller")
        #expect(!window.isVisible)
    }

    @Test @MainActor
    func visibleWhenScrollableUsesVisibleLegacyThinScrollerForOverflowingContent() throws {
        let scrollView = NSScrollView(frame: NSRect(x: 0, y: 0, width: 120, height: 80))
        scrollView.documentView = NSView(frame: NSRect(x: 0, y: 0, width: 120, height: 200))
        scrollView.scrollerStyle = .overlay
        scrollView.hasVerticalScroller = false

        ThinScrollChrome.apply(to: scrollView)
        scrollView.tile()

        let scroller = try #require(scrollView.verticalScroller)
        #expect(scrollView.scrollerStyle == .legacy)
        #expect(scrollView.autohidesScrollers)
        #expect(scrollView.hasVerticalScroller)
        #expect(scroller is ThinScroller)
        #expect(!scroller.isHidden)
        #expect(scroller.knobProportion < 1)
    }

    @Test @MainActor
    func visibleWhenScrollableHidesThinScrollerWhenContentFits() throws {
        let scrollView = NSScrollView(frame: NSRect(x: 0, y: 0, width: 120, height: 80))
        scrollView.documentView = NSView(frame: NSRect(x: 0, y: 0, width: 120, height: 40))
        scrollView.scrollerStyle = .overlay
        scrollView.hasVerticalScroller = false

        ThinScrollChrome.apply(to: scrollView, visibleWhenScrollable: true)
        scrollView.tile()

        let scroller = try #require(scrollView.verticalScroller)
        #expect(scrollView.scrollerStyle == .legacy)
        #expect(scrollView.autohidesScrollers)
        #expect(scroller is ThinScroller)
        #expect(scroller.isHidden)
    }

    @Test @MainActor
    func reappliesVisibleChromeAfterNativeScrollConfigurationChanges() throws {
        let scrollView = NSScrollView(frame: NSRect(x: 0, y: 0, width: 120, height: 80))
        let document = NSView(frame: NSRect(x: 0, y: 0, width: 100, height: 400))
        scrollView.documentView = document
        let host = ThinScrollChromeHost(visibleWhenScrollable: true)
        document.addSubview(host)
        host.applyIfNeeded()
        #expect(scrollView.verticalScroller is ThinScroller)

        scrollView.scrollerStyle = .overlay
        scrollView.autohidesScrollers = false
        scrollView.hasVerticalScroller = false
        host.applyIfNeeded()
        scrollView.tile()

        #expect(scrollView.scrollerStyle == .legacy)
        #expect(scrollView.autohidesScrollers)
        #expect(scrollView.hasVerticalScroller)
        #expect(scrollView.verticalScroller is ThinScroller)
        #expect(scrollView.documentView === document)
        #expect(document.frame.height == 400)
    }

    @Test @MainActor
    func nativeStyleChangesRestoreTheThinScrollbarWithoutAnotherLayout() async throws {
        let scroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: 160, height: 80))
        let document = NSView(frame: NSRect(x: 0, y: 0, width: 140, height: 400))
        scroll.documentView = document
        let host = ThinScrollChromeHost(visibleWhenScrollable: true)
        document.addSubview(host)
        host.applyIfNeeded()
        for _ in 0..<4 {
            await withCheckedContinuation { continuation in
                DispatchQueue.main.async { continuation.resume() }
            }
        }
        scroll.scrollerStyle = .overlay
        for _ in 0..<8 {
            await withCheckedContinuation { continuation in
                DispatchQueue.main.async { continuation.resume() }
            }
            if scroll.scrollerStyle == .legacy { break }
        }
        #expect(scroll.scrollerStyle == .legacy)
        #expect(scroll.verticalScroller is ThinScroller)
        #expect(scroll.documentView === document)
    }

    @Test @MainActor
    func nestedChromeConfiguresItsLocalScrollViewWithoutChangingTheOuterScroller() throws {
        let outer = NSScrollView(frame: NSRect(x: 0, y: 0, width: 320, height: 240))
        outer.hasVerticalScroller = true
        outer.scrollerStyle = .overlay
        let document = NSView(frame: NSRect(x: 0, y: 0, width: 300, height: 600))
        outer.documentView = document
        let wrapper = NSView(frame: NSRect(x: 0, y: 0, width: 280, height: 160))
        document.addSubview(wrapper)
        let inner = NSScrollView(frame: wrapper.bounds)
        inner.hasVerticalScroller = true
        inner.scrollerStyle = .overlay
        inner.documentView = NSView(frame: NSRect(x: 0, y: 0, width: 260, height: 400))
        wrapper.addSubview(inner)
        let host = ThinScrollChromeHost(visibleWhenScrollable: true)
        wrapper.addSubview(host)
        let originalOuterScroller = try #require(outer.verticalScroller)

        host.applyIfNeeded()
        inner.tile()

        #expect(inner.verticalScroller is ThinScroller)
        #expect(inner.scrollerStyle == .legacy)
        #expect(outer.verticalScroller === originalOuterScroller)
        #expect(outer.scrollerStyle == .overlay)
    }

    @Test @MainActor
    func movingTheConfiguratorBetweenScrollViewsPreservesOffsetsAndReleasesItAfterDetaching() throws {
        let first = NSScrollView(frame: NSRect(x: 0, y: 0, width: 160, height: 80))
        let second = NSScrollView(frame: first.frame)
        for scroll in [first, second] {
            scroll.documentView = NSView(frame: NSRect(x: 0, y: 0, width: 140, height: 400))
            scroll.contentView.scroll(to: CGPoint(x: 0, y: 120))
        }
        let firstDocument = try #require(first.documentView)
        let secondDocument = try #require(second.documentView)
        weak var releasedHost: ThinScrollChromeHost?
        try autoreleasepool {
            let host = ThinScrollChromeHost(visibleWhenScrollable: true)
            releasedHost = host
            firstDocument.addSubview(host)
            host.applyIfNeeded()
            let firstScroller = try #require(first.verticalScroller)
            let firstOffset = first.contentView.bounds.origin

            secondDocument.addSubview(host)
            let secondOffset = second.contentView.bounds.origin
            host.applyIfNeeded()
            #expect(second.verticalScroller is ThinScroller)
            #expect(first.verticalScroller === firstScroller)
            #expect(first.contentView.bounds.origin == firstOffset)
            #expect(second.contentView.bounds.origin == secondOffset)
            host.removeFromSuperview()
        }
        #expect(releasedHost == nil, "Deferred styling must not retain a detached page")
        #expect(first.documentView === firstDocument && second.documentView === secondDocument)
    }

    @Test @MainActor
    func movingTheConfiguratorBetweenWindowAttachedScrollViewsReconfiguresTheNewTarget() throws {
        let firstWindow = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 200, height: 120),
                                   styleMask: .borderless, backing: .buffered, defer: false)
        let secondWindow = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 200, height: 120),
                                    styleMask: .borderless, backing: .buffered, defer: false)
        firstWindow.isReleasedWhenClosed = false
        secondWindow.isReleasedWhenClosed = false
        defer {
            firstWindow.contentView = nil
            secondWindow.contentView = nil
            firstWindow.close()
            secondWindow.close()
        }
        let first = NSScrollView(frame: NSRect(x: 0, y: 0, width: 160, height: 80))
        let second = NSScrollView(frame: first.frame)
        first.documentView = NSView(frame: NSRect(x: 0, y: 0, width: 140, height: 400))
        second.documentView = NSView(frame: NSRect(x: 0, y: 0, width: 140, height: 400))
        firstWindow.contentView = first
        secondWindow.contentView = second

        let host = ThinScrollChromeHost(visibleWhenScrollable: true)
        try #require(first.documentView).addSubview(host)
        host.applyIfNeeded()
        #expect(first.verticalScroller is ThinScroller)

        try #require(second.documentView).addSubview(host)
        host.applyIfNeeded()
        #expect(second.verticalScroller is ThinScroller,
                "Moving the host while the old scroll view stays in a window must configure the new scroll view")
        host.removeFromSuperview()
    }

    @Test(arguments: [false, true]) @MainActor
    func independentListOrTextEditorAndSummaryPanesKeepTheirOwnThinScrollbars(usesTextEditor: Bool) async throws {
        let text = (0..<80).map { "Fixture line \($0)" }.joined(separator: "\n")
        let host = NSHostingView(rootView: HStack {
            Group {
                if usesTextEditor {
                    TextEditor(text: .constant(text))
                        .thinScrollChrome()
                } else {
                    List(0..<80, id: \.self) { Text("Fixture row \($0)") }
                        .thinScrollChrome()
                }
            }
            ScrollView { Color.gray.frame(height: 800) }
                .thinScrollChrome()
        })
        host.sizingOptions = []
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 480, height: 160),
                              styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        defer { window.contentView = nil; window.close() }
        for _ in 0..<8 {
            host.layoutSubtreeIfNeeded()
            await withCheckedContinuation { continuation in
                DispatchQueue.main.async { continuation.resume() }
            }
        }
        let scrolls = descendants(in: host).compactMap { $0 as? NSScrollView }
        #expect(scrolls.count == 2)
        for scroll in scrolls {
            let scroller = try #require(scroll.verticalScroller as? ThinScroller)
            #expect(scroll.scrollerStyle == .legacy)
            #expect(!scroller.isHidden)
            let document = try #require(scroll.documentView)
            scroll.contentView.scroll(to: CGPoint(x: 0, y: document.frame.height - scroll.contentView.bounds.height))
            scroll.reflectScrolledClipView(scroll.contentView)
            #expect(scroll.contentView.bounds.minY > 0)
        }
        if usesTextEditor {
            #expect(descendants(in: host).compactMap { $0 as? NSTextView }.first?.string == text)
        }
        #expect(!window.isVisible)
    }

    @Test(arguments: [false, true]) @MainActor
    func keyboardOverviewAndHeatmapUseThinScrollbars(heatmap: Bool) async throws {
        let now = Date(timeIntervalSince1970: 1_900_000_000)
        let snapshot = TypingStatsSnapshot(generatedAt: now, lastInputAt: nil,
                                           today: TypingDaySummary(dateKey: "2030-03-17", date: now, characterCount: 0, peakCPS: 0,
                                                                   activeMinuteBuckets: 0, activeSeconds: 0, topAppName: nil, lastUpdatedAt: nil),
                                           timelineRange: .oneHour, recentBuckets: [], apps: [], recentAppTimelines: [], history: [],
                                           todayKeyCounts: [:], allTimeKeyCounts: [:])
        let host = NSHostingView(rootView: Group {
            if heatmap {
                TypingStatsKeyboardView(snapshot: snapshot)
            } else {
                TypingStatsOverviewView(snapshot: snapshot, selectedRange: .oneHour, onSelectRange: { _ in })
            }
        })
        host.sizingOptions = []
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 820, height: 240),
                              styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        defer { window.contentView = nil; window.close() }
        var scrollView: NSScrollView?
        let deadline = ContinuousClock.now.advanced(by: .seconds(5))
        repeat {
            host.layoutSubtreeIfNeeded()
            scrollView = descendants(in: host).compactMap { $0 as? NSScrollView }.first
            if let scrollView {
                scrollView.tile()
                scrollView.reflectScrolledClipView(scrollView.contentView)
                if let scroller = scrollView.verticalScroller as? ThinScroller,
                   scrollView.scrollerStyle == .legacy,
                   scroller.knobProportion > 0, scroller.knobProportion < 1,
                   !scroller.isHidden { break }
            }
            await withCheckedContinuation { continuation in
                DispatchQueue.main.async { continuation.resume() }
            }
        } while ContinuousClock.now < deadline
        let scroll = try #require(scrollView)
        let scroller = try #require(scroll.verticalScroller as? ThinScroller)
        #expect(scroll.scrollerStyle == .legacy)
        #expect(scroller.knobProportion > 0 && scroller.knobProportion < 1)
        #expect(!scroller.isHidden)
        #expect(!window.isVisible)
    }

    @Test(arguments: [NSAppearance.Name.aqua, .darkAqua]) @MainActor
    func keyboardDashboardScrollbarRemainsVisibleAcrossResizingAndNativeStyleChanges(
        appearanceName: NSAppearance.Name
    ) async throws {
        _ = NSApplication.shared
        let summary = KeyboardTypingStatsSummary(
            generatedAt: Date(timeIntervalSince1970: 1_900_000_000), lastInputAt: nil,
            todayCharacterCount: 0, todayPeakCharactersPerSecond: 0,
            todayActiveSeconds: 0, todayActiveMinuteBuckets: 0, todayTopApplication: nil,
            todayKeyPressCount: 0, allTimeKeyPressCount: 0, applications: [], history: [],
            timelineRange: "day", recentBuckets: [], applicationTimelines: [],
            todayKeyCounts: [:], allTimeKeyCounts: [:]
        )
        let host = NSHostingView(rootView: KeyboardSoundModuleView.content(
            summary: summary,
            voiceStatistics: VoiceHistoryStatistics(
                totalWordCount: 30_540, totalDuration: 13_680, wordsPerMinute: 133, savedTime: 32_040
            ), environment: [:], isDebugBuild: false
        )
        .background(appearanceName == .darkAqua ? Color.black : Color.white)
        .environment(\.colorScheme, appearanceName == .darkAqua ? .dark : .light))
        host.sizingOptions = []
        let window = NSWindow(
            contentRect: CGRect(x: -100_000, y: -100_000, width: 560, height: 160),
            styleMask: .borderless, backing: .buffered, defer: false
        )
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: appearanceName)
        window.contentView = host
        defer { window.contentView = nil; window.close() }

        func settle() async {
            for _ in 0..<8 {
                host.layoutSubtreeIfNeeded()
                await withCheckedContinuation { continuation in
                    DispatchQueue.main.async { continuation.resume() }
                }
            }
        }
        await settle()
        let scroll = try #require(descendants(in: host).compactMap { $0 as? NSScrollView }.first)
        let document = try #require(scroll.documentView)
        let fittingHeight = document.frame.height + 80
        for (height, expectedOverflow) in [(CGFloat(160), true), (fittingHeight, false), (160, true)] {
            scroll.scrollerStyle = .overlay
            window.setContentSize(CGSize(width: 560, height: height))
            await settle()
            scroll.tile()
            scroll.reflectScrolledClipView(scroll.contentView)
            let scroller = try #require(scroll.verticalScroller as? ThinScroller)
            let overflowing = document.frame.height > scroll.contentView.bounds.height
            #expect(overflowing == expectedOverflow)
            #expect(document.frame.width <= scroll.contentView.bounds.width + 0.5,
                    "The dashboard must fit the viewport beside its visible scrollbar")
            if !overflowing {
                let knob = scroller.rect(for: .knob)
                let hitPoint = scroller.convert(NSPoint(x: knob.midX, y: knob.midY), to: nil)
                #expect(scroller.testPart(hitPoint) == .noPart,
                        "Statistics that fit must keep their scrollbar space without an operable knob")
            }
            if overflowing {
                // Layout can briefly reveal an overlay knob; cross its native fade interval before measuring.
                try await Task.sleep(for: .seconds(2))
                let knob = scroller.rect(for: .knob)
                let hitPoint = scroller.convert(NSPoint(x: knob.midX, y: knob.midY), to: nil)
                #expect(scroller.testPart(hitPoint) == .knob,
                        "Overflowing statistics must keep an operable scrollbar before pointer interaction")
                host.displayIfNeeded()
                let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                host.cacheDisplay(in: host.bounds, to: bitmap)
                let paddingColor = try #require(bitmap.colorAt(x: 1, y: 1)?.usingColorSpace(.deviceRGB))
                #expect(abs(paddingColor.redComponent - (appearanceName == .darkAqua ? 0 : 1)) < 0.01,
                        "The statistics scroll container must preserve its enclosing background")
                let track = scroller.convert(scroller.bounds, to: host)
                let scale = CGFloat(bitmap.pixelsWide) / host.bounds.width
                scroller.isHidden = true
                let withoutScroller = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                host.cacheDisplay(in: host.bounds, to: withoutScroller)
                scroller.isHidden = false
                var visibleColumns = Set<Int>()
                for y in 0..<bitmap.pixelsHigh {
                    for x in Int(track.minX * scale)..<Int(track.maxX * scale) {
                        let color = try #require(bitmap.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB))
                        let baseline = try #require(withoutScroller.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB))
                        if abs(color.redComponent - baseline.redComponent) > 0.1 { visibleColumns.insert(x) }
                    }
                }
                #expect(visibleColumns.count == Int(3 * scale),
                        "Overflowing statistics must render their 3pt scrollbar without requiring hover or scrolling")
                scroll.contentView.scroll(to: CGPoint(x: 0,
                                                      y: document.frame.height - scroll.contentView.bounds.height))
                scroll.reflectScrolledClipView(scroll.contentView)
                #expect(scroll.contentView.bounds.minY > 0,
                        "Vertical scrolling must reach the complete statistics")
            }
        }
        #expect(!window.isVisible && !window.isKeyWindow)
    }

    @Test(arguments: [false, true]) @MainActor
    func keyboardDashboardRefreshPreservesTheSwiftUIEnvironmentThroughNativeHosting(arabic: Bool) async throws {
        let releaseAccessibility = EnhancedAccessibilityTestScope.acquire()
        defer { releaseAccessibility() }
        let locale = Locale(identifier: arabic ? "ar" : "en_US")
        let direction: LayoutDirection = arabic ? .rightToLeft : .leftToRight
        let date = Date(timeIntervalSince1970: 1_900_000_000)
        func content(count: Int64, voiceCount: Int, renderedLocale: Locale) -> some View {
            KeyboardSoundModuleView.content(
                summary: KeyboardTypingStatsSummary(
                    generatedAt: date, lastInputAt: nil,
                    todayCharacterCount: count, todayPeakCharactersPerSecond: 0,
                    todayActiveSeconds: 0, todayActiveMinuteBuckets: 0, todayTopApplication: nil,
                    todayKeyPressCount: count, allTimeKeyPressCount: count, applications: [],
                    history: [
                        KeyboardTypingStatsDaySummary(id: "first", date: date,
                                                      characterCount: 10, peakCharactersPerSecond: 1, activeMinuteBuckets: 1),
                        KeyboardTypingStatsDaySummary(id: "last", date: date.addingTimeInterval(86_400 * 30),
                                                      characterCount: 20, peakCharactersPerSecond: 2, activeMinuteBuckets: 2),
                    ], timelineRange: "day", recentBuckets: [], applicationTimelines: [],
                    todayKeyCounts: [:], allTimeKeyCounts: [:]
                ),
                voiceStatistics: VoiceHistoryStatistics(
                    totalWordCount: voiceCount, totalDuration: 13_680, wordsPerMinute: 133, savedTime: 32_040
                ), environment: [:], isDebugBuild: false
            )
            .environment(\.locale, renderedLocale)
            .environment(\.layoutDirection, direction)
            .environment(\.colorScheme, arabic ? .dark : .light)
            .accentColor(.red)
        }
        let host = NSHostingView(rootView: content(count: 123_456, voiceCount: 30_540, renderedLocale: locale))
        host.sizingOptions = []
        let window = NSWindow(contentRect: CGRect(x: -100_000, y: -100_000, width: 560, height: 160),
                              styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: arabic ? .aqua : .darkAqua)
        window.contentView = host
        defer { window.contentView = nil; window.close() }
        func value(_ object: NSObject, _ key: String) -> Any? {
            object.responds(to: NSSelectorFromString(key)) ? object.value(forKey: key) : nil
        }
        func objects(_ object: NSObject) -> [NSObject] {
            [object] + (value(object, "accessibilityChildren") as? [NSObject] ?? []).flatMap(objects)
        }
        for (count, voiceCount) in [(Int64(123_456), 30_540), (654_321, 43_210)] {
            descendants(in: host).compactMap { $0 as? NSScrollView }.first?.contentView.scroll(to: .zero)
            host.rootView = content(count: count, voiceCount: voiceCount, renderedLocale: locale)
            for _ in 0..<8 {
                host.layoutSubtreeIfNeeded()
                await withCheckedContinuation { continuation in
                    DispatchQueue.main.async { continuation.resume() }
                }
            }
            let rendered = objects(host)
            let strings = rendered.compactMap { value($0, "accessibilityValue") as? String }
            #expect(strings.contains(count.formatted(.number)), "Refreshing the native document must expose updated keyboard counts")
            #expect(strings.contains { $0.compactMap(\.wholeNumberValue).map(String.init).joined() == String(voiceCount) },
                    "Refreshing the native document must expose updated voice counts")
            let scroll = try #require(descendants(in: host).compactMap { $0 as? NSScrollView }.first)
            let document = try #require(scroll.documentView)
            let first = try #require(rendered.first { value($0, "accessibilityValue") as? String == count.formatted(.number) }
                as? any NSAccessibilityElementProtocol)
            let documentFrame = window.convertToScreen(document.convert(document.bounds, to: nil))
            #expect((first.accessibilityFrame().midX > documentFrame.midX) == arabic,
                    "The first metric must keep the enclosing layout direction")
            let bitmap = try #require(document.bitmapImageRepForCachingDisplay(in: document.bounds))
            document.cacheDisplay(in: document.bounds, to: bitmap)
            var hasRed = false
            var hasPrimary = false
            appearancePixels: for y in 0..<min(bitmap.pixelsHigh, 160) {
                for x in 0..<bitmap.pixelsWide {
                    let color = try #require(bitmap.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB))
                    hasRed = hasRed || color.redComponent > color.greenComponent + 0.3
                    hasPrimary = hasPrimary || (color.alphaComponent > 0.5
                        && abs(color.redComponent - (arabic ? 1 : 0)) < 0.05)
                    if hasRed && hasPrimary { break appearancePixels }
                }
            }
            #expect(hasRed, "The native document must render the enclosing accent color")
            #expect(hasPrimary, "The explicit color scheme must override the opposite native appearance")
            let axisObject = try #require(rendered.first {
                value($0, "accessibilityRole") as? String == NSAccessibility.Role.unknown.rawValue
                    && (value($0, "accessibilityLabel") as? String)?.isEmpty == false
            })
            let axis = try #require(axisObject as? any NSAccessibilityElementProtocol)
            let axisFrame = document.convert(window.convertFromScreen(axis.accessibilityFrame()), from: nil)
            scroll.contentView.scroll(to: CGPoint(x: 0, y: axisFrame.midY - scroll.contentView.bounds.height / 2))
            scroll.reflectScrolledClipView(scroll.contentView)
            host.layoutSubtreeIfNeeded()
            #expect(document.visibleRect.contains(axisFrame), "The date axis must be visible before measuring locale rendering")
            let beforeLocaleChange = try #require(value(axisObject, "accessibilityLabel") as? String)
            host.rootView = content(count: count, voiceCount: voiceCount,
                                    renderedLocale: Locale(identifier: arabic ? "en_US" : "ar"))
            for _ in 0..<8 {
                host.layoutSubtreeIfNeeded()
                await withCheckedContinuation { continuation in
                    DispatchQueue.main.async { continuation.resume() }
                }
            }
            let afterLocaleChange = try #require(value(axisObject, "accessibilityLabel") as? String)
            #expect(afterLocaleChange != beforeLocaleChange,
                    "Changing only the enclosing locale must update the visible date axis's accessibility label")
        }
        #expect(!window.isVisible && !window.isKeyWindow)
    }

    @Test(arguments: ["", "Short preview", String(repeating: "Preview paragraph\n\n", count: 80)]) @MainActor
    func markdownPreviewScrollbarsStayThinForEmptyShortAndOverflowingDocuments(source: String) async throws {
        let webView = WKWebView(frame: CGRect(x: 0, y: 0, width: 320, height: 240))
        defer { webView.stopLoading() }
        let finished = XCTestExpectation(description: "The local Markdown preview finishes loading")
        let observation = webView.observe(\.isLoading, options: .new) { _, change in
            if change.newValue == false { finished.fulfill() }
        }
        defer { observation.invalidate() }
        let html = MarkdownHTMLRenderer.html(from: source)
        webView.loadHTMLString(html, baseURL: nil)
        try #require(await XCTWaiter.fulfillment(of: [finished], timeout: 10) == .completed)
        let width = try await webView.evaluateJavaScript("getComputedStyle(document.documentElement, '::-webkit-scrollbar').width")
        #expect(width as? String == "3px")
        _ = try await webView.evaluateJavaScript("window.scrollTo(0, 150)")
        #expect(try await webView.evaluateJavaScript("window.scrollY") as? Double == (source.count > 100 ? 150 : 0))
    }

    @Test @MainActor
    func thinScrollChromeDoesNotLockOntoUnrelatedSiblingScrollViewInSplitLayout() throws {
        let root = NSView(frame: NSRect(x: 0, y: 0, width: 400, height: 200))
        let sidebar = NSScrollView(frame: NSRect(x: 0, y: 0, width: 150, height: 200))
        sidebar.documentView = NSView(frame: NSRect(x: 0, y: 0, width: 150, height: 600))
        sidebar.verticalScroller = NSScroller()
        root.addSubview(sidebar)

        let rightPane = NSView(frame: NSRect(x: 150, y: 0, width: 250, height: 200))
        let host = ThinScrollChromeHost(visibleWhenScrollable: true, scrollerStyle: .legacy, softensEdges: true)
        host.frame = NSRect(x: 0, y: 0, width: 250, height: 200)
        rightPane.addSubview(host)
        root.addSubview(rightPane)

        // Before the right pane mounts its own NSScrollView, the host must not bind to the sidebar sibling.
        host.applyIfNeeded()
        #expect(!(sidebar.verticalScroller is ThinScroller))

        let transcript = NSScrollView(frame: NSRect(x: 0, y: 0, width: 250, height: 200))
        transcript.documentView = NSView(frame: NSRect(x: 0, y: 0, width: 250, height: 600))
        transcript.verticalScroller = NSScroller()
        rightPane.addSubview(transcript)

        host.applyIfNeeded()
        #expect(transcript.verticalScroller is ThinScroller)
        #expect(!(sidebar.verticalScroller is ThinScroller))
    }

    @Test @MainActor
    func thinScrollChromeAppliesSynchronouslyOnMountWithoutWaitingForAsyncTurn() throws {
        _ = NSApplication.shared
        let window = NSWindow(
            contentRect: NSRect(x: -10_000, y: -10_000, width: 200, height: 120),
            styleMask: .borderless, backing: .buffered, defer: false
        )
        window.isReleasedWhenClosed = false
        defer { window.contentView = nil; window.close() }

        let scroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: 200, height: 120))
        scroll.documentView = NSView(frame: NSRect(x: 0, y: 0, width: 200, height: 500))
        scroll.scrollerStyle = .overlay
        scroll.verticalScroller = NSScroller()
        window.contentView = scroll

        let host = ThinScrollChromeHost(visibleWhenScrollable: true, scrollerStyle: .legacy)
        scroll.documentView?.addSubview(host)

        // Must already be installed synchronously without draining DispatchQueue.main.async.
        #expect(scroll.verticalScroller is ThinScroller)
        #expect(scroll.scrollerStyle == .legacy)
    }

    @Test @MainActor
    func thinScrollChromeRestoresThinScrollerWhenPreferredStyleNotificationFires() async throws {
        _ = NSApplication.shared
        let window = NSWindow(
            contentRect: NSRect(x: -10_000, y: -10_000, width: 200, height: 120),
            styleMask: .borderless, backing: .buffered, defer: false
        )
        window.isReleasedWhenClosed = false
        defer { window.contentView = nil; window.close() }

        let scroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: 200, height: 120))
        scroll.documentView = NSView(frame: NSRect(x: 0, y: 0, width: 200, height: 500))
        scroll.scrollerStyle = .legacy
        window.contentView = scroll

        let host = ThinScrollChromeHost(visibleWhenScrollable: true, scrollerStyle: .legacy)
        scroll.documentView?.addSubview(host)
        try #require(scroll.verticalScroller is ThinScroller)

        scroll.verticalScroller = NSScroller()
        NotificationCenter.default.post(name: NSScroller.preferredScrollerStyleDidChangeNotification, object: nil)
        let deadline = ContinuousClock.now + .seconds(2)
        while !(scroll.verticalScroller is ThinScroller), ContinuousClock.now < deadline {
            await withCheckedContinuation { continuation in
                DispatchQueue.main.async { continuation.resume() }
            }
        }
        #expect(scroll.verticalScroller is ThinScroller)
        #expect(scroll.scrollerStyle == .legacy)
    }

    @Test @MainActor
    func thinScrollChromeInstallsOnBothScrollViewsInsideFlattenedHostingSplitView() async throws {
        _ = NSApplication.shared
        let window = NSWindow(
            contentRect: NSRect(x: -100_000, y: -100_000, width: 580, height: 220),
            styleMask: .borderless, backing: .buffered, defer: false
        )
        window.isReleasedWhenClosed = false
        defer { window.contentView = nil; window.close() }

        let splitView = HStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 6) {
                    ForEach(0..<30, id: \.self) { index in
                        Text("Sidebar \(index)").frame(maxWidth: .infinity, alignment: .leading).frame(height: 24)
                    }
                }
            }
            .scrollIndicators(.visible)
            .thinScrollChrome(softensEdges: true)
            .frame(width: 160)

            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(0..<30, id: \.self) { index in
                            Text("Message \(index) content").frame(maxWidth: .infinity, alignment: .leading).frame(height: 28).id(index)
                        }
                    }
                }
                .scrollIndicators(.visible)
                .thinScrollChrome(softensEdges: true)
                .onChange(of: 29, initial: true) { _, id in
                    proxy.scrollTo(id, anchor: .top)
                }
            }
            .frame(width: 420)
        }
        .frame(width: 580, height: 220)

        let host = NSHostingView(rootView: splitView)
        window.contentView = host
        for _ in 0..<10 {
            host.layoutSubtreeIfNeeded()
            await withCheckedContinuation { continuation in
                DispatchQueue.main.async { continuation.resume() }
            }
        }

        let scrollViews = descendants(in: host).compactMap { $0 as? NSScrollView }
        try #require(scrollViews.count == 2)
        for scroll in scrollViews {
            scroll.tile()
            #expect(scroll.scrollerStyle == .legacy)
            let scroller = try #require(scroll.verticalScroller as? ThinScroller)
            #expect(scroller.thinKnobRect.width == 3)
        }
    }

    @Test @MainActor
    func thinScrollChromeRebindsWhenHostResizesViaSetFrameSize() throws {
        let root = NSView(frame: NSRect(x: 0, y: 0, width: 400, height: 200))
        let sidebar = NSScrollView(frame: NSRect(x: 0, y: 0, width: 150, height: 200))
        sidebar.documentView = NSView(frame: NSRect(x: 0, y: 0, width: 150, height: 600))
        sidebar.verticalScroller = NSScroller()
        root.addSubview(sidebar)

        let rightPane = NSView(frame: NSRect(x: 150, y: 0, width: 250, height: 200))
        let host = ThinScrollChromeHost(visibleWhenScrollable: true, scrollerStyle: .legacy, softensEdges: true)
        host.frame = .zero
        rightPane.addSubview(host)
        root.addSubview(rightPane)

        let lateWrapper = NSView(frame: NSRect(x: 0, y: 0, width: 250, height: 200))
        let transcript = NSScrollView(frame: NSRect(x: 0, y: 0, width: 250, height: 200))
        transcript.documentView = NSView(frame: NSRect(x: 0, y: 0, width: 250, height: 600))
        transcript.verticalScroller = NSScroller()
        lateWrapper.addSubview(transcript)
        rightPane.addSubview(lateWrapper)
        #expect(!(transcript.verticalScroller is ThinScroller))

        // Resizing the hidden leaf view via setFrameSize must trigger discovery without an explicit applyIfNeeded call.
        host.setFrameSize(NSSize(width: 250, height: 200))
        #expect(transcript.verticalScroller is ThinScroller)
        #expect(!(sidebar.verticalScroller is ThinScroller))
    }

    @Test(arguments: [NSScroller.Style.legacy, .overlay]) @MainActor
    func layerBackedThinScrollerClipsNativeKnobSublayerToThreePointsAcrossStyles(style: NSScroller.Style) throws {
        _ = NSApplication.shared
        let window = NSWindow(
            contentRect: NSRect(x: -10_000, y: -10_000, width: 200, height: 120),
            styleMask: .borderless, backing: .buffered, defer: false
        )
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: .darkAqua)
        defer { window.contentView = nil; window.close() }

        let scroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: 200, height: 120))
        scroll.wantsLayer = true
        scroll.documentView = NSView(frame: NSRect(x: 0, y: 0, width: 200, height: 600))
        ThinScrollChrome.apply(to: scroll, scrollerStyle: style)
        let scroller = try #require(scroll.verticalScroller as? ThinScroller)
        scroller.wantsLayer = true
        window.contentView = scroll
        scroll.tile()
        scroll.contentView.scroll(to: CGPoint(x: 0, y: 120))
        scroll.reflectScrolledClipView(scroll.contentView)
        scroll.layoutSubtreeIfNeeded()
        scroll.displayIfNeeded()

        let layer = try #require(scroller.layer)
        let subs = try #require(layer.sublayers)
        try #require(subs.count >= 2)
        let trackMask = try #require(subs[0].mask as? CAShapeLayer)
        #expect(trackMask.path?.boundingBox.isEmpty == true)
        let knobMask = try #require(subs[1].mask as? CAShapeLayer)
        #expect(knobMask.path?.boundingBox.width == 3)

        // Overlay knobs start faded out until scrolled; force opacity so layer rendering verifies the clipped width.
        subs[1].opacity = 1
        let bitmap = try #require(NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: Int(scroller.bounds.width),
            pixelsHigh: Int(scroller.bounds.height),
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ))
        let context = try #require(NSGraphicsContext(bitmapImageRep: bitmap))
        layer.render(in: context.cgContext)

        var visibleColumns = Set<Int>()
        var visibleRows = Set<Int>()
        for y in 0..<bitmap.pixelsHigh {
            for x in 0..<bitmap.pixelsWide {
                if let color = bitmap.colorAt(x: x, y: y), color.alphaComponent > 0.05 {
                    visibleColumns.insert(x)
                    visibleRows.insert(y)
                }
            }
        }
        #expect(visibleColumns.count == 3, "Expected 3pt rendered knob for style \(style.rawValue), got \(visibleColumns.sorted())")
        #expect(visibleRows.count >= 10)
    }

    @Test @MainActor
    func nestedScrollChromeWaitsForBoundsInsteadOfBindingToOuterScrollView() async throws {
        _ = NSApplication.shared
        let window = NSWindow(
            contentRect: NSRect(x: -10_000, y: -10_000, width: 320, height: 220),
            styleMask: .borderless, backing: .buffered, defer: false
        )
        window.isReleasedWhenClosed = false
        defer { window.contentView = nil; window.close() }

        let outer = NSScrollView(frame: NSRect(x: 0, y: 0, width: 320, height: 220))
        outer.scrollerStyle = .overlay
        outer.verticalScroller = NSScroller()
        let outerDocument = NSView(frame: NSRect(x: 0, y: 0, width: 320, height: 500))
        outer.documentView = outerDocument

        let innerHost = NSHostingView(rootView: EmptyView())
        innerHost.frame = NSRect(x: 0, y: 0, width: 200, height: 180)
        let inner = NSScrollView(frame: NSRect(x: 0, y: 0, width: 200, height: 180))
        inner.scrollerStyle = .legacy
        inner.verticalScroller = NSScroller()
        inner.documentView = NSView(frame: NSRect(x: 0, y: 0, width: 200, height: 600))
        innerHost.addSubview(inner)

        let host = ThinScrollChromeHost(visibleWhenScrollable: true, scrollerStyle: .legacy)
        host.frame = .zero
        innerHost.addSubview(host)
        outerDocument.addSubview(innerHost)
        window.contentView = outer

        // Mounting at zero bounds inside a hosting container must not escape to the outer scroll view.
        host.applyIfNeeded()
        #expect(!(outer.verticalScroller is ThinScroller))
        #expect(outer.scrollerStyle == .overlay)

        host.setFrameSize(NSSize(width: 200, height: 180))
        #expect(inner.verticalScroller is ThinScroller)
        #expect(!(outer.verticalScroller is ThinScroller))
        #expect(outer.scrollerStyle == .overlay)

        inner.scrollerStyle = .overlay
        let deadline = ContinuousClock.now + .seconds(2)
        while inner.scrollerStyle != .legacy, ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(inner.scrollerStyle == .legacy)
        #expect(inner.verticalScroller is ThinScroller)
    }

    @MainActor
    private func descendants(in view: NSView) -> [NSView] {
        view.subviews.flatMap { [$0] + descendants(in: $0) }
    }
}
