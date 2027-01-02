import AppKit
import SwiftUI
import Testing
import ZislaCore
import ZislaKit

@testable import Zisla

@MainActor
@Suite(.serialized)
struct AudioToolsLayoutTests {
    @Test(arguments: [
        (CGFloat(560), false, false), (CGFloat(708), false, false), (CGFloat(708), true, false),
        (CGFloat(560), false, true), (CGFloat(708), false, true), (CGFloat(708), true, true),
    ], [AppLanguage.simplifiedChinese, .english, .arabic])
    func operationListFillsThePageAndScrollsIndependently(scenario: (width: CGFloat, search: Bool, reduceMotion: Bool),
                                                          language: AppLanguage) async throws {
        let (width, search, reduceMotion) = scenario
        let releaseAccessibility = EnhancedAccessibilityTestScope.acquire()
        defer { releaseAccessibility() }
        let previousArguments = UserDefaults.standard.volatileDomain(forName: UserDefaults.argumentDomain)
        var arguments = previousArguments
        arguments[AppLocalization.defaultsKey] = language.rawValue
        UserDefaults.standard.setVolatileDomain(arguments, forName: UserDefaults.argumentDomain)
        defer { UserDefaults.standard.setVolatileDomain(previousArguments, forName: UserDefaults.argumentDomain) }

        let target = search ? SettingsSearchAnchor.audioOperation(.generateTone).localized(locale: language.locale) : nil
        let host = NSHostingView(rootView: SettingsSearchScrollView(target: target, resetID: "", scrollsContent: false) {
            VStack(alignment: .leading, spacing: 22) {
                AppLocalizedText("音频工具")
                    .font(.system(size: 23, weight: .semibold))
                DeferredMount {
                    AudioToolsModuleView(initialOperation: search ? .generateTone : .convert)
                }
            }
            .padding(.horizontal, 26)
            .padding(.vertical, 24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .environment(\.locale, language.locale)
        .environment(\._accessibilityReduceMotion, reduceMotion)
        .environment(\.layoutDirection, language.isRightToLeft ? .rightToLeft : .leftToRight))
        host.sizingOptions = []
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: width, height: 580),
                              styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        defer { window.contentView = nil; window.close() }

        func settle() async {
            for _ in 0..<20 {
                host.layoutSubtreeIfNeeded()
                await withCheckedContinuation { continuation in
                    DispatchQueue.main.async { continuation.resume() }
                }
            }
        }
        await settle()
        let scrolls = descendants(in: host).compactMap { $0 as? NSScrollView }
        try #require(scrolls.count == 2,
                     "Only the audio operation list and configuration may scroll; the page must remain fixed")
        let scroll = try #require(scrolls.min { $0.frame.width < $1.frame.width })
        let configuration = try #require(scrolls.first { $0 !== scroll })
        let document = try #require(scroll.documentView)

        func frame(_ title: String, in coordinateView: NSView, role: NSAccessibility.Role) throws -> CGRect {
            let text = AppLocalization.string(title, language: language)
            let object = try #require(accessibilityObjects(host).first { object in
                value(object, "accessibilityRole") as? String == role.rawValue
                    && ["accessibilityLabel", "accessibilityValue"].contains { value(object, $0) as? String == text }
            }, "The audio page must expose \(text)")
            let element = try #require(object as? any NSAccessibilityElementProtocol)
            return coordinateView.convert(window.convertFromScreen(element.accessibilityFrame()), from: nil)
        }

        func operationFrames() throws -> [CGRect] {
            try AudioToolOperation.allCases.map { try frame($0.title, in: document, role: .button) }
        }
        let title = try frame("音频工具", in: host, role: .staticText)
        let exportButton = try frame("导出音频", in: host, role: .button)
        let list = host.convert(scroll.bounds, from: scroll)
        let expectedHeight = host.bounds.height - 48 - title.height - 22
        #expect(abs(list.height - expectedHeight) < 1,
                "The operation viewport must fill the available page height below its title")
        #expect(abs(configuration.frame.height - list.height) < 1,
                "Both columns must fit the same page height")
        let frames = try operationFrames()
        let last = try #require(frames.last)
        #expect(last.maxY <= document.bounds.maxY,
                "The operation document must include its final button after visual scaling: button=\(String(describing: last)), document=\(String(describing: document.bounds))")
        #expect(last.maxY > scroll.contentView.bounds.height,
                "The long operation list must scroll inside its viewport")
        #expect(zip(frames, frames.dropFirst()).allSatisfy { $0.maxY <= $1.minY },
                "Every operation must remain ordered without overlapping")
        if search {
            #expect(last.minY >= scroll.contentView.bounds.minY && last.maxY <= scroll.contentView.bounds.maxY,
                    "Searching for the last operation must reveal it inside the operation list: button=\(String(describing: last)), viewport=\(String(describing: scroll.contentView.bounds))")
        }

        let configurationOffset = configuration.contentView.bounds.origin
        scroll.contentView.scroll(to: CGPoint(x: 0, y: document.frame.height - scroll.contentView.bounds.height))
        scroll.reflectScrolledClipView(scroll.contentView)
        await settle()
        let bottom = try #require(try operationFrames().last)
        #expect(bottom.minY >= scroll.contentView.bounds.minY && bottom.maxY <= scroll.contentView.bounds.maxY,
                "Scrolling the operation list must reveal its last button in full: button=\(String(describing: bottom)), viewport=\(String(describing: scroll.contentView.bounds))")
        #expect(configuration.contentView.bounds.origin == configurationOffset,
                "Scrolling the operation list must preserve the configuration scroll position")
        #expect(try frame("音频工具", in: host, role: .staticText) == title)
        #expect(try frame("导出音频", in: host, role: .button) == exportButton,
                "Scrolling operations must leave the title and export controls in place")

        window.setContentSize(NSSize(width: width, height: 260))
        await settle()
        #expect(abs(scroll.frame.height - (expectedHeight - 320)) < 1,
                "The operation viewport must shrink with the page without keeping a fixed height")
        scroll.contentView.scroll(to: CGPoint(x: 0, y: document.frame.height - scroll.contentView.bounds.height))
        scroll.reflectScrolledClipView(scroll.contentView)
        await settle()
        let resizedBottom = try #require(try operationFrames().last)
        #expect(resizedBottom.minY >= scroll.contentView.bounds.minY && resizedBottom.maxY <= scroll.contentView.bounds.maxY,
                "The final operation must remain fully visible after shrinking the page")
        let configurationDocument = try #require(configuration.documentView)
        try #require(configurationDocument.frame.height > configuration.contentView.bounds.height,
                     "The smaller page must require scrolling configuration content")
        #expect(configuration.hasVerticalScroller && configuration.verticalScroller?.isHidden == false,
                "Overflowing configuration must expose its scrollbar")
        let listOffset = scroll.contentView.bounds.origin
        configuration.contentView.scroll(to: CGPoint(x: 0,
                                                     y: configurationDocument.frame.height - configuration.contentView.bounds.height))
        configuration.reflectScrolledClipView(configuration.contentView)
        await settle()
        let exportFrame = try frame("导出音频", in: configurationDocument, role: .button)
        #expect(exportFrame.minY >= configuration.contentView.bounds.minY
            && exportFrame.maxY <= configuration.contentView.bounds.maxY,
            "Scrolling configuration must reveal the export action inside the page")
        #expect(scroll.contentView.bounds.origin == listOffset,
                "Scrolling configuration must preserve the operation list position")
        #expect(try frame("音频工具", in: host, role: .staticText) == title)
        #expect(!window.isVisible, "Layout tests must not display a window")
    }

    @Test(arguments: [false, true])
    func operationLabelsScaleAtScrollEdgesUnlessMotionIsReduced(reduceMotion: Bool) async throws {
        struct Operation: Identifiable, Equatable { let id: Int }
        let operations = (0..<25).map(Operation.init)
        let label = "MMMMMMMMMM"
        let releaseAccessibility = EnhancedAccessibilityTestScope.acquire()
        defer { releaseAccessibility() }
        let host = NSHostingView(rootView: ToolOperationSidebarList(
            items: operations,
            selection: operations[0],
            title: { $0.id == 12 ? label : "" },
            symbol: { _ in "circle.fill" },
            scrollable: true,
            onSelect: { _ in }
        )
        .background(.black)
        // Keep the edge fade from changing which label pixels pass the brightness threshold.
        .environment(\.islandVisualStyle, .transparent)
        .environment(\._accessibilityReduceTransparency, false)
        .environment(\._accessibilityReduceMotion, reduceMotion)
        .environment(\.colorScheme, .dark))
        host.sizingOptions = []
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 184, height: 300),
                              styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        defer { window.contentView = nil; window.close() }
        await settle(host)

        let scroll = try #require(descendants(in: host).compactMap { $0 as? NSScrollView }.first)
        let document = try #require(scroll.documentView)
        let object = try #require(accessibilityObjects(host).first {
            value($0, "accessibilityRole") as? String == NSAccessibility.Role.button.rawValue
                && value($0, "accessibilityLabel") as? String == label
        })
        let element = try #require(object as? any NSAccessibilityElementProtocol)
        let frame = document.convert(window.convertFromScreen(element.accessibilityFrame()), from: nil)
        let height = scroll.contentView.bounds.height

        func renderedLabelWidth(centerY: CGFloat) async throws -> CGFloat {
            scroll.contentView.scroll(to: CGPoint(x: 0, y: frame.midY - centerY))
            scroll.reflectScrolledClipView(scroll.contentView)
            await settle(host)
            let bitmap = try cachedBitmap(for: host)
            host.cacheDisplay(in: host.bounds, to: bitmap)
            let scale = CGFloat(bitmap.pixelsWide) / host.bounds.width
            // Between the symbols and the scroller, only the fixture label contributes bright pixels.
            let columns = (Int(40 * scale)..<Int(165 * scale)).filter { x in
                for y in 0..<bitmap.pixelsHigh {
                    if let color = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB), color.redComponent > 0.5 {
                        return true
                    }
                }
                return false
            }
            let first = try #require(columns.first, "The fixture label must be rendered")
            let last = try #require(columns.last)
            return CGFloat(last - first + 1) / scale
        }

        let middle = try await renderedLabelWidth(centerY: height / 2)
        let top = try await renderedLabelWidth(centerY: 24)
        let bottom = try await renderedLabelWidth(centerY: height - 24)
        let backAtMiddle = try await renderedLabelWidth(centerY: height / 2)
        #expect(abs(backAtMiddle - middle) <= 1, "Returning to the same scroll position must restore the label size")
        if reduceMotion {
            #expect(abs(top - middle) <= 2 && abs(bottom - middle) <= 2,
                    "Reduce Motion must keep the label at its resting size")
        } else {
            #expect(top < middle - 3, "The label must noticeably shrink near the top of the list")
            #expect(bottom > middle + 3, "The label must noticeably grow near the bottom of the list")
        }
        #expect(!window.isVisible)
    }

    private func cachedBitmap(for view: NSView) throws -> NSBitmapImageRep {
        try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
    }

    private func settle(_ host: NSView) async {
        for _ in 0..<20 {
            host.layoutSubtreeIfNeeded()
            await withCheckedContinuation { continuation in
                DispatchQueue.main.async { continuation.resume() }
            }
        }
    }

    private func descendants(in view: NSView) -> [NSView] {
        view.subviews.flatMap { [$0] + descendants(in: $0) }
    }

    private func value(_ object: NSObject, _ key: String) -> Any? {
        object.responds(to: NSSelectorFromString(key)) ? object.value(forKey: key) : nil
    }

    private func accessibilityObjects(_ object: NSObject) -> [NSObject] {
        [object] + (value(object, "accessibilityChildren") as? [NSObject] ?? []).flatMap(accessibilityObjects)
    }
}
