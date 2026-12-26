import AppKit
import SwiftUI
import Testing
import ZislaCore

@testable import Zisla
@testable import ZislaKit

@MainActor
@Suite(.serialized)
struct SettingsSplitViewTests {
    @Test
    func nativeToolbarSeparatesSidebarAndDetailControls() async throws {
        let fixture = Fixture()
        defer { fixture.close() }
        await fixture.layout()
        let split = try fixture.controller()
        let toolbar = try #require(fixture.window.toolbar)
        #expect(toolbar.items.map(\.itemIdentifier) == [
            .flexibleSpace, SettingsSplitViewController.sidebarIdentifier,
            .sidebarTrackingSeparator, SettingsSplitViewController.navigationIdentifier, .flexibleSpace,
        ])
        let separator = try #require(toolbar.items[2] as? NSTrackingSeparatorToolbarItem)
        #expect(separator.splitView === split.splitView)
        #expect(separator.dividerIndex == 0)
        #expect(split.splitView.isVertical)
        #expect(split.splitViewItems.allSatisfy { $0.titlebarSeparatorStyle == .none },
                "Both settings panes must meet the toolbar without a hard titlebar rule")
        #expect(fixture.window.titlebarSeparatorStyle == .none)
        #expect(split.splitViewItems[0].behavior == .sidebar)
        let navigation = try fixture.navigationButtons()
        #expect(navigation.back.bezelStyle == .texturedRounded)
        #expect(navigation.forward.bezelStyle == .texturedRounded)
        #expect(navigation.back.accessibilityIdentifier() == "settings-history-back")
        #expect(navigation.forward.accessibilityIdentifier() == "settings-history-forward")
        #expect(!fixture.window.isVisible)
    }

    @Test(arguments: [AppLanguage.english, .arabic])
    func sidebarListScrollsVerticallyWithoutHorizontalMovement(language: AppLanguage) async throws {
        let fixture = Fixture()
        defer { fixture.close() }
        fixture.state.language = language
        fixture.state.isEnabled = true
        await fixture.layout()

        let split = try fixture.controller()
        let view = split.splitViewItems[0].viewController.view
        let scroll = try #require(fixture.descendants(in: view).compactMap { $0 as? NSScrollView }.first)
        let clip = scroll.contentView
        let initialWidth = view.frame.width
        for widenSidebar in [false, true] {
            if widenSidebar {
                split.splitView.setPosition(initialWidth + 80, ofDividerAt: 0)
                await fixture.layout()
                #expect(view.frame.width > initialWidth)
            }
            let origin = clip.bounds.origin
            for deltaX: CGFloat in [-60, 60] {
                let target = clip.constrainBoundsRect(clip.bounds.offsetBy(dx: deltaX, dy: 60))
                clip.scroll(to: target.origin)
                scroll.reflectScrolledClipView(clip)
                #expect(clip.bounds.minX == origin.x)
            }
            #expect(clip.bounds.minY > origin.y)
            #expect(scroll.horizontalScrollElasticity != .allowed)
        }
    }

    @Test(arguments: [false, true])
    func sidebarFirstScrollScalesGraduallyFromFullWidth(reduceMotion: Bool) async throws {
        let fixture = Fixture()
        defer { fixture.close() }
        fixture.host.rootView = AnyView(ScrollView {
            VStack(spacing: 0) {
                Color.clear.frame(height: 25)
                Color.black.frame(height: 38).settingsScrollTopRecede(topZone: 64, bottomZone: 68)
                Color.clear.frame(height: 500)
            }
            .coordinateSpace(name: SettingsScrollTopRecede.sidebarContentSpace)
        }
        .frame(width: 400, height: 200)
        .background(.white)
        .environment(\.settingsScrollTopRecedeEnabled, true)
        .environment(\._accessibilityReduceMotion, reduceMotion))
        await fixture.layout()
        let scroll = try #require(fixture.descendants(in: fixture.host.view).compactMap { $0 as? NSScrollView }.first)
        let bitmap = try #require(scroll.bitmapImageRepForCachingDisplay(in: scroll.bounds))
        let scale = CGFloat(bitmap.pixelsWide) / scroll.bounds.width
        let top = -scroll.contentInsets.top
        for offset: CGFloat in [0, 2, 24, 0] {
            scroll.contentView.scroll(to: CGPoint(x: 0, y: top + offset))
            scroll.reflectScrolledClipView(scroll.contentView)
            await fixture.layout()
            #expect(scroll.contentView.bounds.minY == top + offset)
            scroll.cacheDisplay(in: scroll.bounds, to: bitmap)
            let rowCenter = Int((44 - scroll.contentView.bounds.minY) * scale)
            let edge = try #require((0..<bitmap.pixelsWide).first { column in
                guard let color = bitmap.colorAt(x: column, y: rowCenter)?.usingColorSpace(.sRGB) else { return false }
                return color.alphaComponent > 0.5 && color.redComponent < 0.5
            })
            let inset = CGFloat(edge) / scale
            if offset == 24 && !reduceMotion {
                #expect(inset > 3, "The first row must still recede as it approaches the top")
            } else {
                #expect(inset <= 1, "The first two points of scrolling must not cause a jump, including after returning to the top")
            }
        }
    }

    @Test
    func removingSidebarReleasesItsDocumentWidthConstraintAndPendingUpdates() async throws {
        let fixture = Fixture()
        defer { fixture.close() }
        fixture.host.view.layoutSubtreeIfNeeded()
        let sidebar = try fixture.controller().splitViewItems[0].viewController.view
        let scroll = try #require(fixture.descendants(in: sidebar).compactMap { $0 as? NSScrollView }.first)
        let document = try #require(scroll.documentView)
        let clip = scroll.contentView
        let originalMaskTranslation = document.translatesAutoresizingMaskIntoConstraints
        await fixture.layout()
        let widthConstraint = try #require(clip.constraints.first {
            $0.firstItem === document && $0.secondItem === clip
                && $0.firstAttribute == .width && $0.secondAttribute == .width
        })
        #expect(widthConstraint.isActive)
        #expect(!document.translatesAutoresizingMaskIntoConstraints)

        fixture.input.select(.features)
        fixture.host.view.layoutSubtreeIfNeeded()
        fixture.host.rootView = AnyView(EmptyView())
        await fixture.layout()
        #expect(!widthConstraint.isActive, "Removing settings must release the sidebar's width constraint")
        #expect(document.translatesAutoresizingMaskIntoConstraints == originalMaskTranslation)

        fixture.host.rootView = AnyView(Page(input: fixture.input, state: fixture.state))
        await fixture.layout()
        #expect(!widthConstraint.isActive, "An old queued update must not reclaim a detached document")
        let replacementSidebar = try fixture.controller().splitViewItems[0].viewController.view
        let replacementScroll = try #require(fixture.descendants(in: replacementSidebar).compactMap { $0 as? NSScrollView }.first)
        #expect(replacementScroll !== scroll)
        #expect(!fixture.window.isVisible)
    }

    @Test
    func nativeHistoryButtonsRestoreSearchAnchorsAndVoicePagesAndSkipDisabledFeatures() async throws {
        let fixture = Fixture()
        defer { fixture.close() }
        await fixture.layout()
        let buttons = try fixture.navigationButtons()
        fixture.input.settingsQuery = "PDF"
        #expect(!buttons.back.isEnabled && !buttons.forward.isEnabled)
        buttons.back.performClick(nil)
        #expect(fixture.input.settingsQuery == "PDF")

        fixture.input.select(.voice, searchTarget: .group("本地模型"))
        fixture.input.voicePage = .history
        fixture.input.select(.features)
        await fixture.layout()
        #expect(buttons.back.isEnabled && !buttons.forward.isEnabled)
        buttons.back.performClick(nil)
        await fixture.layout()
        #expect(fixture.input.selection == .voice)
        #expect(fixture.input.voicePage == .history)
        #expect(fixture.input.searchTarget == nil)
        #expect(buttons.forward.isEnabled)
        buttons.back.performClick(nil)
        await fixture.layout()
        #expect(fixture.input.voicePage == .settings)
        #expect(fixture.input.searchTarget == .group("本地模型"))

        fixture.state.settings.voiceInputEnabled = false
        await fixture.layout()
        buttons.back.performClick(nil)
        await fixture.layout()
        #expect(fixture.input.selection == .general)
        #expect(!buttons.back.isEnabled && buttons.forward.isEnabled)
        buttons.forward.performClick(nil)
        await fixture.layout()
        #expect(fixture.input.selection == .features)
        #expect(!buttons.forward.isEnabled)
    }

    @Test
    func nativeCollapseExpandsDetailAndPreservesSharedInputs() async throws {
        let fixture = Fixture()
        defer { fixture.close() }
        fixture.input.select(.voice)
        fixture.input.voicePage = .history
        fixture.input.settingsQuery = "语音"
        fixture.input.weatherQuery = "上海"
        await fixture.layout()
        let split = try fixture.controller()
        let sidebar = split.splitViewItems[0]
        let originalSidebarWidth = sidebar.viewController.view.frame.width
        #expect(abs(originalSidebarWidth - 250) < 1)
        let originalDetailWidth = split.splitViewItems[1].viewController.view.frame.width
        let originalWindowFrame = fixture.window.frame
        let toggle = try #require(fixture.window.toolbar?.items.first {
            $0.itemIdentifier == SettingsSplitViewController.sidebarIdentifier
        })
        #expect(toggle.target as? NSSplitViewController === split)
        let action = try #require(toggle.action)
        await withCheckedContinuation { continuation in
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0
                #expect(NSApp.sendAction(action, to: toggle.target, from: toggle))
            } completionHandler: {
                continuation.resume()
            }
        }
        await fixture.layout()
        #expect(!fixture.input.isSidebarVisible)
        #expect(split.splitViewItems[1].viewController.view.frame.width > originalDetailWidth + 200)
        #expect(fixture.window.frame == originalWindowFrame)
        #expect(fixture.input.selection == .voice && fixture.input.voicePage == .history)
        #expect(fixture.input.settingsQuery == "语音" && fixture.input.weatherQuery == "上海")

        fixture.input.isSidebarVisible = true
        await fixture.layout()
        #expect(!sidebar.isCollapsed)
        #expect(abs(sidebar.viewController.view.frame.width - originalSidebarWidth) < 1)
        #expect(fixture.input.settingsQuery == "语音")
        let buttons = try fixture.navigationButtons()
        buttons.back.performClick(nil)
        await fixture.layout()
        #expect(fixture.input.voicePage == .settings)
        #expect(fixture.input.weatherQuery == "上海")
    }

    @Test
    func toolbarAndBothHostingPanesRefreshAllLanguageAndAccessibilityEnvironments() async throws {
        let fixture = Fixture()
        defer { fixture.close() }
        #expect(AppLanguage.allCases.count == 17)
        for language in AppLanguage.allCases {
            fixture.state.language = language
            await fixture.layout()
            let toolbar = try #require(fixture.window.toolbar)
            let toggle = try #require(toolbar.items.first {
                $0.itemIdentifier == SettingsSplitViewController.sidebarIdentifier
            })
            let buttons = try fixture.navigationButtons()
            let table = try #require(NSDictionary(contentsOf: Self.packageRoot.appendingPathComponent(
                "Resources/Localization/\(language.rawValue).lproj/Localizable.strings"
            )) as? [String: String])
            for key in ["隐藏侧边栏", "显示侧边栏", "后退", "前进", "设置", "zisla 设置"] {
                #expect(!(try #require(table[key])).isEmpty, "Missing toolbar translation: \(language.rawValue)/\(key)")
            }
            #expect(toggle.label == table["隐藏侧边栏"])
            #expect(toggle.toolTip == table["隐藏侧边栏"])
            #expect(buttons.back.toolTip == table["后退"])
            #expect(buttons.back.accessibilityLabel() == table["后退"])
            #expect(buttons.forward.accessibilityLabel() == table["前进"])
            #expect(fixture.window.title == table["zisla 设置"])
            let split = try fixture.controller()
            let probe = try #require(fixture.descendants(in: split.splitViewItems[1].viewController.view)
                .compactMap { $0 as? EnvironmentProbe }.first)
            #expect(probe.locale == language.locale)
            #expect(probe.direction == (language.isRightToLeft ? .rightToLeft : .leftToRight))
            #expect(probe.colorScheme == .dark && probe.isEnabled == false)
            #expect(probe.reduceMotion == NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
            let field = try #require(fixture.descendants(in: split.splitViewItems[0].viewController.view)
                .compactMap { $0 as? NSTextField }.first)
            #expect(field.placeholderString == AppLocalization.string("搜索设置", language: language))
            split.splitViewItems[0].isCollapsed = true
            await fixture.layout()
            #expect(toggle.label == table["显示侧边栏"])
            fixture.input.isSidebarVisible = true
        }
    }

    @Test(arguments: [ColorScheme.light, .dark], [SettingsSection.general, .keyboardSound])
    func productionSidebarShowsOverflowScrollerWithoutOverlappingRowsAndHidesItWhenContentFits(
        colorScheme: ColorScheme, selection: SettingsSection
    ) async throws {
        let fixture = Fixture()
        defer { fixture.close() }
        fixture.input.select(selection)
        fixture.state.height = selection == .keyboardSound ? 1100 : 500
        fixture.state.colorScheme = colorScheme
        fixture.state.isEnabled = true
        await fixture.layout()
        let split = try fixture.controller()
        let sidebarHost = split.splitViewItems[0].viewController.view
        let scroll = try #require(fixture.descendants(in: sidebarHost).compactMap { $0 as? NSScrollView }.first)
        let scroller = try #require(scroll.verticalScroller as? ThinScroller)
        #expect(scroll.scrollerStyle == .legacy)
        #expect(scroller.knobProportion > 0 && scroller.knobProportion < 1)
        #expect(!scroller.isHidden && scroller.alphaValue > 0.99,
                "An overflowing sidebar must show its scrollbar before pointer interaction")
        let knob = scroller.rect(for: .knob)
        let hitPoint = scroller.convert(NSPoint(x: knob.midX, y: knob.midY), to: nil)
        #expect(scroller.testPart(hitPoint) == .knob,
                "The visible scrollbar must be operable before clicking or scrolling")
        if selection == .keyboardSound {
            let document = try #require(scroll.documentView)
            scroll.contentView.scroll(to: CGPoint(x: 0, y: max(0, document.bounds.height - scroll.contentView.bounds.height)))
            scroll.reflectScrolledClipView(scroll.contentView)
            await fixture.layout()
            #expect(!scroller.isHidden && scroller.alphaValue > 0.99,
                    "Scrolling the sidebar must keep its scrollbar visible")
        }
        let scrollFrame = scroll.convert(scroll.bounds, to: sidebarHost)
        #expect(abs(sidebarHost.bounds.maxX - scrollFrame.maxX) <= 1,
                "The sidebar scroll view must flush to the trailing edge without extra gutter whitespace")
        let bitmap = try #require(sidebarHost.bitmapImageRepForCachingDisplay(in: sidebarHost.bounds))
        sidebarHost.cacheDisplay(in: sidebarHost.bounds, to: bitmap)
        let scale = CGFloat(bitmap.pixelsWide) / sidebarHost.bounds.width
        var fullWidthBlueRows = 0
        var accentTitlePixels = 0
        for y in 0..<bitmap.pixelsHigh {
            var blueColumns = [Int]()
            for x in 0..<bitmap.pixelsWide {
                let color = try #require(bitmap.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB))
                if color.blueComponent > color.redComponent + 0.03,
                   color.blueComponent > color.greenComponent + 0.02 {
                    blueColumns.append(x)
                }
                if x >= Int(56 * scale), x < Int(160 * scale),
                   color.blueComponent > color.redComponent + 0.3,
                   color.blueComponent > color.greenComponent + 0.2 {
                    accentTitlePixels += 1
                }
            }
            if let first = blueColumns.first, let last = blueColumns.last,
               CGFloat(last - first) > sidebarHost.bounds.width * scale * 0.7 {
                fullWidthBlueRows += 1
            }
        }
        #expect(fullWidthBlueRows == 0, "Selected sidebar rows must stay transparent without a blue fill across the row")
        var categoryColorPixels = 0
        for y in 0..<bitmap.pixelsHigh {
            for x in Int(22 * scale)..<Int(44 * scale) {
                let color = try #require(bitmap.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB))
                if color.redComponent > color.blueComponent + 0.08 || color.greenComponent > color.blueComponent + 0.08 {
                    categoryColorPixels += 1
                }
            }
        }
        #expect(accentTitlePixels > 10, "The selected title must render the blue accent color")
        #expect(categoryColorPixels > 10, "Unselected category icons must include colors beyond the blue accent")

        fixture.state.settings.keyboardEnabled = false
        fixture.state.settings.clipboardAssistantEnabled = false
        fixture.state.settings.screenshotEnabled = false
        fixture.state.settings.pdfToolsEnabled = false
        fixture.state.settings.imageToolsEnabled = false
        fixture.state.settings.audioToolsEnabled = false
        fixture.state.settings.mediaEnabled = false
        fixture.state.settings.systemMonitorEnabled = false
        fixture.state.settings.lockScreenInfoEnabled = false
        fixture.state.settings.sideNoticesEnabled = false
        fixture.state.settings.mailEnabled = false
        fixture.state.settings.aiProgressEnabled = false
        fixture.state.settings.voiceInputEnabled = false
        fixture.state.settings.petEnabled = false
        fixture.state.settings.downloaderEnabled = false
        fixture.state.settings.weatherEnabled = false
        fixture.state.settings.updateChecksEnabled = false
        fixture.state.settings.recommendedToolsEnabled = false
        fixture.state.height = 900
        await fixture.layout()
        #expect(scroller.isHidden, "A short sidebar must not keep an empty scroll track")
        #expect(!fixture.window.isVisible)
    }

    @Test(arguments: [AppLanguage.simplifiedChinese, .english, .arabic])
    func productionSidebarHidesEmptyGroupsAndKeepsTheAboutHeading(language: AppLanguage) async throws {
        let releaseAccessibility = EnhancedAccessibilityTestScope.acquire()
        defer { releaseAccessibility() }
        let input = SettingsInput()
        var settings = FeatureSettings.default
        settings.keyboardEnabled = false
        settings.clipboardAssistantEnabled = false
        settings.screenshotEnabled = false
        settings.screenRecordingEnabled = false
        settings.pdfToolsEnabled = false
        settings.imageToolsEnabled = false
        settings.audioToolsEnabled = false
        settings.mediaEnabled = false
        settings.systemMonitorEnabled = false
        settings.lockScreenInfoEnabled = false
        settings.sideNoticesEnabled = false
        settings.mailEnabled = false
        settings.aiProgressEnabled = false
        settings.voiceInputEnabled = false
        settings.petEnabled = false
        settings.downloaderEnabled = false
        settings.weatherEnabled = false
        settings.updateChecksEnabled = false
        settings.recommendedToolsEnabled = false
        let titles = ["基础功能", "信息", "工具", "截图与录屏", "AI 与语音", "声音", "其他", "权限", "关于"]
        let localizedTitles = Set(titles.map { AppLocalization.string($0, locale: language.locale) })
        let sidebarHost = NSHostingView(rootView: AnyView(EmptyView()))
        let sidebarWindow = NSWindow(contentRect: NSRect(x: 20_000, y: 100, width: 250, height: 1_200),
                                     styleMask: .borderless, backing: .buffered, defer: false)
        sidebarWindow.isReleasedWhenClosed = false
        sidebarHost.sizingOptions = []
        sidebarWindow.contentView = sidebarHost
        defer { sidebarWindow.close() }

        func expectHeadings(_ keys: [String]) async throws {
            sidebarHost.rootView = AnyView(SidebarPage(input: input, settings: settings)
                .environment(\.locale, language.locale)
                .environment(\.layoutDirection, language.isRightToLeft ? .rightToLeft : .leftToRight))
            for _ in 0..<3 {
                sidebarHost.layoutSubtreeIfNeeded()
                sidebarHost.displayIfNeeded()
                await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
            }
            var values = Set<String>()
            func visit(_ object: NSObject) {
                for key in ["accessibilityLabel", "accessibilityValue"] {
                    if object.responds(to: NSSelectorFromString(key)), let text = object.value(forKey: key) as? String {
                        values.insert(text)
                    }
                }
                if object.responds(to: NSSelectorFromString("accessibilityChildren")) {
                    for child in object.value(forKey: "accessibilityChildren") as? [NSObject] ?? [] {
                        visit(child)
                    }
                }
            }
            visit(sidebarHost)
            #expect(values.intersection(localizedTitles)
                == Set(keys.map { AppLocalization.string($0, locale: language.locale) }),
                "Only groups with enabled pages should render a heading")
            #expect(!sidebarWindow.isVisible)
        }

        try await expectHeadings(["基础功能", "信息", "其他", "权限"])
        settings.pdfToolsEnabled = true
        try await expectHeadings(["基础功能", "信息", "工具", "其他", "权限"])
        settings.pdfToolsEnabled = false
        settings.screenshotEnabled = true
        try await expectHeadings(["基础功能", "信息", "截图与录屏", "其他", "权限"])
        settings.screenshotEnabled = false
        settings.screenRecordingEnabled = true
        try await expectHeadings(["基础功能", "信息", "截图与录屏", "其他", "权限"])
        settings.screenRecordingEnabled = false
        settings.updateChecksEnabled = true
        try await expectHeadings(["基础功能", "信息", "其他", "权限", "关于"])
        settings.recommendedToolsEnabled = true
        try await expectHeadings(["基础功能", "信息", "其他", "权限", "关于"])
        settings.updateChecksEnabled = false
        try await expectHeadings(["基础功能", "信息", "其他", "权限"])
        settings.recommendedToolsEnabled = false
        try await expectHeadings(["基础功能", "信息", "其他", "权限"])
    }

    private struct SidebarPage: View {
        @ObservedObject var input: SettingsInput
        let settings: FeatureSettings
        @FocusState private var searchFocused: Bool

        var body: some View {
            SettingsSidebar(input: input, settings: settings, appVersion: "1.0", settingsSearchFieldFocused: $searchFocused,
                            onSelect: { input.select($0) }, onSubmitSearch: {})
        }
    }

    @Test
    func reparentingAndRemovingTheSplitReleasesOwnedToolbarWithoutClearingAnotherToolbar() async throws {
        let fixture = Fixture()
        defer { fixture.close() }
        await fixture.layout()
        weak var split = try fixture.controller()
        let firstWindow = fixture.window
        let oldToolbar = try #require(firstWindow.toolbar)
        firstWindow.contentViewController = nil
        #expect(firstWindow.toolbar == nil)
        let nextWindow = Fixture.makeWindow()
        nextWindow.contentViewController = fixture.host
        nextWindow.setContentSize(NSSize(width: 960, height: fixture.state.height))
        fixture.window = nextWindow
        defer { firstWindow.close() }
        await fixture.layout()
        #expect(nextWindow.toolbar === oldToolbar)
        #expect(try fixture.controller() === split)

        let replacement = NSToolbar(identifier: "external-test-toolbar")
        nextWindow.toolbar = replacement
        fixture.host.rootView = AnyView(EmptyView())
        await fixture.layout()
        #expect(nextWindow.toolbar === replacement, "Removing settings must not erase another owner's toolbar")
        #expect(split == nil, "The split controller and tracking separator must not form a retain cycle")
        #expect(!firstWindow.isVisible && !nextWindow.isVisible)
    }

    @Test
    func collapsedSettingsScrollPreservesLiquidGlassControlsAndScrolling() async throws {
        let suiteName = "SettingsSplitViewTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let settingsStore = FeatureSettingsStore(defaults: defaults, persistenceDelay: .seconds(60))
        settingsStore.settings.islandVisualStyle = .transparent
        settingsStore.settings.islandControlStyle = .skeuomorphic
        let input = SettingsInput()
        let window = Fixture.makeWindow()
        window.setContentSize(NSSize(width: 960, height: 520))
        let host = NSHostingController(rootView: AnyView(
            GlassScrollTestPage(input: input, settingsStore: settingsStore)
                .environment(\._accessibilityReduceTransparency, false)
        ))
        window.contentViewController = host
        defer {
            window.contentViewController = nil
            window.close()
        }

        func drain() async {
            for _ in 0..<20 {
                host.view.layoutSubtreeIfNeeded()
                host.view.displayIfNeeded()
                for scroll in descendants(in: host.view).compactMap({ $0 as? NSScrollView }) {
                    scroll.tile()
                    scroll.reflectScrolledClipView(scroll.contentView)
                }
                await withCheckedContinuation { continuation in
                    DispatchQueue.main.async { continuation.resume() }
                }
            }
        }
        func descendants(in root: NSView) -> [NSView] {
            var result = [root]
            var index = 0
            while index < result.count {
                result.append(contentsOf: result[index].subviews)
                index += 1
            }
            return result
        }
        func hasLayerClass(_ substring: String, in root: NSView) -> Bool {
            var stack: [CALayer] = root.layer.map { [$0] } ?? []
            while let layer = stack.popLast() {
                if String(describing: type(of: layer)).contains(substring) {
                    return true
                }
                if let sublayers = layer.sublayers {
                    stack.append(contentsOf: sublayers)
                }
            }
            return root.subviews.contains { hasLayerClass(substring, in: $0) }
        }

        await drain()
        let splitControllers = descendants(in: host.view).compactMap {
            ($0 as? NSSplitView)?.delegate as? SettingsSplitViewController
        }
        let split = try #require(splitControllers.first)
        let originalDetailWidth = split.splitViewItems[1].viewController.view.frame.width
        let toggle = try #require(window.toolbar?.items.first {
            $0.itemIdentifier == SettingsSplitViewController.sidebarIdentifier
        })
        let action = try #require(toggle.action)
        await withCheckedContinuation { continuation in
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0
                #expect(NSApp.sendAction(action, to: toggle.target, from: toggle))
            } completionHandler: {
                continuation.resume()
            }
        }
        await drain()

        #expect(split.splitViewItems[0].isCollapsed)
        #expect(!input.isSidebarVisible)
        let detailView = split.splitViewItems[1].viewController.view
        #expect(detailView.frame.width > originalDetailWidth + 200)

        let detailScrolls = descendants(in: detailView).compactMap { $0 as? NSScrollView }
        let scroll = try #require(detailScrolls.first)
        let document = try #require(scroll.documentView)
        let scroller = try #require(scroll.verticalScroller as? ThinScroller)
        #expect(document.frame.height > scroll.contentView.bounds.height)
        #expect(scroller.knobProportion > 0 && scroller.knobProportion < 1)

        if #available(macOS 26, *) {
            #expect(hasLayerClass("CABackdropLayer", in: detailView),
                    "Liquid Glass controls must keep native backdrop layers when visual style is transparent")
            #expect(hasLayerClass("CASDFLayer", in: detailView),
                    "Liquid Glass controls must keep native SDF glass layers when visual style is transparent")
            #expect(!scroll.subviews.contains { $0 is ScrollEdgeBlur })
            #expect(scroll.layer?.mask == nil)
            #expect(scroll.layer?.sublayers?.contains(where: { $0.backgroundFilters != nil }) != true)
        }

        let startY = scroll.contentView.bounds.minY
        let maxOffset = max(0, document.frame.height - scroll.contentView.bounds.height)
        let targetY = min(60, max(10, maxOffset / 2))
        scroll.contentView.scroll(to: CGPoint(x: 0, y: targetY))
        scroll.reflectScrolledClipView(scroll.contentView)
        #expect(scroll.contentView.bounds.minY > startY)

        let wheel = try #require(CGEvent(
            scrollWheelEvent2Source: nil,
            units: .line,
            wheelCount: 1,
            wheel1: -8,
            wheel2: 0,
            wheel3: 0
        ))
        let scrollEvent = try #require(NSEvent(cgEvent: wheel))
        let beforeWheelY = scroll.contentView.bounds.minY
        scroll.scrollWheel(with: scrollEvent)
        for _ in 0..<20 where scroll.contentView.bounds.minY <= beforeWheelY {
            try await Task.sleep(for: .milliseconds(25))
        }
        #expect(scroll.contentView.bounds.minY > beforeWheelY,
                "Wheel scrolling must advance the collapsed detail scroll view")
        #expect(!window.isVisible)
    }

    @Test
    func settingsWindowLayoutPreservesCenterAndClampsToVisibleScreen() {
        let visible = CGRect(x: 0, y: 25, width: 1440, height: 875)

        let centeredStandard = CGRect(x: 240, y: 120, width: SettingsWindowLayout.standardWidth, height: SettingsWindowLayout.height)
        let widened = SettingsWindowLayout.targetFrame(
            from: centeredStandard,
            targetWidth: SettingsWindowLayout.wideWidth,
            visibleFrame: visible
        )
        #expect(abs(widened.width - SettingsWindowLayout.wideWidth) < 0.01)
        #expect(abs(widened.midX - centeredStandard.midX) < 0.01)
        #expect(widened.origin.y == centeredStandard.origin.y)
        #expect(widened.height == centeredStandard.height)

        let narrowed = SettingsWindowLayout.targetFrame(
            from: widened,
            targetWidth: SettingsWindowLayout.standardWidth,
            visibleFrame: visible
        )
        #expect(narrowed == centeredStandard)

        // Near the left edge: expanding must clamp inside the visible screen instead of drifting off-screen.
        let nearLeft = CGRect(x: 30, y: 120, width: SettingsWindowLayout.standardWidth, height: SettingsWindowLayout.height)
        let clampedLeft = SettingsWindowLayout.targetFrame(
            from: nearLeft,
            targetWidth: SettingsWindowLayout.wideWidth,
            visibleFrame: visible
        )
        #expect(clampedLeft.minX == visible.minX)
        #expect(clampedLeft.width == SettingsWindowLayout.wideWidth)

        // Near the right edge: expanding must clamp so maxX stays inside the visible screen.
        let nearRight = CGRect(x: 450, y: 120, width: SettingsWindowLayout.standardWidth, height: SettingsWindowLayout.height)
        let clampedRight = SettingsWindowLayout.targetFrame(
            from: nearRight,
            targetWidth: SettingsWindowLayout.wideWidth,
            visibleFrame: visible
        )
        #expect(clampedRight.maxX == visible.maxX)
        #expect(clampedRight.width == SettingsWindowLayout.wideWidth)

        // Animation only runs when Reduce Motion is off and the window is visible.
        #expect(SettingsWindowLayout.shouldAnimateTransition(reduceMotion: false, isWindowVisible: true))
        #expect(!SettingsWindowLayout.shouldAnimateTransition(reduceMotion: true, isWindowVisible: true))
        #expect(!SettingsWindowLayout.shouldAnimateTransition(reduceMotion: false, isWindowVisible: false))
        #expect(!SettingsWindowLayout.shouldAnimateTransition(reduceMotion: true, isWindowVisible: false))
    }

    @Test
    func settingsWindowFrameSpringAnimatesSmoothlyResistsStallsAndReversesContinuously() {
        let start = CGRect(x: 240, y: 120, width: SettingsWindowLayout.standardWidth, height: SettingsWindowLayout.height)
        let target = CGRect(x: 160, y: 120, width: SettingsWindowLayout.wideWidth, height: SettingsWindowLayout.height)

        // Stall resilience: even a 150ms main-thread hiccup must clamp dt and not jump straight to target.
        var stalledSpring = SettingsWindowFrameSpring(frame: start, targetFrame: target)
        let settledOnStall = stalledSpring.step(deltaTime: 0.15)
        #expect(!settledOnStall)
        #expect(stalledSpring.currentWidth > start.width + 5)
        #expect(stalledSpring.currentWidth < start.width + 55,
                "A heavy mount stall must not consume the resize animation in one frame")

        // Smooth 60Hz glide from 960 -> 1120 converges symmetrically with minimal overshoot.
        var spring = SettingsWindowFrameSpring(frame: start, targetFrame: target)
        var steps = 0
        var maxOvershoot: CGFloat = 0
        var intermediateWidths: [CGFloat] = []
        while steps < 120 {
            steps += 1
            let done = spring.step(deltaTime: 1.0 / 60.0)
            let frame = spring.interpolatedFrame(originY: start.origin.y, height: start.height, backingScale: 2)
            #expect(abs(frame.midX - start.midX) <= 0.5)
            maxOvershoot = max(maxOvershoot, spring.currentWidth - target.width)
            intermediateWidths.append(frame.width)
            if done { break }
        }
        #expect(steps >= 12 && steps <= 40, "Resize should unfold over ~200-650ms at 60Hz, got \(steps) steps")
        #expect(abs(spring.currentWidth - target.width) < 0.01)
        #expect(maxOvershoot < 2.0)
        #expect(Set(intermediateWidths).count >= 10)

        // Mid-flight reversal preserves velocity and smoothly returns to 960.
        var reversing = SettingsWindowFrameSpring(frame: start, targetFrame: target)
        for _ in 0..<6 { _ = reversing.step(deltaTime: 1.0 / 60.0) }
        let midFlightWidth = reversing.currentWidth
        #expect(midFlightWidth > start.width + 30 && midFlightWidth < target.width - 30)
        reversing.retarget(to: start)
        let velocityAtReversal = reversing.widthVelocity
        #expect(velocityAtReversal > 0, "Retargeting must preserve live spring momentum")
        var reverseSteps = 0
        while reverseSteps < 120 {
            reverseSteps += 1
            if reversing.step(deltaTime: 1.0 / 60.0) { break }
        }
        #expect(reverseSteps < 60)
        #expect(abs(reversing.currentWidth - start.width) < 0.01)
        #expect(abs(reversing.currentCenterX - start.midX) < 0.01)
    }

    @Test
    func settingsWindowWidthTransitionsKeepSidebarPinnedFlushWithZeroLeftGap() async throws {
        _ = NSApplication.shared
        let input = SettingsInput()
        let state = State()
        let window = SettingsWindow(
            contentRect: CGRect(x: 240, y: 120, width: SettingsWindowLayout.standardWidth, height: SettingsWindowLayout.height),
            styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.toolbarStyle = .unified
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        let hostingView = NSHostingView(rootView: FlexiblePage(input: input, state: state))
        hostingView.sizingOptions = []
        window.contentView = hostingView
        window.bindLayoutWidth(to: input, reduceMotion: { false })
        defer {
            window.unbindLayoutWidth()
            window.contentView = nil
            window.close()
        }

        func settle() async {
            for _ in 0..<12 {
                hostingView.layoutSubtreeIfNeeded()
                hostingView.displayIfNeeded()
                await withCheckedContinuation { continuation in
                    DispatchQueue.main.async { continuation.resume() }
                }
            }
        }
        func descendants(in root: NSView) -> [NSView] {
            var result = [root]
            var index = 0
            while index < result.count {
                result.append(contentsOf: result[index].subviews)
                index += 1
            }
            return result
        }

        await settle()
        let splitControllers = descendants(in: hostingView)
            .compactMap { ($0 as? NSSplitView)?.delegate as? SettingsSplitViewController }
        let split = try #require(splitControllers.first)
        #expect(split.splitViewItems[0].holdingPriority > split.splitViewItems[1].holdingPriority,
                "Sidebar holding priority must exceed detail so width transitions widen only the detail pane")

        let sidebarView = split.splitViewItems[0].viewController.view
        let detailView = split.splitViewItems[1].viewController.view
        let initialSidebarWidth = sidebarView.frame.width
        let initialDetailWidth = detailView.frame.width
        #expect(abs(window.frame.width - SettingsWindowLayout.standardWidth) < 1)
        #expect(abs(split.splitView.frame.minX) < 0.5)
        #expect(abs(sidebarView.frame.minX) < 0.5)

        // Switch from standard (960) to wide (.ai, 1120) and verify flush leading edge and detail growth.
        let beforeMidX = window.frame.midX
        input.select(.ai)
        await settle()
        #expect(abs(window.frame.width - SettingsWindowLayout.wideWidth) < 1)
        #expect(abs(split.splitView.frame.minX) < 0.5,
                "Split view must stay flush to the leading edge with zero left white gap")
        #expect(abs(split.splitView.frame.width - hostingView.bounds.width) < 1)
        #expect(abs(sidebarView.frame.minX) < 0.5,
                "Sidebar must remain flush to x = 0 after widening")
        #expect(abs(sidebarView.frame.width - initialSidebarWidth) < 1,
                "Sidebar thickness must not stretch when switching to a wide settings page")
        #expect(detailView.frame.width > initialDetailWidth + 150)
        if let visible = window.screen?.visibleFrame,
           beforeMidX - SettingsWindowLayout.wideWidth / 2 >= visible.minX,
           beforeMidX + SettingsWindowLayout.wideWidth / 2 <= visible.maxX {
            #expect(abs(window.frame.midX - beforeMidX) < 1)
        }

        // Switching between two wide sections (.ai -> .voice) must keep the wide width intact.
        let wideFrameBeforeVoice = window.frame
        input.select(.voice)
        await settle()
        #expect(window.frame == wideFrameBeforeVoice)

        // Verify every intermediate width step stays flush at minX == 0 without stretching the sidebar.
        for stepWidth: CGFloat in [1080, 1040, 1000, SettingsWindowLayout.wideWidth] {
            var stepped = window.frame
            stepped.origin.x = stepped.midX - stepWidth / 2
            stepped.size.width = stepWidth
            window.setFrame(stepped, display: true, animate: false)
            hostingView.layoutSubtreeIfNeeded()
            #expect(abs(split.splitView.frame.minX) < 0.5)
            #expect(abs(split.splitView.frame.width - hostingView.bounds.width) < 1)
            #expect(abs(sidebarView.frame.minX) < 0.5)
            #expect(abs(sidebarView.frame.width - initialSidebarWidth) < 1)
        }

        // Switching back to a standard section (.general) contracts cleanly to 960 with zero left gap.
        input.select(.general)
        await settle()
        #expect(abs(window.frame.width - SettingsWindowLayout.standardWidth) < 1)
        #expect(abs(split.splitView.frame.minX) < 0.5)
        #expect(abs(sidebarView.frame.minX) < 0.5)
        #expect(abs(sidebarView.frame.width - initialSidebarWidth) < 1)
        #expect(abs(detailView.frame.width - initialDetailWidth) < 1)
        #expect(!window.lastLayoutTransitionAnimated)
        #expect(!window.isVisible)
    }

    private struct FlexiblePage: View {
        @ObservedObject var input: SettingsInput
        @ObservedObject var state: State
        @FocusState private var searchFocused: Bool

        var body: some View {
            SettingsSplitView(input: input, settings: state.settings, onNavigate: {
                input.navigate(backward: $0, settings: state.settings)
            }) {
                SettingsSidebar(
                    input: input, settings: state.settings, appVersion: "1.0",
                    settingsSearchFieldFocused: $searchFocused,
                    onSelect: { input.select($0) }, onSubmitSearch: {}
                )
            } detail: {
                EnvironmentProbeView()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .environment(\.locale, state.language.locale)
            .environment(\.layoutDirection, state.language.isRightToLeft ? .rightToLeft : .leftToRight)
            .environment(\.colorScheme, state.colorScheme)
            .environment(\.isEnabled, state.isEnabled)
        }
    }

    private struct GlassScrollTestPage: View {
        @ObservedObject var input: SettingsInput
        @ObservedObject var settingsStore: FeatureSettingsStore
        @FocusState private var searchFocused: Bool

        var body: some View {
            SettingsSplitView(input: input, settings: settingsStore.settings, onNavigate: {
                input.navigate(backward: $0, settings: settingsStore.settings)
            }) {
                SettingsSidebar(
                    input: input,
                    settings: settingsStore.settings,
                    appVersion: "1.0",
                    settingsSearchFieldFocused: $searchFocused,
                    onSelect: { input.select($0) },
                    onSubmitSearch: {}
                )
            } detail: {
                SettingsSearchScrollView(target: nil, resetID: "glass-scroll") {
                    VStack(alignment: .leading, spacing: 20) {
                        Picker("界面语言", selection: .constant(AppLanguage.simplifiedChinese)) {
                            ForEach(AppLanguage.allCases, id: \.self) { language in
                                Text(language.nativeDisplayName).tag(language)
                            }
                        }
                        .labelsHidden()
                        .settingsGlassMenuPicker()

                        IslandOutlinedPicker(
                            selection: $settingsStore.settings.islandControlStyle,
                            options: IslandControlStyle.allCases,
                            title: { $0.title },
                            selectionID: "style"
                        )

                        IslandVisualStylePicker(selection: $settingsStore.settings.islandVisualStyle)

                        Color.clear
                            .frame(height: 520)
                            .background {
                                SettingsSelectionGlass(shape: RoundedRectangle(cornerRadius: 16, style: .continuous))
                            }
                    }
                    .padding(24)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .environment(\.islandControlStyle, settingsStore.settings.islandControlStyle)
            .environment(\.islandVisualStyle, settingsStore.settings.islandVisualStyle)
            .frame(width: 960, height: 520)
        }
    }

    @MainActor
    private final class State: ObservableObject {
        @Published var settings = FeatureSettings.default
        @Published var language = AppLanguage.english
        @Published var height: CGFloat = 400
        @Published var colorScheme = ColorScheme.dark
        @Published var isEnabled = false

        init() {
            settings.voiceInputEnabled = true
        }
    }

    private struct Page: View {
        @ObservedObject var input: SettingsInput
        @ObservedObject var state: State
        @FocusState private var searchFocused: Bool

        var body: some View {
            SettingsSplitView(input: input, settings: state.settings, onNavigate: {
                input.navigate(backward: $0, settings: state.settings)
            }) {
                SettingsSidebar(
                    input: input, settings: state.settings, appVersion: "1.0",
                    settingsSearchFieldFocused: $searchFocused,
                    onSelect: { input.select($0) }, onSubmitSearch: {}
                )
            } detail: {
                EnvironmentProbeView()
            }
            .frame(width: 960, height: state.height)
            .environment(\.locale, state.language.locale)
            .environment(\.layoutDirection, state.language.isRightToLeft ? .rightToLeft : .leftToRight)
            .environment(\.colorScheme, state.colorScheme)
            .accentColor(.blue)
            .environment(\.isEnabled, state.isEnabled)
        }
    }

    @MainActor
    private final class Fixture {
        let input = SettingsInput()
        let state = State()
        let host: NSHostingController<AnyView>
        var window: NSWindow

        init() {
            _ = NSApplication.shared
            host = NSHostingController(rootView: AnyView(Page(input: input, state: state)))
            window = Self.makeWindow()
            window.contentViewController = host
            window.setContentSize(NSSize(width: 960, height: state.height))
        }

        static func makeWindow() -> NSWindow {
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 960, height: 400),
                styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false
            )
            window.isReleasedWhenClosed = false
            window.toolbarStyle = .unified
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            return window
        }

        func close() {
            window.contentViewController = nil
            window.close()
        }

        func layout() async {
            for _ in 0..<20 {
                host.view.layoutSubtreeIfNeeded()
                host.view.displayIfNeeded()
                for scroll in descendants(in: host.view).compactMap({ $0 as? NSScrollView }) {
                    scroll.tile()
                    scroll.reflectScrolledClipView(scroll.contentView)
                }
                await withCheckedContinuation { continuation in
                    DispatchQueue.main.async { continuation.resume() }
                }
            }
        }

        func descendants(in view: NSView) -> [NSView] {
            var result = [view]
            var index = 0
            while index < result.count {
                result.append(contentsOf: result[index].subviews)
                index += 1
            }
            return result
        }

        func controller() throws -> SettingsSplitViewController {
            let controllers = descendants(in: host.view).compactMap {
                ($0 as? NSSplitView)?.delegate as? SettingsSplitViewController
            }
            return try #require(controllers.first)
        }

        func navigationButtons() throws -> (back: NSButton, forward: NSButton) {
            let group = try #require(window.toolbar?.items.compactMap { $0 as? NSToolbarItemGroup }.first)
            return (try #require(group.subitems.first?.view as? NSButton),
                    try #require(group.subitems.last?.view as? NSButton))
        }
    }

    private final class EnvironmentProbe: NSView {
        var locale = Locale(identifier: "")
        var direction = LayoutDirection.leftToRight
        var colorScheme = ColorScheme.light
        var isEnabled = true
        var reduceMotion = false
    }

    private struct EnvironmentProbeView: NSViewRepresentable {
        func makeNSView(context: Context) -> EnvironmentProbe { EnvironmentProbe() }

        func updateNSView(_ nsView: EnvironmentProbe, context: Context) {
            nsView.locale = context.environment.locale
            nsView.direction = context.environment.layoutDirection
            nsView.colorScheme = context.environment.colorScheme
            nsView.isEnabled = context.environment.isEnabled
            nsView.reduceMotion = context.environment.accessibilityReduceMotion
        }
    }

    private static var packageRoot: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
    }
}
