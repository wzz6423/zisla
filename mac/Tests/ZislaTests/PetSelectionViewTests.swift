import AppKit
import SwiftUI
import Testing
import ZislaCore

@testable import Zisla
@testable import ZislaKit

@MainActor
@Suite(.serialized)
struct PetSelectionViewTests {
    @Test(arguments: [AppLanguage.simplifiedChinese, .english, .arabic])
    func catalogUsesSixColumnsWithImportedPetsFirst(language: AppLanguage) async throws {
        let fixture = Fixture(language: language)
        defer { fixture.close() }
        await fixture.layout()
        let ids = ["custom-b", "custom-a"] + (0..<10).map { "builtin-\($0)" }
        let frames = try ids.map { try fixture.frame("pet-select-" + $0) }
        #expect(Set(frames.prefix(6).map { Int($0.midY.rounded()) }).count == 1)
        #expect(abs(frames[6].midY - frames[0].midY) > 80)
        for index in 0..<5 {
            #expect(language.isRightToLeft ? frames[index].midX > frames[index + 1].midX
                : frames[index].midX < frames[index + 1].midX)
        }
        #expect(try fixture.label("pet-import") == AppLocalization.string("导入宠物", language: language))
        #expect(try fixture.label("pet-remove-custom-b") == AppLocalization.string("移除", language: language))
        #expect(!fixture.window.isVisible)
    }

    @Test
    func fixedSelectionAndManagementActionsWorkWithoutOpeningASelectionSheet() async throws {
        let fixture = Fixture()
        defer { fixture.close() }
        await fixture.layout()
        var expected = fixture.state.settings
        expected.petID = "custom-a"
        try fixture.press("pet-select-custom-a")
        await fixture.layout()
        #expect(fixture.state.settings == expected)
        try fixture.press("pet-import")
        try fixture.press("pet-remove-custom-b")
        #expect(fixture.state.imports == 1)
        #expect(fixture.state.removals == ["custom-b"])
        #expect(fixture.state.settings == expected, "Requesting removal must leave settings intact until confirmation")
        #expect(!fixture.objects().contains { fixture.value($0, "accessibilityIdentifier") as? String == "pet-remove-builtin-0" })

        fixture.state.entries.removeAll { $0.id == "custom-b" }
        await fixture.layout()
        #expect(!fixture.objects().contains { fixture.value($0, "accessibilityIdentifier") as? String == "pet-select-custom-b" })
        #expect(try fixture.frame("pet-select-custom-a").midY == fixture.frame("pet-select-builtin-0").midY)
    }

    @Test
    func randomPoolSupportsEmptySelectionAndTogglesSelectAll() async throws {
        let fixture = Fixture()
        defer { fixture.close() }
        fixture.state.settings.petSelectionMode = .randomRotation
        fixture.state.settings.petRandomPool = ["custom-b", "missing-pet"]
        await fixture.layout()
        #expect(try fixture.enabled("pet-select-custom-b"))
        try fixture.press("pet-select-custom-b")
        await fixture.layout()
        #expect(fixture.state.settings.petRandomPool == [])
        try fixture.press("pet-select-custom-a")
        await fixture.layout()
        #expect(fixture.state.settings.petRandomPool == ["custom-a"])
        try fixture.press("pet-select-custom-b")
        await fixture.layout()
        #expect(fixture.state.settings.petRandomPool == ["custom-b", "custom-a"])
        #expect(fixture.state.settings.petID == "builtin-0")

        #expect(try fixture.label("pet-toggle-all") == "Select All")
        try fixture.press("pet-toggle-all")
        await fixture.layout()
        #expect(fixture.state.settings.petRandomPool == nil)
        #expect(try fixture.label("pet-toggle-all") == "Deselect All")
        #expect(try fixture.enabled("pet-toggle-all"))
        try fixture.press("pet-toggle-all")
        await fixture.layout()
        #expect(fixture.state.settings.petRandomPool == [])
        #expect(try fixture.label("pet-toggle-all") == "Select All")
        try fixture.press("pet-toggle-all")
        await fixture.layout()
        try fixture.press("pet-select-custom-b")
        #expect(fixture.state.settings.petRandomPool == Set(fixture.state.entries.map(\.id)).subtracting(["custom-b"]))
        await fixture.layout()
        try fixture.press("pet-select-custom-b")
        #expect(fixture.state.settings.petRandomPool == nil)
    }

    @Test(arguments: [ColorScheme.light, .dark])
    func selectedCardsKeepANeutralSurface(colorScheme: ColorScheme) async throws {
        let fixture = Fixture(colorScheme: colorScheme)
        defer { fixture.close() }
        await fixture.layout()
        for identifier in ["pet-select-builtin-0", "pet-select-custom-a"] {
            try fixture.press(identifier)
            await fixture.layout()
            let frame = try fixture.frame(identifier)
            let bitmap = try #require(fixture.host.bitmapImageRepForCachingDisplay(in: frame))
            fixture.host.cacheDisplay(in: frame, to: bitmap)
            let color = try #require(bitmap.colorAt(x: 6, y: bitmap.pixelsHigh / 2)?.usingColorSpace(.sRGB))
            #expect(color.alphaComponent > 0.9, "The selected card must have a visible glass surface")
            #expect(abs(color.redComponent - color.blueComponent) < 0.02,
                    "Selected pet cards must use the neutral settings surface instead of an accent-color fill")
            #expect(abs(color.greenComponent - color.blueComponent) < 0.02)
        }
    }

    @Test
    func scrollingScalesCardsUnlessReduceMotionIsEnabled() async throws {
        var topWidths: [CGFloat] = []
        var middleWidths: [CGFloat] = []
        for reduceMotion in [false, true] {
            let fixture = Fixture(reduceMotion: reduceMotion)
            defer { fixture.close() }
            fixture.state.entries += (10..<50).map { Self.entry("builtin-\($0)", origin: .builtin) }
            await fixture.layout()
            topWidths.append(try fixture.frame("pet-select-custom-b").width)
            middleWidths.append(try fixture.frame("pet-select-builtin-4").width)
        }
        #expect(topWidths[0] < topWidths[1] - 1, "Cards at the top edge must recede when motion is enabled")
        #expect(abs(middleWidths[0] - middleWidths[1]) < 1, "Cards inside the viewport must retain their resting size")
    }

    @Test(arguments: [PetSelectionMode.fixed, .randomRotation])
    func catalogMutationsUpdateGridOrderWithoutAnimatingCardPositions(mode: PetSelectionMode) async throws {
        let fixture = Fixture(reduceMotion: false)
        defer { fixture.close() }
        fixture.state.entries += (10..<22).map { Self.entry("builtin-\($0)", origin: .builtin) }
        fixture.state.settings.petSelectionMode = mode
        await fixture.layout()
        let scroll = try #require(fixture.views().compactMap { $0 as? NSScrollView }.first)
        scroll.tile()
        await fixture.layout()
        let previous = try fixture.frame("pet-select-builtin-9")

        fixture.state.entries.append(Self.entry("custom-c", origin: .imported))
        if mode == .fixed { fixture.state.settings.petID = "custom-c" }
        await fixture.step()
        let actual = try fixture.frame("pet-select-builtin-9")
        let immediateImage = try fixture.snapshot()
        await fixture.layout()
        let expected = try fixture.frame("pet-select-builtin-9")
        let settledImage = try fixture.snapshot()
        let rowOneColOne = try fixture.frame("pet-select-custom-b")
        let rowThreeColTwo = try fixture.frame("pet-select-builtin-10")

        #expect(previous.midY < expected.midY && previous.midX > expected.midX,
                "Adding an imported pet must wrap the last card of row 2 onto row 3 column 1")
        #expect(abs(actual.midX - rowOneColOne.midX) < 1 && abs(actual.midY - rowThreeColTwo.midY) < 1,
                "The wrapped row-2 card must land in row 3 column 1 immediately without drifting")
        #expect(abs(actual.midX - expected.midX) < 1 && abs(actual.midY - expected.midY) < 1,
                "The wrapped row-2 card must settle immediately at its new grid cell (actual=\(actual) expected=\(expected))")
        #expect(try fixture.pixelDifferenceCount(immediateImage, settledImage, in: expected) < 20,
                "The wrapped row-2 card must render at its final cell immediately without drifting")

        fixture.state.entries.removeAll { $0.id == "custom-c" }
        if mode == .fixed { fixture.state.settings.petID = "builtin-0" }
        await fixture.step()
        let restored = try fixture.frame("pet-select-builtin-9")
        let restoredImage = try fixture.snapshot()
        await fixture.layout()
        let settledRestored = try fixture.frame("pet-select-builtin-9")
        let settledRestoredImage = try fixture.snapshot()
        let rowOneColSix = try fixture.frame("pet-select-builtin-3")
        let rowTwoColFive = try fixture.frame("pet-select-builtin-8")
        #expect(abs(restored.midX - rowOneColSix.midX) < 1 && abs(restored.midY - rowTwoColFive.midY) < 1,
                "Removing an imported pet must return the card to row 2 column 6 immediately")
        #expect(abs(restored.midX - settledRestored.midX) < 1 && abs(restored.midY - settledRestored.midY) < 1,
                "Removing an imported pet must settle immediately without drifting")
        #expect(try fixture.pixelDifferenceCount(restoredImage, settledRestoredImage, in: settledRestored) < 20,
                "Removing an imported pet must render at row 2 column 6 immediately without drifting")
    }

    @Test(arguments: [false, true])
    func cardSelectionAnimatesOnlyWhenReduceMotionIsOff(reduceMotion: Bool) async throws {
        let fixture = Fixture(reduceMotion: reduceMotion)
        defer { fixture.close() }
        await fixture.layout()
        fixture.state.observedAnimations.removeAll()

        try fixture.press("pet-select-custom-a")
        await fixture.layout()
        #expect(fixture.state.settings.petID == "custom-a")
        #expect(fixture.state.observedAnimations.contains(true) == !reduceMotion,
                "Direct card selection must animate the glass highlight unless Reduce Motion is enabled")

        fixture.state.settings.petSelectionMode = .randomRotation
        await fixture.layout()
        fixture.state.observedAnimations.removeAll()
        try fixture.press("pet-toggle-all")
        await fixture.layout()
        #expect(fixture.state.settings.petRandomPool == [])
        #expect(fixture.state.observedAnimations.contains(true) == !reduceMotion,
                "Select All / Deselect All must respect Reduce Motion")
    }

    @Test
    func emptyAndDisabledCatalogsKeepImportAndRemovalAvailable() async throws {
        let fixture = Fixture()
        defer { fixture.close() }
        fixture.state.settings.petEnabled = false
        await fixture.layout()
        let before = fixture.state.settings
        #expect(try !fixture.enabled("pet-select-custom-a"))
        try fixture.press("pet-select-custom-a")
        #expect(fixture.state.settings == before)
        #expect(try fixture.enabled("pet-remove-custom-a"))
        try fixture.press("pet-remove-custom-a")
        #expect(fixture.state.removals == ["custom-a"])
        fixture.state.settings.petSelectionMode = .randomRotation
        await fixture.layout()
        #expect(try !fixture.enabled("pet-toggle-all"))
        try fixture.press("pet-toggle-all")
        #expect(fixture.state.settings.petRandomPool == nil)
        fixture.state.entries = []
        fixture.state.settings.petEnabled = true
        await fixture.layout()
        #expect(try !fixture.enabled("pet-toggle-all"))
        try fixture.press("pet-import")
        #expect(fixture.state.imports == 1)
        #expect(fixture.state.settings.petID == before.petID)
        #expect(fixture.state.settings.petRandomPool == nil)
    }

    @Test
    func overflowScrollsInsideTheBoundedCatalogAndKeepsManagementVisible() async throws {
        let fixture = Fixture()
        defer { fixture.close() }
        fixture.state.entries += (10..<50).map { Self.entry("builtin-\($0)", origin: .builtin) }
        await fixture.layout()
        let scroll = try #require(fixture.views().compactMap { $0 as? NSScrollView }.first)
        let document = try #require(scroll.documentView)
        #expect(abs(scroll.frame.height - 300) < 1)
        #expect(document.bounds.height > scroll.contentView.bounds.height)
        #expect(!scroll.hasHorizontalScroller)
        #expect(scroll.hasVerticalScroller)
        #expect(!scroll.autohidesScrollers)
        #expect(scroll.scrollerStyle == .legacy)
        #expect(scroll.verticalScroller is ThinScroller)
        #expect(scroll.subviews.contains { $0 is ScrollEdgeBlur })
        let importFrame = try fixture.frame("pet-import")
        let viewport = scroll.convert(scroll.bounds, to: fixture.host)
        #expect(fixture.host.isFlipped ? importFrame.maxY <= viewport.minY : importFrame.minY >= viewport.maxY,
                "Import must stay above the scrolling grid inside the catalog")
        scroll.contentView.scroll(to: CGPoint(x: 0, y: document.bounds.height - scroll.contentView.bounds.height))
        scroll.reflectScrolledClipView(scroll.contentView)
        await fixture.layout()
        #expect(scroll.contentView.bounds.minY > 0)
        #expect(try fixture.frame("pet-import") == importFrame)
        let lastFrame = try fixture.frame("pet-select-builtin-49")
        #expect(viewport.intersects(lastFrame), "The final row must be reachable by scrolling the catalog")
        try fixture.press("pet-select-builtin-49")
        #expect(fixture.state.settings.petID == "builtin-49")
        #expect(!fixture.window.isVisible)
    }

    private static func entry(_ id: String, origin: PetLibrary.Entry.Origin) -> PetLibrary.Entry {
        PetLibrary.Entry(manifest: PetManifest(id: id, displayName: id, description: "", spritePath: "sprite.png"), origin: origin)
    }

    @MainActor
    private final class State: ObservableObject {
        @Published var settings = FeatureSettings(petID: "builtin-0", petSide: .right)
        @Published var entries = (0..<10).map { PetSelectionViewTests.entry("builtin-\($0)", origin: .builtin) }
            + [PetSelectionViewTests.entry("custom-b", origin: .imported), PetSelectionViewTests.entry("custom-a", origin: .imported)]
        var imports = 0
        var removals: [String] = []
        var observedAnimations: [Bool] = []
    }

    private struct Page: View {
        @ObservedObject var state: State
        let language: AppLanguage
        let colorScheme: ColorScheme
        let reduceMotion: Bool

        var body: some View {
            PetSelectionView(entries: state.entries, settings: $state.settings, currentID: state.settings.petID,
                             displayLabel: { $0.manifest.displayName },
                             onImport: { state.imports += 1 }, onRemove: { state.removals.append($0.id) })
                .padding(16)
                .environment(\.locale, language.locale)
                .environment(\.layoutDirection, language.isRightToLeft ? .rightToLeft : .leftToRight)
                .environment(\._accessibilityReduceMotion, reduceMotion)
                .environment(\._accessibilityReduceTransparency, true)
                .environment(\.colorScheme, colorScheme)
                .tint(.blue)
                .transaction { transaction in
                    state.observedAnimations.append(transaction.animation != nil)
                }
        }
    }

    @MainActor
    private final class Fixture {
        let state = State()
        let host: NSHostingView<Page>
        let window: NSWindow
        private let releaseAccessibility: @MainActor () -> Void

        init(language: AppLanguage = .english, colorScheme: ColorScheme = .light, reduceMotion: Bool = true) {
            releaseAccessibility = EnhancedAccessibilityTestScope.acquire()
            host = NSHostingView(rootView: Page(state: state, language: language, colorScheme: colorScheme, reduceMotion: reduceMotion))
            host.sizingOptions = []
            window = NSWindow(contentRect: NSRect(x: 20_000, y: 100, width: 620, height: 380),
                              styleMask: .borderless, backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = host
        }

        func close() {
            window.contentView = nil
            window.close()
            releaseAccessibility()
        }

        func layout() async {
            for _ in 0..<8 {
                await step()
            }
        }

        func step() async {
            host.layoutSubtreeIfNeeded()
            host.displayIfNeeded()
            await withCheckedContinuation { continuation in
                DispatchQueue.main.async { continuation.resume() }
            }
            host.layoutSubtreeIfNeeded()
            host.displayIfNeeded()
        }

        func views() -> [NSView] {
            func descendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(descendants) }
            return descendants(host)
        }

        func value(_ object: NSObject, _ key: String) -> Any? {
            object.responds(to: NSSelectorFromString(key)) ? object.value(forKey: key) : nil
        }

        func objects() -> [NSObject] {
            func descendants(_ object: NSObject) -> [NSObject] {
                [object] + (value(object, "accessibilityChildren") as? [NSObject] ?? []).flatMap(descendants)
            }
            return descendants(host)
        }

        func control(_ identifier: String) throws -> NSObject {
            try #require(objects().first { value($0, "accessibilityIdentifier") as? String == identifier }, "Missing \(identifier)")
        }

        func frame(_ identifier: String) throws -> CGRect {
            let element = try #require(control(identifier) as? any NSAccessibilityElementProtocol)
            return host.convert(window.convertFromScreen(element.accessibilityFrame()), from: nil)
        }

        func snapshot() throws -> NSBitmapImageRep {
            host.layoutSubtreeIfNeeded()
            host.displayIfNeeded()
            let image = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: image)
            return image
        }

        func pixelDifferenceCount(_ lhs: NSBitmapImageRep, _ rhs: NSBitmapImageRep, in rect: CGRect) throws -> Int {
            let scale = CGFloat(lhs.pixelsWide) / host.bounds.width
            let xRange = max(0, Int(rect.minX * scale))..<min(lhs.pixelsWide, Int(rect.maxX * scale))
            let yRange = max(0, Int(rect.minY * scale))..<min(lhs.pixelsHigh, Int(rect.maxY * scale))
            var differences = 0
            for y in yRange {
                for x in xRange {
                    let left = try #require(lhs.colorAt(x: x, y: y)?.usingColorSpace(.sRGB))
                    let right = try #require(rhs.colorAt(x: x, y: y)?.usingColorSpace(.sRGB))
                    let distance = abs(left.redComponent - right.redComponent)
                        + abs(left.greenComponent - right.greenComponent)
                        + abs(left.blueComponent - right.blueComponent)
                        + abs(left.alphaComponent - right.alphaComponent)
                    if distance > 0.04 { differences += 1 }
                }
            }
            return differences
        }

        func label(_ identifier: String) throws -> String {
            try #require(value(control(identifier), "accessibilityLabel") as? String)
        }

        func enabled(_ identifier: String) throws -> Bool {
            try #require(value(control(identifier), "isAccessibilityEnabled") as? Bool)
        }

        func press(_ identifier: String) throws { press(try control(identifier)) }

        func press(_ object: NSObject) {
            object.performSelector(onMainThread: NSSelectorFromString("accessibilityPerformPress"), with: nil, waitUntilDone: true)
        }
    }
}
