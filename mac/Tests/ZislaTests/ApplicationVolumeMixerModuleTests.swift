import AppKit
import Foundation
import SwiftUI
import Testing
import ZislaCore

@testable import Zisla
@testable import ZislaKit

struct ApplicationVolumeMixerModuleTests {
    @Test(arguments: [CGFloat(400), 752], IslandControlStyle.allCases) @MainActor
    func applicationsKeepNameSliderAndMuteOnOneFullWidthRow(width: CGFloat, style: IslandControlStyle) async throws {
        let suite = "Zisla.SingleRowMixer.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let monitor = VolumeLayoutMonitor()
        let names = ["Fixture Player With A Long Application Name", "Another Player"]
        monitor.sources = names.enumerated().map { index, name in
            AudioPlaybackSource(id: "fixture.\(index)", processIdentifiers: [pid_t(index + 100)],
                                bundleIdentifier: "fixture.\(index)", applicationName: name,
                                iconData: nil, isFrontmost: false)
        }
        let service = ApplicationVolumeMixerService(
            monitor: monitor, backend: VolumeLayoutBackend(isSupported: true),
            ownProcessIdentifier: -1, ownBundleIdentifier: "fixture.zisla", defaults: defaults
        )
        service.start()
        defer { service.stop() }
        let store = FeatureSettingsStore(defaults: defaults)
        store.settings.systemAVControls = .init(enabled: false)
        store.settings.applicationVolumeMixingEnabled = true
        let releaseAccessibility = EnhancedAccessibilityTestScope.acquire()
        defer { releaseAccessibility() }
        let host = NSHostingView(rootView: ApplicationVolumeMixerModuleView(
            service: service, controls: SystemAVControls(pollInterval: nil), settingsStore: store
        ).environment(\.islandControlStyle, style))
        host.sizingOptions = []
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: width, height: 300),
                              styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        defer { window.close() }
        for _ in 0..<3 {
            host.layoutSubtreeIfNeeded()
            await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
        }
        func frame(_ label: String) throws -> CGRect {
            let object = try #require(accessibleElement(in: host) { $0 == label })
            return try #require(object as? any NSAccessibilityElementProtocol).accessibilityFrame()
        }
        var sliderFrames: [CGRect] = []
        for name in names {
            let nameFrame = try frame(name)
            let slider = try frame(AppLocalization.text("%@ 的音量", name))
            let mute = try frame(AppLocalization.text("将 %@ 静音", name))
            #expect(abs(nameFrame.midY - slider.midY) < 3, "The app name and volume slider share a row")
            #expect(abs(mute.midY - slider.midY) < 3, "The mute button stays on the slider row")
            #expect(nameFrame.maxX <= slider.minX && slider.maxX <= mute.minX)
            #expect(mute.minX - slider.maxX >= 36, "Both styles reserve room for the visible percentage")
            #expect(slider.width > width * 0.3, "Each app uses the full available row instead of a half-width card")
            #expect(window.frame.insetBy(dx: -1, dy: -1).contains(mute))
            sliderFrames.append(slider)
        }
        #expect(abs(sliderFrames[0].midY - sliderFrames[1].midY) > 40)
        #expect(!window.isVisible)
    }

    @Test(arguments: [CGFloat(400), 752], IslandControlStyle.allCases) @MainActor
    func volumePercentageRemainsReadableAndUpdatesInBothAppearances(width: CGFloat, style: IslandControlStyle) async throws {
        let suite = "Zisla.MixerPercentage.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let monitor = VolumeLayoutMonitor()
        let name = "Fixture Player"
        let identifier = "fixture.percentage"
        monitor.sources = [AudioPlaybackSource(
            id: identifier, processIdentifiers: [101], bundleIdentifier: identifier,
            applicationName: name, iconData: nil, isFrontmost: false
        )]
        let service = ApplicationVolumeMixerService(
            monitor: monitor, backend: VolumeLayoutBackend(isSupported: true),
            ownProcessIdentifier: -1, ownBundleIdentifier: "fixture.zisla", defaults: defaults
        )
        service.start()
        defer { service.stop() }
        let store = FeatureSettingsStore(defaults: defaults)
        store.settings.systemAVControls = .init(enabled: false)
        store.settings.applicationVolumeMixingEnabled = true
        let releaseAccessibility = EnhancedAccessibilityTestScope.acquire()
        defer { releaseAccessibility() }

        for scheme in [ColorScheme.dark, .light] {
            service.setVolume(1, for: identifier)
            let host = NSHostingView(rootView: ApplicationVolumeMixerModuleView(
                service: service, controls: SystemAVControls(pollInterval: nil), settingsStore: store
            )
            .environment(\.islandControlStyle, style)
            .environment(\.colorScheme, scheme)
            .environment(\._accessibilityReduceMotion, true)
            .background(scheme == .dark ? Color.black : Color.white))
            host.sizingOptions = []
            let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: width, height: 180),
                                  styleMask: .borderless, backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = host
            defer { window.contentView = nil; window.close() }

            func settle() async {
                for _ in 0..<3 {
                    host.layoutSubtreeIfNeeded()
                    await withCheckedContinuation { continuation in
                        DispatchQueue.main.async { continuation.resume() }
                    }
                }
            }
            func percentagePixels(muted: Bool = false) throws -> [CGFloat] {
                let mute = try #require(accessibleElement(in: host) {
                    $0 == AppLocalization.text(muted ? "取消 %@ 的静音" : "将 %@ 静音", name)
                })
                let element = try #require(mute as? any NSAccessibilityElementProtocol)
                let muteFrame = host.convert(window.convertFromScreen(element.accessibilityFrame()), from: nil)
                // Only the percentage occupies the gap before the mute button.
                let region = CGRect(x: muteFrame.minX - 44, y: muteFrame.midY - 9, width: 36, height: 18)
                let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                host.cacheDisplay(in: host.bounds, to: bitmap)
                let scale = CGFloat(bitmap.pixelsWide) / host.bounds.width
                let top = host.isFlipped ? region.minY : host.bounds.height - region.maxY
                var pixels: [CGFloat] = []
                for y in Int(top * scale)..<Int((top + region.height) * scale) {
                    for x in Int(region.minX * scale)..<Int(region.maxX * scale) {
                        let color = try #require(bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB))
                        pixels.append(color.redComponent)
                    }
                }
                return pixels
            }
            func hasReadableDigits(_ pixels: [CGFloat], muted: Bool = false) -> Bool {
                pixels.filter { scheme == .dark ? $0 > (muted ? 0.4 : 0.8) : $0 < (muted ? 0.6 : 0.2) }.count > 6
            }

            await settle()
            let fullVolume = try percentagePixels()
            #expect(hasReadableDigits(fullVolume), "The 100% reading must have strong foreground contrast")
            service.setVolume(0.4, for: identifier)
            await settle()
            let lowerVolume = try percentagePixels()
            #expect(hasReadableDigits(lowerVolume), "The updated reading must stay readable")
            #expect(fullVolume != lowerVolume, "Changing volume must change the visible percentage digits")
            service.toggleMute(for: identifier)
            await settle()
            let mutedVolume = try percentagePixels(muted: true)
            #expect(hasReadableDigits(mutedVolume, muted: true), "Muted readings must remain legible")
            #expect(mutedVolume != lowerVolume, "Muting must visibly soften the percentage without hiding it")
            #expect(!window.isVisible)
        }
    }

    @Test(arguments: [CGFloat(400), 752]) @MainActor
    func externalDisplayVolumeAndBrightnessShareOneRow(width: CGFloat) async throws {
        let releaseAccessibility = EnhancedAccessibilityTestScope.acquire()
        defer { releaseAccessibility() }
        let controls = SystemAVControls(pollInterval: nil)
        let display = ExternalDisplayLevels(displayID: 0, transportID: 1, levels: [.volume: 0.3, .brightness: 0.7])
        let host = NSHostingView(rootView: SystemAVControlsView(service: controls, settings: .init(enabled: false))
            .externalDisplayRow(display))
        host.sizingOptions = []
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: width, height: 120),
                              styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        defer { window.close() }
        for _ in 0..<3 {
            host.layoutSubtreeIfNeeded()
            await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
        }
        func slider(_ label: String) throws -> CGRect {
            let object = try #require(accessibleElement(in: host) { $0 == label })
            return try #require(object as? any NSAccessibilityElementProtocol).accessibilityFrame()
        }
        let volume = try slider(AppLocalization.text("音量"))
        let brightness = try slider(AppLocalization.text("屏幕亮度"))
        #expect(abs(volume.midY - brightness.midY) < 1)
        #expect(volume.maxX < brightness.minX, "External-display volume is left of brightness")
        #expect(window.frame.contains(volume) && window.frame.contains(brightness))
        #expect(!window.isVisible)
    }

    @Test(arguments: [0, 1, 2, 3, 5], [CGFloat(400), 752, 1_200]) @MainActor
    func cardsFillOneOrTwoColumnsAndAnOddLastRow(count: Int, width: CGFloat) async throws {
        for direction in [LayoutDirection.leftToRight, .rightToLeft] {
            let host = NSHostingView(rootView: MixerControlGrid {
                ForEach(0..<count, id: \.self) { index in
                    MixerLayoutProbe(index: index).frame(height: 42)
                }
            }.environment(\.layoutDirection, direction))
            host.sizingOptions = []
            host.frame = CGRect(x: 0, y: 0, width: width, height: 300)
            for _ in 0..<3 {
                host.layoutSubtreeIfNeeded()
                await withCheckedContinuation { continuation in
                    DispatchQueue.main.async { continuation.resume() }
                }
            }
            func probes(in view: NSView) -> [MixerLayoutProbeView] {
                (view as? MixerLayoutProbeView).map { [$0] } ?? view.subviews.flatMap { probes(in: $0) }
            }
            let views = probes(in: host).sorted { $0.index < $1.index }
            #expect(views.count == count)
            for (index, view) in views.enumerated() {
                let frame = view.convert(view.bounds, to: host)
                let fullWidth = width < 560 || (count.isMultiple(of: 2) == false && index == count - 1)
                let expectedWidth = fullWidth ? width : (width - 8) / 2
                #expect(abs(frame.width - expectedWidth) < 1, "Card \(index) must fill its available row")
                #expect(frame.minX >= -1 && frame.maxX <= width + 1)
                let column = index % 2
                let expectedX = fullWidth ? 0 : direction == .rightToLeft
                    ? width - CGFloat(column + 1) * expectedWidth - CGFloat(column) * 8
                    : CGFloat(column) * (expectedWidth + 8)
                #expect(abs(frame.minX - expectedX) < 1, "Card order must follow the layout direction")
                if index > 0 {
                    let previous = views[index - 1].convert(views[index - 1].bounds, to: host)
                    let sameRow = width >= 560 && index % 2 == 1
                    #expect((abs(frame.minY - previous.minY) < 1) == sameRow)
                }
            }
        }
    }

    @Test(arguments: [false, true], [false, true])
    func moduleUsesOnlyVolumeToggle(pdfEnabled: Bool, volumeEnabled: Bool) {
        let settings = FeatureSettings(pdfToolsEnabled: pdfEnabled, volumeMixerEnabled: volumeEnabled)
        #expect(IslandModule.volumeMixer.isEnabled(in: settings) == volumeEnabled)
        #expect(IslandModule.enabledOrder(settings).contains(.volumeMixer) == volumeEnabled)
        #expect(!IslandModule.configuredOrder(settings).contains { $0.rawValue == "pdf" })
    }

    @Test
    func legacyPDFNavigationPositionResolvesToMixer() {
        var settings = FeatureSettings.default
        settings.moduleOrder = [.mail, .pdf, .dashboard, .volumeMixer]
        #expect(Array(IslandModule.configuredOrder(settings).prefix(3)) == [.mail, .volumeMixer, .dashboard])
        #expect(IslandModule.configuredOrder(settings).filter { $0 == .volumeMixer }.count == 1)
        #expect(!IslandModule.allCases.contains { $0.rawValue == "pdf" })
    }

    @Test(arguments: [CGFloat(16), 44])
    func mixerSharesTheSystemMonitorPanelHeight(contentTopInset: CGFloat) {
        #expect(IslandModule.volumeMixer.layout == IslandModule.system.layout)
        #expect(IslandModuleLayout.resolved(
            for: .volumeMixer, dashboardCardCount: 0, contentTopInset: contentTopInset
        ) == IslandModuleLayout.resolved(
            for: .system, dashboardCardCount: 0, contentTopInset: contentTopInset
        ))
    }

    @Test(arguments: [false, true], [false, true]) @MainActor
    func islandShowsOnlyLiveControls(isSupported: Bool, isEnabled: Bool) async throws {
        let suite = "Zisla.ApplicationVolumeLayout.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let service = ApplicationVolumeMixerService(
            monitor: VolumeLayoutMonitor(), backend: VolumeLayoutBackend(isSupported: isSupported),
            ownProcessIdentifier: -1, ownBundleIdentifier: "fixture.zisla", defaults: defaults
        )
        let controls = SystemAVControls(hardware: .init(readOutput: {
            SystemAVOutputLevel(deviceID: 1, level: 0.5, isMuted: false, canSetLevel: true, canSetMute: true)
        }), pollInterval: nil)
        let store = FeatureSettingsStore(defaults: defaults)
        store.settings.applicationVolumeMixingEnabled = isEnabled
        store.settings.systemAVControls = .init(enabled: false)
        store.settings.systemAVControls.outputVolumeEnabled = true
        controls.configure(store.settings.systemAVControls)
        store.flushPendingChanges()
        let releaseAccessibility = EnhancedAccessibilityTestScope.acquire()
        defer { releaseAccessibility() }
        let host = NSHostingView(rootView: ApplicationVolumeMixerModuleView(service: service, controls: controls, settingsStore: store)
            .environment(\.locale, AppLanguage.english.locale))
        host.sizingOptions = []
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 752, height: 300),
                              styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        defer { window.close() }
        host.layoutSubtreeIfNeeded()
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
        host.layoutSubtreeIfNeeded()

        let settingsTitle = AppLocalization.string("系统音视频设置", language: .english)
        let outputTitle = AppLocalization.string("系统输出音量", language: .english)
        #expect(accessibleElement(in: host) { $0.contains(settingsTitle) || $0 == "应用音量" } == nil)
        #expect(accessibleElement(in: host) { $0.contains(outputTitle) } != nil)
        let appState = AppLocalization.text(
            isSupported ? "暂无正在播放声音的应用" : "应用音量需要 macOS 14.4 或更高版本"
        )
        #expect((accessibleElement(in: host) { $0.contains(appState) } != nil) == isEnabled)
        #expect(!window.isVisible)
    }

    @Test(arguments: [true, false]) @MainActor
    func emptyApplicationStateCentersVerticallyInRemainingArea(isSupported: Bool) async throws {
        let suite = "Zisla.ApplicationVolumeCenter.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let service = ApplicationVolumeMixerService(
            monitor: VolumeLayoutMonitor(), backend: VolumeLayoutBackend(isSupported: isSupported),
            ownProcessIdentifier: -1, ownBundleIdentifier: "fixture.zisla", defaults: defaults
        )
        let controls = SystemAVControls(hardware: .init(readOutput: {
            SystemAVOutputLevel(deviceID: 1, level: 0.5, isMuted: false, canSetLevel: true, canSetMute: true)
        }), pollInterval: nil)
        let store = FeatureSettingsStore(defaults: defaults)
        store.settings.applicationVolumeMixingEnabled = true
        store.settings.systemAVControls = .init(enabled: false)
        store.settings.systemAVControls.outputVolumeEnabled = true
        controls.configure(store.settings.systemAVControls)
        store.flushPendingChanges()

        let releaseAccessibility = EnhancedAccessibilityTestScope.acquire()
        defer { releaseAccessibility() }
        let windowHeight: CGFloat = 460
        let host = NSHostingView(
            rootView: ApplicationVolumeMixerModuleView(service: service, controls: controls, settingsStore: store)
                .environment(\.locale, AppLanguage.simplifiedChinese.locale)
        )
        host.sizingOptions = []
        let window = NSWindow(
            contentRect: CGRect(x: -10000, y: 0, width: 752, height: windowHeight),
            styleMask: .borderless, backing: .buffered, defer: false
        )
        window.isReleasedWhenClosed = false
        window.contentView = host
        defer { window.contentView = nil; window.close() }
        for _ in 0..<4 {
            host.layoutSubtreeIfNeeded()
            await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
        }

        let header = try #require(accessibleElement(in: host) { $0 == AppLocalization.text("应用音量") } as? any NSAccessibilityElementProtocol)
        let emptyTitle = AppLocalization.text(isSupported ? "暂无正在播放声音的应用" : "应用音量混音器")
        let emptyElement = try #require(accessibleElement(in: host) { $0 == emptyTitle } as? any NSAccessibilityElementProtocol)
        let headerFrame = header.accessibilityFrame()
        let emptyFrame = emptyElement.accessibilityFrame()
        let regionTop = headerFrame.minY
        let regionBottom = window.frame.minY + 12
        let expectedMidY = (regionTop + regionBottom) / 2
        // Account for the icon above and optional detail below the title text inside EmptyState.
        #expect(abs(emptyFrame.midY - expectedMidY) <= 20,
                "Empty title midY \(emptyFrame.midY) should sit near region center \(expectedMidY) (top \(regionTop), bottom \(regionBottom))")
    }

    @Test(arguments: [false, true]) @MainActor
    func compactListsKeepScrollingAndPreserveVolumeState(hasFailure: Bool) async throws {
        let monitor = VolumeLayoutMonitor()
        monitor.sources = (0..<20).map { index in
            AudioPlaybackSource(
                id: "fixture.\(index)", processIdentifiers: [pid_t(index + 100)],
                bundleIdentifier: "fixture.\(index)", applicationName: "Fixture \(index)",
                iconData: nil, isFrontmost: false
            )
        }
        let backend = VolumeLayoutBackend(isSupported: true)
        let suite = "Zisla.ApplicationVolumeLayout.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let service = ApplicationVolumeMixerService(
            monitor: monitor, backend: backend,
            ownProcessIdentifier: -1, ownBundleIdentifier: "fixture.zisla", defaults: defaults
        )
        service.start()
        defer { service.stop() }
        service.setVolume(0.4, for: "fixture.0")
        if hasFailure { backend.onControlFailure?("fixture.0", .permissionDenied) }
        let applications = service.applications
        #expect((service.errorMessage != nil) == hasFailure)

        _ = NSApplication.shared
        let host = NSHostingView(rootView: ApplicationVolumeMixerModuleView(
            service: service, controls: SystemAVControls(pollInterval: nil),
            settingsStore: FeatureSettingsStore(defaults: defaults)
        )
        .environment(\.colorScheme, .dark))
        host.sizingOptions = []
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 752, height: 136),
                              styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        defer { window.close() }
        host.layoutSubtreeIfNeeded()
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
        host.layoutSubtreeIfNeeded()

        func scrollViews(in view: NSView) -> [NSScrollView] {
            (view as? NSScrollView).map { [$0] } ?? view.subviews.flatMap { scrollViews(in: $0) }
        }
        let scrollView = try #require(scrollViews(in: host).first)
        #expect(scrollView.verticalScroller is ThinScroller)
        #expect(scrollView.scrollerStyle == .legacy)
        let document = try #require(scrollView.documentView)
        #expect(abs(scrollView.frame.width - 752) <= 1)
        #expect(abs(scrollView.frame.height - 136) <= 1)
        #expect(document.bounds.height > scrollView.contentView.bounds.height)
        let initialOffset = scrollView.contentView.bounds.minY
        scrollView.contentView.scroll(to: CGPoint(
            x: 0, y: document.bounds.height - scrollView.contentView.bounds.height
        ))
        scrollView.reflectScrolledClipView(scrollView.contentView)
        #expect(scrollView.contentView.bounds.minY > initialOffset)
        #expect(service.applications == applications)
        #expect(!window.isVisible)
    }

    @Test(.serialized, arguments: [false, true]) @MainActor
    func settingsOffersRetryWithOrWithoutAPlayingRow(hasPlayingRow: Bool) async throws {
        let monitor = VolumeLayoutMonitor()
        monitor.sources = [AudioPlaybackSource(
            id: "fixture.retry", processIdentifiers: [101], bundleIdentifier: "fixture.retry",
            applicationName: "Fixture Player", iconData: nil, isFrontmost: false
        )]
        let backend = VolumeLayoutBackend(isSupported: true)
        backend.failure = .permissionDenied
        backend.reportsPlayback = hasPlayingRow
        let suite = "Zisla.ApplicationVolumeRetry.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let service = ApplicationVolumeMixerService(
            monitor: monitor, backend: backend,
            ownProcessIdentifier: -1, ownBundleIdentifier: "fixture.zisla", defaults: defaults
        )
        service.start()
        defer { service.stop() }
        #expect(service.errorMessage != nil)
        #expect(service.applications.isEmpty == !hasPlayingRow)

        _ = NSApplication.shared
        let releaseAccessibility = EnhancedAccessibilityTestScope.acquire()
        defer { releaseAccessibility() }
        let store = FeatureSettingsStore(defaults: defaults)
        let controls = SystemAVControls(pollInterval: nil)
        let host = NSHostingView(rootView: SystemAVSettingsView(service: controls, mixer: service, settingsStore: store)
            .environment(\.locale, AppLanguage.english.locale))
        host.sizingOptions = []
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 752, height: 680),
                              styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        defer { window.close() }

        func settle() async {
            for _ in 0..<3 {
                host.layoutSubtreeIfNeeded()
                await withCheckedContinuation { continuation in
                    DispatchQueue.main.async { continuation.resume() }
                }
            }
        }
        func retryButton() -> NSObject? {
            var visited: Set<ObjectIdentifier> = []
            func find(in object: NSObject) -> NSObject? {
                guard visited.insert(ObjectIdentifier(object)).inserted else { return nil }
                if object.responds(to: NSSelectorFromString("accessibilityRole")),
                   object.value(forKey: "accessibilityRole") as? String == NSAccessibility.Role.button.rawValue,
                   object.responds(to: NSSelectorFromString("accessibilityLabel")),
                   object.value(forKey: "accessibilityLabel") as? String
                   == AppLocalization.string("重试", locale: AppLanguage.english.locale) {
                    return object
                }
                guard object.responds(to: NSSelectorFromString("accessibilityChildren")) else { return nil }
                for child in object.value(forKey: "accessibilityChildren") as? [NSObject] ?? [] {
                    if let result = find(in: child) { return result }
                }
                return nil
            }
            return find(in: host)
        }
        await settle()
        let button = try #require(retryButton(), "A failed detection must offer retry even when no application row exists")
        backend.failure = nil
        backend.reportsPlayback = true
        let press = NSSelectorFromString("accessibilityPerformPress")
        try #require(button.responds(to: press))
        _ = button.perform(press)
        await settle()

        #expect(backend.retryIdentifiers == ["fixture.retry"])
        #expect(service.errorMessage == nil)
        #expect(service.applications.map(\.id) == ["fixture.retry"])
        #expect(retryButton() == nil)
        #expect(!window.isVisible)
    }

    @Test @MainActor
    func settingsKeepAppMixingAndKeyboardPermissionsIndependent() async throws {
        let suite = "Zisla.AVSettingsPermissions.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = FeatureSettingsStore(defaults: defaults)
        let mixer = ApplicationVolumeMixerService(
            monitor: VolumeLayoutMonitor(), backend: VolumeLayoutBackend(isSupported: true),
            ownProcessIdentifier: -1, ownBundleIdentifier: "fixture.zisla", defaults: defaults
        )
        let controls = SystemAVControls(
            hardware: .init(readOutput: { nil }),
            keys: .init(canListen: { false }, canFilter: { false }, setTap: { _, _ in false },
                        setShortcut: { _, _ in .registered }),
            pollInterval: nil
        )
        store.settings.systemAVControls = .init(enabled: false)
        store.settings.systemAVControls.outputVolumeEnabled = true
        store.settings.systemAVControls.replacesSystemHUD = true
        controls.configure(store.settings.systemAVControls)
        #expect(controls.keyAccess == .inputMonitoringRequired)
        let releaseAccessibility = EnhancedAccessibilityTestScope.acquire()
        defer { releaseAccessibility() }
        let host = NSHostingView(rootView: SystemAVSettingsView(service: controls, mixer: mixer, settingsStore: store)
            .environment(\.locale, AppLanguage.english.locale))
        host.sizingOptions = []
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 650, height: 680),
                              styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        defer { window.close() }

        func settle() async {
            for _ in 0..<3 {
                host.layoutSubtreeIfNeeded()
                await withCheckedContinuation { continuation in
                    DispatchQueue.main.async { continuation.resume() }
                }
            }
        }

        func press(_ identifier: String) throws {
            let control = try #require(accessibleElement(in: host) { $0 == identifier })
            let selector = NSSelectorFromString("accessibilityPerformPress")
            try #require(control.responds(to: selector))
            _ = control.perform(selector)
        }

        await settle()
        #expect(accessibleElement(in: host) { $0.hasPrefix("permission-") } == nil)
        try press("应用音量")
        await settle()
        #expect(!store.settings.applicationVolumeMixingEnabled)
        #expect(store.settings.systemAVControls.outputVolumeEnabled)
        #expect(store.settings.systemAVControls.replacesSystemHUD)
        store.flushPendingChanges()
        #expect(FeatureSettingsStore(defaults: defaults).settings == store.settings)
        #expect(!window.isVisible)
    }

    @Test(arguments: [
        (volume: 1.0, muted: false, controlled: false, error: nil as String?, expected: nil as String?),
        (volume: 0.0, muted: false, controlled: false, error: nil, expected: nil),
        (volume: 0.4, muted: false, controlled: false, error: nil, expected: nil),
        (volume: 1.0, muted: true, controlled: false, error: nil, expected: nil),
        (volume: 0.4, muted: true, controlled: false, error: nil, expected: nil),
        (volume: 1.0, muted: true, controlled: true, error: nil, expected: nil),
        (volume: 0.4, muted: false, controlled: false, error: "denied", expected: "音量调整未生效"),
        (volume: 1.0, muted: true, controlled: false, error: "denied", expected: "音量调整未生效"),
        (volume: 0.4, muted: false, controlled: true, error: "other application failed", expected: nil),
        (volume: 1.0, muted: false, controlled: false, error: "other application failed", expected: nil),
    ])
    @MainActor
    func rowsStayQuietUntilControlFails(
        sample: (volume: Double, muted: Bool, controlled: Bool, error: String?, expected: String?)
    ) {
        let application = ApplicationVolumeApplication(
            id: "fixture.player", name: "Fixture Player", bundleIdentifier: "fixture.player",
            iconData: nil, volume: sample.volume, isMuted: sample.muted, isControlled: sample.controlled
        )
        #expect(ApplicationVolumeMixerModuleView.controlStatus(
            for: application, errorMessage: sample.error
        ) == sample.expected)
    }

    @MainActor
    private func accessibleElement(in root: NSObject, matching predicate: (String) -> Bool) -> NSObject? {
        let children = NSSelectorFromString("accessibilityChildren")
        var visited = Set<ObjectIdentifier>()
        func find(in object: NSObject) -> NSObject? {
            guard visited.insert(ObjectIdentifier(object)).inserted else { return nil }
            for key in ["accessibilityIdentifier", "accessibilityLabel", "accessibilityValue"] where object.responds(to: NSSelectorFromString(key)) {
                if let value = object.value(forKey: key) as? String, predicate(value) { return object }
            }
            if object.responds(to: children) {
                for child in object.value(forKey: "accessibilityChildren") as? [NSObject] ?? [] {
                    if let match = find(in: child) { return match }
                }
            }
            return nil
        }
        return find(in: root)
    }
}

private struct MixerLayoutProbe: NSViewRepresentable {
    let index: Int
    func makeNSView(context: Context) -> MixerLayoutProbeView { MixerLayoutProbeView(index: index) }
    func updateNSView(_ nsView: MixerLayoutProbeView, context: Context) {}
}

private final class MixerLayoutProbeView: NSView {
    let index: Int
    init(index: Int) {
        self.index = index
        super.init(frame: .zero)
    }
    required init?(coder: NSCoder) { fatalError() }
}

@MainActor
private final class VolumeLayoutMonitor: ApplicationVolumeSourceMonitoring {
    var sources: [AudioPlaybackSource] = []
    var onSourcesChanged: (@MainActor ([AudioPlaybackSource]) -> Void)?
    func start() {}
    func stop() {}
}

@MainActor
private final class VolumeLayoutBackend: ApplicationVolumeMixing {
    let isSupported: Bool
    var playingApplications: Set<String> = []
    var failure: ApplicationVolumeFailure?
    var reportsPlayback = true
    var retryIdentifiers: [String] = []
    var onOutputChanged: (@MainActor () -> Void)?
    var onControlFailure: (@MainActor (String, ApplicationVolumeFailure) -> Void)?
    var onPlaybackChanged: (@MainActor (Set<String>) -> Void)?

    init(isSupported: Bool) { self.isSupported = isSupported }
    func start() {}
    func stop(waitForHardware: Bool) { playingApplications = [] }
    func apply(
        _ requests: [ApplicationVolumeRequest], retryingApplication: String?,
        completion: @escaping @MainActor ([String: ApplicationVolumeFailure]) -> Void
    ) {
        if let retryingApplication { retryIdentifiers.append(retryingApplication) }
        completion(failure.map { failure in
            Dictionary(uniqueKeysWithValues: requests.map { ($0.id, failure) })
        } ?? [:])
        let playing = reportsPlayback ? Set(requests.map(\.id)) : []
        guard playing != playingApplications else { return }
        playingApplications = playing
        onPlaybackChanged?(playing)
    }
}
