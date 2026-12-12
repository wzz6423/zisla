import AppKit
import SwiftUI
import Testing
import ZislaCore
import ZislaKit

@testable import Zisla

@MainActor
@Suite(.serialized)
struct PermissionsSettingsViewTests {
    @Test
    func permissionArcRotatesOneStepPerGrantAndReachesTheRightEdge() {
        let bounds = CGRect(x: 0, y: 0, width: 320, height: 640)
        let arc = PermissionProgressArcGeometry.arcRect(in: bounds)
        #expect(arc.midX == bounds.maxX)
        #expect(arc.midY == bounds.midY)
        #expect(arc.minX >= 0)
        #expect(arc.minY >= 0 && arc.maxY <= bounds.maxY)
        for granted in 0..<15 {
            let before = PermissionProgressArcGeometry.rotation(grantedCount: granted)
            let after = PermissionProgressArcGeometry.rotation(grantedCount: granted + 1)
            #expect(after - before == 90)
        }
    }

    @Test(arguments: [0, 1, 7, 13, 14, 15], [false, true])
    func permissionArcHighlightsSegmentsAcrossGrantProgress(granted: Int, reduceMotion: Bool) throws {
        let size = CGSize(width: 320, height: 640)
        let renderer = ImageRenderer(content: PermissionProgressArc(grantedCount: granted, totalCount: 15, locale: AppLanguage.english.locale)
            .frame(width: size.width, height: size.height)
            .environment(\.colorScheme, .light)
            .environment(\._accessibilityReduceMotion, reduceMotion))
        let bitmap = NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
        let arc = PermissionProgressArcGeometry.arcRect(in: CGRect(origin: .zero, size: size))
        func color(at degrees: CGFloat) throws -> NSColor {
            let angle = degrees * .pi / 180
            let x = Int((arc.midX + cos(angle) * arc.width / 2).rounded())
            let y = Int((arc.midY + sin(angle) * arc.height / 2).rounded())
            return try #require(bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB))
        }
        let expectedGreenCount: Int = switch granted {
        case 0: 0
        case 14: 2
        case 15: 3
        default: 1
        }
        #expect(PermissionProgressArcGeometry.greenSegmentCount(grantedCount: granted, totalCount: 15) == expectedGreenCount)

        let sampleAnglesTopToBottom: [CGFloat] = [250, 180, 110]
        for (index, angle) in sampleAnglesTopToBottom.enumerated() {
            let sample = try color(at: angle)
            #expect(sample.alphaComponent > 0)
            if index < expectedGreenCount {
                #expect(sample.greenComponent - sample.redComponent > 0.15)
            } else {
                #expect(abs(sample.redComponent - sample.greenComponent) < 0.05)
            }
        }
        #expect(try color(at: 135).alphaComponent < 0.05)
        #expect(try color(at: 225).alphaComponent < 0.05)
    }

    @Test
    func grantedPermissionsMoveBehindPendingPermissionsWithoutReorderingEitherGroup() async throws {
        let fixture = Fixture()
        defer { fixture.close() }
        fixture.statuses[.camera] = .granted
        await fixture.layout()
        let first = PermissionListView.orderedPermissions(fixture.coordinator.permissions, grantedOrder: [.camera])
        #expect(first.suffix(1).map(\.id) == [.camera])
        fixture.statuses[.accessibility] = .granted
        fixture.coordinator.refresh()
        await fixture.layout()
        let second = PermissionListView.orderedPermissions(
            fixture.coordinator.permissions,
            grantedOrder: [.camera, .accessibility]
        )
        #expect(second.suffix(2).map(\.id) == [.camera, .accessibility])
        fixture.statuses[.camera] = .denied
        fixture.coordinator.refresh()
        await fixture.layout()
        let revoked = PermissionListView.orderedPermissions(
            fixture.coordinator.permissions,
            grantedOrder: [.camera, .accessibility]
        )
        let cameraIndex = try #require(revoked.firstIndex { $0.id == .camera })
        let accessibilityIndex = try #require(revoked.firstIndex { $0.id == .accessibility })
        #expect(cameraIndex < accessibilityIndex)
        #expect(fixture.requests.isEmpty && fixture.opened.isEmpty)
    }

    @Test
    func settingsPermissionsHaveNoProgressArcAndCenterGrantedStatusAtTheRight() async throws {
        let fixture = Fixture(size: CGSize(width: 640, height: 3000))
        defer { fixture.close() }
        fixture.statuses[.microphone] = .granted
        await fixture.layout()
        #expect(fixture.accessibilityObject(identifier: "permission-progress-gauge") == nil)
        let card = try #require(fixture.accessibilityFrame(identifier: "permission-card-microphone"))
        let status = try #require(fixture.accessibilityFrame(identifier: "permission-status-microphone"))
        #expect(abs(card.midY - status.midY) <= 2)
        #expect(card.maxX - status.maxX <= 20)
        #expect(fixture.button(.microphone) == nil)
        #expect(fixture.requests.isEmpty && fixture.opened.isEmpty)
    }

    @Test(arguments: [false, true])
    func onboardingProgressArcUsesAvailableRightSideAndKeepsCounter(reduceMotion: Bool) async throws {
        let fixture = Fixture(onboardingLayout: true, reduceMotion: reduceMotion, size: CGSize(width: 960, height: 640))
        defer { fixture.close() }
        fixture.statuses[.microphone] = .granted
        fixture.statuses[.camera] = .granted
        await fixture.layout()

        let gauge = try #require(fixture.accessibilityObject(identifier: "permission-progress-gauge"))
        let frame = try #require(fixture.accessibilityFrame(identifier: "permission-progress-gauge"))
        #expect(frame.width >= 260, "The onboarding left semicircle must span its right-side radius")
        #expect(frame.height >= 500, "The onboarding arc must stretch beside the scrollable list")
        #expect((gauge.value(forKey: "accessibilityLabel") as? String)?.hasSuffix("2/\(OnboardingPermissionID.allCases.count)") == true)
        let scroll = try #require(fixture.views().compactMap { $0 as? NSScrollView }.first)
        let document = try #require(scroll.documentView)
        #expect(document.frame.width <= scroll.contentView.bounds.width + 1)
        #expect(!scroll.hasHorizontalScroller)
        #expect(fixture.requests.isEmpty && fixture.opened.isEmpty)
    }

    @Test
    func openingAndReturningRefreshStatusWithoutRequestingAccess() async throws {
        let fixture = Fixture()
        defer { fixture.close() }
        fixture.statuses[.microphone] = .granted
        fixture.statuses[.camera] = .restricted
        await fixture.layout()
        #expect(fixture.requests.isEmpty && fixture.opened.isEmpty)
        #expect(fixture.button(.microphone) == nil)
        #expect(fixture.button(.camera) != nil)
        #expect(fixture.status(.camera) == .restricted)

        fixture.statuses[.microphone] = .denied
        fixture.statuses[.camera] = .granted
        NotificationCenter.default.post(name: NSApplication.didBecomeActiveNotification, object: nil)
        await fixture.layout()
        #expect(fixture.status(.microphone) == .denied)
        #expect(fixture.button(.microphone) != nil)
        #expect(fixture.button(.camera) == nil)
        #expect(fixture.requests.isEmpty && fixture.opened.isEmpty)
    }

    @Test
    func notificationCardRefreshesAuthorizationAfterReturningFromSystemSettings() async throws {
        let fixture = Fixture()
        defer { fixture.close() }
        fixture.statuses[.notifications] = .denied
        await fixture.layout()
        #expect(fixture.status(.notifications) == .denied)
        let button = try #require(fixture.button(.notifications))
        #expect(button.value(forKey: "accessibilityLabel") as? String
            == AppLocalization.string("onboarding.open_settings", language: .english) + " · "
            + AppLocalization.string(OnboardingPermissionID.notifications.titleKey, language: .english))
        try await fixture.press(.notifications)
        #expect(fixture.opened == [OnboardingPermissionID.notifications.settingsURL])

        for expected in [OnboardingPermissionStatus.granted, .denied, .granted] {
            fixture.statuses[.notifications] = expected
            NotificationCenter.default.post(name: NSApplication.didBecomeActiveNotification, object: nil)
            await fixture.layout()
            #expect(fixture.status(.notifications) == expected)
            #expect((fixture.button(.notifications) == nil) == (expected == .granted),
                    "An authorized notification card must not keep the Open System Settings action")
        }
        #expect(fixture.requests.isEmpty, "Reading notification authorization must not request access")
        #expect(fixture.opened == [OnboardingPermissionID.notifications.settingsURL])
    }

    @Test
    func grantedSystemPermissionsRefreshAfterRevocationAndRecovery() async throws {
        let fixture = Fixture()
        defer { fixture.close() }
        let permissions: [OnboardingPermissionID] = [.systemAudio, .location, .automation, .files, .fullDiskAccess]
        for permission in permissions { fixture.statuses[permission] = .granted }
        await fixture.layout()
        for permission in permissions { #expect(fixture.button(permission) == nil) }

        for permission in permissions { fixture.statuses[permission] = .denied }
        NotificationCenter.default.post(name: NSApplication.didBecomeActiveNotification, object: nil)
        await fixture.layout()
        for permission in permissions {
            #expect(fixture.status(permission) == .denied)
            try await fixture.press(permission)
        }
        #expect(fixture.opened == permissions.map(\.settingsURL))

        for permission in permissions { fixture.statuses[permission] = .granted }
        NotificationCenter.default.post(name: NSApplication.didBecomeActiveNotification, object: nil)
        await fixture.layout()
        for permission in permissions { #expect(fixture.button(permission) == nil) }
        #expect(fixture.requests.isEmpty)
    }

    @Test(arguments: [OnboardingPermissionStatus.unknown, .partiallyGranted])
    func undeterminedAndPartialSystemPermissionsKeepTheirSettingsAction(status: OnboardingPermissionStatus) async throws {
        let fixture = Fixture()
        defer { fixture.close() }
        fixture.statuses[.automation] = status
        await fixture.layout()
        #expect(fixture.displayedText().contains(AppLocalization.string(status.localizationKey, language: .english)))
        try await fixture.press(.automation)
        #expect(fixture.opened == [OnboardingPermissionID.automation.settingsURL])
        #expect(fixture.status(.automation) == status)
        #expect(fixture.requests.isEmpty)
    }

    @Test
    func buttonsSerializeRequestsAndUseSystemSettingsAfterDenial() async throws {
        let fixture = Fixture()
        defer { fixture.close() }
        await fixture.layout()
        try await fixture.press(.microphone)
        #expect(fixture.requests == [.microphone])
        #expect(fixture.status(.microphone) == .requesting)
        #expect(try !fixture.isEnabled(.camera))
        #expect(try !fixture.isEnabled(.fullDiskAccess))

        fixture.complete(.microphone, .denied)
        await fixture.layout()
        #expect(try fixture.isEnabled(.camera))
        try await fixture.press(.microphone)
        #expect(fixture.opened == [OnboardingPermissionID.microphone.settingsURL])
        #expect(fixture.status(.microphone) == .denied)
        try await fixture.press(.fullDiskAccess)
        #expect(fixture.opened.last == OnboardingPermissionID.fullDiskAccess.settingsURL)
        #expect(fixture.status(.fullDiskAccess) == .manual)
        #expect(fixture.requests == [.microphone])

        fixture.statuses[.camera] = .unavailable
        fixture.coordinator.refresh()
        await fixture.layout()
        try await fixture.press(.camera)
        fixture.completions.last?(.failure(CancellationError()))
        await fixture.layout()
        #expect(fixture.coordinator.requesting == nil)
        #expect(!fixture.resourceActive)
        #expect(fixture.status(.camera) == .unavailable)
        try await fixture.press(.camera)
        fixture.complete(.camera, .granted)
        await fixture.layout()
        #expect(fixture.button(.camera) == nil)
    }

    @Test
    func leavingCancelsPendingWorkAndReopeningRemainsUsable() async throws {
        let fixture = Fixture()
        defer { fixture.close() }
        await fixture.layout()
        try await fixture.press(.location)
        let lateCompletion = try #require(fixture.completions.last)
        fixture.input.visible = false
        await fixture.layout()
        #expect(!fixture.resourceActive)
        #expect(fixture.coordinator.requesting == nil)
        lateCompletion(.success(.granted))
        #expect(fixture.status(.location) == .notDetermined)

        fixture.input.visible = true
        await fixture.layout()
        try await fixture.press(.bluetooth)
        fixture.complete(.bluetooth, .granted)
        await fixture.layout()
        #expect(fixture.status(.bluetooth) == .granted)
    }

    @Test
    func failedSettingsNavigationShowsAnErrorAndCanBeRetried() async throws {
        let fixture = Fixture()
        defer { fixture.close() }
        fixture.canOpenSettings = false
        await fixture.layout()
        try await fixture.press(.fullDiskAccess)
        #expect(fixture.displayedText().contains(AppLocalization.string("无法打开系统设置，请手动打开。", language: .english)))
        #expect(fixture.status(.fullDiskAccess) == .manual)
        fixture.canOpenSettings = true
        try await fixture.press(.fullDiskAccess)
        #expect(!fixture.displayedText().contains(AppLocalization.string("无法打开系统设置，请手动打开。", language: .english)))
        #expect(fixture.opened.count == 2)
        #expect(fixture.requests.isEmpty)
    }

    @Test(arguments: AppLanguage.allCases)
    func actionsExposeTheRequestedLanguage(language: AppLanguage) async throws {
        let fixture = Fixture(language: language)
        defer { fixture.close() }
        await fixture.layout()
        for permission in OnboardingPermissionID.allCases {
            let button = try #require(fixture.button(permission), "Missing \(permission) action")
            let actionKey = permission.requiresManualSetup ? "onboarding.open_settings" : "onboarding.grant"
            #expect(button.value(forKey: "accessibilityLabel") as? String
                == AppLocalization.string(actionKey, language: language) + " · "
                + AppLocalization.string(permission.titleKey, language: language))
        }
    }

    @Test(arguments: [AppLanguage.simplifiedChinese, .english, .arabic])
    func searchScrollsToTheFullDiskAccessRow(language: AppLanguage) async throws {
        let fixture = Fixture(language: language)
        defer { fixture.close() }
        await fixture.layout()
        fixture.input.target = .row(OnboardingPermissionID.fullDiskAccess.titleKey).localized(locale: language.locale)
        await fixture.layout()
        let scroll = try #require(fixture.views().compactMap { $0 as? NSScrollView }.first)
        #expect(scroll.contentView.bounds.minY > 100)
        // Once scrolled to the search target, user scrolling away must not be snapped back.
        scroll.contentView.scroll(to: .zero)
        scroll.reflectScrolledClipView(scroll.contentView)
        await fixture.layout()
        #expect(scroll.contentView.bounds.minY < 20)
    }

    @MainActor
    private final class Input: ObservableObject {
        @Published var visible = true
        @Published var target: SettingsSearchAnchor?
    }

    private struct Host: View {
        @ObservedObject var input: Input
        let coordinator: OnboardingPermissionCoordinator
        let language: AppLanguage
        let onboardingLayout: Bool
        let reduceMotion: Bool

        var body: some View {
            Group {
                if onboardingLayout {
                    PermissionProgressSection(coordinator: coordinator, performAction: { _ in }, scrollsList: true) {
                        AppLocalizedText("onboarding.permissions.title")
                    }
                    .onAppear { coordinator.refresh() }
                } else {
                    SettingsSearchScrollView(target: input.target, resetID: "") {
                        if input.visible { PermissionsSettingsView(coordinator: coordinator) }
                    }
                }
            }
            .environment(\.locale, language.locale)
            .environment(\.layoutDirection, language.isRightToLeft ? .rightToLeft : .leftToRight)
            .environment(\._accessibilityReduceMotion, reduceMotion)
        }
    }

    @MainActor
    private final class Fixture {
        let input = Input()
        var statuses: [OnboardingPermissionID: OnboardingPermissionStatus] = [:]
        var requests: [OnboardingPermissionID] = []
        var completions: [OnboardingPermissionCoordinator.RequestCompletion] = []
        var opened: [URL] = []
        var resourceActive = false
        var canOpenSettings = true
        let window: NSPanel
        private(set) var host: NSView!
        let releaseAccessibility: @MainActor () -> Void
        lazy var coordinator = OnboardingPermissionCoordinator(dependencies: .init(
            read: { [unowned self] id, completion in
                completion(self.statuses[id] ?? (id.requiresManualSetup ? .manual : .notDetermined))
            },
            request: { [unowned self] id, completion in
                self.requests.append(id)
                self.completions.append(completion)
                self.resourceActive = true
            },
            cancel: { [unowned self] in self.resourceActive = false },
            openSettings: { [unowned self] url in self.opened.append(url); return self.canOpenSettings }
        ))

        init(
            language: AppLanguage = .english,
            onboardingLayout: Bool = false,
            reduceMotion: Bool = false,
            size: CGSize = CGSize(width: 640, height: 600)
        ) {
            releaseAccessibility = EnhancedAccessibilityTestScope.acquire()
            window = NSPanel(
                contentRect: NSRect(x: -100_000, y: -100_000, width: size.width, height: size.height),
                styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false
            )
            window.isReleasedWhenClosed = false
            let hosting = NSHostingView(rootView: Host(
                input: input, coordinator: coordinator, language: language,
                onboardingLayout: onboardingLayout, reduceMotion: reduceMotion
            ))
            hosting.sizingOptions = []
            host = hosting
            window.contentView = host
        }

        func close() {
            window.contentView = nil
            window.close()
            coordinator.close()
            releaseAccessibility()
        }

        func layout() async {
            for _ in 0..<10 {
                host.layoutSubtreeIfNeeded()
                await withCheckedContinuation { continuation in
                    DispatchQueue.main.async { continuation.resume() }
                }
            }
        }

        func status(_ id: OnboardingPermissionID) -> OnboardingPermissionStatus? {
            coordinator.permissions.first { $0.id == id }?.status
        }

        func complete(_ id: OnboardingPermissionID, _ status: OnboardingPermissionStatus) {
            statuses[id] = status
            completions.last?(.success(status))
        }

        func press(_ id: OnboardingPermissionID) async throws {
            let button = try #require(self.button(id))
            try #require(try isEnabled(id))
            let action = NSSelectorFromString("accessibilityPerformPress")
            try #require(button.responds(to: action))
            _ = button.perform(action)
            await layout()
        }

        func isEnabled(_ id: OnboardingPermissionID) throws -> Bool {
            try #require(button(id)?.value(forKey: "accessibilityEnabled") as? Bool)
        }

        func button(_ id: OnboardingPermissionID) -> NSObject? {
            accessibilityObjects().first { object in
                object.responds(to: NSSelectorFromString("accessibilityIdentifier"))
                    && object.value(forKey: "accessibilityIdentifier") as? String == "permission-\(id.rawValue)"
            }
        }

        func displayedText() -> [String] {
            accessibilityObjects().flatMap { object in
                ["accessibilityLabel", "accessibilityValue"].compactMap { key -> String? in
                    guard object.responds(to: NSSelectorFromString(key)) else { return nil }
                    return object.value(forKey: key) as? String
                }
            }
        }

        func accessibilityObject(identifier: String) -> NSObject? {
            accessibilityObjects().first { object in
                object.responds(to: NSSelectorFromString("accessibilityIdentifier"))
                    && object.value(forKey: "accessibilityIdentifier") as? String == identifier
            }
        }

        func accessibilityFrame(identifier: String) -> CGRect? {
            (accessibilityObject(identifier: identifier)?
                .value(forKey: "accessibilityFrame") as? NSValue)?.rectValue
        }

        func accessibilityObjects() -> [NSObject] {
            func descendants(_ object: NSObject) -> [NSObject] {
                let children = object.responds(to: NSSelectorFromString("accessibilityChildren"))
                    ? object.value(forKey: "accessibilityChildren") as? [NSObject] ?? [] : []
                return [object] + children.flatMap(descendants)
            }
            return descendants(host)
        }

        func views() -> [NSView] {
            func descendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(descendants) }
            return descendants(host)
        }
    }
}
