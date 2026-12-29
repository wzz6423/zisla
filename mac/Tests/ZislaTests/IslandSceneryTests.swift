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

        #expect(IslandSceneryMotion.particleSamples(in: .zero, at: 1, count: 10, motions: [.canopyFall], reduceMotion: false).isEmpty)
        #expect(IslandSceneryMotion.particleSamples(in: CGSize(width: CGFloat.nan, height: 200), at: 1, count: 10, motions: [.canopyFall], reduceMotion: false).isEmpty)
        #expect(IslandSceneryMotion.particleSamples(in: CGSize(width: 480, height: 200), at: 1, count: 10, motions: [], reduceMotion: false).isEmpty)

        let size = CGSize(width: 480, height: 200)
        let frozenA = IslandSceneryMotion.particleSamples(in: size, at: 0.4, count: 12, motions: [.canopyFall], reduceMotion: true)
        let frozenB = IslandSceneryMotion.particleSamples(in: size, at: 5.9, count: 12, motions: [.canopyFall], reduceMotion: true)
        #expect(frozenA == frozenB)

        let movingA = IslandSceneryMotion.particleSamples(in: size, at: 0.4, count: 12, motions: [.canopyFall], reduceMotion: false)
        let movingB = IslandSceneryMotion.particleSamples(in: size, at: 2.9, count: 12, motions: [.canopyFall], reduceMotion: false)
        #expect(movingA != movingB)

        // Upright particles must stay upright even at real-world reference timestamps.
        for motion in [IslandSceneryParticleMotion.fullWidthFallUpright, .risingUpright, .floatingFirefly] {
            let upright = IslandSceneryMotion.particleSamples(
                in: size,
                at: 820_000_000.0,
                count: 14,
                motions: [motion],
                reduceMotion: false
            )
            #expect(upright.allSatisfy { abs($0.rotationRadians) <= 0.25 },
                    "\(motion) must stay upright with gentle sway only")
        }

        // Full-width tumbling snow must populate the right half of the island.
        let snowSamples = IslandSceneryMotion.particleSamples(
            in: size,
            at: 1.5,
            count: 18,
            motions: [.fullWidthFallTumble],
            reduceMotion: false
        )
        #expect((snowSamples.map(\.x).max() ?? 0) > size.width * 0.65,
                "Winter snow must drift across the full island width")

        // Mixed summer maple + firefly particles must keep fireflies upright while falling leaves descend.
        let summerA = IslandSceneryMotion.particleSamples(
            in: size,
            at: 1.0,
            count: 6,
            motions: [.canopyFall, .floatingFirefly],
            reduceMotion: false
        )
        let summerB = IslandSceneryMotion.particleSamples(
            in: size,
            at: 1.25,
            count: 6,
            motions: [.canopyFall, .floatingFirefly],
            reduceMotion: false
        )
        #expect(summerB[0].y > summerA[0].y, "Summer canopy leaf must drift downward")
        #expect(abs(summerA[1].rotationRadians) <= 0.25, "Summer firefly must stay upright")
        #expect(summerA[1].opacity != summerB[1].opacity, "Summer firefly opacity must pulse")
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
        #expect(!visibleItems.contains { $0.title == "展示地区" })
        #expect(!visibleItems.contains { $0.title == "季节模式" })

        #expect(SettingsSection.general.iconColor(for: "sparkles") == SettingsSection.general.iconColor,
                "General section scenery sparkles icon must stay unified gray")
        #expect(SettingsSection.ai.iconColor(for: "sparkles") == SettingsSection.ai.iconColor)

        let allKeys: [String] = [
            "四季节日城市",
            "展开灵动岛时在两侧轻柔展示当前季节、节日与界面语言对应地区插画",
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

    @Test
    func bundledRegionsSeasonsFestivalsAndAnimationSpritesAllDecodeCleanly() throws {
        // Every one of the 17 regions must carry exactly 23 decodable artworks.
        for language in AppLanguage.allCases {
            let variants = LanguageSwitchLandmarkCatalog.variants(for: language)
            #expect(variants.count == 23,
                    "Expected exactly 23 artworks for \(language.rawValue), got \(variants.count)")
            for variant in variants {
                let image = try #require(NSImage(contentsOf: variant.url),
                                         "Failed to decode \(language.rawValue)/\(variant.id)")
                #expect(image.size.width > 100 && image.size.height > 100,
                        "Unexpectedly small image \(language.rawValue)/\(variant.id): \(image.size)")
            }
        }

        // All 4 seasons must supply >= 2 left-side tree artworks.
        for season in IslandSeason.allCases {
            let trees = IslandSceneryAssetCatalog.seasonalLeftVariants(for: season)
            #expect(trees.count >= 2, "Expected >= 2 seasonal trees for \(season.rawValue), got \(trees.count)")
            for tree in trees {
                let image = try #require(NSImage(contentsOf: tree.url),
                                         "Failed to decode seasonal tree \(season.rawValue)/\(tree.id)")
                #expect(image.size.width > 100 && image.size.height > 100)
            }
        }

        // All 44 festivals must resolve right-side artwork for at least one region, and global festivals across regions.
        for festival in IslandFestival.allCases {
            let matchedRegions = AppLanguage.allCases.filter { language in
                let variants = IslandSceneryAssetCatalog.festivalRightVariants(for: festival, region: language)
                return !variants.isEmpty && NSImage(contentsOf: variants[0].url) != nil
            }
            #expect(!matchedRegions.isEmpty, "Festival \(festival.rawValue) must resolve at least one decodable right artwork")
        }
        for globalFestival in [IslandFestival.newYear, .christmas, .halloween, .valentinesDay] {
            for language in AppLanguage.allCases {
                let variants = IslandSceneryAssetCatalog.festivalRightVariants(for: globalFestival, region: language)
                #expect(!variants.isEmpty, "Global festival \(globalFestival.rawValue) missing for \(language.rawValue)")
            }
        }

        // Verify all 36 animation sprites (8 TopEffects + 16 Particles + 12 Transit) resolve and decode.
        var topIDs = Set<String>()
        var particleIDs = Set<String>()
        var transitIDs = Set<String>()

        for festival in IslandFestival.allCases {
            if let garland = IslandSceneryAssetCatalog.topGarlandVariant(for: festival) {
                topIDs.insert(garland.id)
                let image = try #require(NSImage(contentsOf: garland.url))
                #expect(image.size.width > 100 && image.size.height > 50)
            }
            for fw in IslandSceneryAssetCatalog.fireworkVariants(for: festival) {
                topIDs.insert(fw.id)
                let image = try #require(NSImage(contentsOf: fw.url))
                #expect(image.size.width > 100 && image.size.height > 100)
            }
            let snap = IslandScenerySnapshot(region: .simplifiedChinese, season: .spring, festival: festival, dayKey: "2026-01-01")
            for p in IslandSceneryAssetCatalog.particleVariants(for: snap) {
                particleIDs.insert(p.id)
                let image = try #require(NSImage(contentsOf: p.url))
                #expect(image.size.width > 40 && image.size.height > 40)
            }
        }
        for season in IslandSeason.allCases {
            let snap = IslandScenerySnapshot(region: .japanese, season: season, festival: nil, dayKey: "2026-04-01")
            for p in IslandSceneryAssetCatalog.particleVariants(for: snap) {
                particleIDs.insert(p.id)
                let image = try #require(NSImage(contentsOf: p.url))
                #expect(image.size.width > 40 && image.size.height > 40)
            }
        }
        for language in AppLanguage.allCases {
            let pool = IslandSceneryAssetCatalog.transitVariants(for: language)
            #expect(!pool.isEmpty, "Transit pool must not be empty for \(language.rawValue)")
            for v in pool {
                transitIDs.insert(v.id)
                let image = try #require(NSImage(contentsOf: v.url))
                #expect(image.size.width > 80 && image.size.height > 40)
            }
            let resolved = try #require(IslandSceneryAssetCatalog.resolveTransit(for: language, seed: "test|\(language.rawValue)"))
            #expect(resolved.image.size.width > 80)
        }
        #expect(topIDs.count == 8, "Expected all 8 TopEffects sprites, got \(topIDs.count): \(topIDs.sorted())")
        #expect(particleIDs.count == 16, "Expected all 16 Particles sprites, got \(particleIDs.count): \(particleIDs.sorted())")
        #expect(transitIDs.count == 12, "Expected all 12 Transit sprites, got \(transitIDs.count): \(transitIDs.sorted())")

        // Verify per-sprite particle motion archetypes and all 5 transit vehicle kinds.
        #expect(IslandSceneryAssetCatalog.particleMotion(forSpriteID: "particle-mini-lantern") == .risingUpright)
        #expect(IslandSceneryAssetCatalog.particleMotion(forSpriteID: "particle-water-droplet") == .fullWidthFallUpright)
        #expect(IslandSceneryAssetCatalog.particleMotion(forSpriteID: "particle-firefly-glow") == .floatingFirefly)
        #expect(IslandSceneryAssetCatalog.particleMotion(forSpriteID: "particle-golden-spark-star") == .floatingSparkle)
        #expect(IslandSceneryAssetCatalog.particleMotion(forSpriteID: "snowflake-crystal-01") == .fullWidthFallTumble)
        #expect(IslandSceneryAssetCatalog.particleMotion(forSpriteID: "leaf-autumn-maple") == .canopyFall)

        #expect(IslandSceneryAssetCatalog.transitKind(forSpriteID: "transit-airplane-classic") == .airplane)
        #expect(IslandSceneryAssetCatalog.transitKind(forSpriteID: "transit-hot-air-balloon") == .balloon)
        #expect(IslandSceneryAssetCatalog.transitKind(forSpriteID: "transit-high-speed-train") == .rail)
        #expect(IslandSceneryAssetCatalog.transitKind(forSpriteID: "transit-retro-car") == .road)
        #expect(IslandSceneryAssetCatalog.transitKind(forSpriteID: "transit-ocean-ferry") == .sea)
    }

    @Test
    func fireworkAndTransitMotionAndSpritesRenderAnimateFreezeAndMirror() throws {
        // Motion math guards & Reduce Motion freeze.
        #expect(IslandSceneryMotion.fireworkSamples(in: .zero, at: 1, count: 3, reduceMotion: false).isEmpty)
        #expect(IslandSceneryMotion.fireworkSamples(in: CGSize(width: CGFloat.nan, height: 200), at: 1, count: 3, reduceMotion: false).isEmpty)
        let fSize = CGSize(width: 748, height: 324)
        let fwFrozenA = IslandSceneryMotion.fireworkSamples(in: fSize, at: 0.3, count: 4, avoidCenterNotch: true, reduceMotion: true)
        let fwFrozenB = IslandSceneryMotion.fireworkSamples(in: fSize, at: 4.9, count: 4, avoidCenterNotch: true, reduceMotion: true)
        #expect(fwFrozenA == fwFrozenB)
        let fwMovingA = IslandSceneryMotion.fireworkSamples(in: fSize, at: 0.5, count: 4, avoidCenterNotch: true, reduceMotion: false)
        let fwMovingB = IslandSceneryMotion.fireworkSamples(in: fSize, at: 4.5, count: 4, avoidCenterNotch: true, reduceMotion: false)
        #expect(fwMovingA != fwMovingB)
        #expect(fwMovingA.map(\.center.x) != fwMovingB.map(\.center.x), "Firework bursts must shift position across cycles")
        for sample in fwMovingA + fwMovingB {
            let inNotchX = sample.center.x >= fSize.width * 0.36 && sample.center.x <= fSize.width * 0.64
            let inNotchY = sample.center.y < fSize.height * 0.16
            #expect(!(inNotchX && inNotchY), "Firework center must avoid the center hardware notch strip")
        }

        #expect(LanguageSwitchTransitMotion.sample(in: .zero, elapsed: 0.5, kind: .airplane).opacity == 0)
        #expect(LanguageSwitchTransitMotion.sample(in: fSize, elapsed: .nan, kind: .road).opacity == 0)
        let trFrozenA = LanguageSwitchTransitMotion.sample(in: fSize, elapsed: 0.2, kind: .airplane, reduceMotion: true)
        let trFrozenB = LanguageSwitchTransitMotion.sample(in: fSize, elapsed: 2.5, kind: .airplane, reduceMotion: true)
        #expect(trFrozenA == trFrozenB)
        let trStart = LanguageSwitchTransitMotion.sample(in: fSize, elapsed: 0.3, kind: .road, reduceMotion: false)
        let trEnd = LanguageSwitchTransitMotion.sample(in: fSize, elapsed: 2.6, kind: .road, reduceMotion: false)
        #expect(trEnd.center.x > trStart.center.x)

        // Spring Festival uses top garland, fireworks, and hand-drawn particle sprites.
        let sfSnapshot = IslandScenerySnapshot(region: .simplifiedChinese, season: .winter, festival: .springFestival, dayKey: "2026-02-17")
        let sfArtwork = IslandSceneryAssetCatalog.resolveArtwork(for: sfSnapshot)
        #expect(sfArtwork.topGarlandImage != nil)
        #expect(!sfArtwork.fireworkImages.isEmpty)
        #expect(!sfArtwork.particleSprites.isEmpty)

        let sfConfig = IslandSceneryConfiguration(snapshot: sfSnapshot, artwork: sfArtwork, presentation: .islandBackdrop)
        let frameA = try renderCanvasPixels(configuration: sfConfig, time: 0.4)
        let frameB = try renderCanvasPixels(configuration: sfConfig, time: 2.2)
        #expect(maximumPixelDifference(frameA, frameB) > 15, "Top fireworks and particle sprites must animate visibly")

        let frozenA = try renderCanvasPixels(configuration: sfConfig, time: 0.4, reduceMotion: true)
        let frozenB = try renderCanvasPixels(configuration: sfConfig, time: 2.2, reduceMotion: true)
        #expect(maximumPixelDifference(frozenA, frozenB) <= 1, "Reduce Motion must freeze top effects and particle sprites")

        let ltr = try renderCanvasPixels(configuration: sfConfig, time: 1.4, layoutDirection: .leftToRight)
        let rtl = try renderCanvasPixels(configuration: sfConfig, time: 1.4, layoutDirection: .rightToLeft)
        #expect(maximumPixelDifference(ltr, rtl) > 20, "RTL must mirror top effects and particle sprites")

        // Wide-island top garland must visibly decorate both the top-left and top-right wings.
        let wideSize = CGSize(width: 748, height: 324)
        let bareArtwork = IslandSceneryResolvedArtwork(
            leftURL: nil,
            rightURL: nil,
            leftImage: nil,
            rightImage: nil,
            topGarlandURL: nil,
            topGarlandImage: nil,
            fireworkImages: [],
            particleSprites: []
        )
        let garlandOnlyArtwork = IslandSceneryResolvedArtwork(
            leftURL: nil,
            rightURL: nil,
            leftImage: nil,
            rightImage: nil,
            topGarlandURL: sfArtwork.topGarlandURL,
            topGarlandImage: sfArtwork.topGarlandImage,
            fireworkImages: [],
            particleSprites: []
        )
        let plainWide = try renderCanvasImage(
            configuration: IslandSceneryConfiguration(snapshot: sfSnapshot, artwork: bareArtwork, presentation: .islandBackdrop),
            time: 1.0,
            size: wideSize,
            reduceMotion: true
        )
        let garlandWide = try renderCanvasImage(
            configuration: IslandSceneryConfiguration(snapshot: sfSnapshot, artwork: garlandOnlyArtwork, presentation: .islandBackdrop),
            time: 1.0,
            size: wideSize,
            reduceMotion: true
        )
        #expect(maxPixelDiffInRegion(plainWide, garlandWide, rect: CGRect(x: 0, y: 0, width: 120, height: 74)) > 20,
                "Wide-island top garland must render on the top-left wing")
        #expect(maxPixelDiffInRegion(plainWide, garlandWide, rect: CGRect(x: wideSize.width - 120, y: 0, width: 120, height: 74)) > 20,
                "Wide-island top garland must render on the top-right wing")

        // Christmas pine-lights garland must show on the outer corner and smoothly feather to zero before wingWidth.
        let xmasSnapshot = IslandScenerySnapshot(region: .english, season: .winter, festival: .christmas, dayKey: "2026-12-25")
        let xmasVariant = try #require(IslandSceneryAssetCatalog.topGarlandVariant(for: .christmas))
        let xmasGarlandImage = try #require(NSImage(contentsOf: xmasVariant.url))
        let xmasBare = IslandSceneryConfiguration(snapshot: xmasSnapshot, artwork: bareArtwork, presentation: .islandBackdrop)
        let xmasGarlandOnly = IslandSceneryConfiguration(
            snapshot: xmasSnapshot,
            artwork: IslandSceneryResolvedArtwork(
                leftURL: nil,
                rightURL: nil,
                leftImage: nil,
                rightImage: nil,
                topGarlandURL: xmasVariant.url,
                topGarlandImage: xmasGarlandImage,
                fireworkImages: [],
                particleSprites: []
            ),
            presentation: .islandBackdrop
        )
        let xmasPlainImg = try renderCanvasImage(configuration: xmasBare, time: 1.0, size: wideSize, reduceMotion: true)
        let xmasGarlandImg = try renderCanvasImage(configuration: xmasGarlandOnly, time: 1.0, size: wideSize, reduceMotion: true)
        let maxHeight = IslandSceneryBackdropMetrics.garlandMaxHeight(in: wideSize, isPreview: false)
        let wingWidth = min(maxHeight * (xmasGarlandImage.size.width / xmasGarlandImage.size.height), wideSize.width * 0.52)
        #expect(maxPixelDiffInRegion(xmasPlainImg, xmasGarlandImg, rect: CGRect(x: 8, y: 0, width: 62, height: 42)) > 20,
                "Christmas garland must stay visible near the outer top-left corner")
        #expect(maxPixelDiffInRegion(xmasPlainImg, xmasGarlandImg, rect: CGRect(x: wingWidth - 4, y: 0, width: 6, height: 42)) <= 6,
                "Christmas garland inner edge must feather smoothly to transparent instead of cutting off bluntly")

        // Live island backdrop transit transition renders, glides, freezes under Reduce Motion, and mirrors in RTL.
        let transit = try #require(IslandSceneryAssetCatalog.resolveTransit(for: .simplifiedChinese, seed: "island-transit-test"))
        let transition = IslandSceneryTransitTransition(artwork: transit, startedAt: Date(timeIntervalSinceReferenceDate: 0), duration: 2.4)
        let noTransitConfig = IslandSceneryConfiguration(snapshot: sfSnapshot, artwork: bareArtwork, presentation: .islandBackdrop)
        let withTransitConfig = IslandSceneryConfiguration(
            snapshot: sfSnapshot,
            artwork: bareArtwork,
            presentation: .islandBackdrop,
            transitTransition: transition
        )
        let trBase = try renderCanvasPixels(configuration: noTransitConfig, time: 1.2)
        let trOverlay = try renderCanvasPixels(configuration: withTransitConfig, time: 1.2)
        #expect(maximumPixelDifference(trBase, trOverlay) > 20, "Live island transit vehicle must render visibly")

        let trEarly = try renderCanvasPixels(configuration: withTransitConfig, time: 0.4)
        let trLate = try renderCanvasPixels(configuration: withTransitConfig, time: 2.0)
        #expect(maximumPixelDifference(trEarly, trLate) > 20, "Live island transit vehicle must glide across time")

        let trPxFrozenA = try renderCanvasPixels(configuration: withTransitConfig, time: 0.4, reduceMotion: true)
        let trPxFrozenB = try renderCanvasPixels(configuration: withTransitConfig, time: 2.0, reduceMotion: true)
        #expect(maximumPixelDifference(trPxFrozenA, trPxFrozenB) <= 1, "Reduce Motion must freeze live island transit vehicle")

        let trLTR = try renderCanvasPixels(configuration: withTransitConfig, time: 1.2, layoutDirection: .leftToRight)
        let trRTL = try renderCanvasPixels(configuration: withTransitConfig, time: 1.2, layoutDirection: .rightToLeft)
        #expect(maximumPixelDifference(trLTR, trRTL) > 20, "RTL must mirror live island transit vehicle")
    }

    @Test
    func islandSceneryBackdropMetricsKeepExpandedArtworkCompactAndSubtle() {
        for size in [CGSize(width: 748, height: 324), CGSize(width: 460, height: 220)] {
            let left = IslandSceneryBackdropMetrics.leftMaxSize(in: size, isPreview: false)
            let right = IslandSceneryBackdropMetrics.rightMaxSize(in: size, isPreview: false)
            #expect(left.height <= size.height * 0.40, "Expanded left corner artwork must stay compact vertically")
            #expect(left.width <= size.width * 0.20, "Expanded left corner artwork must stay compact horizontally")
            #expect(right.height <= size.height * 0.40, "Expanded right corner artwork must stay compact vertically")
            #expect(right.width <= size.width * 0.20, "Expanded right corner artwork must stay compact horizontally")
        }

        let dayAlpha = IslandSceneryBackdropMetrics.artworkAlpha(isPreview: false, surfaceTone: .day, reduceTransparency: false)
        let nightAlpha = IslandSceneryBackdropMetrics.artworkAlpha(isPreview: false, surfaceTone: .night, reduceTransparency: false)
        let reducedAlpha = IslandSceneryBackdropMetrics.artworkAlpha(isPreview: false, surfaceTone: .night, reduceTransparency: true)
        let previewAlpha = IslandSceneryBackdropMetrics.artworkAlpha(isPreview: true, surfaceTone: .night, reduceTransparency: false)
        #expect(dayAlpha <= 0.30 && nightAlpha <= 0.30 && reducedAlpha <= 0.30)
        #expect(previewAlpha > nightAlpha)
    }

    @Test
    func dynamicParticleLayerAnimatesAcrossAllFourSeasonsAndFreezesForReduceMotion() throws {
        let size = CGSize(width: 748, height: 324)
        let allMotions: [IslandSceneryParticleMotion] = [
            .canopyFall, .fullWidthFallTumble, .fullWidthFallUpright,
            .risingUpright, .floatingFirefly, .floatingSparkle,
        ]
        let boundedSamples = IslandSceneryMotion.particleSamples(
            in: size,
            at: 1.5,
            count: 12,
            motions: allMotions,
            verticalBand: 0.78...1.0,
            reduceMotion: false
        )
        #expect(boundedSamples.count == 12)
        #expect(boundedSamples.allSatisfy { $0.y >= size.height * 0.76 },
                "Compact bottom-band particles must stay inside the bottom quarter of the island")

        let upperBand = CGRect(x: 0, y: 0, width: size.width, height: size.height * 0.70)
        let bottomBand = CGRect(x: 0, y: size.height * 0.72, width: size.width, height: size.height * 0.28)
        for season in IslandSeason.allCases {
            let snapshot = IslandScenerySnapshot(region: .english, season: season, festival: nil, dayKey: "2026-12-29")
            let config = IslandSceneryConfiguration(
                snapshot: snapshot,
                artwork: IslandSceneryAssetCatalog.resolveArtwork(for: snapshot),
                presentation: .islandBackdrop
            )
            let frameA = try renderParticleOnlyImage(configuration: config, time: 0.6, size: size, reduceMotion: false)
            let frameB = try renderParticleOnlyImage(configuration: config, time: 3.2, size: size, reduceMotion: false)
            #expect(maxPixelDiffInRegion(frameA, frameB, rect: bottomBand) > 25,
                    "Dynamic particle layer must visibly animate inside the bottom quarter in \(season.rawValue)")
            #expect(maxPixelDiffInRegion(frameA, frameB, rect: upperBand) <= 1,
                    "Upper 70% of the island must stay clear of drifting particles in \(season.rawValue)")

            let frozenA = try renderParticleOnlyImage(configuration: config, time: 0.6, size: size, reduceMotion: true)
            let frozenB = try renderParticleOnlyImage(configuration: config, time: 3.2, size: size, reduceMotion: true)
            let frozenDataA = try #require(frozenA.dataProvider?.data) as Data
            let frozenDataB = try #require(frozenB.dataProvider?.data) as Data
            #expect(maximumPixelDifference(frozenDataA, frozenDataB) <= 1,
                    "Reduce Motion must freeze particle-only layer in \(season.rawValue)")
        }

        // Verify English + Christmas override loads garland, right scene, and snow/sparkle sprites and animates.
        let christmasSnapshot = IslandSceneryDebug.resolve(
            date: Date(timeIntervalSinceReferenceDate: 0),
            currentLanguage: .english,
            override: .festival(.christmas)
        )
        let christmasArtwork = IslandSceneryAssetCatalog.resolveArtwork(for: christmasSnapshot)
        #expect(christmasArtwork.leftImage != nil)
        #expect(christmasArtwork.rightImage != nil)
        #expect(christmasArtwork.topGarlandURL?.lastPathComponent.hasPrefix("top-christmas-pine-lights") == true)
        #expect(!christmasArtwork.particleSprites.isEmpty)
        let christmasConfig = IslandSceneryConfiguration(
            snapshot: christmasSnapshot,
            artwork: christmasArtwork,
            presentation: .islandBackdrop
        )
        let xmasA = try renderCanvasImage(configuration: christmasConfig, time: 0.6, size: size, reduceMotion: false)
        let xmasB = try renderCanvasImage(configuration: christmasConfig, time: 3.2, size: size, reduceMotion: false)
        #expect(maxPixelDiffInRegion(xmasA, xmasB, rect: bottomBand) > 20,
                "English Christmas festival particles must animate inside the bottom quarter")
    }

    @Test
    func islandGroundEffectsRenderSnowbankRainCollisionsAndSeasonalFallenAccents() throws {
        // Verify ground style mapping for all seasons, representative festivals, and live precipitation overrides.
        func snapshot(season: IslandSeason, festival: IslandFestival? = nil) -> IslandScenerySnapshot {
            IslandScenerySnapshot(region: .english, season: season, festival: festival, dayKey: "2026-12-29")
        }
        #expect(IslandSceneryCanvas.resolveGroundStyle(snapshot: snapshot(season: .winter), liveWeather: .none) == .snow)
        #expect(IslandSceneryCanvas.resolveGroundStyle(snapshot: snapshot(season: .spring), liveWeather: .none) == .petals)
        #expect(IslandSceneryCanvas.resolveGroundStyle(snapshot: snapshot(season: .autumn), liveWeather: .none) == .leaves)
        #expect(IslandSceneryCanvas.resolveGroundStyle(snapshot: snapshot(season: .summer), liveWeather: .none) == .grass)

        #expect(IslandSceneryCanvas.resolveGroundStyle(snapshot: snapshot(season: .winter, festival: .christmas), liveWeather: .none) == .snow)
        #expect(IslandSceneryCanvas.resolveGroundStyle(snapshot: snapshot(season: .spring, festival: .songkran), liveWeather: .none) == .rain)
        #expect(IslandSceneryCanvas.resolveGroundStyle(snapshot: snapshot(season: .spring, festival: .hanami), liveWeather: .none) == .petals)
        #expect(IslandSceneryCanvas.resolveGroundStyle(snapshot: snapshot(season: .autumn, festival: .chuseok), liveWeather: .none) == .leaves)
        #expect(IslandSceneryCanvas.resolveGroundStyle(snapshot: snapshot(season: .summer, festival: .carnivalBrazil), liveWeather: .none) == .confetti)
        #expect(IslandSceneryCanvas.resolveGroundStyle(snapshot: snapshot(season: .winter, festival: .springFestival), liveWeather: .none) == .warmGlow)
        #expect(IslandSceneryCanvas.resolveGroundStyle(snapshot: snapshot(season: .winter, festival: .newYear), liveWeather: .none) == .warmGlow)

        // Live rain, storm, and snow override plain seasons, while festivals keep their own ground style.
        #expect(IslandSceneryCanvas.resolveGroundStyle(snapshot: snapshot(season: .winter), liveWeather: .rain) == .rain)
        #expect(IslandSceneryCanvas.resolveGroundStyle(snapshot: snapshot(season: .summer), liveWeather: .storm) == .rain)
        #expect(IslandSceneryCanvas.resolveGroundStyle(snapshot: snapshot(season: .autumn), liveWeather: .snow) == .snow)
        #expect(IslandSceneryCanvas.resolveGroundStyle(snapshot: snapshot(season: .winter, festival: .christmas), liveWeather: .rain) == .snow)

        let size = CGSize(width: 748, height: 324)
        let upperBand = CGRect(x: 0, y: 0, width: size.width, height: size.height * 0.70)
        let floor10 = CGRect(x: 0, y: size.height - 10, width: size.width, height: 10)
        let floor14 = CGRect(x: 0, y: size.height - 14, width: size.width, height: 14)

        let blankRenderer = ImageRenderer(content: Color(white: 0.08).frame(width: size.width, height: size.height))
        blankRenderer.scale = 1
        let blankImage = try #require(blankRenderer.cgImage)

        func makeConfig(season: IslandSeason, festival: IslandFestival? = nil, liveWeather: SettingsWeatherEffectKind = .none) -> IslandSceneryConfiguration {
            let snap = snapshot(season: season, festival: festival)
            return IslandSceneryConfiguration(
                snapshot: snap,
                artwork: IslandSceneryAssetCatalog.resolveArtwork(for: snap),
                presentation: .islandBackdrop,
                liveWeather: liveWeather
            )
        }

        func renderGroundOnly(
            season: IslandSeason,
            festival: IslandFestival? = nil,
            liveWeather: SettingsWeatherEffectKind = .none,
            time: TimeInterval,
            reduceMotion: Bool = false
        ) throws -> CGImage {
            let snap = snapshot(season: season, festival: festival)
            let renderer = ImageRenderer(
                content: ZStack {
                    Color(white: 0.08)
                    Canvas(opaque: false, rendersAsynchronously: false) { baseContext, canvasSize in
                        var context = baseContext
                        IslandSceneryCanvas.drawGroundEffect(
                            in: &context,
                            size: canvasSize,
                            snapshot: snap,
                            liveWeather: liveWeather,
                            accentColor: Color(red: 1.0, green: 0.80, blue: 0.30),
                            time: time,
                            reduceMotion: reduceMotion,
                            isPreview: false
                        )
                    }
                }
                .frame(width: size.width, height: size.height)
            )
            renderer.scale = 1
            return try #require(renderer.cgImage)
        }

        // Winter and Christmas render a faint bottom snowbank without touching the upper 70%.
        let snowCases: [(IslandSeason, IslandFestival?)] = [(.winter, nil), (.winter, .christmas)]
        for snowPair in snowCases {
            let ground = try renderGroundOnly(season: snowPair.0, festival: snowPair.1, time: 0.6)
            let floorDiff = maxPixelDiffInRegion(blankImage, ground, rect: floor10)
            #expect(floorDiff > 30 && floorDiff <= 140,
                    "Bottom snowbank must stay faint yet clearly visible along the island floor (diff=\(floorDiff))")
            #expect(maxPixelDiffInRegion(blankImage, ground, rect: upperBand) <= 1,
                    "Upper 70% of the island must stay clear of snow ground effects")
        }

        // Songkran (.waterDroplets) and live rain animate bottom collision splashes and freeze for Reduce Motion.
        let rainCases: [(IslandSeason, IslandFestival?, SettingsWeatherEffectKind)] = [
            (.spring, .songkran, .none),
            (.winter, nil, .rain),
        ]
        for rainCase in rainCases {
            let frameA = try renderGroundOnly(season: rainCase.0, festival: rainCase.1, liveWeather: rainCase.2, time: 0.25, reduceMotion: false)
            let frameB = try renderGroundOnly(season: rainCase.0, festival: rainCase.1, liveWeather: rainCase.2, time: 0.75, reduceMotion: false)
            #expect(maxPixelDiffInRegion(frameA, frameB, rect: floor14) > 20,
                    "Raindrop collision splashes must visibly animate along the island floor")
            #expect(maxPixelDiffInRegion(blankImage, frameA, rect: upperBand) <= 1,
                    "Upper 70% of the island must stay clear of rain ground effects")

            let frozenA = try renderGroundOnly(season: rainCase.0, festival: rainCase.1, liveWeather: rainCase.2, time: 0.25, reduceMotion: true)
            let frozenB = try renderGroundOnly(season: rainCase.0, festival: rainCase.1, liveWeather: rainCase.2, time: 0.75, reduceMotion: true)
            #expect(maxPixelDiffInRegion(frozenA, frozenB, rect: floor14) <= 1,
                    "Reduce Motion must freeze raindrop collision splashes on the island")
        }

        // Spring and Autumn scatter localized fallen petals and leaves along the bottom floor.
        for season in [IslandSeason.spring, .autumn] {
            let ground = try renderGroundOnly(season: season, time: 0.6)
            let crop = try #require(ground.cropping(to: floor10))
            let bytes = try #require(crop.dataProvider?.data) as Data
            var horizontalContrast = 0
            for row in 0..<crop.height {
                let rowBase = row * crop.bytesPerRow
                let refR = Int(bytes[rowBase])
                let refG = Int(bytes[rowBase + 1])
                let refB = Int(bytes[rowBase + 2])
                for col in 1..<crop.width {
                    let idx = rowBase + col * 4
                    let d = max(
                        abs(Int(bytes[idx]) - refR),
                        abs(Int(bytes[idx + 1]) - refG),
                        abs(Int(bytes[idx + 2]) - refB)
                    )
                    if d > horizontalContrast { horizontalContrast = d }
                }
            }
            #expect(horizontalContrast > 18,
                    "Fallen petals/leaves must create localized horizontal contrast along the bottom floor for \(season)")
            #expect(maxPixelDiffInRegion(blankImage, ground, rect: upperBand) <= 1,
                    "Upper 70% of the island must stay clear of fallen seasonal ground accents")
        }

        // Full particle+ground layer keeps the upper 70% clear even with live rain enabled.
        let fullLiveRain = try renderParticleOnlyImage(
            configuration: makeConfig(season: .winter, liveWeather: .rain),
            time: 0.6,
            size: size,
            reduceMotion: false
        )
        #expect(maxPixelDiffInRegion(blankImage, fullLiveRain, rect: upperBand) <= 1,
                "Upper 70% of the island must stay clear during combined live rain particles and splashes")
    }

    // MARK: - Helpers

    private func renderParticleOnlyImage(
        configuration: IslandSceneryConfiguration,
        time: TimeInterval,
        size: CGSize,
        reduceMotion: Bool
    ) throws -> CGImage {
        let renderer = ImageRenderer(
            content: IslandSceneryCanvas(
                configuration: configuration,
                time: time,
                surfaceTone: .night,
                reduceMotion: reduceMotion,
                reduceTransparency: false,
                layoutDirection: .leftToRight,
                drawsStaticLayers: false,
                drawsParticles: true,
                drawsFireworks: false,
                drawsTransit: false,
                drawsGarland: false
            )
            .frame(width: size.width, height: size.height)
            .background(Color(white: 0.08))
        )
        renderer.scale = 1
        return try #require(renderer.cgImage)
    }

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

    private func renderCanvasImage(
        configuration: IslandSceneryConfiguration,
        time: TimeInterval,
        size: CGSize = CGSize(width: 420, height: 140),
        reduceMotion: Bool = false,
        layoutDirection: LayoutDirection = .leftToRight
    ) throws -> CGImage {
        let renderer = ImageRenderer(
            content: IslandSceneryCanvas(
                configuration: configuration,
                time: time,
                surfaceTone: .night,
                reduceMotion: reduceMotion,
                reduceTransparency: false,
                layoutDirection: layoutDirection
            )
            .frame(width: size.width, height: size.height)
            .background(Color(white: 0.08))
            .environment(\.layoutDirection, layoutDirection)
        )
        renderer.scale = 1
        return try #require(renderer.cgImage)
    }

    private func renderCanvasPixels(
        configuration: IslandSceneryConfiguration,
        time: TimeInterval,
        reduceMotion: Bool = false,
        layoutDirection: LayoutDirection = .leftToRight
    ) throws -> Data {
        let image = try renderCanvasImage(
            configuration: configuration,
            time: time,
            reduceMotion: reduceMotion,
            layoutDirection: layoutDirection
        )
        return try #require(image.dataProvider?.data) as Data
    }

    private func maxPixelDiffInRegion(_ first: CGImage, _ second: CGImage, rect: CGRect) -> Int {
        guard let cropA = first.cropping(to: rect),
              let cropB = second.cropping(to: rect),
              let dataA = cropA.dataProvider?.data as Data?,
              let dataB = cropB.dataProvider?.data as Data? else {
            return 0
        }
        return maximumPixelDifference(dataA, dataB)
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
