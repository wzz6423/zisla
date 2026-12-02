import Foundation
import Testing
import ZislaCore
import ZislaKit

@testable import Zisla

struct MenuBarOverflowTests {
    @Test
    func takesOnlyExplicitActionForTheSelectedElementWithoutScreenCoordinates() async throws {
        let fixture = InventoryFixture()
        fixture.configure([candidate("first", element: 1), candidate("second", element: 2)])
        let inventory = fixture.inventory
        let items = await inventory.refresh([application])
        let selected = try #require(items.first { $0.id.value == "second" })

        #expect(await inventory.activate(selected) == .sent)
        #expect(fixture.pressed == [2])
    }

    @Test
    func emptyOrAmbiguousAppItemsAreNotOffered() async {
        let fixture = InventoryFixture()
        let inventory = fixture.inventory
        #expect(await inventory.refresh([]).isEmpty)

        fixture.configure([
            candidate("same", element: 1), candidate("same", element: 2, canPress: false),
            candidate("disabled", element: 3, canPress: false),
        ])
        #expect(await inventory.refresh([application]).isEmpty)

        fixture.configure([candidate("same", element: 1)])
        let duplicateApp = MenuBarOverflowApplication(pid: 81, bundleIdentifier: application.bundleIdentifier,
                                                      name: application.name, launchDate: nil)
        #expect(await inventory.refresh([application, duplicateApp]).isEmpty)
        #expect(fixture.pressed.isEmpty)
    }

    @Test
    func changingOrderDoesNotChangeTheTargetAndReplacedElementsRequireANewSnapshot() async throws {
        let fixture = InventoryFixture()
        fixture.configure([candidate("first", element: 1), candidate("second", element: 2)])
        let inventory = fixture.inventory
        let original = await inventory.refresh([application])
        let selected = try #require(original.first { $0.id.value == "second" })

        fixture.configure([candidate("second", element: 2), candidate("first", element: 1)])
        #expect(await inventory.refresh([application]) == original)
        #expect(await inventory.activate(selected) == .sent)

        fixture.configure([candidate("second", element: 3)])
        #expect(await inventory.activate(selected) == .unavailable)
        let replacement = await inventory.refresh([application])
        #expect(await inventory.activate(selected) == .unavailable)
        #expect(fixture.pressed == [2])

        let replacementItem = try #require(replacement.first)
        #expect(await inventory.activate(replacementItem) == .sent)
        #expect(fixture.pressed == [2, 3])
    }

    @Test
    func losingPermissionDuringValidationOrDuringRefreshCannotSendAnAction() async throws {
        let fixture = InventoryFixture()
        fixture.configure([candidate("only", element: 1)])
        let inventory = fixture.inventory
        let items = await inventory.refresh([application])
        let selected = try #require(items.first)

        fixture.configure([candidate("only", element: 1)], trusted: false)
        #expect(await inventory.activate(selected) == .permissionRequired)
        #expect(await inventory.refresh([application]).isEmpty)

        fixture.configure([candidate("only", element: 1)])
        let refreshed = await inventory.refresh([application])
        let refreshedItem = try #require(refreshed.first)
        fixture.configure([candidate("only", element: 1)], revokeAfterRead: true)
        #expect(await inventory.activate(refreshedItem) == .permissionRequired)
        #expect(fixture.pressed.isEmpty)

        fixture.configure([candidate("only", element: 1)], revokeAfterRead: true)
        #expect(await inventory.refresh([application]).isEmpty)
        #expect(fixture.pressed.isEmpty)
    }

    @Test
    func continuesWhenAnActionReturnsAnAmbiguousFailureAndDoesNotRepeatThePress() async throws {
        let fixture = InventoryFixture()
        fixture.configure([candidate("only", element: 1)], pressResult: false)
        let inventory = fixture.inventory
        let items = await inventory.refresh([application])
        let selected = try #require(items.first)
        #expect(await inventory.activate(selected) == .unconfirmed)
        #expect(fixture.pressed == [1])
    }

    @Test
    func cancelsAnActionThatIsStillResolvingWhenThePanelCloses() async throws {
        let fixture = InventoryFixture()
        fixture.configure([candidate("only", element: 1)])
        let inventory = fixture.inventory
        let items = await inventory.refresh([application])
        let selected = try #require(items.first)

        fixture.configure([candidate("only", element: 1)], cancelAfterRead: true)
        let result = await Task { await inventory.activate(selected) }.value
        #expect(result == .unavailable)
        #expect(fixture.pressed.isEmpty)
    }

    @Test
    func notchedDisplayRejectsObscuredAnchorsAndReservesTheMenuStripEvenWhenHidden() {
        let screen = ScreenSnapshot(
            displayID: 1,
            frame: CGRect(x: 0, y: 0, width: 1440, height: 900),
            visibleFrame: CGRect(x: 0, y: 0, width: 1440, height: 900),
            safeAreaInsets: ScreenInsets(top: 38),
            auxiliaryTopLeftArea: CGRect(x: 0, y: 862, width: 640, height: 38),
            auxiliaryTopRightArea: CGRect(x: 800, y: 862, width: 640, height: 38),
            menuBarHeightFallback: 24
        )
        #expect(MenuBarOverflowPlacement.anchor(on: screen, rect: CGRect(x: 690, y: 862, width: 32, height: 38)) == nil)
        let anchor = MenuBarOverflowPlacement.anchor(on: screen, rect: CGRect(x: 900, y: 862, width: 32, height: 38))
        #expect(anchor == 916)
        let frame = MenuBarOverflowPlacement.frame(size: CGSize(width: 300, height: 46), screen: screen, anchorX: anchor)
        #expect(frame == CGRect(x: 766, y: 808, width: 300, height: 46))
    }

    @Test
    func externalDisplayClampsTheRowToItsUsableWidthAndIgnoresAnotherDisplayAnchor() {
        let screen = ScreenSnapshot(
            displayID: 2,
            frame: CGRect(x: -1280, y: 170, width: 1280, height: 800),
            visibleFrame: CGRect(x: -1230, y: 170, width: 1230, height: 772),
            menuBarHeightFallback: 24
        )
        let invalid = CGRect(x: 1220, y: 910, width: 26, height: 24)
        #expect(MenuBarOverflowPlacement.anchor(on: screen, rect: invalid) == nil)
        let frame = MenuBarOverflowPlacement.frame(size: CGSize(width: 2000, height: 46), screen: screen, anchorX: nil)
        #expect(frame == CGRect(x: -1222, y: 888, width: 1214, height: 46))
    }

    @Test
    func defaultAndMalformedLegacyPreferencesKeepTheFeatureOffWithoutChangingOtherSettings() throws {
        for source in ["{}", #"{"menuBarOverflow":false}"#] {
            let decoded = try JSONDecoder().decode(FeatureSettings.self, from: Data(source.utf8))
            #expect(decoded.menuBarOverflow == MenuBarOverflowSettings())
            #expect(decoded.menuBarAppIconEnabled)
        }

        let settings = FeatureSettings(
            menuBarAppIconEnabled: false,
            menuBarOverflow: MenuBarOverflowSettings(
                enabled: true, pinned: true,
                selections: [MenuBarOverflowSelection(id: candidate("only", element: 1).id, name: "Sample")]
            )
        )
        let decoded = try JSONDecoder().decode(FeatureSettings.self, from: JSONEncoder().encode(settings))
        #expect(decoded.menuBarOverflow == settings.menuBarOverflow)
        #expect(!decoded.menuBarAppIconEnabled)
    }

    @Test
    func nativeCopyResolvesInAllSeventeenLanguages() throws {
        let keys = [
            "菜单栏二级栏", "显示二级栏", "在系统菜单栏下方显示所选项目", "授权辅助功能", "选择菜单栏项目",
            "固定二级栏", "取消固定二级栏", "没有可操作的菜单栏项目", "菜单栏项目不可用", "无法确认菜单栏项目的响应",
        ]
        let resources = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Resources/Localization")
        #expect(AppLanguage.allCases.count == 17)
        for language in AppLanguage.allCases {
            let url = resources.appendingPathComponent("\(language.rawValue).lproj/Localizable.strings")
            let table = try #require(NSDictionary(contentsOf: url) as? [String: String])
            for key in keys {
                let translation = try #require(table[key], "\(language.rawValue): \(key)")
                #expect(!translation.isEmpty)
                #expect(AppLocalization.string(key, locale: language.locale) == translation)
                if language != .simplifiedChinese { #expect(translation != key) }
            }
        }
    }

    private let application = MenuBarOverflowApplication(pid: 80, bundleIdentifier: "test.sample", name: "Sample", launchDate: nil)

    private func candidate(_ value: String, element: Int, canPress: Bool = true) -> InventoryFixture.Inventory.Candidate {
        InventoryFixture.Inventory.Candidate(
            id: MenuBarOverflowItemID(bundleIdentifier: application.bundleIdentifier, source: .identifier, value: value),
            name: value,
            element: element,
            canPress: canPress
        )
    }
}

private final class InventoryFixture: @unchecked Sendable {
    typealias Inventory = MenuBarOverflowInventory<Int>

    private let lock = NSLock()
    private var candidates: [Inventory.Candidate] = []
    private var sent: [Int] = []
    private var trusted = true
    private var revokeAfterRead = false
    private var cancelAfterRead = false
    private var pressResult = true

    var inventory: Inventory {
        Inventory(
            isTrusted: { self.lock.withLock { self.trusted } },
            read: { _ in
                self.lock.withLock {
                    if self.revokeAfterRead { self.trusted = false }
                    if self.cancelAfterRead { withUnsafeCurrentTask { $0?.cancel() } }
                    return self.candidates
                }
            },
            isSameElement: { $0 == $1 },
            press: { element in
                self.lock.withLock {
                    self.sent.append(element)
                    return self.pressResult
                }
            }
        )
    }

    var pressed: [Int] { lock.withLock { sent } }

    func configure(
        _ candidates: [Inventory.Candidate], trusted: Bool = true, revokeAfterRead: Bool = false,
        cancelAfterRead: Bool = false, pressResult: Bool = true
    ) {
        lock.withLock {
            self.candidates = candidates
            self.trusted = trusted
            self.revokeAfterRead = revokeAfterRead
            self.cancelAfterRead = cancelAfterRead
            self.pressResult = pressResult
        }
    }
}
