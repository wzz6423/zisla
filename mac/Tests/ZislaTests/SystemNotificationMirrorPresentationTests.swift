import AppKit
import SwiftUI
import Testing
import ZislaCore
import ZislaKit

@testable import Zisla

@MainActor
@Suite(.serialized)
struct SystemNotificationMirrorPresentationTests {
    @Test(arguments: [IslandEdge.top, .right])
    func pressingMirroredNoticeOpensSourceAppAndDismissesWithoutOpeningOnClose(edge: IslandEdge) async throws {
        let releaseAccessibility = EnhancedAccessibilityTestScope.acquire()
        defer { releaseAccessibility() }

        let queue = SideNoticeQueue()
        defer { queue.removeAll() }
        let notice = SystemNotificationMirror.MirroredNotification(
            id: "101-1",
            appName: "Slack",
            appBundleIdentifier: "com.tinyspeck.slackmacgap",
            title: "Alice",
            body: "Build is green",
            createdAt: Date(timeIntervalSince1970: 42)
        ).makeNotice()

        var openedBundles: [String] = []
        queue.enqueue(notice, expiresAfter: nil)
        let presentation = try #require(SideNoticeLayoutEngine.transientCompactPresentation(for: queue.left + queue.right))
        let length = presentation.length(thickness: 32, edge: edge)
        let size = edge.isVertical ? CGSize(width: 32, height: length) : CGSize(width: length, height: 32)
        let host = NSHostingView(rootView: CompactPillStatusContent(
            presentation: presentation, text: presentation.text, edge: edge, visualizationStyle: .waveform,
            item: nil, date: .distantPast, queue: queue,
            onOpenNoticeApp: { openedBundles.append($0) }
        ))
        host.sizingOptions = []
        let window = NSWindow(contentRect: CGRect(origin: .zero, size: size),
                              styleMask: .borderless, backing: .buffered, defer: false)
        window.contentView = host
        window.isReleasedWhenClosed = false
        defer { window.close() }
        for _ in 0..<3 {
            host.layoutSubtreeIfNeeded()
            await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
        }

        let openButton = try #require(accessibleDescendant(in: host, identifier: "notice.open-app"))
        let press = NSSelectorFromString("accessibilityPerformPress")
        try #require(openButton.responds(to: press))
        _ = openButton.perform(press)
        await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
        #expect(openedBundles == ["com.tinyspeck.slackmacgap"])
        #expect(queue.left.isEmpty && queue.right.isEmpty)

        // Pressing dismiss removes the notice without invoking onOpenNoticeApp.
        openedBundles.removeAll()
        queue.enqueue(notice, expiresAfter: nil)
        for _ in 0..<3 {
            host.layoutSubtreeIfNeeded()
            await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
        }
        let dismissButton = try #require(accessibleDescendant(in: host, identifier: "notice.dismiss"))
        try #require(dismissButton.responds(to: press))
        _ = dismissButton.perform(press)
        await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
        #expect(openedBundles.isEmpty)
        #expect(queue.left.isEmpty && queue.right.isEmpty)
    }

    @Test
    func settingsToggleFollowsSideNoticesAvailabilityAndCallsOnEnableOnlyWhenTurnedOn() async throws {
        let releaseAccessibility = EnhancedAccessibilityTestScope.acquire()
        defer { releaseAccessibility() }
        let panel = NSPanel(contentRect: .init(x: -100_000, y: -100_000, width: 300, height: 100),
                            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        defer { panel.contentView = nil; panel.close() }

        for sideNoticesEnabled in [false, true] {
            for savedPreference in [false, true] {
                var settings = FeatureSettings.default
                settings.sideNoticesEnabled = sideNoticesEnabled
                settings.systemNotificationMirroringEnabled = savedPreference
                var enableRequests = 0
                let host = NSHostingView(rootView: SettingsView.systemNotificationMirroringToggle(
                    settings: Binding(get: { settings }, set: { settings = $0 }),
                    onEnable: { enableRequests += 1 }
                ))
                host.sizingOptions = []
                panel.contentView = host
                for _ in 0..<3 {
                    host.layoutSubtreeIfNeeded()
                    await withCheckedContinuation { continuation in
                        DispatchQueue.main.async { continuation.resume() }
                    }
                }
                func descendants(_ object: NSObject) -> [NSObject] {
                    let children = object.responds(to: NSSelectorFromString("accessibilityChildren"))
                        ? object.value(forKey: "accessibilityChildren") as? [NSObject] ?? [] : []
                    return [object] + children.flatMap(descendants)
                }
                let toggle = try #require(descendants(host).first {
                    $0.responds(to: NSSelectorFromString("accessibilityRole"))
                        && $0.value(forKey: "accessibilityRole") as? String == NSAccessibility.Role.checkBox.rawValue
                })
                #expect(try #require(toggle.value(forKey: "isAccessibilityEnabled") as? Bool) == sideNoticesEnabled)
                #expect(try #require(toggle.value(forKey: "accessibilityValue") as? Int) == (savedPreference ? 1 : 0))
                let press = NSSelectorFromString("accessibilityPerformPress")
                try #require(toggle.responds(to: press))
                _ = toggle.perform(press)
                #expect(settings.systemNotificationMirroringEnabled == (sideNoticesEnabled ? !savedPreference : savedPreference))
                #expect(enableRequests == (sideNoticesEnabled && !savedPreference ? 1 : 0))
                #expect(settings.systemNotificationMirroringActive == (sideNoticesEnabled && settings.systemNotificationMirroringEnabled))
            }
        }
    }

    @Test(arguments: AppLanguage.allCases)
    func settingsSearchFindsMirrorToggleInEveryLanguage(language: AppLanguage) {
        let titleQuery = AppLocalization.string("系统通知镜像", language: language)
        let matches = SettingsSearchIndex.results(
            for: titleQuery,
            settings: .default,
            locale: language.locale,
            displayCount: 1
        )
        #expect(matches.contains { $0.section == .informationOthers && $0.anchor == .row("系统通知镜像") })
        #expect(!matches.contains { $0.section == .features && $0.anchor == .row("系统通知镜像") })

        let accessibilityQuery = AppLocalization.string(OnboardingPermissionID.accessibility.titleKey, language: language)
        let keywordMatches = SettingsSearchIndex.results(
            for: accessibilityQuery,
            settings: .default,
            locale: language.locale,
            displayCount: 1
        )
        #expect(keywordMatches.contains { $0.section == .informationOthers && $0.anchor == .row("系统通知镜像") })
        #expect(!keywordMatches.contains { $0.section == .features && $0.anchor == .row("系统通知镜像") })
    }

    @Test
    func everyLanguageTranslatesMirrorKeysAndSymbolsExist() throws {
        #expect(NSImage(systemSymbolName: SystemNotificationMirror.fallbackSymbolName, accessibilityDescription: nil) != nil)
        #expect(NSImage(systemSymbolName: "bell.badge.fill", accessibilityDescription: nil) != nil)

        let keys = [
            "系统通知镜像",
            "将其他应用的系统通知横幅镜像到灵动岛",
            "打开 %@",
            "清除全部通知",
            OnboardingPermissionID.accessibility.bodyKey,
        ]
        #expect(AppLanguage.allCases.count == 17)
        for language in AppLanguage.allCases {
            let table = try #require(Self.stringsTable(for: language), "Missing table for \(language.rawValue)")
            for key in keys {
                let value = try #require(table[key], "\(language.rawValue) missing \(key)")
                #expect(!value.isEmpty)
                #expect(Self.placeholders(in: value) == Self.placeholders(in: key),
                        "\(language.rawValue) placeholder mismatch for \(key)")
                #expect(AppLocalization.string(key, locale: language.locale) == value)
                if language != .simplifiedChinese {
                    #expect(value != key, "\(language.rawValue) did not translate \(key)")
                }
            }
        }
        #expect(AppLocalization.string("系统通知镜像", language: .english) == "Mirror System Notifications")
        #expect(AppLocalization.string("系统通知镜像", language: .arabic) == "عكس إشعارات النظام")
        #expect(AppLocalization.string("系统通知镜像", language: .japanese) == "システム通知ミラーリング")
        #expect(AppLocalization.string("系统通知镜像", language: .traditionalChinese) == "系統通知鏡像")
    }

    @Test
    func dashboardCardHandlesSingleStackExpandCollapseAndToolbarClearVisibility() async throws {
        let releaseAccessibility = EnhancedAccessibilityTestScope.acquire()
        defer { releaseAccessibility() }

        #expect(IslandRootView.showsClearMirroredNotificationsButton(activeModule: .dashboard, hasMirroredNotifications: true))
        #expect(!IslandRootView.showsClearMirroredNotificationsButton(activeModule: .dashboard, hasMirroredNotifications: false))
        #expect(!IslandRootView.showsClearMirroredNotificationsButton(activeModule: .clipboard, hasMirroredNotifications: true))
        #expect(!IslandRootView.showsClearMirroredNotificationsButton(activeModule: nil, hasMirroredNotifications: true))

        let inbox = MirroredNotificationInbox()
        let first = SystemNotificationMirror.MirroredNotification(
            id: "201-1",
            appName: "Slack",
            appBundleIdentifier: "com.tinyspeck.slackmacgap",
            title: "Alice",
            body: "First message"
        ).makeNotice()
        let second = SystemNotificationMirror.MirroredNotification(
            id: "201-2",
            appName: "Slack",
            appBundleIdentifier: "com.tinyspeck.slackmacgap",
            title: "Bob",
            body: "Second message"
        ).makeNotice()
        inbox.append(first)
        inbox.append(second)
        #expect(inbox.displayedCardCount == 1)
        let stackCard = try #require(inbox.displayedCards.first)
        guard case .stack(let group) = stackCard else {
            Issue.record("Expected same-source notifications to stack")
            return
        }
        #expect(group.count == 2)
        #expect(group.latest.id == second.id)

        var openedBundles: [String] = []
        var dismissedNotices: [String] = []
        var dismissedGroups: [String] = []
        var toggledStacks: [String] = []
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 260, height: IslandDashboardLayout.cardHeight),
                              styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        let press = NSSelectorFromString("accessibilityPerformPress")

        func mount(_ card: MirroredNotificationInbox.DisplayedCard) async -> NSHostingView<DashboardMirroredNotificationCard> {
            let host = NSHostingView(rootView: DashboardMirroredNotificationCard(
                card: card,
                onOpenApp: { bundleID, noticeID in
                    openedBundles.append(bundleID)
                    dismissedNotices.append(noticeID)
                    inbox.remove(id: noticeID)
                },
                onDismissNotice: { noticeID in
                    dismissedNotices.append(noticeID)
                    inbox.remove(id: noticeID)
                },
                onDismissGroup: { sourceKey in
                    dismissedGroups.append(sourceKey)
                    _ = inbox.removeGroup(sourceKey: sourceKey)
                },
                onToggleStack: { sourceKey in
                    toggledStacks.append(sourceKey)
                    inbox.toggleExpanded(forSourceKey: sourceKey)
                }
            ))
            host.sizingOptions = []
            window.contentView = host
            for _ in 0..<3 {
                host.layoutSubtreeIfNeeded()
                await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
            }
            return host
        }

        // Pressing a stacked card expands it without opening the app.
        let stackHost = await mount(stackCard)
        let expandButton = try #require(accessibleDescendant(in: stackHost, identifier: "dashboard.notice.expand-stack"))
        try #require(expandButton.responds(to: press))
        _ = expandButton.perform(press)
        await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
        #expect(toggledStacks == [group.id])
        #expect(openedBundles.isEmpty)
        #expect(inbox.displayedCardCount == 2)
        #expect(IslandDashboardLayout.cardRowCount(forCardCount: inbox.displayedCardCount) == 1)

        // Pressing collapse on the expanded group's first card re-stacks the group.
        let expandedHeaderCard = try #require(inbox.displayedCards.first)
        let expandedHost = await mount(expandedHeaderCard)
        let collapseButton = try #require(accessibleDescendant(in: expandedHost, identifier: "dashboard.notice.collapse-stack"))
        try #require(collapseButton.responds(to: press))
        _ = collapseButton.perform(press)
        await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
        #expect(inbox.displayedCardCount == 1)

        // Re-expand and verify clicking an expanded item opens the app and removes just that item.
        inbox.setExpanded(true, forSourceKey: group.id)
        let openHost = await mount(try #require(inbox.displayedCards.first))
        let openButton = try #require(accessibleDescendant(in: openHost, identifier: "dashboard.notice.open-app"))
        try #require(openButton.responds(to: press))
        _ = openButton.perform(press)
        await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
        #expect(openedBundles == ["com.tinyspeck.slackmacgap"])
        #expect(dismissedNotices == [second.id])
        #expect(inbox.notifications.map(\.id) == [first.id])
        #expect(inbox.expandedSourceKeys.isEmpty)

        // Dismissing a remaining single card removes it without opening the app.
        openedBundles.removeAll()
        let singleHost = await mount(try #require(inbox.displayedCards.first))
        let dismissButton = try #require(accessibleDescendant(in: singleHost, identifier: "dashboard.notice.dismiss"))
        try #require(dismissButton.responds(to: press))
        _ = dismissButton.perform(press)
        await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
        #expect(openedBundles.isEmpty)
        #expect(inbox.isEmpty)

        // Dismissing a collapsed stack clears the entire source group.
        inbox.append(first)
        inbox.append(second)
        let dismissStackHost = await mount(try #require(inbox.displayedCards.first))
        let stackDismissButton = try #require(accessibleDescendant(in: dismissStackHost, identifier: "dashboard.notice.dismiss"))
        try #require(stackDismissButton.responds(to: press))
        _ = stackDismissButton.perform(press)
        await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
        #expect(dismissedGroups == [group.id])
        #expect(inbox.isEmpty)
    }

    private func accessibleDescendant(in root: NSObject, identifier: String) -> NSObject? {
        var visited = Set<ObjectIdentifier>()
        func find(_ element: NSObject) -> NSObject? {
            guard visited.insert(ObjectIdentifier(element)).inserted else { return nil }
            if element.responds(to: NSSelectorFromString("accessibilityIdentifier")),
               element.value(forKey: "accessibilityIdentifier") as? String == identifier {
                return element
            }
            guard element.responds(to: NSSelectorFromString("accessibilityChildren")) else { return nil }
            let children = element.value(forKey: "accessibilityChildren") as? [NSObject] ?? []
            for child in children {
                if let match = find(child) { return match }
            }
            return nil
        }
        return find(root)
    }

    private static func placeholders(in value: String) -> [String] {
        let pattern = try! NSRegularExpression(pattern: "%(?:\\d+\\$)?[@diuoxXfegGs]")
        return pattern.matches(in: value, range: NSRange(value.startIndex..., in: value)).map {
            String(value[Range($0.range, in: value)!])
        }
    }

    private static func stringsTable(for language: AppLanguage) -> [String: String]? {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Resources/Localization/\(language.rawValue).lproj/Localizable.strings")
        return NSDictionary(contentsOf: url) as? [String: String]
    }
}
