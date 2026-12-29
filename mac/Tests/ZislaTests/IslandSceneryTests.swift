import AppKit
import Foundation
import SwiftUI
import Testing
import ZislaCore
import ZislaKit

@testable import Zisla

@MainActor
struct IslandSceneryTests {
    @Test
    func assetCatalogResolvesSeasonalFestivalAndRegionalHierarchyWithSafeFallbacks() throws {
        let fm = FileManager.default
        let tempRoot = fm.temporaryDirectory.appendingPathComponent("zisla-scenery-\(UUID().uuidString)", isDirectory: true)
        defer { try? fm.removeItem(at: tempRoot) }

        let springDir = tempRoot.appendingPathComponent("IslandScenes/Seasons/spring", isDirectory: true)
        let festDir = tempRoot.appendingPathComponent("IslandScenes/Festivals/christmas", isDirectory: true)
        let festRegionDir = tempRoot.appendingPathComponent("IslandScenes/Festivals/christmas-de", isDirectory: true)
        let landmarkDeDir = tempRoot.appendingPathComponent("LanguageLandmarks/de", isDirectory: true)
        let landmarkCnDir = tempRoot.appendingPathComponent("LanguageLandmarks/zh-Hans", isDirectory: true)
        for dir in [springDir, festDir, festRegionDir, landmarkDeDir, landmarkCnDir] {
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        }

        let validPNG = try makeTinyPNGData(color: .systemPink)
        try validPNG.write(to: springDir.appendingPathComponent("tree-01.png"))
        try Data([0x00, 0x01]).write(to: springDir.appendingPathComponent("notes.txt"))
        try validPNG.write(to: festDir.appendingPathComponent("left-bough.png"))
        try validPNG.write(to: festDir.appendingPathComponent("scene-01.png"))
        try validPNG.write(to: festRegionDir.appendingPathComponent("market.png"))
        try validPNG.write(to: landmarkDeDir.appendingPathComponent("scene-01.png"))
        try validPNG.write(to: landmarkCnDir.appendingPathComponent("scene-01.png"))
        try validPNG.write(to: landmarkCnDir.appendingPathComponent("festival-lantern-festival.png"))
        try Data("not-an-image".utf8).write(to: tempRoot.appendingPathComponent("IslandScenes/Seasons/winter.png"))

        let springLeft = IslandSceneryAssetCatalog.seasonalLeftVariants(for: .spring, searchRoots: [tempRoot], fileManager: fm)
        #expect(springLeft.map(\.id) == ["tree-01"])

        // Region-specific festival folder overrides shared festival folder on the right.
        let deChristmasRight = IslandSceneryAssetCatalog.festivalRightVariants(
            for: .christmas,
            region: .german,
            searchRoots: [tempRoot],
            fileManager: fm
        )
        #expect(deChristmasRight.map(\.id) == ["market"])

        // Shared festival folder supplies both left and right for other regions.
        let enChristmasRight = IslandSceneryAssetCatalog.festivalRightVariants(
            for: .christmas,
            region: .english,
            searchRoots: [tempRoot],
            fileManager: fm
        )
        let enChristmasLeft = IslandSceneryAssetCatalog.festivalLeftVariants(
            for: .christmas,
            region: .english,
            searchRoots: [tempRoot],
            fileManager: fm
        )
        #expect(enChristmasRight.map(\.id) == ["scene-01"])
        #expect(enChristmasLeft.map(\.id) == ["left-bough"])

        // Festival files inside LanguageLandmarks/<region>/festival-<id>* are picked on festival days and skipped on regular days.
        let cnLanternRight = IslandSceneryAssetCatalog.festivalRightVariants(
            for: .lanternFestival,
            region: .simplifiedChinese,
            searchRoots: [tempRoot],
            fileManager: fm
        )
        let cnRegularRight = IslandSceneryAssetCatalog.regionRightVariants(
            for: .simplifiedChinese,
            searchRoots: [tempRoot],
            fileManager: fm
        )
        #expect(cnLanternRight.map(\.id) == ["festival-lantern-festival"])
        #expect(cnRegularRight.map(\.id) == ["scene-01"])

        // Corrupt image data must safely resolve to nil NSImage without throwing or crashing.
        let corruptSnapshot = IslandScenerySnapshot(region: .german, season: .winter, festival: nil, dayKey: "2026-12-29")
        let corruptResolved = IslandSceneryAssetCatalog.resolveArtwork(for: corruptSnapshot, searchRoots: [tempRoot], fileManager: fm)
        #expect(corruptResolved.leftURL?.lastPathComponent == "winter.png")
        #expect(corruptResolved.leftImage == nil)
        #expect(corruptResolved.rightImage != nil)

        // Decoded images stay cached in memory so SwiftUI redraws avoid repeated disk decoding.
        let cachedFirst = IslandSceneryAssetCatalog.resolveArtwork(for: corruptSnapshot, searchRoots: [tempRoot], fileManager: fm)
        #expect(cachedFirst.rightImage === corruptResolved.rightImage)
    }

    @Test
    func bundledCatalogManifestMatchesAllSeasonsAndFestivalsWithoutBundleModule() throws {
        let macRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let manifestURL = macRoot.appendingPathComponent("Resources/IslandScenes/catalog.json")
        let data = try Data(contentsOf: manifestURL)
        struct Manifest: Decodable {
            let version: Int
            let seasons: [String]
            let festivals: [String]
        }
        let manifest = try JSONDecoder().decode(Manifest.self, from: data)
        #expect(manifest.version == 1)
        #expect(Set(manifest.seasons) == Set(IslandSeason.allCases.map(\.rawValue)))
        #expect(Set(manifest.festivals) == Set(IslandFestival.allCases.map(\.rawValue)))

        for fileName in ["IslandSceneryCatalog.swift", "IslandSceneryBackdropView.swift"] {
            let source = try String(contentsOf: macRoot.appendingPathComponent("Sources/Zisla/\(fileName)"), encoding: .utf8)
            let codeLines = source
                .components(separatedBy: .newlines)
                .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
                .joined(separator: "\n")
            #expect(!codeLines.contains("Bundle.module"), "\(fileName) must never reference Bundle.module")
        }
    }

    @Test
    func motionSamplesGuardInvalidInputsAndFreezeUnderReduceMotion() {
        #expect(IslandSceneryMotion.swayRadians(at: .nan, reduceMotion: false) == 0)
        #expect(IslandSceneryMotion.swayRadians(at: 1.5, reduceMotion: true) == 0)
        #expect(IslandSceneryMotion.swayRadians(at: 1.5, reduceMotion: false) != 0)

        #expect(IslandSceneryMotion.particleSamples(in: .zero, at: 1, count: 10, rising: false, reduceMotion: false).isEmpty)
        #expect(IslandSceneryMotion.particleSamples(in: CGSize(width: CGFloat.nan, height: 200), at: 1, count: 10, rising: false, reduceMotion: false).isEmpty)

        let size = CGSize(width: 480, height: 200)
        let frozenA = IslandSceneryMotion.particleSamples(in: size, at: 0.4, count: 12, rising: false, reduceMotion: true)
        let frozenB = IslandSceneryMotion.particleSamples(in: size, at: 5.9, count: 12, rising: false, reduceMotion: true)
        #expect(frozenA == frozenB)

        let movingA = IslandSceneryMotion.particleSamples(in: size, at: 0.4, count: 12, rising: false, reduceMotion: false)
        let movingB = IslandSceneryMotion.particleSamples(in: size, at: 2.9, count: 12, rising: false, reduceMotion: false)
        #expect(movingA != movingB)
    }

    @Test
    func seasonsFestivalsMotionAndRTLRenderDistinctPixels() throws {
        let springSnapshot = IslandScenerySnapshot(region: .japanese, season: .spring, festival: nil, dayKey: "2026-04-01")
        let winterSnapshot = IslandScenerySnapshot(region: .japanese, season: .winter, festival: nil, dayKey: "2026-01-15")
        let christmasSnapshot = IslandScenerySnapshot(region: .english, season: .winter, festival: .christmas, dayKey: "2026-12-25")
        let springFestSnapshot = IslandScenerySnapshot(region: .simplifiedChinese, season: .winter, festival: .springFestival, dayKey: "2026-02-17")

        let springConfig = IslandSceneryConfiguration(
            snapshot: springSnapshot,
            artwork: IslandSceneryAssetCatalog.resolveArtwork(for: springSnapshot),
            presentation: .settingsPreview
        )
        let winterConfig = IslandSceneryConfiguration(
            snapshot: winterSnapshot,
            artwork: IslandSceneryAssetCatalog.resolveArtwork(for: winterSnapshot),
            presentation: .settingsPreview
        )
        let christmasConfig = IslandSceneryConfiguration(
            snapshot: christmasSnapshot,
            artwork: IslandSceneryAssetCatalog.resolveArtwork(for: christmasSnapshot),
            presentation: .settingsPreview
        )
        let springFestConfig = IslandSceneryConfiguration(
            snapshot: springFestSnapshot,
            artwork: IslandSceneryAssetCatalog.resolveArtwork(for: springFestSnapshot),
            presentation: .settingsPreview
        )

        #expect(springConfig.artwork.rightImage != nil, "Bundled regional landmark artwork must load on the right side")

        let springA = try renderCanvasPixels(configuration: springConfig, time: 0.5)
        let springB = try renderCanvasPixels(configuration: springConfig, time: 3.1)
        #expect(maximumPixelDifference(springA, springB) > 12, "Drifting spring petals and swaying foliage must animate visibly")

        let frozenA = try renderCanvasPixels(configuration: springConfig, time: 0.5, reduceMotion: true)
        let frozenB = try renderCanvasPixels(configuration: springConfig, time: 3.1, reduceMotion: true)
        #expect(maximumPixelDifference(frozenA, frozenB) <= 1, "Reduce Motion must freeze seasonal particles and sway")

        let winterPixels = try renderCanvasPixels(configuration: winterConfig, time: 1.5)
        let christmasPixels = try renderCanvasPixels(configuration: christmasConfig, time: 1.5)
        let springFestPixels = try renderCanvasPixels(configuration: springFestConfig, time: 1.5)
        #expect(maximumPixelDifference(springA, winterPixels) > 20, "Spring and Winter must look distinct")
        #expect(maximumPixelDifference(winterPixels, christmasPixels) > 20, "Christmas festival must look distinct from plain winter")
        #expect(maximumPixelDifference(christmasPixels, springFestPixels) > 20, "Christmas and Spring Festival must look distinct")

        let ltr = try renderCanvasPixels(configuration: springConfig, time: 1.5, layoutDirection: .leftToRight)
        let rtl = try renderCanvasPixels(configuration: springConfig, time: 1.5, layoutDirection: .rightToLeft)
        #expect(maximumPixelDifference(ltr, rtl) > 20, "RTL scenery must mirror horizontally")
    }

    @Test
    func islandSurfaceAppliesSceneryOnlyWhenExpandedAndConfigured() throws {
        let size = CGSize(width: 460, height: 220)
        let snapshot = IslandScenerySnapshot(region: .simplifiedChinese, season: .spring, festival: nil, dayKey: "2026-04-08")
        let config = IslandSceneryConfiguration(
            snapshot: snapshot,
            artwork: IslandSceneryAssetCatalog.resolveArtwork(for: snapshot),
            presentation: .islandBackdrop
        )

        let plain = try renderSurfacePixels(
            IslandSurface(expandedSize: size, visualStyle: .frosted) { Color.clear }
                .environment(\.islandSurfaceTone, .night)
                .environment(\._accessibilityReduceTransparency, true)
                .environment(\._accessibilityReduceMotion, true),
            size: size
        )
        let decorated = try renderSurfacePixels(
            IslandSurface(expandedSize: size, visualStyle: .frosted, scenery: config) { Color.clear }
                .environment(\.islandSurfaceTone, .night)
                .environment(\._accessibilityReduceTransparency, true)
                .environment(\._accessibilityReduceMotion, true),
            size: size
        )
        #expect(maximumPixelDifference(plain, decorated) > 15,
                "Expanded IslandSurface must render seasonal and regional artwork when scenery is enabled")

        let collapsedPlain = try renderSurfacePixels(
            IslandSurface(isCollapsed: true, expandedSize: size, visualStyle: .frosted) { Color.clear }
                .environment(\._accessibilityReduceTransparency, true)
                .environment(\._accessibilityReduceMotion, true),
            size: size
        )
        let collapsedWithScenery = try renderSurfacePixels(
            IslandSurface(isCollapsed: true, expandedSize: size, visualStyle: .frosted, scenery: config) { Color.clear }
                .environment(\._accessibilityReduceTransparency, true)
                .environment(\._accessibilityReduceMotion, true),
            size: size
        )
        #expect(maximumPixelDifference(collapsedPlain, collapsedWithScenery) == 0,
                "Collapsed IslandSurface must not render expanded scenery artwork")
    }

    @Test
    func settingsSearchAndAll17LocalizationsCoverEverySceneryKey() throws {
        var settings = FeatureSettings.default
        let hiddenItems = SettingsSearchIndex.items(settings: settings, displayCount: 1)
        #expect(hiddenItems.contains { $0.title == "四季节日城市" })
        #expect(!hiddenItems.contains { $0.title == "展示地区" })

        settings.islandSceneryEnabled = true
        let visibleItems = SettingsSearchIndex.items(settings: settings, displayCount: 1)
        #expect(visibleItems.contains { $0.title == "展示地区" })
        #expect(visibleItems.contains { $0.title == "季节模式" })

        let allKeys: [String] = [
            "四季节日城市",
            "展开灵动岛时在两侧展示四季树影、节日与所选地区插画",
            "展示地区",
            "选择右侧展示的地区图案与本地节日",
            "季节模式",
            "自动按日期与节日切换，或固定为指定季节",
        ]
            + IslandSceneryRegion.allCases.map(\.title)
            + IslandSceneryMode.allCases.map(\.title)
            + IslandSeason.allCases.map(\.title)
            + IslandFestival.allCases.map(\.title)

        let uniqueKeys = Array(Set(allKeys))
        #expect(uniqueKeys.count == 73)
        #expect(AppLanguage.allCases.count == 17)

        for language in AppLanguage.allCases {
            let table = try #require(stringsTable(for: language), "Missing Localizable.strings for \(language.rawValue)")
            for key in uniqueKeys {
                let value = try #require(table[key], "\(language.rawValue) missing scenery key「\(key)」")
                #expect(!value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                #expect(AppLocalization.string(key, locale: language.locale) == value)
            }
        }

        #expect(AppLocalization.string("四季节日城市", locale: Locale(identifier: "en")) == "Seasonal, Festival & City Scenery")
        #expect(AppLocalization.string("四季节日城市", locale: Locale(identifier: "ja")) == "四季・祝日・都市の風景")
        #expect(AppLocalization.string("四季节日城市", locale: Locale(identifier: "ar")) == "مشاهد الفصول والأعياد والمدن")
        #expect(AppLocalization.string("元宵节", locale: Locale(identifier: "en")) == "Lantern Festival")
    }

    // MARK: - Helpers

    private func makeTinyPNGData(color: NSColor) throws -> Data {
        let rep = try #require(NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: 32,
            pixelsHigh: 32,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ))
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        color.setFill()
        NSBezierPath(rect: NSRect(x: 0, y: 0, width: 32, height: 32)).fill()
        NSGraphicsContext.restoreGraphicsState()
        return try #require(rep.representation(using: .png, properties: [:]))
    }

    private func renderCanvasPixels(
        configuration: IslandSceneryConfiguration,
        time: TimeInterval,
        reduceMotion: Bool = false,
        layoutDirection: LayoutDirection = .leftToRight
    ) throws -> Data {
        let renderer = ImageRenderer(
            content: IslandSceneryCanvas(
                configuration: configuration,
                time: time,
                surfaceTone: .night,
                reduceMotion: reduceMotion,
                reduceTransparency: false,
                layoutDirection: layoutDirection
            )
            .frame(width: 420, height: 140)
            .background(Color(white: 0.08))
            .environment(\.layoutDirection, layoutDirection)
        )
        renderer.scale = 1
        let image = try #require(renderer.cgImage)
        return try #require(image.dataProvider?.data) as Data
    }

    private func renderSurfacePixels<V: View>(_ view: V, size: CGSize) throws -> Data {
        let renderer = ImageRenderer(content: view.frame(width: size.width, height: size.height))
        renderer.scale = 1
        let image = try #require(renderer.cgImage)
        return try #require(image.dataProvider?.data) as Data
    }

    private func maximumPixelDifference(_ first: Data, _ second: Data) -> Int {
        zip(first, second).map { abs(Int($0) - Int($1)) }.max() ?? 0
    }

    private func stringsTable(for language: AppLanguage) -> [String: String]? {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Resources/Localization/\(language.rawValue).lproj/Localizable.strings")
        return NSDictionary(contentsOf: url) as? [String: String]
    }
}
