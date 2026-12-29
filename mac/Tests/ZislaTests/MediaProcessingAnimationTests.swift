import AppKit
import SwiftUI
import Testing
import ZislaCore
import ZislaKit

@testable import Zisla

@MainActor
@Suite(.serialized)
struct MediaProcessingAnimationTests {
    @Test
    func previewIncludesEveryOperationExactlyOnce() {
        let activities = MediaProcessingActivity.allCases
        #expect(activities.count == 49)
        #expect(Set(activities.map(\.id)).count == activities.count)
        #expect(activities.filter { if case .image = $0 { true } else { false } }.count == ImageToolOperation.allCases.count)
        #expect(activities.filter { if case .pdf = $0 { true } else { false } }.count == PDFToolOperation.allCases.count)
        #expect(activities.filter { if case .audio = $0 { true } else { false } }.count == AudioToolOperation.allCases.count)
    }

    @Test
    func securityWatermarkAndFileCompressionHaveSeparateEffects() {
        #expect(MediaProcessingActivity.pdf(.protect).effect == .encrypt)
        #expect(MediaProcessingActivity.pdf(.unlock).effect == .decrypt)
        #expect(MediaProcessingActivity.pdf(.watermark).effect == .watermark)
        #expect(MediaProcessingActivity.image(.watermark).effect == .watermark)
        #expect(MediaProcessingActivity.image(.compress).effect == .compress)
        #expect(MediaProcessingActivity.audio(.compress).effect == .compress)
        #expect(MediaProcessingActivity.audio(.dynamics).effect != .compress,
                "Audio dynamics must not use the file-size compression animation")
    }

    @Test(arguments: MediaProcessingActivity.allCases)
    func artworkChangesOverTimeAndRepeatsWithoutAccumulatingState(activity: MediaProcessingActivity) throws {
        let first = try pixels(activity, elapsed: 0.4)
        let next = try pixels(activity, elapsed: 1.6)
        let repeated = try pixels(activity, elapsed: 3.6)
        #expect(maximumPixelDifference(first, next) > 8, "\(activity.id) must have visible motion beyond raster rounding")
        #expect(MediaProcessingArtwork(activity: activity, elapsed: 0.4).phase
            == MediaProcessingArtwork(activity: activity, elapsed: 3.6).phase)
        #expect(maximumPixelDifference(first, repeated) <= 1,
                "\(activity.id) must repeat within one 8-bit raster rounding step")
    }

    @Test(arguments: MediaProcessingActivity.allCases)
    func reducedMotionKeepsAStaticOperationSpecificIllustration(activity: MediaProcessingActivity) throws {
        let first = try pixels(activity, elapsed: 0.4, reduceMotion: true)
        let next = try pixels(activity, elapsed: 1.6, reduceMotion: true)
        #expect(MediaProcessingArtwork(activity: activity, elapsed: 0.4, reduceMotion: true).phase
            == MediaProcessingArtwork(activity: activity, elapsed: 1.6, reduceMotion: true).phase)
        #expect(maximumPixelDifference(first, next) <= 1, "Reduce Motion must freeze \(activity.id)")
    }

    @Test
    func semanticOperationsProduceDifferentArtwork() throws {
        let encryption = try pixels(.pdf(.protect), elapsed: 1.6)
        for activity in [MediaProcessingActivity.pdf(.unlock), .pdf(.watermark), .image(.compress), .audio(.dynamics)] {
            #expect(maximumPixelDifference(encryption, try pixels(activity, elapsed: 1.6)) > 8)
        }
    }

    @Test(arguments: [0, 5])
    func progressCardKeepsTheOperationAndHonestProgressAccessible(total: Int) async throws {
        let releaseAccessibility = EnhancedAccessibilityTestScope.acquire()
        defer { releaseAccessibility() }
        let host = NSHostingView(rootView: MediaProcessingProgressView(activity: .pdf(.protect), completed: 2, total: total))
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 360, height: 110),
                              styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        defer { window.contentView = nil; window.close() }
        for _ in 0..<10 {
            host.layoutSubtreeIfNeeded()
            await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
        }
        let labels = accessibilityLabels(host).joined(separator: " ")
        let localizedTitles = AppLanguage.allCases.map { AppLocalization.string("加密 PDF", language: $0) }
        #expect(localizedTitles.contains { labels.contains($0) })
        let localizedStatuses = AppLanguage.allCases.map { language in
            total > 0
                ? AppLocalization.format("正在处理 %ld / %ld", locale: language.locale, [2, total])
                : AppLocalization.string("正在处理…", language: language)
        }
        #expect(localizedStatuses.contains { labels.contains($0) })
    }

    @Test
    func progressAnimationHasNoTintedBackgroundBox() throws {
        let renderer = ImageRenderer(content: MediaProcessingProgressView(activity: .audio(.compress))
            .frame(width: 360, height: 110)
            .background(.white)
            .environment(\.colorScheme, .light))
        renderer.scale = 1
        let bitmap = NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
        let corner = try #require(bitmap.colorAt(x: 8, y: 8)?.usingColorSpace(.deviceRGB))
        #expect(corner.redComponent > 0.98 && corner.greenComponent > 0.98 && corner.blueComponent > 0.98)
    }

    @Test(arguments: [LayoutDirection.leftToRight, .rightToLeft])
    func indeterminateTrackMovesFromLeadingToTrailingWithoutDoubleFlip(direction: LayoutDirection) throws {
        let renderer = ImageRenderer(
            content: MediaProcessingIndeterminateTrack(tint: .blue, progress: 0.2)
                .frame(width: 200, height: 4)
                .background(.white)
                .environment(\.colorScheme, .light)
                .environment(\.layoutDirection, direction)
        )
        renderer.scale = 1
        let bitmap = NSBitmapImageRep(cgImage: try #require(renderer.cgImage))

        var weightedX = 0.0
        var count = 0
        for y in 0..<4 {
            for x in 0..<200 {
                let c = try #require(bitmap.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB))
                if c.blueComponent - c.redComponent > 0.15 {
                    weightedX += Double(x)
                    count += 1
                }
            }
        }
        #expect(count > 0, "Expected colored indeterminate bar pixels in \(direction)")
        let averageX = weightedX / Double(count)
        if direction == .leftToRight {
            #expect(averageX < 100, "LTR bar at progress 0.2 must sit in left half (got averageX \(averageX))")
        } else {
            #expect(averageX > 100, "RTL bar at progress 0.2 must sit in right half (got averageX \(averageX))")
        }
    }

    @Test
    func motionProgressClampsExplicitAndInvalidValuesAndFreezesUnderReduceMotion() {
        #expect(MediaProcessingArtwork.motionProgress(phase: 0.2, explicitProgress: -0.5, reduceMotion: true) == 0.08)
        #expect(MediaProcessingArtwork.motionProgress(phase: 0.2, explicitProgress: 0, reduceMotion: true) == 0.08)
        #expect(MediaProcessingArtwork.motionProgress(phase: 0.2, explicitProgress: 1.5, reduceMotion: true) == 0.96)
        #expect(MediaProcessingArtwork.motionProgress(phase: 0.2, explicitProgress: .nan, reduceMotion: true) == 0.08)
        #expect(MediaProcessingArtwork.motionProgress(phase: 0.2, explicitProgress: .infinity, reduceMotion: true) == 0.08)
        let low = MediaProcessingArtwork.motionProgress(phase: 0.25, explicitProgress: 0.15, reduceMotion: true)
        let high = MediaProcessingArtwork.motionProgress(phase: 0.25, explicitProgress: 0.85, reduceMotion: true)
        #expect(high > low)
        #expect(MediaProcessingArtwork.motionProgress(phase: 0.1, explicitProgress: nil, reduceMotion: true) == 0.56)
        #expect(MediaProcessingArtwork.motionProgress(phase: 0.9, explicitProgress: nil, reduceMotion: true) == 0.56)
        #expect((0.08...0.96).contains(MediaProcessingArtwork.motionProgress(phase: -1, explicitProgress: nil, reduceMotion: false)))
        #expect((0.08...0.96).contains(MediaProcessingArtwork.motionProgress(phase: .nan, explicitProgress: nil, reduceMotion: false)))
        #expect(MediaProcessingArtwork.motionProgress(phase: 0.5, explicitProgress: nil, reduceMotion: false)
            > MediaProcessingArtwork.motionProgress(phase: 0.1, explicitProgress: nil, reduceMotion: false))
    }

    @Test
    func chipStackCompactsRemainingItemsWithOverflowCount() {
        #expect(MediaProcessingArtwork.visibleChipCount(completed: 0, total: 10, itemCount: 10) == 3)
        #expect(MediaProcessingArtwork.overflowChipCount(completed: 0, total: 10, itemCount: 10) == 7)
        #expect(MediaProcessingArtwork.visibleChipCount(completed: 8, total: 10, itemCount: 10) == 2)
        #expect(MediaProcessingArtwork.overflowChipCount(completed: 8, total: 10, itemCount: 10) == 0)
        #expect(MediaProcessingArtwork.visibleChipCount(completed: 10, total: 10, itemCount: 10) == 1)
        #expect(MediaProcessingArtwork.overflowChipCount(completed: 10, total: 10, itemCount: 10) == 0)
        #expect(MediaProcessingArtwork.visibleChipCount(completed: 0, total: 0, itemCount: 5) == 3)
        #expect(MediaProcessingArtwork.overflowChipCount(completed: 0, total: 0, itemCount: 5) == 2)
        #expect(MediaProcessingArtwork.visibleChipCount(completed: 0, total: 0, itemCount: 0) == 1)
        #expect(MediaProcessingArtwork.overflowChipCount(completed: 0, total: 0, itemCount: 0) == 0)
    }

    @Test(arguments: [ColorScheme.light, .dark])
    func determinateProgressVisiblyAdvancesAcrossBothCompressAndSemanticOperations(colorScheme: ColorScheme) throws {
        for activity in [MediaProcessingActivity.image(.compress), .pdf(.protect), .audio(.normalize)] {
            let early = try progressPixels(activity: activity, completed: 1, total: 10, colorScheme: colorScheme)
            let late = try progressPixels(activity: activity, completed: 9, total: 10, colorScheme: colorScheme)
            #expect(maximumPixelDifference(early, late) > 8,
                    "Determinate progress must visibly advance \(activity.id) artwork and native bar in \(colorScheme)")
        }
    }

    @Test
    func lightModeProgressBarUsesNativeLightChromeInsteadOfOpaqueBlackCapsule() throws {
        let renderer = ImageRenderer(content: MediaProcessingProgressView(activity: .image(.compress), completed: 3, total: 10, itemCount: 10)
            .frame(width: 360, height: 110)
            .background(.white)
            .environment(\.colorScheme, .light))
        renderer.scale = 1
        let bitmap = NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
        // Right-hand progress column should not contain an opaque near-black capsule fill block.
        var darkPixels = 0
        for y in 55..<105 {
            for x in 155..<345 {
                if let c = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB),
                   c.redComponent < 0.22 && c.greenComponent < 0.22 && c.blueComponent < 0.22 {
                    darkPixels += 1
                }
            }
        }
        #expect(darkPixels < 80, "Light-mode progress column must not render a heavy dark/black progress capsule")
    }

    @Test
    func pdfToolsViewPlacesFooterDirectlyBelowConfigurationLikeImageAndAudioTools() throws {
        let source = try String(contentsOf: URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Sources/Zisla/PDFToolsModuleView.swift"), encoding: .utf8)
        #expect(source.contains("configuration\n                footer"),
                "PDFToolsModuleView must place footer directly below configuration without pinning it to the bottom via Spacer")
    }

    private func progressPixels(activity: MediaProcessingActivity, completed: Int, total: Int, colorScheme: ColorScheme) throws -> Data {
        let bg: Color = colorScheme == .dark ? Color(white: 0.12) : .white
        let renderer = ImageRenderer(content: MediaProcessingProgressView(activity: activity, completed: completed, total: total, itemCount: total)
            .frame(width: 360, height: 110)
            .background(bg)
            .environment(\.colorScheme, colorScheme))
        renderer.scale = 1
        let image = try #require(renderer.cgImage)
        return try #require(image.dataProvider?.data) as Data
    }

    @Test(arguments: AppLanguage.allCases)
    func operationAndStatusLabelsHaveAuthoredTranslations(language: AppLanguage) throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let table = try #require(NSDictionary(contentsOf: root.appendingPathComponent(
            "Resources/Localization/\(language.rawValue).lproj/Localizable.strings"
        )) as? [String: String])
        let keys = Set(MediaProcessingActivity.allCases.flatMap { [$0.title, $0.toolTitle] }
            + ["正在处理…", "正在处理 %ld / %ld"])
        for key in keys {
            let value = try #require(table[key], "Missing \(key) for \(language.rawValue)")
            #expect(!value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            #expect(AppLocalization.string(key, language: language) == value)
        }
    }

    #if DEBUG
        @Test
        func processingPreviewIsAnExplicitDebugMode() {
            #expect(MotionPreview(rawValue: "processing") == .processing)
            #expect(MotionPreview(rawValue: "") == nil)
            #expect(MotionPreview(rawValue: "invalid") == nil)
            #expect(MediaProcessingDebugState.isActive(environment: ["ZISLA_DEBUG_MOTION": "processing"]))
            #expect(!MediaProcessingDebugState.isActive(environment: [:]))
            #expect(!MediaProcessingDebugState.isActive(environment: ["ZISLA_DEBUG_MOTION": "updates"]))
        }

        @Test
        func processingDebugOpensTheExistingImageToolsSettingsPage() {
            let input = SettingsInput()
            input.select(MediaProcessingDebugState.settingSection, searchTarget: .imageOperation(.compress))
            #expect(input.selection == .imageTools)
            #expect(input.selectedImageOperation == .compress)
            #expect(input.searchTarget == .imageOperation(.compress))
        }
    #endif

    private func pixels(_ activity: MediaProcessingActivity, elapsed: Double, reduceMotion: Bool = false) throws -> Data {
        let renderer = ImageRenderer(content: MediaProcessingArtwork(activity: activity, elapsed: elapsed, reduceMotion: reduceMotion)
            .frame(width: 260, height: 120).background(.black).environment(\.colorScheme, .dark))
        renderer.scale = 1
        let image = try #require(renderer.cgImage)
        return try #require(image.dataProvider?.data) as Data
    }

    private func maximumPixelDifference(_ first: Data, _ second: Data) -> Int {
        zip(first, second).map { abs(Int($0) - Int($1)) }.max() ?? 0
    }

    private func accessibilityLabels(_ object: NSObject) -> [String] {
        let labels = ["accessibilityLabel", "accessibilityValue"].compactMap { key -> String? in
            object.responds(to: NSSelectorFromString(key)) ? object.value(forKey: key) as? String : nil
        }
        let children = object.responds(to: NSSelectorFromString("accessibilityChildren"))
            ? object.value(forKey: "accessibilityChildren") as? [NSObject] ?? [] : []
        return labels + children.flatMap(accessibilityLabels)
    }
}
