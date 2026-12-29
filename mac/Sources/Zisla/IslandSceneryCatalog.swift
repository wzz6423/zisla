import AppKit
import Foundation
import ZislaCore

/// Vehicle motion category used to tailor transit sizing and trajectories.
enum IslandSceneryTransitKind: Equatable, Sendable {
    case airplane
    case balloon
    case rail
    case road
    case sea
}

/// Particle movement archetype assigned per hand-drawn sprite.
enum IslandSceneryParticleMotion: Equatable, Sendable {
    case canopyFall
    case fullWidthFallTumble
    case fullWidthFallUpright
    case risingUpright
    case floatingFirefly
    case floatingSparkle
}

/// Loaded particle sprite paired with its intended motion archetype.
struct IslandSceneryParticleSprite: Equatable {
    let id: String
    let image: NSImage
    let motion: IslandSceneryParticleMotion
}

/// Resolved image bundle for a Dynamic Island scenery snapshot; any slot may be `nil`/empty when using procedural fallback art.
struct IslandSceneryResolvedArtwork: Equatable {
    let leftURL: URL?
    let rightURL: URL?
    let leftImage: NSImage?
    let rightImage: NSImage?
    var topGarlandURL: URL? = nil
    var topGarlandImage: NSImage? = nil
    var fireworkImages: [NSImage] = []
    var particleSprites: [IslandSceneryParticleSprite] = []
}

/// Resolved transit vehicle sprite displayed while switching language or scenery region.
struct IslandSceneryTransitArtwork: Equatable {
    let id: String
    let url: URL
    let image: NSImage
    let kind: IslandSceneryTransitKind
}

/// Discovers seasonal tree artwork, festival artwork, regional landmark artwork, and animation sprites from bundled or drop-in resources.
enum IslandSceneryAssetCatalog {
    private static let supportedExtensions: Set<String> = ["webp", "png", "jpg", "jpeg"]
    private nonisolated(unsafe) static let imageCache: NSCache<NSURL, NSImage> = {
        let cache = NSCache<NSURL, NSImage>()
        cache.countLimit = 96
        return cache
    }()

    static func seasonalLeftVariants(
        for season: IslandSeason,
        searchRoots: [URL] = LanguageSwitchLandmarkCatalog.defaultSearchRoots(),
        fileManager: FileManager = .default
    ) -> [LanguageSwitchArtworkVariant] {
        for root in searchRoots {
            let seasonsDir = root
                .appendingPathComponent("IslandScenes", isDirectory: true)
                .appendingPathComponent("Seasons", isDirectory: true)
            let nestedDir = seasonsDir.appendingPathComponent(season.rawValue, isDirectory: true)
            let nested = imageVariants(in: nestedDir, fileManager: fileManager)
            if !nested.isEmpty { return nested }
            let flat = matchingFiles(in: seasonsDir, matchingBaseName: season.rawValue, fileManager: fileManager)
            if !flat.isEmpty { return flat }
        }
        return []
    }

    static func festivalLeftVariants(
        for festival: IslandFestival,
        region: AppLanguage,
        searchRoots: [URL] = LanguageSwitchLandmarkCatalog.defaultSearchRoots(),
        fileManager: FileManager = .default
    ) -> [LanguageSwitchArtworkVariant] {
        for root in searchRoots {
            let festivalsDir = root
                .appendingPathComponent("IslandScenes", isDirectory: true)
                .appendingPathComponent("Festivals", isDirectory: true)
            for folderName in ["\(festival.rawValue)-\(region.rawValue)", festival.rawValue] {
                let dir = festivalsDir.appendingPathComponent(folderName, isDirectory: true)
                let matched = imageVariants(in: dir, fileManager: fileManager)
                    .filter { $0.id.lowercased().hasPrefix("left") }
                if !matched.isEmpty { return matched }
            }
        }
        return []
    }

    static func festivalRightVariants(
        for festival: IslandFestival,
        region: AppLanguage,
        searchRoots: [URL] = LanguageSwitchLandmarkCatalog.defaultSearchRoots(),
        fileManager: FileManager = .default
    ) -> [LanguageSwitchArtworkVariant] {
        for root in searchRoots {
            let festivalsDir = root
                .appendingPathComponent("IslandScenes", isDirectory: true)
                .appendingPathComponent("Festivals", isDirectory: true)
            for folderName in ["\(festival.rawValue)-\(region.rawValue)", festival.rawValue] {
                let dir = festivalsDir.appendingPathComponent(folderName, isDirectory: true)
                let matched = imageVariants(in: dir, fileManager: fileManager)
                    .filter { !$0.id.lowercased().hasPrefix("left") }
                if !matched.isEmpty { return matched }
            }
        }

        // Also discover festival artwork placed inside LanguageLandmarks/<region>/festival-<id>*.
        let landmarkPrefix = "festival-\(festival.rawValue)".lowercased()
        return LanguageSwitchLandmarkCatalog.variants(
            for: region,
            searchRoots: searchRoots,
            fileManager: fileManager
        ).filter {
            let lower = $0.id.lowercased()
            return lower == landmarkPrefix || lower.hasPrefix("\(landmarkPrefix)-")
        }
    }

    static func regionRightVariants(
        for region: AppLanguage,
        searchRoots: [URL] = LanguageSwitchLandmarkCatalog.defaultSearchRoots(),
        fileManager: FileManager = .default
    ) -> [LanguageSwitchArtworkVariant] {
        let all = LanguageSwitchLandmarkCatalog.variants(
            for: region,
            searchRoots: searchRoots,
            fileManager: fileManager
        )
        let regular = all.filter { !$0.id.lowercased().hasPrefix("festival-") }
        return regular.isEmpty ? all : regular
    }

    static func resolveArtwork(
        for snapshot: IslandScenerySnapshot,
        searchRoots: [URL] = LanguageSwitchLandmarkCatalog.defaultSearchRoots(),
        fileManager: FileManager = .default
    ) -> IslandSceneryResolvedArtwork {
        let leftPool: [LanguageSwitchArtworkVariant]
        let rightPool: [LanguageSwitchArtworkVariant]

        if let festival = snapshot.festival {
            let festivalLeft = festivalLeftVariants(
                for: festival,
                region: snapshot.region,
                searchRoots: searchRoots,
                fileManager: fileManager
            )
            leftPool = festivalLeft.isEmpty
                ? seasonalLeftVariants(for: snapshot.season, searchRoots: searchRoots, fileManager: fileManager)
                : festivalLeft
            rightPool = festivalRightVariants(
                for: festival,
                region: snapshot.region,
                searchRoots: searchRoots,
                fileManager: fileManager
            )
        } else {
            leftPool = seasonalLeftVariants(for: snapshot.season, searchRoots: searchRoots, fileManager: fileManager)
            rightPool = regionRightVariants(for: snapshot.region, searchRoots: searchRoots, fileManager: fileManager)
        }

        let leftVariant = pickVariant(
            from: leftPool,
            seed: "\(snapshot.dayKey)|\(snapshot.season.rawValue)|\(snapshot.festival?.rawValue ?? "none")|left"
        )
        let rightVariant = pickVariant(
            from: rightPool,
            seed: "\(snapshot.dayKey)|\(snapshot.region.rawValue)|\(snapshot.festival?.rawValue ?? "none")|right"
        )

        let topGarlandVariant = snapshot.festival.flatMap {
            topGarlandVariant(for: $0, searchRoots: searchRoots, fileManager: fileManager)
        }
        let fireworkImages = snapshot.festival.map { festival in
            fireworkVariants(for: festival, searchRoots: searchRoots, fileManager: fileManager)
                .compactMap { loadImage(at: $0.url) }
        } ?? []
        let particleSprites = particleVariants(for: snapshot, searchRoots: searchRoots, fileManager: fileManager)
            .compactMap { variant -> IslandSceneryParticleSprite? in
                guard let image = loadImage(at: variant.url) else { return nil }
                return IslandSceneryParticleSprite(
                    id: variant.id,
                    image: image,
                    motion: particleMotion(forSpriteID: variant.id)
                )
            }

        return IslandSceneryResolvedArtwork(
            leftURL: leftVariant?.url,
            rightURL: rightVariant?.url,
            leftImage: leftVariant.flatMap { loadImage(at: $0.url) },
            rightImage: rightVariant.flatMap { loadImage(at: $0.url) },
            topGarlandURL: topGarlandVariant?.url,
            topGarlandImage: topGarlandVariant.flatMap { loadImage(at: $0.url) },
            fireworkImages: fireworkImages,
            particleSprites: particleSprites
        )
    }

    static func particleMotion(forSpriteID id: String) -> IslandSceneryParticleMotion {
        switch id.lowercased() {
        case "petal-sakura-single", "blossom-sakura-flower", "leaf-spring-willow",
             "leaf-summer-maple", "leaf-autumn-maple", "leaf-autumn-ginkgo", "leaf-autumn-oak":
            .canopyFall
        case "snowflake-crystal-01", "snowflake-crystal-02", "particle-confetti-ribbon":
            .fullWidthFallTumble
        case "particle-water-droplet", "particle-gold-ingot-envelope":
            .fullWidthFallUpright
        case "particle-mini-lantern", "particle-heart-blossom":
            .risingUpright
        case "particle-firefly-glow":
            .floatingFirefly
        case "particle-golden-spark-star":
            .floatingSparkle
        default:
            .canopyFall
        }
    }

    static func transitKind(forSpriteID id: String) -> IslandSceneryTransitKind {
        switch id.lowercased() {
        case "transit-airplane-classic", "transit-paper-plane-globe":
            .airplane
        case "transit-hot-air-balloon":
            .balloon
        case "transit-high-speed-train", "transit-steam-train", "transit-vintage-tram":
            .rail
        case "transit-ocean-ferry", "transit-sailboat-junk":
            .sea
        default:
            .road
        }
    }

    static func topGarlandVariant(
        for festival: IslandFestival,
        searchRoots: [URL] = LanguageSwitchLandmarkCatalog.defaultSearchRoots(),
        fileManager: FileManager = .default
    ) -> LanguageSwitchArtworkVariant? {
        let spriteID: String? = switch festival {
        case .springFestival, .lanternFestival, .midAutumnFestival, .tet, .tetTrungThu,
             .chinaNationalDay, .seollal, .chuseok, .dragonBoatFestival, .loyKrathong, .obon:
            "top-spring-lantern-garland"
        case .christmas, .orthodoxChristmas:
            "top-christmas-pine-lights"
        case .ramadanNights, .eidAlFitr, .eidAlAdha:
            "top-ramadan-crescent-lamps"
        case .newYear, .carnivalBrazil, .festaJunina, .carnevaleVenezia, .oktoberfest,
             .kingsDay, .lasFallas, .laTomatina, .feteDeLaMusique, .songkran, .tanabata,
             .maslenitsa, .bastilleDay, .independenceDayUS, .germanUnityDay,
             .indonesiaIndependenceDay, .republicDayTurkey, .ferragosto, .batikDay,
             .shogatsu, .diaDeReyes:
            "top-festival-bunting"
        case .halloween, .valentinesDay, .qixiFestival, .hanami, .thanksgiving,
             .tulipFestival, .istanbulTulipFestival:
            nil
        }
        guard let spriteID else { return nil }
        return animationVariant(in: "TopEffects", named: spriteID, searchRoots: searchRoots, fileManager: fileManager)
    }

    static func fireworkVariants(
        for festival: IslandFestival,
        searchRoots: [URL] = LanguageSwitchLandmarkCatalog.defaultSearchRoots(),
        fileManager: FileManager = .default
    ) -> [LanguageSwitchArtworkVariant] {
        let spriteIDs: [String] = switch festival {
        case .springFestival, .lanternFestival, .tet, .seollal, .shogatsu,
             .chinaNationalDay, .republicDayTurkey:
            ["firework-red-gold", "firework-gold-chrysanthemum", "firework-spark-ring"]
        case .newYear, .independenceDayUS, .bastilleDay, .germanUnityDay,
             .indonesiaIndependenceDay, .carnivalBrazil, .lasFallas, .ferragosto,
             .kingsDay, .loyKrathong:
            ["firework-multicolor-burst", "firework-gold-chrysanthemum", "firework-spark-ring"]
        default:
            []
        }
        return spriteIDs.compactMap {
            animationVariant(in: "TopEffects", named: $0, searchRoots: searchRoots, fileManager: fileManager)
        }
    }

    static func particleVariants(
        for snapshot: IslandScenerySnapshot,
        searchRoots: [URL] = LanguageSwitchLandmarkCatalog.defaultSearchRoots(),
        fileManager: FileManager = .default
    ) -> [LanguageSwitchArtworkVariant] {
        let spriteIDs: [String]
        if let festival = snapshot.festival {
            spriteIDs = switch festival {
            case .springFestival, .seollal, .tet:
                ["particle-mini-lantern", "particle-gold-ingot-envelope", "particle-golden-spark-star"]
            case .valentinesDay, .qixiFestival:
                ["particle-heart-blossom", "petal-sakura-single"]
            case .lanternFestival, .midAutumnFestival, .tetTrungThu, .loyKrathong, .obon:
                ["particle-mini-lantern", "particle-golden-spark-star"]
            case .christmas, .orthodoxChristmas:
                ["snowflake-crystal-01", "snowflake-crystal-02", "particle-golden-spark-star"]
            case .hanami, .tulipFestival, .istanbulTulipFestival:
                ["petal-sakura-single", "blossom-sakura-flower"]
            case .songkran:
                ["particle-water-droplet", "blossom-sakura-flower"]
            case .thanksgiving, .chuseok, .halloween, .oktoberfest:
                ["leaf-autumn-maple", "leaf-autumn-ginkgo", "leaf-autumn-oak"]
            case .ramadanNights, .eidAlFitr, .eidAlAdha, .shogatsu, .tanabata,
                 .batikDay, .maslenitsa, .diaDeReyes, .dragonBoatFestival:
                ["particle-golden-spark-star", "particle-mini-lantern"]
            case .newYear, .carnivalBrazil, .bastilleDay, .chinaNationalDay, .independenceDayUS,
                 .germanUnityDay, .kingsDay, .lasFallas, .laTomatina, .festaJunina,
                 .carnevaleVenezia, .ferragosto, .feteDeLaMusique, .indonesiaIndependenceDay,
                 .republicDayTurkey:
                ["particle-confetti-ribbon", "particle-golden-spark-star"]
            }
        } else {
            spriteIDs = switch snapshot.season {
            case .spring:
                ["petal-sakura-single", "blossom-sakura-flower", "leaf-spring-willow"]
            case .summer:
                ["leaf-summer-maple", "particle-firefly-glow"]
            case .autumn:
                ["leaf-autumn-maple", "leaf-autumn-ginkgo", "leaf-autumn-oak"]
            case .winter:
                ["snowflake-crystal-01", "snowflake-crystal-02"]
            }
        }
        return spriteIDs.compactMap {
            animationVariant(in: "Particles", named: $0, searchRoots: searchRoots, fileManager: fileManager)
        }
    }

    static func transitVariants(
        for language: AppLanguage,
        searchRoots: [URL] = LanguageSwitchLandmarkCatalog.defaultSearchRoots(),
        fileManager: FileManager = .default
    ) -> [LanguageSwitchArtworkVariant] {
        let spriteIDs: [String] = switch language {
        case .simplifiedChinese:
            ["transit-high-speed-train", "transit-airplane-classic", "transit-paper-plane-globe"]
        case .traditionalChinese:
            ["transit-vintage-tram", "transit-high-speed-train", "transit-ocean-ferry"]
        case .english:
            ["transit-red-double-decker", "transit-airplane-classic", "transit-retro-car"]
        case .japanese:
            ["transit-high-speed-train", "transit-ocean-ferry", "transit-paper-plane-globe"]
        case .korean:
            ["transit-high-speed-train", "transit-airplane-classic", "transit-retro-car"]
        case .french:
            ["transit-high-speed-train", "transit-hot-air-balloon", "transit-retro-car"]
        case .german:
            ["transit-steam-train", "transit-high-speed-train", "transit-retro-car"]
        case .spanish:
            ["transit-vintage-tram", "transit-retro-car", "transit-sailboat-junk"]
        case .brazilianPortuguese:
            ["transit-airplane-classic", "transit-hot-air-balloon", "transit-sailboat-junk"]
        case .italian:
            ["transit-vespa-scooter", "transit-vintage-tram", "transit-sailboat-junk"]
        case .dutch:
            ["transit-vintage-tram", "transit-ocean-ferry", "transit-steam-train"]
        case .russian:
            ["transit-steam-train", "transit-airplane-classic", "transit-hot-air-balloon"]
        case .arabic:
            ["transit-airplane-classic", "transit-hot-air-balloon", "transit-sailboat-junk"]
        case .thai:
            ["transit-tuktuk-rickshaw", "transit-ocean-ferry", "transit-paper-plane-globe"]
        case .indonesian:
            ["transit-tuktuk-rickshaw", "transit-ocean-ferry", "transit-sailboat-junk"]
        case .vietnamese:
            ["transit-tuktuk-rickshaw", "transit-sailboat-junk", "transit-vespa-scooter"]
        case .turkish:
            ["transit-hot-air-balloon", "transit-vintage-tram", "transit-ocean-ferry"]
        }
        return spriteIDs.compactMap {
            animationVariant(in: "Transit", named: $0, searchRoots: searchRoots, fileManager: fileManager)
        }
    }

    static func resolveTransit(
        for language: AppLanguage,
        seed: String,
        searchRoots: [URL] = LanguageSwitchLandmarkCatalog.defaultSearchRoots(),
        fileManager: FileManager = .default
    ) -> IslandSceneryTransitArtwork? {
        let pool = transitVariants(for: language, searchRoots: searchRoots, fileManager: fileManager)
        guard let variant = pickVariant(from: pool, seed: seed),
              let image = loadImage(at: variant.url) else {
            return nil
        }
        return IslandSceneryTransitArtwork(
            id: variant.id,
            url: variant.url,
            image: image,
            kind: transitKind(forSpriteID: variant.id)
        )
    }

    private static func animationVariant(
        in subfolder: String,
        named targetID: String,
        searchRoots: [URL],
        fileManager: FileManager
    ) -> LanguageSwitchArtworkVariant? {
        let lowerTarget = targetID.lowercased()
        for root in searchRoots {
            let dir = root
                .appendingPathComponent("IslandScenes", isDirectory: true)
                .appendingPathComponent("Animations", isDirectory: true)
                .appendingPathComponent(subfolder, isDirectory: true)
            let matches = imageVariants(in: dir, fileManager: fileManager)
                .filter { $0.id.lowercased() == lowerTarget }
            if let first = matches.first {
                return first
            }
        }
        return nil
    }

    private static func pickVariant(
        from variants: [LanguageSwitchArtworkVariant],
        seed: String
    ) -> LanguageSwitchArtworkVariant? {
        guard !variants.isEmpty else { return nil }
        // Deterministic FNV-1a 64-bit hash keeps daily artwork stable across redraws and launches.
        var hash: UInt64 = 14_695_981_039_346_656_037
        for byte in seed.utf8 {
            hash ^= UInt64(byte)
            hash &*= 1_099_511_628_211
        }
        return variants[Int(hash % UInt64(variants.count))]
    }

    private static func loadImage(at url: URL) -> NSImage? {
        let key = url as NSURL
        if let cached = imageCache.object(forKey: key) {
            return cached
        }
        guard let image = NSImage(contentsOf: url),
              image.size.width > 0,
              image.size.height > 0 else {
            return nil
        }
        imageCache.setObject(image, forKey: key)
        return image
    }

    private static func imageVariants(
        in directory: URL,
        fileManager: FileManager
    ) -> [LanguageSwitchArtworkVariant] {
        guard let contents = try? fileManager.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) else { return [] }
        return contents
            .filter { url in
                guard supportedExtensions.contains(url.pathExtension.lowercased()) else { return false }
                let values = try? url.resourceValues(forKeys: [.isRegularFileKey])
                return values?.isRegularFile != false
            }
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
            .map { LanguageSwitchArtworkVariant(id: $0.deletingPathExtension().lastPathComponent, url: $0) }
    }

    private static func matchingFiles(
        in directory: URL,
        matchingBaseName target: String,
        fileManager: FileManager
    ) -> [LanguageSwitchArtworkVariant] {
        let lowerTarget = target.lowercased()
        return imageVariants(in: directory, fileManager: fileManager)
            .filter { $0.id.lowercased() == lowerTarget }
    }
}
