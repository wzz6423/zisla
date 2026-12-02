import CoreGraphics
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
    func ambiguousItemsAreOmittedAndReadOnlyItemsCannotSendActions() async throws {
        let fixture = InventoryFixture()
        let inventory = fixture.inventory
        #expect(await inventory.refresh([]).isEmpty)

        fixture.configure([
            candidate("same", element: 1), candidate("same", element: 2, canPress: false),
            candidate("disabled", element: 3, canPress: false),
        ])
        let unambiguous = await inventory.refresh([application])
        let disabled = try #require(unambiguous.first)
        #expect(unambiguous.map(\.id.value) == ["disabled"])
        #expect(disabled.action == nil)
        #expect(await inventory.activate(disabled) == .unavailable)

        fixture.configure([candidate("same", element: 1)])
        let duplicateApp = MenuBarOverflowApplication(pid: 81, bundleIdentifier: application.bundleIdentifier,
                                                      name: application.name, launchDate: nil)
        #expect(await inventory.refresh([application, duplicateApp]).isEmpty)
        #expect(fixture.pressed.isEmpty)
    }

    @Test
    func systemHostedInventoryMergesMatchingSlotsAndKeepsTheirSupportedAction() async throws {
        let origin = CGRect(x: 80, y: 0, width: 30, height: 24)
        let host = MenuBarOverflowApplication(
            pid: 81, bundleIdentifier: MenuBarOverflowApplication.menuBarAgentID, name: "Menu Bar", launchDate: nil
        )
        let fixture = InventoryFixture()
        fixture.configure([
            candidate("weather", element: 1, bounds: origin),
            candidate("control", element: 2, canPress: false, bounds: origin.offsetBy(dx: 40, dy: 0)),
            candidate("weather-slot", element: 3, bounds: origin, app: host),
            candidate("control-slot", element: 4, bounds: origin.offsetBy(dx: 40, dy: 0), app: host, action: .showMenu),
        ])
        let inventory = fixture.inventory
        let items = await inventory.refresh([application, host])
        #expect(items.count == 2)
        let weather = try #require(items.first { $0.id.value == "weather" })
        let control = try #require(items.first { $0.id.value == "control-slot" })
        #expect(weather.hasSystemSlot)
        #expect(weather.pid == application.pid)
        #expect(control.pid == host.pid)
        #expect(await inventory.activate(control) == .sent)
        #expect(fixture.pressed == [4])
        #expect(fixture.actions == [.showMenu])

        #expect(await inventory.stillOccupiesMenuSlot(weather))
        fixture.configure([
            candidate("weather", element: 1, bounds: origin),
            candidate("weather-slot", element: 3, bounds: origin.offsetBy(dx: 100, dy: 0), app: host),
        ])
        #expect(!(await inventory.stillOccupiesMenuSlot(weather)))
    }

    @Test
    func aChangedSlotCannotEndorseACaptureFromTheOldBounds() async throws {
        let fixture = InventoryFixture()
        let initialBounds = CGRect(x: 200, y: 0, width: 24, height: 24)
        fixture.configure([candidate("only", element: 1, bounds: initialBounds)])
        let inventory = fixture.inventory
        let items = await inventory.refresh([application])
        let selected = try #require(items.first)
        #expect(await inventory.stillOccupiesMenuSlot(selected))

        fixture.configure([candidate("only", element: 1, bounds: initialBounds.offsetBy(dx: 40, dy: 0))])
        #expect(!(await inventory.stillOccupiesMenuSlot(selected)))
        fixture.configure([candidate("only", element: 1, bounds: initialBounds)], revokeAfterRead: true)
        #expect(!(await inventory.stillOccupiesMenuSlot(selected)))
    }

    @Test
    func capturesOnlyTheOwningStatusWindowOrAConfirmedSystemSlot() {
        let bar = CGRect(x: 0, y: 0, width: 1440, height: 28)
        let bounds = CGRect(x: 1050, y: 0, width: 44, height: 28)
        let scope = MenuBarOverflowInventoryScope(
            menuBarFrame: bar,
            visibleRegions: [CGRect(x: 800, y: 0, width: 640, height: 28)]
        )
        let id = candidate("sample", element: 1).id
        var item = MenuBarOverflowItem(
            id: id, name: "Sample", pid: application.pid, token: UUID(), bounds: bounds, action: .press, hasSystemSlot: false
        )
        let status = MenuBarOverflowWindow(id: 50, pid: application.pid, layer: CGWindowLevelForKey(.statusWindow), frame: bounds)
        let unrelated = MenuBarOverflowWindow(id: 51, pid: 90, layer: CGWindowLevelForKey(.statusWindow), frame: bounds)
        let menu = MenuBarOverflowWindow(id: 52, pid: 92, layer: CGWindowLevelForKey(.mainMenuWindow), frame: bar)

        #expect(MenuBarOverflowCapturePlan.make(for: item, scope: scope, windows: [status, menu])?.source == .itemWindow(status))
        #expect(MenuBarOverflowCapturePlan.make(for: item, scope: scope, windows: [unrelated, menu]) == nil)
        item.hasSystemSlot = true
        #expect(MenuBarOverflowCapturePlan.make(for: item, scope: scope, windows: [menu])?.source == .screenMenu(menu))
        #expect(MenuBarOverflowCapturePlan.make(for: item, scope: scope, windows: [unrelated, menu]) == nil)
        #expect(MenuBarOverflowCapturePlan.make(for: item, scope: scope, windows: []) == nil)

        let cutout = MenuBarOverflowItem(
            id: id, name: "Sample", pid: application.pid, token: UUID(),
            bounds: bounds.offsetBy(dx: -350, dy: 0), action: .press, hasSystemSlot: true
        )
        #expect(MenuBarOverflowCapturePlan.make(for: cutout, scope: scope, windows: [status, menu]) == nil)
    }

    @Test
    func systemPlacementRequiresExplicitConfirmationAndSupportsRestoration() {
        let id = candidate("sample", element: 1).id
        var placement = MenuBarOverflowSystemPlacement()
        placement.confirm(for: id, visible: false, trusted: true)
        #expect(placement.hiddenByUser.isEmpty)
        placement.request(for: id)
        #expect(placement.pending[id] == .hide)
        placement.confirm(for: id, visible: true, trusted: true)
        placement.confirm(for: id, visible: false, trusted: false)
        #expect(placement.pending[id] == .hide)
        #expect(placement.hiddenByUser.isEmpty)

        placement.confirm(for: id, visible: false, trusted: true)
        #expect(placement.pending[id] == nil)
        #expect(placement.hiddenByUser == [id])

        placement.request(for: id)
        #expect(placement.pending[id] == .restore)
        placement.confirm(for: id, visible: false, trusted: true)
        #expect(placement.hiddenByUser == [id])
        placement.cancel(for: id)
        #expect(placement.hiddenByUser == [id])
        placement.request(for: id)
        placement.confirm(for: id, visible: true, trusted: true)
        #expect(placement.hiddenByUser.isEmpty)
    }

    @Test
    func rowHeightStaysCloseToTheSystemMenuBar() {
        let frame = CGRect(x: 0, y: 0, width: 1440, height: 900)
        let compact = ScreenSnapshot(displayID: 1, frame: frame, visibleFrame: frame, menuBarHeightFallback: 24)
        let tall = ScreenSnapshot(displayID: 1, frame: frame, visibleFrame: frame, menuBarHeightFallback: 38)
        #expect(MenuBarOverflowPlacement.rowHeight(on: compact) == 24)
        #expect(MenuBarOverflowPlacement.rowHeight(on: tall) == 32)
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
            "上次捕捉的菜单栏外观", "屏幕录制权限用于显示菜单栏项目的实际外观",
            "在系统设置中调整原项目后确认。时钟等固定项目由 macOS 管理。", "确认已从系统栏移出", "确认已恢复到系统栏",
            "已确认移出系统栏", "在系统设置中恢复", "在系统设置中收纳", "系统未提供项目操作",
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

    private func candidate(
        _ value: String, element: Int, canPress: Bool = true, bounds: CGRect? = nil,
        app: MenuBarOverflowApplication? = nil, action: MenuBarOverflowAXAction = .press
    ) -> InventoryFixture.Inventory.Candidate {
        InventoryFixture.Inventory.Candidate(
            id: MenuBarOverflowItemID(bundleIdentifier: (app ?? application).bundleIdentifier, source: .identifier, value: value),
            name: value,
            element: element,
            action: canPress ? action : nil,
            bounds: bounds
        )
    }
}

private final class InventoryFixture: @unchecked Sendable {
    typealias Inventory = MenuBarOverflowInventory<Int>

    private let lock = NSLock()
    private var candidates: [Inventory.Candidate] = []
    private var sent: [Int] = []
    private var sentActions: [MenuBarOverflowAXAction] = []
    private var trusted = true
    private var revokeAfterRead = false
    private var cancelAfterRead = false
    private var pressResult = true

    var inventory: Inventory {
        Inventory(
            isTrusted: { self.lock.withLock { self.trusted } },
            read: { app, _ in
                self.lock.withLock {
                    if self.revokeAfterRead { self.trusted = false }
                    if self.cancelAfterRead { withUnsafeCurrentTask { $0?.cancel() } }
                    return self.candidates.filter { $0.id.bundleIdentifier == app.bundleIdentifier }
                }
            },
            isSameElement: { $0 == $1 },
            press: { element, action in
                self.lock.withLock {
                    self.sent.append(element)
                    self.sentActions.append(action)
                    return self.pressResult
                }
            }
        )
    }

    var pressed: [Int] { lock.withLock { sent } }
    var actions: [MenuBarOverflowAXAction] { lock.withLock { sentActions } }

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
