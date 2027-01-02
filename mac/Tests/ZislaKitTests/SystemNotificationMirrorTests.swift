import Foundation
import Testing
@testable import ZislaCore
@testable import ZislaKit

@MainActor
struct SystemNotificationMirrorTests {
    @Test
    func disabledOrUntrustedMirrorSubscribesToNothing() {
        let fixture = Fixture()
        let mirror = SystemNotificationMirror(dependencies: fixture.dependencies)
        mirror.setEnabled(false) { _ in Issue.record("Disabled mirror must not emit") }
        #expect(fixture.processReads == 0 && fixture.eventCallbacks.isEmpty && fixture.processChanged == nil)

        fixture.trusted = false
        mirror.setEnabled(true) { _ in Issue.record("Untrusted mirror must not emit") }
        #expect(fixture.processReads == 0 && fixture.eventCallbacks.isEmpty && fixture.processChanged == nil)
    }

    @Test
    func disablingRevokingTrustAndDeinitCleanAllSubscriptionsAndPendingReads() throws {
        let fixture = Fixture()
        var received: [SystemNotificationMirror.MirroredNotification] = []
        var mirror: SystemNotificationMirror? = SystemNotificationMirror(dependencies: fixture.dependencies)
        weak let weakMirror = mirror
        mirror?.setEnabled(true) { received.append($0) }

        let fireEvent = try #require(fixture.eventCallbacks[101])
        fixture.windows[101] = [fixture.bannerWindow(appIcon: "Slack", texts: ["Alice", "Deploy ready"])]
        fireEvent()
        let pendingRead = try #require(fixture.pendingReads.last)

        mirror?.stop()
        #expect(fixture.cancelledReads == 1)
        #expect(fixture.stoppedObservers == [101] && fixture.processChanged == nil)
        pendingRead.action()
        #expect(received.isEmpty)

        mirror?.setEnabled(true) { received.append($0) }
        let resumedEvent = try #require(fixture.eventCallbacks[101])
        fixture.trusted = false
        resumedEvent()
        fixture.flushPendingReads()
        #expect(received.isEmpty)
        #expect(fixture.stoppedObservers == [101, 101] && fixture.processChanged == nil)

        fixture.trusted = true
        mirror?.setEnabled(true) { received.append($0) }
        let deinitEvent = try #require(fixture.eventCallbacks[101])
        deinitEvent()
        mirror = nil
        #expect(weakMirror == nil)
        #expect(fixture.stoppedObservers == [101, 101, 101] && fixture.processChanged == nil)
        fixture.flushPendingReads()
        #expect(received.isEmpty)
    }

    @Test
    func relaunchReplacesObserverAndSeedsExistingBannersWithoutReplaying() throws {
        let fixture = Fixture()
        fixture.windows[101] = [fixture.bannerWindow(appIcon: "Slack", texts: ["Old", "Already visible"])]
        let mirror = SystemNotificationMirror(dependencies: fixture.dependencies)
        defer { mirror.stop() }
        var received: [SystemNotificationMirror.MirroredNotification] = []
        mirror.setEnabled(true) { received.append($0) }
        #expect(received.isEmpty)

        let oldEvent = try #require(fixture.eventCallbacks[101])
        fixture.processes = [202]
        fixture.windows[202] = [fixture.bannerWindow(appIcon: "Slack", texts: ["Seeded", "On relaunch"])]
        fixture.processChanged?()

        #expect(fixture.stoppedObservers == [101])
        #expect(fixture.eventCallbacks[202] != nil)
        #expect(received.isEmpty)

        oldEvent()
        fixture.flushPendingReads()
        #expect(received.isEmpty)

        fixture.windows[202]?.append(fixture.bannerWindow(appIcon: "Mail", texts: ["Bob", "Invoice"]))
        let relaunchedEvent = try #require(fixture.eventCallbacks[202])
        relaunchedEvent()
        fixture.flushPendingReads()
        #expect(received.count == 1)
        #expect(received.first?.appName == "Mail")
        #expect(received.first?.title == "Bob")
        #expect(received.first?.body == "Invoice")
    }

    @Test
    func unavailableObserverFailsQuietlyAndRecoversOnNextProcessChange() throws {
        let fixture = Fixture()
        fixture.observerUnavailable = true
        let mirror = SystemNotificationMirror(dependencies: fixture.dependencies)
        defer { mirror.stop() }
        var received: [SystemNotificationMirror.MirroredNotification] = []
        mirror.setEnabled(true) { received.append($0) }
        #expect(fixture.eventCallbacks.isEmpty && received.isEmpty)

        fixture.observerUnavailable = false
        fixture.processChanged?()
        fixture.windows[101] = [fixture.bannerWindow(appIcon: "Slack", texts: ["Alice", "Recovered"])]
        let recoveredEvent = try #require(fixture.eventCallbacks[101])
        recoveredEvent()
        fixture.flushPendingReads()
        #expect(received.count == 1)
        #expect(received.first?.body == "Recovered")
    }

    @Test
    func burstsCoalesceAndDedupAcrossLayoutUpdatesAndTTLCoolDown() throws {
        let fixture = Fixture()
        let mirror = SystemNotificationMirror(dependencies: fixture.dependencies)
        defer { mirror.stop() }
        var received: [SystemNotificationMirror.MirroredNotification] = []
        mirror.setEnabled(true) { received.append($0) }

        let fireEvent = try #require(fixture.eventCallbacks[101])
        fixture.windows[101] = [fixture.bannerWindow(appIcon: "Slack", texts: ["Alice", "Build passed"])]
        fireEvent()
        fireEvent()
        fireEvent()
        #expect(fixture.cancelledReads == 2)
        let readsBefore = fixture.windowReads
        fixture.flushPendingReads()
        #expect(fixture.windowReads == readsBefore + 1)
        #expect(received.count == 1)

        // Same banner still visible across a later layout update must not re-emit.
        fireEvent()
        fixture.flushPendingReads()
        #expect(received.count == 1)

        // Different banner from the same app emits immediately.
        fixture.windows[101] = [
            fixture.bannerWindow(appIcon: "Slack", texts: ["Alice", "Build passed"]),
            fixture.bannerWindow(appIcon: "Slack", texts: ["Alice", "Second update"]),
        ]
        fireEvent()
        fixture.flushPendingReads()
        #expect(received.count == 2)

        // Identical banner dismissed and reposted inside cooldown stays suppressed.
        fixture.windows[101] = []
        fireEvent()
        fixture.flushPendingReads()
        fixture.uptime += 5
        fixture.windows[101] = [fixture.bannerWindow(appIcon: "Slack", texts: ["Alice", "Build passed"])]
        fireEvent()
        fixture.flushPendingReads()
        #expect(received.count == 2)

        // After the 10-second cooldown, the same content emits again with a new ID.
        fixture.windows[101] = []
        fireEvent()
        fixture.flushPendingReads()
        fixture.uptime += 6
        fixture.windows[101] = [fixture.bannerWindow(appIcon: "Slack", texts: ["Alice", "Build passed"])]
        fireEvent()
        fixture.flushPendingReads()
        #expect(received.count == 3)
        #expect(received[0].id != received[2].id)
    }

    @Test
    func recentFingerprintCacheEvictsOldestEntriesAtCapacity() throws {
        let fixture = Fixture()
        let mirror = SystemNotificationMirror(dependencies: fixture.dependencies)
        defer { mirror.stop() }
        var received: [SystemNotificationMirror.MirroredNotification] = []
        mirror.setEnabled(true) { received.append($0) }
        let fireEvent = try #require(fixture.eventCallbacks[101])

        // Emit 65 distinct banners within the cooldown window to overflow capacity (64).
        let total = SystemNotificationMirror.maxRecentFingerprints + 1
        for index in 0..<total {
            fixture.windows[101] = [fixture.bannerWindow(appIcon: "Slack", texts: ["Msg \(index)", "Body \(index)"])]
            fireEvent()
            fixture.flushPendingReads()
        }
        #expect(received.count == total)

        // The newest banner stays deduplicated after dismissal within cooldown.
        fixture.windows[101] = []
        fireEvent()
        fixture.flushPendingReads()
        fixture.windows[101] = [fixture.bannerWindow(appIcon: "Slack", texts: ["Msg \(total - 1)", "Body \(total - 1)"])]
        fireEvent()
        fixture.flushPendingReads()
        #expect(received.count == total)

        // The evicted oldest banner can emit again even within the cooldown window.
        fixture.windows[101] = [fixture.bannerWindow(appIcon: "Slack", texts: ["Msg 0", "Body 0"])]
        fireEvent()
        fixture.flushPendingReads()
        #expect(received.count == total + 1)
        #expect(received.last?.title == "Msg 0")
    }

    @Test
    func walkRespectsNodeBudgetTimeBudgetAndPrunesSubtrees() {
        var visited: [Int] = []
        SystemNotificationMirror.walk(0, maxNodes: 10, maxDuration: 1, children: { [$0 + 1] }, now: { 0 }) {
            visited.append($0)
            return true
        }
        #expect(visited == Array(0..<10))

        visited = []
        var clock: TimeInterval = 0
        SystemNotificationMirror.walk(0, maxNodes: 96, maxDuration: 0.15, children: { [$0 + 1] }, now: { clock }) {
            visited.append($0)
            clock += 0.1
            return true
        }
        #expect(visited == [0, 1])

        visited = []
        SystemNotificationMirror.walk(0, maxNodes: 96, maxDuration: 1, children: { node in
            switch node {
            case 0: [1, 2]
            case 1: [10]
            case 2: [20]
            default: []
            }
        }, now: { 0 }) { node in
            visited.append(node)
            return node != 1
        }
        #expect(visited == [0, 1, 2, 20])
    }

    @Test
    func parsesMacOS14MacOS15AndDescriptionOnlyLayouts() throws {
        let fixture = Fixture()

        // macOS 15/26/27 layout: icon description + [title, body].
        let modern = try #require(SystemNotificationMirror.parse(
            .init(subrole: "AXNotificationCenterBanner", title: nil, description: nil,
                  appIconDescription: "Slack", staticTexts: ["Alice", "Ship it"]),
            resolveApplication: fixture.resolveApp,
            ownBundleIdentifiers: fixture.ownBundles,
            ownApplicationNames: fixture.ownNames
        ))
        #expect(modern.appName == "Slack")
        #expect(modern.appBundleIdentifier == "com.tinyspeck.slackmacgap")
        #expect(modern.title == "Alice")
        #expect(modern.body == "Ship it")

        // macOS 14 layout: staticTexts includes leading app name.
        let legacy = try #require(SystemNotificationMirror.parse(
            .init(subrole: "AXNotificationCenterAlert", title: nil, description: nil,
                  appIconDescription: nil, staticTexts: ["Mail", "Project update", "Ready for review"]),
            resolveApplication: fixture.resolveApp,
            ownBundleIdentifiers: fixture.ownBundles,
            ownApplicationNames: fixture.ownNames
        ))
        #expect(legacy.appName == "Mail")
        #expect(legacy.appBundleIdentifier == "com.apple.mail")
        #expect(legacy.title == "Project update")
        #expect(legacy.body == "Ready for review")

        // Combined AXDescription-only layout (SwiftUI fallback with multiple trailing system suffixes).
        let described = try #require(SystemNotificationMirror.parse(
            .init(subrole: "AXNotificationCenterBannerStack", title: nil, description: "Slack, Bob, Deploy ready, stacked, from iPhone",
                  appIconDescription: nil, staticTexts: []),
            resolveApplication: fixture.resolveApp,
            ownBundleIdentifiers: fixture.ownBundles,
            ownApplicationNames: fixture.ownNames
        ))
        #expect(described.appName == "Slack")
        #expect(described.title == "Bob")
        #expect(described.body == "Deploy ready")

        // macOS 27 live banner layout: no AXImage/AXTitle; AXDescription prefixes "<appName> <firstText>, ...".
        let macOS27 = try #require(SystemNotificationMirror.parse(
            .init(
                subrole: "AXNotificationCenterBanner",
                title: nil,
                description: "脚本编辑器 Alice (#1), zisla-dev, Build is green",
                appIconDescription: nil,
                staticTexts: ["Alice (#1)", "zisla-dev", "Build is green"]
            ),
            resolveApplication: fixture.resolveApp,
            ownBundleIdentifiers: fixture.ownBundles,
            ownApplicationNames: fixture.ownNames
        ))
        #expect(macOS27.appName == "脚本编辑器")
        #expect(macOS27.appBundleIdentifier == "com.apple.ScriptEditor2")
        #expect(macOS27.title == "Alice (#1)")
        #expect(macOS27.body == "zisla-dev · Build is green")

        // Commas inside the title still resolve the space-separated app prefix, and unknown prefixes stay intact.
        let commaTitle = try #require(SystemNotificationMirror.parse(
            .init(
                subrole: "AXNotificationCenterBanner",
                title: nil,
                description: "UnknownApp Hello, world, body",
                appIconDescription: nil,
                staticTexts: ["Hello, world", "body"]
            ),
            resolveApplication: fixture.resolveApp,
            ownBundleIdentifiers: fixture.ownBundles,
            ownApplicationNames: fixture.ownNames
        ))
        #expect(commaTitle.appName == "UnknownApp")
        #expect(commaTitle.appBundleIdentifier == nil)
        #expect(commaTitle.title == "Hello, world")
        #expect(commaTitle.body == "body")

        // A banner titled after another app must resolve from the AXDescription app prefix, not the title.
        let spoofedTitle = try #require(SystemNotificationMirror.parse(
            .init(
                subrole: "AXNotificationCenterBanner",
                title: nil,
                description: "脚本编辑器 Mail, Not really Mail",
                appIconDescription: nil,
                staticTexts: ["Mail", "Not really Mail"]
            ),
            resolveApplication: fixture.resolveApp,
            ownBundleIdentifiers: fixture.ownBundles,
            ownApplicationNames: fixture.ownNames
        ))
        #expect(spoofedTitle.appName == "脚本编辑器")
        #expect(spoofedTitle.appBundleIdentifier == "com.apple.ScriptEditor2")
        #expect(spoofedTitle.title == "Mail")
        #expect(spoofedTitle.body == "Not really Mail")
    }

    @Test
    func resolvesMultiWordAppPrefixWithoutSubstringCollisionOrFalseSelfDrop() throws {
        let fixture = Fixture()

        let chrome = try #require(SystemNotificationMirror.parse(
            .init(
                subrole: "AXNotificationCenterBanner",
                title: nil,
                description: "Google Chrome Chrome, Update ready",
                appIconDescription: nil,
                staticTexts: ["Chrome", "Update ready"]
            ),
            resolveApplication: fixture.resolveApp,
            ownBundleIdentifiers: fixture.ownBundles,
            ownApplicationNames: fixture.ownNames
        ))
        #expect(chrome.appName == "Google Chrome")
        #expect(chrome.appBundleIdentifier == "com.google.chrome")
        #expect(chrome.title == "Chrome")
        #expect(chrome.body == "Update ready")

        let helper = try #require(SystemNotificationMirror.parse(
            .init(
                subrole: "AXNotificationCenterBanner",
                title: nil,
                description: "Zisla Helper Helper, Background sync done",
                appIconDescription: nil,
                staticTexts: ["Helper", "Background sync done"]
            ),
            resolveApplication: fixture.resolveApp,
            ownBundleIdentifiers: fixture.ownBundles,
            ownApplicationNames: fixture.ownNames
        ))
        #expect(helper.appName == "Zisla Helper")
        #expect(helper.appBundleIdentifier == "dev.wzz.zisla.helper")
        #expect(helper.title == "Helper")
        #expect(helper.body == "Background sync done")
    }

    @Test
    func resolvesDescriptionPrefixWhenTitleExceedsBodyMaxLength() throws {
        let fixture = Fixture()
        let longTitle = String(repeating: "a", count: 130)
        let parsed = try #require(SystemNotificationMirror.parse(
            .init(
                subrole: "AXNotificationCenterBanner",
                title: nil,
                description: "Google Chrome \(longTitle), Update ready",
                appIconDescription: nil,
                staticTexts: [longTitle, "Update ready"]
            ),
            resolveApplication: fixture.resolveApp,
            ownBundleIdentifiers: fixture.ownBundles,
            ownApplicationNames: fixture.ownNames
        ))
        #expect(parsed.appName == "Google Chrome")
        #expect(parsed.appBundleIdentifier == "com.google.chrome")
        #expect(parsed.title == String(repeating: "a", count: SystemNotificationMirror.titleMaxLength) + "…")
        #expect(parsed.body == "Update ready")
    }

    @Test
    func cachesParsedBannersAcrossRepeatedLayoutEventsAndInvalidatesOnChange() throws {
        let fixture = Fixture()
        fixture.windows[101] = [fixture.bannerWindow(appIcon: "Slack", texts: ["Alice", "Build passed"])]
        let mirror = SystemNotificationMirror(dependencies: fixture.dependencies)
        defer { mirror.stop() }
        var received: [SystemNotificationMirror.MirroredNotification] = []
        mirror.setEnabled(true) { received.append($0) }

        #expect(fixture.resolveCalls == 1)
        let fireEvent = try #require(fixture.eventCallbacks[101])
        for _ in 0..<10 {
            fireEvent()
            fixture.flushPendingReads()
        }
        #expect(fixture.resolveCalls == 1)
        #expect(received.isEmpty)

        fixture.windows[101] = [fixture.bannerWindow(appIcon: "Slack", texts: ["Alice", "Deploy finished"])]
        fireEvent()
        fixture.flushPendingReads()
        #expect(fixture.resolveCalls == 2)
        #expect(received.count == 1)
        #expect(received.first?.body == "Deploy finished")

        // Changing ownApplicationNames invalidates the cached parse result for unchanged banners.
        fixture.applicationNames = ["Zisla", "zisla", "Slack"]
        fireEvent()
        fixture.flushPendingReads()
        #expect(fixture.resolveCalls == 3)
    }

    @Test
    func rejectsSidebarHistoryWidgetsEmptyShellsAndSelfNotifications() throws {
        let fixture = Fixture()
        let mirror = SystemNotificationMirror(dependencies: fixture.dependencies)
        defer { mirror.stop() }
        var received: [SystemNotificationMirror.MirroredNotification] = []
        mirror.setEnabled(true) { received.append($0) }

        let fireEvent = try #require(fixture.eventCallbacks[101])
        fixture.windows[101] = [
            .init(containsSidebarMarker: true, banners: [
                .init(subrole: "AXNotificationCenterBanner", title: "Slack", description: nil,
                      appIconDescription: "Slack", staticTexts: ["History", "Ignore"]),
            ]),
            .init(containsSidebarMarker: false, banners: (0..<5).map {
                .init(subrole: "AXNotificationCenterBanner", title: "Slack", description: nil,
                      appIconDescription: "Slack", staticTexts: ["Dump \($0)", "Ignore"])
            }),
            .init(containsSidebarMarker: false, banners: [
                .init(subrole: "AXUnknownWidget", title: "Weather", description: nil,
                      appIconDescription: "Weather", staticTexts: ["22°"]),
                .init(subrole: "AXNotificationCenterBanner", title: "Slack", description: nil,
                      appIconDescription: "Slack", staticTexts: []),
                .init(subrole: "AXNotificationCenterBanner", title: "Zisla", description: nil,
                      appIconDescription: "Zisla", staticTexts: ["Pomodoro done"]),
                .init(subrole: "AXNotificationCenterBanner", title: "SelfByBundle", description: nil,
                      appIconDescription: "SelfAlias", staticTexts: ["Should be ignored"]),
            ]),
        ]
        fireEvent()
        fixture.flushPendingReads()
        #expect(received.isEmpty)

        // A previously empty shell must not block the later populated banner update.
        fixture.windows[101] = [fixture.bannerWindow(appIcon: "Slack", texts: ["Alice", "Populated later"])]
        fireEvent()
        fixture.flushPendingReads()
        #expect(received.count == 1)
        #expect(received.first?.body == "Populated later")
    }

    @Test
    func sanitizesUntrustedTextAndPassesSeededFuzzInvariants() throws {
        let fixture = Fixture()
        let hostile = "\u{202E}\u{0000}Hello\u{0007}\n  \tWorld\u{2066}" + String(repeating: "A", count: 400)
        let parsed = try #require(SystemNotificationMirror.parse(
            .init(subrole: "AXNotificationCenterBanner", title: "\u{202E}Slack\u{0000}",
                  description: nil, appIconDescription: "Slack\u{200F}", staticTexts: [hostile, hostile]),
            resolveApplication: fixture.resolveApp,
            ownBundleIdentifiers: fixture.ownBundles,
            ownApplicationNames: fixture.ownNames
        ))
        #expect(parsed.appName == "Slack")
        #expect(parsed.title.count == SystemNotificationMirror.titleMaxLength + 1)
        #expect(parsed.body.count == SystemNotificationMirror.bodyMaxLength + 1)
        #expect(!parsed.title.contains("\u{202E}") && !parsed.title.contains("\u{0000}"))
        #expect(!parsed.body.contains("\u{2066}") && !parsed.body.contains("\u{0007}"))

        // Deterministic seeded fuzz over random banner snapshots.
        var rng = SeededGenerator(state: 0x5EED_2026)
        let alphabet = ["a", "Z", "中", " ", "\n", "\t", ",", "，", "\u{0000}", "\u{0007}", "\u{202E}", "\u{2066}", "\u{200F}"]
        let subroles = ["AXNotificationCenterBanner", "AXNotificationCenterAlert", "AXWidget", ""]
        let forbidden: Set<UInt32> = [0x0000, 0x0007, 0x061C, 0x200E, 0x200F, 0x202A, 0x202B, 0x202C, 0x202D, 0x202E, 0x2066, 0x2067, 0x2068, 0x2069]

        for _ in 0..<200 {
            let subrole = subroles[Int(rng.next() % UInt64(subroles.count))]
            func randomText() -> String {
                let len = Int(rng.next() % 180)
                return (0..<len).map { _ in alphabet[Int(rng.next() % UInt64(alphabet.count))] }.joined()
            }
            let textCount = Int(rng.next() % 4)
            let snapshot = SystemNotificationMirror.BannerSnapshot(
                subrole: subrole,
                title: rng.next() % 2 == 0 ? nil : randomText(),
                description: rng.next() % 2 == 0 ? nil : randomText(),
                appIconDescription: rng.next() % 2 == 0 ? nil : randomText(),
                staticTexts: (0..<textCount).map { _ in randomText() }
            )
            if let result = SystemNotificationMirror.parse(
                snapshot,
                resolveApplication: fixture.resolveApp,
                ownBundleIdentifiers: fixture.ownBundles,
                ownApplicationNames: fixture.ownNames
            ) {
                #expect(!result.title.isEmpty || !result.body.isEmpty)
                #expect(result.appName.count <= SystemNotificationMirror.appNameMaxLength + 1)
                #expect(result.title.count <= SystemNotificationMirror.titleMaxLength + 1)
                #expect(result.body.count <= SystemNotificationMirror.bodyMaxLength + 1)
                for field in [result.appName, result.title, result.body] {
                    #expect(!field.unicodeScalars.contains { forbidden.contains($0.value) })
                }
                if let bundle = result.appBundleIdentifier {
                    #expect(!fixture.ownBundles.contains(bundle.lowercased()))
                }
            }
        }
    }

    @Test
    func layoutBubblesAndDisplayDurationHandleMirroredNotices() throws {
        let short = SystemNotificationMirror.MirroredNotification(
            id: "101-1", appName: "Calendar", appBundleIdentifier: "com.apple.iCal",
            title: "Calendar", body: "Standup in 5m", createdAt: Date(timeIntervalSince1970: 10)
        ).makeNotice()
        #expect(short.id == "system-notification-101-1")
        #expect(short.style == .message)
        #expect(short.symbolName == SystemNotificationMirror.fallbackSymbolName)

        let presentation = try #require(SideNoticeLayoutEngine.transientCompactPresentation(for: [short]))
        #expect(presentation.text == "Calendar · Standup in 5m")
        #expect(presentation.dismissalIDs == [short.id])

        var settings = FeatureSettings.default
        settings.collapsedIslandBubblesEnabled = true
        let bubbles = CollapsedIslandBubbles(notices: [short], settings: settings)
        #expect(bubbles.items.count == 1)
        #expect(bubbles.items.first?.presentation.dismissalIDs == [short.id])

        let long = SystemNotificationMirror.MirroredNotification(
            id: "101-2", appName: "Mail", appBundleIdentifier: "com.apple.mail",
            title: "Quarterly Update", body: String(repeating: "Detailed summary line ", count: 10),
            createdAt: Date(timeIntervalSince1970: 20)
        ).makeNotice()
        let shortDuration = SystemNotificationMirror.displayDuration(for: short)
        let longDuration = SystemNotificationMirror.displayDuration(for: long)
        #expect(shortDuration == SystemNotificationMirror.minimumDisplaySeconds)
        #expect(longDuration > shortDuration)
        #expect(longDuration <= SystemNotificationMirror.maximumDisplaySeconds)
    }

    @Test
    func inboxStacksBySourceExpandsCollapsesEvictsAndAutoExpires() async throws {
        final class SleepGate: @unchecked Sendable {
            private let lock = NSLock()
            private var continuations: [CheckedContinuation<Void, Error>] = []

            func wait() async throws {
                try Task.checkCancellation()
                try await withCheckedThrowingContinuation { continuation in
                    lock.withLock { continuations.append(continuation) }
                }
            }

            func resumeAll() {
                let pending = lock.withLock {
                    let current = continuations
                    continuations.removeAll()
                    return current
                }
                for continuation in pending {
                    continuation.resume(returning: ())
                }
            }
        }

        var currentTime = Date(timeIntervalSince1970: 1_000)
        let sleepGate = SleepGate()
        defer { sleepGate.resumeAll() }
        let inbox = MirroredNotificationInbox(
            retentionSeconds: 60,
            maxPerSource: 3,
            maxTotal: 5,
            now: { currentTime },
            sleeper: { _ in try await sleepGate.wait() }
        )

        func makeNotice(_ id: String, app: String, bundle: String?) -> IslandNotice {
            SystemNotificationMirror.MirroredNotification(
                id: id,
                appName: app,
                appBundleIdentifier: bundle,
                title: "Title \(id)",
                body: "Body \(id)",
                createdAt: currentTime
            ).makeNotice()
        }

        // Same-source notifications stack newest-first; distinct sources stay separate.
        inbox.append(makeNotice("1", app: "Slack", bundle: "com.tinyspeck.slackmacgap"))
        currentTime.addTimeInterval(10)
        inbox.append(makeNotice("2", app: "Mail", bundle: "com.apple.mail"))
        currentTime.addTimeInterval(10)
        inbox.append(makeNotice("3", app: "Slack", bundle: "com.tinyspeck.slackmacgap"))

        #expect(inbox.groups.map(\.id) == ["bundle:com.tinyspeck.slackmacgap", "bundle:com.apple.mail"])
        #expect(inbox.displayedCardCount == 2)
        guard case .stack(let slackStack) = inbox.displayedCards.first else {
            Issue.record("Expected Slack notifications to be stacked")
            return
        }
        #expect(slackStack.notices.map(\.id) == ["system-notification-3", "system-notification-1"])

        // Expanding reveals individual items with a collapse header only on the first card.
        inbox.toggleExpanded(forSourceKey: slackStack.id)
        #expect(inbox.displayedCardCount == 3)
        if case .expandedItem(let head, let sourceKey, let isHeader, let count) = inbox.displayedCards[0],
           case .expandedItem(let tail, _, let tailHeader, _) = inbox.displayedCards[1] {
            #expect(head.id == "system-notification-3" && sourceKey == slackStack.id && isHeader && count == 2)
            #expect(tail.id == "system-notification-1" && !tailHeader)
        } else {
            Issue.record("Expected expanded items for Slack")
        }

        // Per-source capacity (3) evicts oldest Slack entry; total capacity (5) evicts globally oldest.
        currentTime.addTimeInterval(5)
        inbox.append(makeNotice("4", app: "Slack", bundle: "com.tinyspeck.slackmacgap"))
        currentTime.addTimeInterval(5)
        inbox.append(makeNotice("5", app: "Slack", bundle: "com.tinyspeck.slackmacgap"))
        #expect(inbox.groups.first?.notices.map(\.id) == [
            "system-notification-5",
            "system-notification-4",
            "system-notification-3",
        ])

        // Pausing expiry while expanded holds expired items until resumed.
        inbox.setExpiryPaused(true)
        currentTime.addTimeInterval(100)
        #expect(inbox.notifications.count == 4)
        inbox.setExpiryPaused(false)
        #expect(inbox.isEmpty)

        // Single-timer automatic expiry removes only items whose deadline has passed.
        inbox.append(makeNotice("a", app: "Notes", bundle: nil))
        currentTime.addTimeInterval(30)
        inbox.append(makeNotice("b", app: "Calendar", bundle: nil))
        currentTime.addTimeInterval(35)
        for _ in 0..<4 { await Task.yield() }
        sleepGate.resumeAll()
        for _ in 0..<4 { await Task.yield() }
        #expect(inbox.notifications.map(\.id) == ["system-notification-b"])

        // Clear all empties both entries and expanded keys.
        inbox.append(makeNotice("c", app: "Calendar", bundle: nil))
        inbox.toggleExpanded(forSourceKey: "app:calendar")
        let cleared = inbox.removeAll()
        #expect(cleared.count == 2)
        #expect(inbox.isEmpty && inbox.expandedSourceKeys.isEmpty)
    }

    @Test
    func inboxPausedExpiryCancellationRaceDoesNotPruneUntilResumed() async {
        final class SleepGate: @unchecked Sendable {
            private let lock = NSLock()
            private var continuations: [CheckedContinuation<Void, Error>] = []
            private(set) var waits = 0

            func wait() async throws {
                try Task.checkCancellation()
                try await withCheckedThrowingContinuation { continuation in
                    lock.withLock {
                        waits += 1
                        continuations.append(continuation)
                    }
                }
            }

            func resumeAll() {
                let pending = lock.withLock {
                    let current = continuations
                    continuations.removeAll()
                    return current
                }
                for continuation in pending {
                    continuation.resume(returning: ())
                }
            }
        }

        var currentTime = Date(timeIntervalSince1970: 2_000)
        let sleepGate = SleepGate()
        defer { sleepGate.resumeAll() }
        let inbox = MirroredNotificationInbox(
            retentionSeconds: 60,
            maxPerSource: 3,
            maxTotal: 5,
            now: { currentTime },
            sleeper: { _ in try await sleepGate.wait() }
        )

        func makeNotice(_ id: String) -> IslandNotice {
            SystemNotificationMirror.MirroredNotification(
                id: id,
                appName: "Slack",
                appBundleIdentifier: "com.tinyspeck.slackmacgap",
                title: "Title \(id)",
                body: "Body \(id)",
                createdAt: currentTime
            ).makeNotice()
        }

        // Resume sleepGate and synchronously pause before the expiry task runs.
        inbox.append(makeNotice("race"))
        for _ in 0..<4 { await Task.yield() }
        currentTime.addTimeInterval(120)
        sleepGate.resumeAll()
        inbox.setExpiryPaused(true)
        for _ in 0..<4 { await Task.yield() }
        #expect(inbox.notifications.map(\.id) == ["system-notification-race"])

        // Direct pruneExpired while paused must also retain the entry.
        inbox.pruneExpired()
        #expect(inbox.notifications.map(\.id) == ["system-notification-race"])

        inbox.setExpiryPaused(false)
        #expect(inbox.isEmpty)

        // Cancelling a resumed expiry task via replacement must not trigger an extra reschedule.
        inbox.append(makeNotice("old"))
        for _ in 0..<4 { await Task.yield() }
        let waitsAfterOld = sleepGate.waits
        sleepGate.resumeAll()
        inbox.remove(id: "system-notification-old")
        inbox.append(makeNotice("new"))
        for _ in 0..<4 { await Task.yield() }
        #expect(inbox.notifications.map(\.id) == ["system-notification-new"])
        #expect(sleepGate.waits == waitsAfterOld + 1)
    }

    @Test
    func sideNoticeQueueDismissNotifiesCallbackWhileRemoveDoesNot() {
        let queue = SideNoticeQueue()
        defer { queue.removeAll() }
        var dismissed: [String] = []
        queue.onDismiss = { dismissed.append($0) }

        let expired = SystemNotificationMirror.MirroredNotification(
            id: "10", appName: "Slack", title: "Expired"
        ).makeNotice()
        let userClosed = SystemNotificationMirror.MirroredNotification(
            id: "11", appName: "Slack", title: "Dismissed"
        ).makeNotice()
        queue.enqueue(expired, expiresAfter: nil)
        queue.enqueue(userClosed, expiresAfter: nil)

        queue.remove(id: expired.id)
        #expect(dismissed.isEmpty)
        queue.dismiss(id: userClosed.id)
        #expect(dismissed == [userClosed.id])
    }

    private struct SeededGenerator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return state
        }
    }

    private final class Fixture {
        var trusted = true
        var processes: [pid_t] = [101]
        var windows: [pid_t: [SystemNotificationMirror.WindowSnapshot]] = [:]
        var processReads = 0
        var windowReads = 0
        var resolveCalls = 0
        var cancelledReads = 0
        var observerUnavailable = false
        var processChanged: (@MainActor () -> Void)?
        var eventCallbacks: [pid_t: @MainActor () -> Void] = [:]
        var stoppedObservers: [pid_t] = []
        var pendingReads: [(id: Int, action: @MainActor () -> Void)] = []
        private var nextReadID = 0
        private var cancelledReadIDs: Set<Int> = []
        var uptime: TimeInterval = 100
        let ownBundles: Set<String> = ["dev.wzz.zisla", "com.wzz.zisla"]
        let ownNames: Set<String> = ["zisla"]
        var applicationNames: Set<String> = ["Zisla", "zisla"]

        var dependencies: SystemNotificationMirror.Dependencies {
            .init(
                isTrusted: { self.trusted },
                processes: {
                    self.processReads += 1
                    return self.processes
                },
                observeProcesses: { changed in
                    self.processChanged = changed
                    return { self.processChanged = nil }
                },
                observeEvents: { pid, onEvent in
                    guard !self.observerUnavailable else { return nil }
                    self.eventCallbacks[pid] = onEvent
                    return {
                        self.stoppedObservers.append(pid)
                        self.eventCallbacks.removeValue(forKey: pid)
                    }
                },
                readWindows: { pid in
                    self.windowReads += 1
                    return self.windows[pid] ?? []
                },
                resolveApplication: self.resolveApp,
                ownBundleIdentifiers: { self.ownBundles },
                ownApplicationNames: { self.applicationNames },
                scheduleCoalescedRead: { action in
                    let id = self.nextReadID
                    self.nextReadID += 1
                    self.pendingReads.append((id: id, action: action))
                    return {
                        if self.cancelledReadIDs.insert(id).inserted {
                            self.cancelledReads += 1
                        }
                    }
                },
                now: { self.uptime },
                currentDate: { Date(timeIntervalSince1970: self.uptime) }
            )
        }

        @MainActor
        func flushPendingReads() {
            let queued = pendingReads
            pendingReads.removeAll()
            for entry in queued where !cancelledReadIDs.contains(entry.id) {
                entry.action()
            }
        }

        func bannerWindow(appIcon: String, texts: [String]) -> SystemNotificationMirror.WindowSnapshot {
            .init(containsSidebarMarker: false, banners: [
                .init(subrole: "AXNotificationCenterBanner", title: appIcon, description: nil,
                      appIconDescription: appIcon, staticTexts: texts),
            ])
        }

        func resolveApp(_ candidate: String) -> SystemNotificationMirror.ResolvedApplication? {
            resolveCalls += 1
            return switch candidate.lowercased() {
            case "slack": .init(displayName: "Slack", bundleIdentifier: "com.tinyspeck.slackmacgap")
            case "mail": .init(displayName: "Mail", bundleIdentifier: "com.apple.mail")
            case "calendar": .init(displayName: "Calendar", bundleIdentifier: "com.apple.iCal")
            case "google chrome": .init(displayName: "Google Chrome", bundleIdentifier: "com.google.chrome")
            case "脚本编辑器": .init(displayName: "脚本编辑器", bundleIdentifier: "com.apple.ScriptEditor2")
            case "zisla": .init(displayName: "Zisla", bundleIdentifier: "dev.wzz.zisla")
            case "zisla helper": .init(displayName: "Zisla Helper", bundleIdentifier: "dev.wzz.zisla.helper")
            case "selfalias": .init(displayName: "SelfAlias", bundleIdentifier: "dev.wzz.zisla")
            default: nil
            }
        }
    }
}
