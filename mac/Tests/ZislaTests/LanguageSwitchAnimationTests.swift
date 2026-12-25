import AppKit
import SwiftUI
import Testing
import ZislaCore

@testable import Zisla

@MainActor
struct LanguageSwitchAnimationTests {
    @Test
    func everySupportedLanguageMapsToAUniqueLandmark() {
        let landmarks = AppLanguage.allCases.map(LanguageSwitchLandmark.init(language:))
        #expect(AppLanguage.allCases.count == 17)
        #expect(Set(landmarks).count == AppLanguage.allCases.count)
    }

    @Test
    func timelineStaysBoundedAndExitsCleanlyAtEnd() {
        let duration = LanguageSwitchSceneryTimeline.totalDuration
        for elapsed in [-Double.greatestFiniteMagnitude, -1, duration, duration + 5, 100, .nan, .infinity, -.infinity] {
            let frame = LanguageSwitchSceneryTimeline.frame(at: elapsed)
            #expect(frame.opacity == 0, "Out-of-range elapsed \(elapsed) must hide scenery")
            #expect((0...1).contains(frame.backdropProgress))
            #expect((0...1).contains(frame.landmarkProgress))
            #expect((0...1).contains(frame.motionPhase))
        }

        let start = LanguageSwitchSceneryTimeline.frame(at: 0)
        #expect(start.opacity == 0)
        #expect(start.backdropProgress == 0)
        #expect(start.landmarkProgress == 0)

        let early = LanguageSwitchSceneryTimeline.frame(at: 0.08)
        #expect(early.backdropProgress > 0)
        #expect(early.landmarkProgress == 0, "Landmark must rise slightly after the backdrop")

        let hero = LanguageSwitchSceneryTimeline.frame(at: LanguageSwitchSceneryTimeline.heroElapsed)
        #expect(hero.opacity == 1)
        #expect(hero.backdropProgress == 1)
        #expect(hero.landmarkProgress == 1)

        let reduced = LanguageSwitchSceneryTimeline.frame(at: 0.05, reduceMotion: true)
        #expect(reduced.opacity == 1)
        #expect(reduced.backdropProgress == 1)
        #expect(reduced.landmarkProgress == 1)
    }

    @Test(arguments: AppLanguage.allCases)
    func everyLanguageAnimatesVisiblyInLightAndDarkModes(language: AppLanguage) throws {
        for scheme in [ColorScheme.light, .dark] {
            let early = try pixels(language: language, elapsed: 0.25, colorScheme: scheme)
            let mid = try pixels(language: language, elapsed: 1.5, colorScheme: scheme)
            #expect(maximumPixelDifference(early, mid) > 8,
                    "\(language.rawValue) in \(scheme) must animate visibly between 0.25s and 1.5s")
        }
    }

    @Test(arguments: AppLanguage.allCases)
    func reduceMotionFreezesLandmarkPixels(language: AppLanguage) throws {
        let first = try pixels(language: language, elapsed: 0.25, colorScheme: .light, reduceMotion: true)
        let second = try pixels(language: language, elapsed: 2.2, colorScheme: .light, reduceMotion: true)
        #expect(maximumPixelDifference(first, second) <= 1,
                "Reduce Motion must freeze \(language.rawValue) scenery")
    }

    @Test
    func distinctLanguagesProduceDistinctScenicArtwork() throws {
        let samples: [AppLanguage] = [.english, .japanese, .turkish, .simplifiedChinese, .arabic]
        var rendered: [(AppLanguage, Data)] = []
        for language in samples {
            rendered.append((language, try pixels(language: language, elapsed: 1.45, colorScheme: .light)))
        }
        for i in rendered.indices {
            for j in (i + 1)..<rendered.count {
                let diff = maximumPixelDifference(rendered[i].1, rendered[j].1)
                #expect(diff > 8, "\(rendered[i].0.rawValue) and \(rendered[j].0.rawValue) must differ visually")
            }
        }
    }

    @Test
    func arabicSceneryMirrorsHorizontallyForRTL() throws {
        let ltr = try pixels(language: .arabic, elapsed: 1.45, colorScheme: .light, layoutDirection: .leftToRight)
        let rtl = try pixels(language: .arabic, elapsed: 1.45, colorScheme: .light, layoutDirection: .rightToLeft)
        #expect(maximumPixelDifference(ltr, rtl) > 8, "RTL Arabic scenery must mirror horizontally relative to LTR")
    }

    private func pixels(
        language: AppLanguage,
        elapsed: TimeInterval,
        colorScheme: ColorScheme,
        layoutDirection: LayoutDirection = .leftToRight,
        reduceMotion: Bool = false
    ) throws -> Data {
        let background: Color = colorScheme == .dark ? Color(white: 0.12) : .white
        let renderer = ImageRenderer(
            content: LanguageSwitchSceneryArtwork(
                language: language,
                elapsed: elapsed,
                colorScheme: colorScheme,
                layoutDirection: layoutDirection,
                reduceMotion: reduceMotion
            )
            .frame(width: 420, height: 110)
            .background(background)
            .environment(\.colorScheme, colorScheme)
            .environment(\.layoutDirection, layoutDirection)
        )
        renderer.scale = 1
        let image = try #require(renderer.cgImage)
        return try #require(image.dataProvider?.data) as Data
    }

    private func maximumPixelDifference(_ first: Data, _ second: Data) -> Int {
        zip(first, second).map { abs(Int($0) - Int($1)) }.max() ?? 0
    }
}
