import AppKit
import ScreenCaptureKit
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

    @Test(arguments: [false, true], [IslandVisualStyle.frosted, .transparent])
    func scrollingNativeControlsPreservesLayoutAndReusesEdgeLayers(collapsed: Bool, style: IslandVisualStyle) async throws {
        let fixture = Fixture()
        defer { fixture.close() }
        fixture.state.scrollableDetail = true
        fixture.state.settings.islandVisualStyle = style
        fixture.state.isEnabled = true
        fixture.input.isSidebarVisible = !collapsed
        await fixture.layout()
        let split = try fixture.controller()
        let detail = split.splitViewItems[1].viewController.view
        let scroll = try #require(fixture.descendants(in: detail).compactMap { $0 as? NSScrollView }.first)
        let document = try #require(scroll.documentView)
        let documentSize = document.frame.size
        scroll.contentView.scroll(to: CGPoint(x: 0, y: 100))
        scroll.reflectScrolledClipView(scroll.contentView)
        await fixture.layout()
        let mask = try #require(scroll.layer?.mask)
        let edges = try #require(scroll.layer?.sublayers?.filter { $0.backgroundFilters != nil })
        #expect(edges.count == 2)

        for offset in stride(from: CGFloat(120), through: 600, by: 40) {
            scroll.contentView.scroll(to: CGPoint(x: 0, y: offset))
            scroll.reflectScrolledClipView(scroll.contentView)
            await fixture.layout()
            #expect(abs(scroll.contentView.bounds.minY - offset) < 1)
            #expect(document.frame.size == documentSize)
            #expect(scroll.layer?.mask === mask, "Continuous settings scrolling must reuse its viewport mask")
            #expect(edges.allSatisfy { $0.superlayer === scroll.layer },
                    "Continuous settings scrolling must reuse its edge blur layers")
            #expect(scroll.contentFilters.isEmpty)
        }
        #expect(!fixture.window.isVisible)
    }

    @Test(.enabled(if: ProcessInfo.processInfo.environment["ZISLA_NATIVE_SETTINGS_SCROLL_TESTS"] == "1"),
          arguments: [false, true], [ColorScheme.light, .dark])
    func scrollingSettingsPreservesForegroundPixels(collapsed: Bool, colorScheme: ColorScheme) async throws {
        try #require(CGPreflightScreenCaptureAccess(), "This opt-in test requires existing screen capture permission")
        let fixture = Fixture()
        defer { fixture.close() }
        fixture.state.scrollableDetail = true
        fixture.state.showsRenderingProbes = true
        fixture.state.settings.islandVisualStyle = .transparent
        fixture.state.colorScheme = colorScheme
        fixture.state.isEnabled = true
        fixture.input.isSidebarVisible = !collapsed
        fixture.window.hasShadow = false
        fixture.window.orderFront(nil)
        await fixture.layout()
        let split = try fixture.controller()
        let detail = split.splitViewItems[1].viewController.view
        let scroll = try #require(fixture.descendants(in: detail).compactMap { $0 as? NSScrollView }.first)
        for offset: CGFloat in [100, 400] {
            scroll.contentView.scroll(to: CGPoint(x: 0, y: offset))
            scroll.reflectScrolledClipView(scroll.contentView)
            await fixture.layout()
            CATransaction.flush()
            try await Task.sleep(for: .milliseconds(150))
            let shareable = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true)
            let owned = try #require(shareable.windows.first { $0.windowID == CGWindowID(fixture.window.windowNumber) })
            let configuration = SCStreamConfiguration()
            configuration.width = Int(fixture.window.frame.width * fixture.window.backingScaleFactor)
            configuration.height = Int(fixture.window.frame.height * fixture.window.backingScaleFactor)
            configuration.showsCursor = false
            configuration.ignoreShadowsSingleWindow = true
            let image = try await SCScreenshotManager.captureImage(
                contentFilter: SCContentFilter(desktopIndependentWindow: owned), configuration: configuration
            )
            let bitmap = NSBitmapImageRep(cgImage: image)
            let scale = CGFloat(bitmap.pixelsWide) / fixture.window.frame.width
            let viewport = scroll.contentView.convert(scroll.contentView.bounds, to: nil).insetBy(dx: 0, dy: 64)
            let probes = fixture.descendants(in: detail).compactMap { $0 as? RenderingProbeMarker }.filter {
                viewport.contains($0.convert($0.bounds, to: nil))
            }
            #expect(probes.count >= 2, "The center must contain both control and selection foreground samples")
            for probe in probes {
                let screen = fixture.window.convertToScreen(probe.convert(probe.bounds, to: nil))
                let sample = CGRect(x: (screen.minX - fixture.window.frame.minX) * scale,
                                    y: (fixture.window.frame.maxY - screen.maxY) * scale,
                                    width: screen.width * scale, height: screen.height * scale).insetBy(dx: 4, dy: 4)
                var values: [CGFloat] = []
                for row in Int(sample.minY)..<Int(sample.maxY) {
                    for column in Int(sample.minX)..<Int(sample.maxX) {
                        let color = try #require(bitmap.colorAt(x: column, y: row)?.usingColorSpace(.deviceRGB))
                        values.append(color.redComponent)
                    }
                }
                let contrast = try #require(values.max()) - (try #require(values.min()))
                print("Settings foreground: collapsed=\(collapsed) scheme=\(colorScheme) offset=\(offset) contrast=\(contrast)")
                #expect(contrast > 0.9, "Control backgrounds must not blur or cover foreground pixels")
            }
        }
        let start = ContinuousClock.now
        for step in 0..<240 {
            scroll.contentView.scroll(to: CGPoint(x: 0, y: CGFloat(step % 120) * 6))
            scroll.reflectScrolledClipView(scroll.contentView)
            fixture.host.view.layoutSubtreeIfNeeded()
            fixture.host.view.displayIfNeeded()
            CATransaction.flush()
            await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
        }
        print("Settings scroll: collapsed=\(collapsed) scheme=\(colorScheme) frames=240 duration=\(start.duration(to: .now))")
        #expect(abs(scroll.contentView.bounds.minY - 714) < 1)
    }

    @Test(.enabled(if: ProcessInfo.processInfo.environment["ZISLA_NATIVE_SETTINGS_SCROLL_TESTS"] == "1"
            && ProcessInfo.processInfo.operatingSystemVersion.majorVersion >= 26))
    func scrollingMaterialAvoidsRefractiveControlWork() async throws {
        let fixture = Fixture()
        defer { fixture.close() }
        fixture.state.scrollableDetail = true
        fixture.state.showsRenderingProbes = true
        fixture.state.settings.islandVisualStyle = .transparent
        fixture.state.isEnabled = true
        fixture.input.isSidebarVisible = false
        fixture.window.orderFront(nil)
        await fixture.layout()
        let split = try fixture.controller()
        let detail = split.splitViewItems[1].viewController.view
        let scroll = try #require(fixture.descendants(in: detail)
            .compactMap { $0 as? NSScrollView }.first)
        var materialTime = Duration.zero
        var refractiveTime = Duration.zero
        for refractive in [true, false, false, true] {
            fixture.state.usesRefractiveControls = refractive
            await fixture.layout()
            let start = ContinuousClock.now
            for step in 0..<240 {
                scroll.contentView.scroll(to: CGPoint(x: 0, y: CGFloat(step % 120) * 6))
                scroll.reflectScrolledClipView(scroll.contentView)
                fixture.host.view.layoutSubtreeIfNeeded()
                fixture.host.view.displayIfNeeded()
                CATransaction.flush()
                await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
            }
            let elapsed = start.duration(to: .now)
            if refractive { refractiveTime += elapsed } else { materialTime += elapsed }
        }
        print("Settings material work: material=\(materialTime) refractive=\(refractiveTime) frames=480 per mode")
        #expect(materialTime < refractiveTime * 0.85,
                "The managed scrolling page must reduce rendering work compared with refractive controls")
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
        if selection == .keyboardSound {
            let document = try #require(scroll.documentView)
            scroll.contentView.scroll(to: CGPoint(x: 0, y: max(0, document.bounds.height - scroll.contentView.bounds.height)))
            scroll.reflectScrolledClipView(scroll.contentView)
            await fixture.layout()
        }
        let scroller = try #require(scroll.verticalScroller as? ThinScroller)
        #expect(scroll.scrollerStyle == .overlay)
        #expect(scroller.knobProportion > 0 && scroller.knobProportion < 1)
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

    @MainActor
    private final class State: ObservableObject {
        @Published var settings = FeatureSettings.default
        @Published var language = AppLanguage.english
        @Published var height: CGFloat = 400
        @Published var colorScheme = ColorScheme.dark
        @Published var isEnabled = false
        @Published var scrollableDetail = false
        @Published var showsRenderingProbes = false
        @Published var usesRefractiveControls = false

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
                if state.scrollableDetail {
                    SettingsSearchScrollView(target: nil, resetID: "") {
                        VStack(spacing: 20) {
                            ForEach(0..<30) { index in
                                HStack {
                                    Text("Setting \(index)")
                                    Spacer()
                                    if state.showsRenderingProbes {
                                        RenderingProbe()
                                            .padding(8)
                                            .background { ControlGlassBackground(isCapsule: true) }
                                        RenderingProbe()
                                            .padding(8)
                                            .background { SettingsSelectionGlass(shape: Capsule()) }
                                    }
                                    IslandOutlinedPicker(selection: .constant(0), options: [0, 1],
                                                         title: { "Option \($0)" }, selectionID: "setting-\(index)")
                                }
                                .frame(height: 56)
                                .settingsScrollTopRecede()
                            }
                        }
                        .padding(26)
                        .environment(\.settingsScrollContent, !state.usesRefractiveControls)
                    }
                } else {
                    EnvironmentProbeView()
                }
            }
            .frame(width: 960, height: state.height)
            .environment(\.locale, state.language.locale)
            .environment(\.layoutDirection, state.language.isRightToLeft ? .rightToLeft : .leftToRight)
            .environment(\.colorScheme, state.colorScheme)
            .accentColor(.blue)
            .environment(\.isEnabled, state.isEnabled)
            .environment(\.islandVisualStyle, state.settings.islandVisualStyle)
            .environment(\._accessibilityReduceTransparency, false)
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

    private struct RenderingProbe: View {
        var body: some View {
            Canvas { context, size in
                for column in 0..<16 {
                    context.fill(Path(CGRect(x: CGFloat(column) * 4, y: 0, width: 4, height: size.height)),
                                 with: .color(column.isMultiple(of: 2) ? .black : .white))
                }
            }
            .frame(width: 64, height: 24)
            .background(RenderingProbeLocation())
        }
    }

    private final class RenderingProbeMarker: NSView {}

    private struct RenderingProbeLocation: NSViewRepresentable {
        func makeNSView(context: Context) -> RenderingProbeMarker { RenderingProbeMarker() }
        func updateNSView(_ nsView: RenderingProbeMarker, context: Context) {}
    }

    private static var packageRoot: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
    }
}
