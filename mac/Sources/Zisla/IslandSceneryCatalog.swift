import AppKit
import Foundation
import ZislaCore

/// Resolved image pair for a Dynamic Island scenery snapshot; either slot may be `nil` when using procedural fallback art.
struct IslandSceneryResolvedArtwork: Equatable {
    let leftURL: URL?
    let rightURL: URL?
    let leftImage: NSImage?
    let rightImage: NSImage?
}

/// Discovers seasonal tree artwork, festival artwork, and regional landmark artwork from bundled or drop-in resources.
enum IslandSceneryAssetCatalog {
    private static let supportedExtensions: Set<String> = ["webp", "png", "jpg", "jpeg"]
    private nonisolated(unsafe) static let imageCache: NSCache<NSURL, NSImage> = {
        let cache = NSCache<NSURL, NSImage>()
        cache.countLimit = 48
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

        return IslandSceneryResolvedArtwork(
            leftURL: leftVariant?.url,
            rightURL: rightVariant?.url,
            leftImage: leftVariant.flatMap { loadImage(at: $0.url) },
            rightImage: rightVariant.flatMap { loadImage(at: $0.url) }
        )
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
