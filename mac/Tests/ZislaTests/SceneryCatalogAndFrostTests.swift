import AppKit
import Foundation
import SwiftUI
import Testing
import ZislaCore

@testable import Zisla

@MainActor
struct SceneryCatalogAndFrostTests {
    @Test
    func resolveArtworkCachesDirectoryListingsWithinAndAcrossCalls() throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("zisla-scenery-cache-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let festivalDir = tempRoot.appendingPathComponent("IslandScenes/Festivals/spring-festival", isDirectory: true)
        let topEffectsDir = tempRoot.appendingPathComponent("IslandScenes/Animations/TopEffects", isDirectory: true)
        let particlesDir = tempRoot.appendingPathComponent("IslandScenes/Animations/Particles", isDirectory: true)
        for dir in [festivalDir, topEffectsDir, particlesDir] {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }

        let png = try makeTinyPNGData(color: .systemOrange)
        for name in ["left-bough.png", "scene-01.png"] {
            try png.write(to: festivalDir.appendingPathComponent(name))
        }
        for name in [
            "top-spring-lantern-garland.png",
            "firework-red-gold.png",
            "firework-gold-chrysanthemum.png",
            "firework-spark-ring.png",
        ] {
            try png.write(to: topEffectsDir.appendingPathComponent(name))
        }
        for name in [
            "particle-mini-lantern.png",
            "particle-gold-ingot-envelope.png",
            "particle-golden-spark-star.png",
        ] {
            try png.write(to: particlesDir.appendingPathComponent(name))
        }

        let fm = CountingFileManager()
        let snapshot = IslandScenerySnapshot(
            region: .simplifiedChinese,
            season: .winter,
            festival: .springFestival,
            dayKey: "2026-02-17"
        )

        let first = IslandSceneryAssetCatalog.resolveArtwork(
            for: snapshot,
            searchRoots: [tempRoot],
            fileManager: fm
        )
        #expect(first.leftImage != nil)
        #expect(first.rightImage != nil)
        #expect(first.topGarlandImage != nil)
        #expect(first.fireworkImages.count == 3)
        #expect(first.particleSprites.count == 3)

        let firstCounts = fm.snapshotCounts()
        let topEffectsKey = topEffectsDir.standardizedFileURL.path
        let particlesKey = particlesDir.standardizedFileURL.path
        let festivalKey = festivalDir.standardizedFileURL.path
        let regionFestivalKey = tempRoot
            .appendingPathComponent("IslandScenes/Festivals/spring-festival-zh-Hans", isDirectory: true)
            .standardizedFileURL.path

        #expect(firstCounts[topEffectsKey] == 1, "TopEffects must be enumerated once per resolveArtwork call, got \(firstCounts[topEffectsKey] ?? 0)")
        #expect(firstCounts[particlesKey] == 1, "Particles must be enumerated once per resolveArtwork call, got \(firstCounts[particlesKey] ?? 0)")
        #expect(firstCounts[festivalKey] == 1, "Shared festival directory must be enumerated once per resolveArtwork call, got \(firstCounts[festivalKey] ?? 0)")
        #expect((firstCounts[regionFestivalKey] ?? 0) <= 1, "Region festival directory must be enumerated at most once per resolveArtwork call, got \(firstCounts[regionFestivalKey] ?? 0)")

        fm.resetCounts()
        let second = IslandSceneryAssetCatalog.resolveArtwork(
            for: snapshot,
            searchRoots: [tempRoot],
            fileManager: fm
        )
        let secondCounts = fm.snapshotCounts()
        let secondTotalCalls = secondCounts.values.reduce(0, +)
        #expect(secondTotalCalls == 0, "Repeated resolveArtwork call must hit cross-call cache with 0 directory enumerations, got \(secondCounts)")
        #expect(second.leftImage === first.leftImage)
        #expect(second.rightImage === first.rightImage)
        #expect(second.topGarlandImage === first.topGarlandImage)
        #expect(second.fireworkImages.count == first.fireworkImages.count)
        #expect(second.particleSprites.map(\.id) == first.particleSprites.map(\.id))

        let otherSnapshot = IslandScenerySnapshot(
            region: .simplifiedChinese,
            season: .spring,
            festival: nil,
            dayKey: "2026-04-01"
        )
        let other = IslandSceneryAssetCatalog.resolveArtwork(
            for: otherSnapshot,
            searchRoots: [tempRoot],
            fileManager: fm
        )
        #expect(other.topGarlandImage == nil)
        #expect(other.fireworkImages.isEmpty)
        #expect(fm.snapshotCounts().values.reduce(0, +) > 0, "Different snapshot must not reuse cached festival entry")
    }

    @Test
    func shouldResolveSceneryGatesCollapsedCompactToolAndDisabledStates() {
        #expect(IslandRootView.shouldResolveScenery(
            sceneryEnabled: true,
            hasDebugOverride: false,
            isToolPresented: false,
            isCollapsed: false,
            usesCompactSurface: false
        ) == true)

        #expect(IslandRootView.shouldResolveScenery(
            sceneryEnabled: false,
            hasDebugOverride: true,
            isToolPresented: false,
            isCollapsed: false,
            usesCompactSurface: false
        ) == true)

        #expect(IslandRootView.shouldResolveScenery(
            sceneryEnabled: false,
            hasDebugOverride: false,
            isToolPresented: false,
            isCollapsed: false,
            usesCompactSurface: false
        ) == false)

        #expect(IslandRootView.shouldResolveScenery(
            sceneryEnabled: true,
            hasDebugOverride: true,
            isToolPresented: false,
            isCollapsed: true,
            usesCompactSurface: false
        ) == false)

        #expect(IslandRootView.shouldResolveScenery(
            sceneryEnabled: true,
            hasDebugOverride: true,
            isToolPresented: false,
            isCollapsed: false,
            usesCompactSurface: true
        ) == false)

        #expect(IslandRootView.shouldResolveScenery(
            sceneryEnabled: true,
            hasDebugOverride: true,
            isToolPresented: true,
            isCollapsed: false,
            usesCompactSurface: false
        ) == false)
    }

    @Test
    func frostCornerCrystalsRenderWithinClippedCapsuleAroundAllThreeCenters() throws {
        let size = CGSize(width: 260, height: 28)
        let scale: CGFloat = 2
        let rect = CGRect(origin: .zero, size: size)
        let crystals = SettingsWeatherGeometry.frostCornerCrystals(in: rect, isCapsule: true)
        #expect(crystals.count == 3)

        let renderer = ImageRenderer(
            content: ZStack {
                Color.black
                SettingsWeatherInputDecoration(
                    isCapsule: true,
                    effectOverride: .frost
                )
            }
            .frame(width: size.width, height: size.height)
            .environment(\.colorScheme, .dark)
            .environment(\._accessibilityReduceTransparency, true)
        )
        renderer.scale = scale
        let cgImage = try #require(renderer.cgImage)

        let width = cgImage.width
        let height = cgImage.height
        #expect(width == Int(size.width * scale))
        #expect(height == Int(size.height * scale))

        let bytesPerRow = width * 4
        var rgba = [UInt8](repeating: 0, count: bytesPerRow * height)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue
        let ctx = try #require(CGContext(
            data: &rgba,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: colorSpace,
            bitmapInfo: bitmapInfo
        ))
        ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))

        for (index, crystal) in crystals.enumerated() {
            let pad = crystal.radius + 2
            let minX = max(0, Int(floor((crystal.center.x - pad) * scale)))
            let maxX = min(width - 1, Int(ceil((crystal.center.x + pad) * scale)))
            let minY = max(0, Int(floor((crystal.center.y - pad) * scale)))
            let maxY = min(height - 1, Int(ceil((crystal.center.y + pad) * scale)))

            var frostPixelCount = 0
            for y in minY...maxY {
                let rowOffset = y * bytesPerRow
                for x in minX...maxX {
                    let i = rowOffset + x * 4
                    let r = Int(rgba[i])
                    let g = Int(rgba[i + 1])
                    let b = Int(rgba[i + 2])
                    // Corner glow stays below ~40/255 under Reduce Transparency; crystal spokes and core exceed 110/255.
                    if b >= 110, g >= 100, b >= r {
                        frostPixelCount += 1
                    }
                }
            }
            #expect(
                frostPixelCount > 0,
                "Expected frost crystal pixels inside clipped capsule around crystal \(index) at \(crystal.center)"
            )
        }
    }

    private func makeTinyPNGData(color: NSColor) throws -> Data {
        let rep = try #require(NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: 8,
            pixelsHigh: 8,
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
        NSBezierPath(rect: NSRect(x: 0, y: 0, width: 8, height: 8)).fill()
        NSGraphicsContext.restoreGraphicsState()
        return try #require(rep.representation(using: .png, properties: [:]))
    }
}

private final class CountingFileManager: FileManager {
    private let lock = NSLock()
    private var counts: [String: Int] = [:]

    override func contentsOfDirectory(
        at url: URL,
        includingPropertiesForKeys keys: [URLResourceKey]?,
        options mask: FileManager.DirectoryEnumerationOptions = []
    ) throws -> [URL] {
        let key = url.standardizedFileURL.path
        lock.withLock {
            counts[key, default: 0] += 1
        }
        return try super.contentsOfDirectory(
            at: url,
            includingPropertiesForKeys: keys,
            options: mask
        )
    }

    func snapshotCounts() -> [String: Int] {
        lock.withLock { counts }
    }

    func resetCounts() {
        lock.withLock { counts.removeAll() }
    }
}
