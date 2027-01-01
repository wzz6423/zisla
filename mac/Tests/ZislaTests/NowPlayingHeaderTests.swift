import AppKit
import Testing
import ZislaCore

@testable import Zisla
@testable import ZislaKit

struct NowPlayingHeaderTests {
    @Test
    func backgroundSoundSnapshotDisplaysSourceAndLocalizedSoundName() {
        let snapshot = MediaTextFormatting.backgroundSoundSnapshot(for: .rain)
        let title = AppLocalization.text("背景音")
        let artist = AppLocalization.text("雨声")

        #expect(snapshot.isPlaying)
        #expect(!snapshot.supportsControls)
        #expect(snapshot.title == title)
        #expect(snapshot.artist == artist)
        #expect(MediaTextFormatting.titleArtistText(snapshot) == title + " · " + artist)
    }

    @Test
    func mediaScrubTrackDistinguishesOtherwiseIdenticalSourceApplications() {
        let first = NowPlayingSnapshot(
            title: "同名曲目",
            artist: "同一艺人",
            album: nil,
            artworkData: nil,
            duration: 180,
            elapsedTime: 30,
            isPlaying: true,
            sourceBundleIdentifier: "com.apple.Music"
        )
        let second = NowPlayingSnapshot(
            title: "同名曲目",
            artist: "同一艺人",
            album: nil,
            artworkData: nil,
            duration: 180,
            elapsedTime: 30,
            isPlaying: true,
            sourceBundleIdentifier: "com.apple.podcasts"
        )

        #expect(MediaScrubTrack(first) != MediaScrubTrack(second))
    }

    @Test
    func seekControlDescriptorHidesWhenDisabledOrUnsupported() {
        let seekable = NowPlayingSnapshot(
            title: "Podcast",
            artist: "Host",
            album: nil,
            artworkData: nil,
            duration: 600,
            elapsedTime: 120,
            isPlaying: true,
            supportsControls: true
        )
        #expect(MediaSeekControlDescriptor(item: seekable, step: .off, locale: Locale(identifier: "en")) == nil)

        let background = MediaTextFormatting.backgroundSoundSnapshot(for: .rain)
        #expect(MediaSeekControlDescriptor(item: background, step: .fifteenSeconds) == nil)

        var readOnly = seekable
        readOnly.supportsControls = false
        #expect(MediaSeekControlDescriptor(item: readOnly, step: .fifteenSeconds) == nil)

        var liveStream = seekable
        liveStream.duration = nil
        #expect(MediaSeekControlDescriptor(item: liveStream, step: .fifteenSeconds) == nil)

        var missingElapsed = seekable
        missingElapsed.elapsedTime = nil
        #expect(MediaSeekControlDescriptor(item: missingElapsed, step: .fifteenSeconds) == nil)
    }

    @Test(arguments: MediaSeekStep.allCases.filter { $0 != .off })
    func seekControlDescriptorUsesAvailableSystemSymbols(step: MediaSeekStep) throws {
        let seekable = NowPlayingSnapshot(
            title: "Lesson",
            artist: "Teacher",
            album: nil,
            artworkData: nil,
            duration: 300,
            elapsedTime: 60,
            isPlaying: true,
            supportsControls: true
        )
        let descriptor = try #require(
            MediaSeekControlDescriptor(item: seekable, step: step, locale: Locale(identifier: "en"))
        )
        let seconds = try #require(step.seconds)
        #expect(descriptor.stepSeconds == seconds)
        #expect(descriptor.backwardSymbol == "gobackward.\(seconds)")
        #expect(descriptor.forwardSymbol == "goforward.\(seconds)")
        #expect(NSImage(systemSymbolName: descriptor.backwardSymbol, accessibilityDescription: nil) != nil)
        #expect(NSImage(systemSymbolName: descriptor.forwardSymbol, accessibilityDescription: nil) != nil)
    }

    @Test(arguments: AppLanguage.allCases)
    func mediaSeekLocalizationCoversEveryLanguage(language: AppLanguage) throws {
        let table = try Self.table(for: language)
        let english = try Self.table(for: .english)
        let issues = try Self.catalogIssues(keys: Self.seekKeys, table: table, language: language, english: english)
        #expect(issues.isEmpty, "Incomplete seek catalog \(language.rawValue): \(issues.joined(separator: ", "))")

        let seekable = NowPlayingSnapshot(
            title: "Episode",
            artist: "Host",
            album: nil,
            artworkData: nil,
            duration: 300,
            elapsedTime: 60,
            isPlaying: true,
            supportsControls: true
        )
        let descriptor = try #require(
            MediaSeekControlDescriptor(item: seekable, step: .fifteenSeconds, locale: language.locale)
        )
        let backTemplate = try #require(table["快退 %ld 秒"])
        let forwardTemplate = try #require(table["快进 %ld 秒"])
        #expect(descriptor.backwardHelp == String(format: backTemplate, locale: language.locale, arguments: [15]))
        #expect(descriptor.forwardHelp == String(format: forwardTemplate, locale: language.locale, arguments: [15]))

        for step in MediaSeekStep.allCases {
            let value = try #require(table[step.title])
            #expect(AppLocalization.string(step.title, locale: language.locale) == value)
        }
    }

    @Test
    func mediaSeekHelpUsesExpectedSpotCheckedTranslations() throws {
        let seekable = NowPlayingSnapshot(
            title: "Episode",
            artist: "Host",
            album: nil,
            artworkData: nil,
            duration: 300,
            elapsedTime: 60,
            isPlaying: true,
            supportsControls: true
        )
        let expected: [(AppLanguage, String, String)] = [
            (.simplifiedChinese, "快退 15 秒", "快进 15 秒"),
            (.traditionalChinese, "倒轉 15 秒", "快轉 15 秒"),
            (.english, "Skip back 15 seconds", "Skip forward 15 seconds"),
            (.japanese, "15秒戻す", "15秒進める"),
            (.arabic, "الترجيع بمقدار 15 ثانية", "التقديم بمقدار 15 ثانية"),
        ]
        for (language, back, forward) in expected {
            let descriptor = try #require(
                MediaSeekControlDescriptor(item: seekable, step: .fifteenSeconds, locale: language.locale)
            )
            #expect(descriptor.backwardHelp == back)
            #expect(descriptor.forwardHelp == forward)
        }
    }

    @Test
    func seekCatalogValidatorDetectsMissingDamagedAndCopiedEntries() throws {
        let english = try Self.table(for: .english)
        var missing = english
        missing.removeValue(forKey: "快进快退步长")
        #expect(try Self.catalogIssues(keys: ["快进快退步长"], table: missing, language: .english, english: english)
            == ["Missing: 快进快退步长"])

        var damaged = english
        damaged["快退 %ld 秒"] = "Skip back %@ seconds"
        #expect(try Self.catalogIssues(keys: ["快退 %ld 秒"], table: damaged, language: .english, english: english)
            == ["Placeholders: 快退 %ld 秒"])

        var copied = try Self.table(for: .german)
        copied["快进快退步长"] = english["快进快退步长"]
        #expect(try Self.catalogIssues(keys: ["快进快退步长"], table: copied, language: .german, english: english)
            == ["Copied English: 快进快退步长"])
    }

    private static let seekKeys: Set<String> = [
        "已关闭",
        "5 秒",
        "10 秒",
        "15 秒",
        "30 秒",
        "60 秒",
        "快进快退步长",
        "在媒体控制中显示快退与快进按钮，并设置每次跳转的秒数",
        "快退 %ld 秒",
        "快进 %ld 秒",
    ]

    private static func catalogIssues(
        keys: Set<String>,
        table: [String: String],
        language: AppLanguage,
        english: [String: String]
    ) throws -> [String] {
        let expression = try NSRegularExpression(pattern: #"%(?:\d+\$)?(?:ld|lu|lld|llu|@|\d*\.?\d*[fd])"#)
        func placeholders(_ text: String) -> [String] {
            expression.matches(in: text, range: NSRange(text.startIndex..., in: text))
                .compactMap { Range($0.range, in: text).map { String(text[$0]) } }
        }
        return keys.sorted().compactMap { key in
            guard let value = table[key] else { return "Missing: \(key)" }
            if value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return "Empty: \(key)" }
            if placeholders(value) != placeholders(key) { return "Placeholders: \(key)" }
            if language == .english, value.range(of: #"[\u4E00-\u9FFF]"#, options: .regularExpression) != nil {
                return "Chinese in English: \(key)"
            }
            if language != .english, language != .simplifiedChinese, language != .traditionalChinese,
               value == english[key] {
                return "Copied English: \(key)"
            }
            return nil
        }
    }

    private static func table(for language: AppLanguage) throws -> [String: String] {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let url = root.appendingPathComponent("Resources/Localization/\(language.rawValue).lproj/Localizable.strings")
        return try #require(NSDictionary(contentsOf: url) as? [String: String])
    }
}

@MainActor
struct MediaArtworkImageCacheTests {
    @Test
    func albumArtworkHasPriorityOverSourceIcon() throws {
        let artwork = try #require(makePNG(pixelSize: 32, color: .systemBlue))
        let sourceIcon = try #require(makePNG(pixelSize: 64, color: .systemRed))

        let image = try #require(
            MediaArtworkImageCache.image(from: artwork, fallback: sourceIcon)
        )

        #expect(image.size == NSSize(width: 32, height: 32))
    }

    @Test
    func sourceIconReplacesMissingOrInvalidArtwork() throws {
        let sourceIcon = try #require(makePNG(pixelSize: 64, color: .systemRed))
        let invalidArtworkData = Data([0x00])

        let missingArtwork = MediaArtworkImageCache.image(from: nil, fallback: sourceIcon)
        let invalidArtworkImage = MediaArtworkImageCache.image(
            from: invalidArtworkData,
            fallback: sourceIcon
        )

        #expect(missingArtwork?.size == NSSize(width: 64, height: 64))
        #expect(invalidArtworkImage?.size == NSSize(width: 64, height: 64))
        #expect(
            MediaArtworkImageCache.displayData(from: invalidArtworkData, fallback: sourceIcon)
                == sourceIcon
        )
    }

    @Test
    func missingArtworkAndSourceIconKeepThePlaceholderPath() {
        #expect(MediaArtworkImageCache.image(from: nil, fallback: nil) == nil)
    }

    private func makePNG(pixelSize: Int, color: NSColor) -> Data? {
        guard let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: pixelSize,
            pixelsHigh: pixelSize,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ), let context = NSGraphicsContext(bitmapImageRep: bitmap) else { return nil }

        bitmap.size = NSSize(width: pixelSize, height: pixelSize)
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = context
        color.setFill()
        NSRect(x: 0, y: 0, width: pixelSize, height: pixelSize).fill()
        context.flushGraphics()
        return bitmap.representation(using: .png, properties: [:])
    }
}
