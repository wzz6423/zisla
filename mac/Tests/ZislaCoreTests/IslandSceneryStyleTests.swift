import Foundation
import Testing
@testable import ZislaCore

struct IslandSceneryStyleTests {
    private let utc = TimeZone(secondsFromGMT: 0)!

    private func gregorianDate(_ year: Int, _ month: Int, _ day: Int) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = utc
        return calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
    }

    private func chineseDate(gregorianYear: Int, lunarMonth: Int, lunarDay: Int) -> Date {
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = utc
        var chinese = Calendar(identifier: .chinese)
        chinese.timeZone = utc
        let start = gregorianDate(gregorianYear, 1, 1)
        for offset in 0..<366 {
            let candidate = gregorian.date(byAdding: .day, value: offset, to: start)!
            let parts = chinese.dateComponents([.month, .day, .isLeapMonth], from: candidate)
            if parts.month == lunarMonth, parts.day == lunarDay, (parts.isLeapMonth ?? false) == false {
                return candidate
            }
        }
        fatalError("Could not find lunar \(lunarMonth)/\(lunarDay) in \(gregorianYear)")
    }

    private func hijriDate(gregorianYear: Int, hijriMonth: Int, hijriDay: Int) -> Date {
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = utc
        var islamic = Calendar(identifier: .islamicUmmAlQura)
        islamic.timeZone = utc
        let start = gregorianDate(gregorianYear, 1, 1)
        for offset in 0..<366 {
            let candidate = gregorian.date(byAdding: .day, value: offset, to: start)!
            let parts = islamic.dateComponents([.month, .day], from: candidate)
            if parts.month == hijriMonth, parts.day == hijriDay {
                return candidate
            }
        }
        fatalError("Could not find Hijri \(hijriMonth)/\(hijriDay) in \(gregorianYear)")
    }

    @Test
    func legacyAndNullScenerySettingsPreserveOffDefaultWithoutTouchingOtherFields() throws {
        #expect(!FeatureSettings.default.islandSceneryEnabled)
        #expect(FeatureSettings.default.islandSceneryRegion == .followLanguage)
        #expect(FeatureSettings.default.islandSceneryMode == .automatic)

        for payload in [
            "{}",
            #"{"islandSceneryEnabled":null,"islandSceneryRegion":null,"islandSceneryMode":null}"#,
        ] {
            let decoded = try JSONDecoder().decode(FeatureSettings.self, from: Data(payload.utf8))
            #expect(!decoded.islandSceneryEnabled)
            #expect(decoded.islandSceneryRegion == .followLanguage)
            #expect(decoded.islandSceneryMode == .automatic)
            #expect(decoded.islandVisualStyle == FeatureSettings.default.islandVisualStyle)
            #expect(decoded.islandControlStyle == FeatureSettings.default.islandControlStyle)
            #expect(decoded.islandNotchBackground == FeatureSettings.default.islandNotchBackground)
        }
    }

    @Test(arguments: IslandSceneryRegion.allCases, IslandSceneryMode.allCases)
    func scenerySettingsRoundTripAcrossAllRegionsAndModes(
        region: IslandSceneryRegion,
        mode: IslandSceneryMode
    ) throws {
        var settings = FeatureSettings.default
        settings.islandSceneryEnabled = true
        settings.islandSceneryRegion = region
        settings.islandSceneryMode = mode
        let encoded = try JSONEncoder().encode(settings)
        let decoded = try JSONDecoder().decode(FeatureSettings.self, from: encoded)
        #expect(decoded == settings)
    }

    @Test(arguments: [
        #"{"islandSceneryEnabled":"yes"}"#,
        #"{"islandSceneryRegion":"unknown-region"}"#,
        #"{"islandSceneryMode":"monsoon"}"#,
        #"{"islandSceneryMode":42}"#,
    ])
    func malformedScenerySettingsAreRejected(payload: String) {
        #expect(throws: DecodingError.self) {
            _ = try JSONDecoder().decode(FeatureSettings.self, from: Data(payload.utf8))
        }
    }

    @Test
    func everySupportedLanguageRoundTripsWithSceneryRegion() {
        #expect(AppLanguage.allCases.count == 17)
        for language in AppLanguage.allCases {
            #expect(IslandSceneryRegion.followLanguage.resolvedLanguage(currentLanguage: language) == language)
            let region = IslandSceneryRegion.forLanguage(language)
            #expect(region != .followLanguage)
            #expect(region.resolvedLanguage(currentLanguage: .english) == language)
        }
    }

    @Test
    func seasonsRespectNorthernAndSouthernHemispheresAndManualPinOverridesFestivals() {
        let aprilDate = gregorianDate(2026, 4, 8)
        let julyDate = gregorianDate(2026, 7, 20)
        let octoberDate = gregorianDate(2026, 10, 12)
        let decemberDate = gregorianDate(2026, 12, 25)

        #expect(IslandSeason.current(for: aprilDate, region: .simplifiedChinese, timeZone: utc) == .spring)
        #expect(IslandSeason.current(for: julyDate, region: .simplifiedChinese, timeZone: utc) == .summer)
        #expect(IslandSeason.current(for: octoberDate, region: .simplifiedChinese, timeZone: utc) == .autumn)
        #expect(IslandSeason.current(for: decemberDate, region: .simplifiedChinese, timeZone: utc) == .winter)

        // Brazil sits in the Southern Hemisphere.
        #expect(IslandSeason.current(for: aprilDate, region: .brazilianPortuguese, timeZone: utc) == .autumn)
        #expect(IslandSeason.current(for: julyDate, region: .brazilianPortuguese, timeZone: utc) == .winter)
        #expect(IslandSeason.current(for: octoberDate, region: .brazilianPortuguese, timeZone: utc) == .spring)
        #expect(IslandSeason.current(for: decemberDate, region: .brazilianPortuguese, timeZone: utc) == .summer)

        let autoChristmas = IslandSceneryResolver.resolve(
            date: decemberDate,
            regionPreference: .englishWorld,
            mode: .automatic,
            currentLanguage: .simplifiedChinese,
            timeZone: utc
        )
        #expect(autoChristmas.festival == .christmas)
        #expect(autoChristmas.season == .winter)

        let pinnedSpring = IslandSceneryResolver.resolve(
            date: decemberDate,
            regionPreference: .englishWorld,
            mode: .spring,
            currentLanguage: .simplifiedChinese,
            timeZone: utc
        )
        #expect(pinnedSpring.season == .spring)
        #expect(pinnedSpring.festival == nil, "Pinning a specific season must override automatic festival switching")
    }

    @Test
    func chineseAndEastAsianLunarFestivalsResolveAccurately() {
        let lunarNewYear = chineseDate(gregorianYear: 2026, lunarMonth: 1, lunarDay: 1)
        let lunarEve = Calendar(identifier: .gregorian).date(byAdding: .day, value: -1, to: lunarNewYear)!
        let lanternDay = chineseDate(gregorianYear: 2026, lunarMonth: 1, lunarDay: 15)
        let dragonBoat = chineseDate(gregorianYear: 2026, lunarMonth: 5, lunarDay: 5)
        let qixi = chineseDate(gregorianYear: 2026, lunarMonth: 7, lunarDay: 7)
        let midAutumn = chineseDate(gregorianYear: 2026, lunarMonth: 8, lunarDay: 15)

        #expect(IslandSceneryResolver.activeFestival(on: lunarEve, region: .simplifiedChinese, timeZone: utc) == .springFestival)
        #expect(IslandSceneryResolver.activeFestival(on: lunarNewYear, region: .simplifiedChinese, timeZone: utc) == .springFestival)
        #expect(IslandSceneryResolver.activeFestival(on: lunarNewYear, region: .traditionalChinese, timeZone: utc) == .springFestival)
        #expect(IslandSceneryResolver.activeFestival(on: lunarNewYear, region: .korean, timeZone: utc) == .seollal)
        #expect(IslandSceneryResolver.activeFestival(on: lunarNewYear, region: .vietnamese, timeZone: utc) == .tet)

        #expect(IslandSceneryResolver.activeFestival(on: lanternDay, region: .simplifiedChinese, timeZone: utc) == .lanternFestival)
        #expect(IslandSceneryResolver.activeFestival(on: lanternDay, region: .traditionalChinese, timeZone: utc) == .lanternFestival)
        #expect(IslandSceneryResolver.activeFestival(on: dragonBoat, region: .simplifiedChinese, timeZone: utc) == .dragonBoatFestival)
        #expect(IslandSceneryResolver.activeFestival(on: qixi, region: .traditionalChinese, timeZone: utc) == .qixiFestival)
        #expect(IslandSceneryResolver.activeFestival(on: midAutumn, region: .simplifiedChinese, timeZone: utc) == .midAutumnFestival)
        #expect(IslandSceneryResolver.activeFestival(on: midAutumn, region: .korean, timeZone: utc) == .chuseok)
        #expect(IslandSceneryResolver.activeFestival(on: midAutumn, region: .vietnamese, timeZone: utc) == .tetTrungThu)
    }

    @Test
    func globalAndLocalRegionalFestivalsResolveAcrossAll17Regions() {
        // Local festivals take priority over generic global festivals on shared dates.
        #expect(IslandSceneryResolver.activeFestival(on: gregorianDate(2026, 1, 1), region: .english, timeZone: utc) == .newYear)
        #expect(IslandSceneryResolver.activeFestival(on: gregorianDate(2026, 1, 1), region: .japanese, timeZone: utc) == .shogatsu)
        #expect(IslandSceneryResolver.activeFestival(on: gregorianDate(2026, 12, 25), region: .simplifiedChinese, timeZone: utc) == .christmas)
        #expect(IslandSceneryResolver.activeFestival(on: gregorianDate(2026, 2, 14), region: .french, timeZone: utc) == .valentinesDay)
        #expect(IslandSceneryResolver.activeFestival(on: gregorianDate(2026, 10, 31), region: .english, timeZone: utc) == .halloween)
        #expect(IslandSceneryResolver.activeFestival(on: gregorianDate(2026, 10, 31), region: .arabic, timeZone: utc) == nil)

        // Regional Gregorian and movable festivals.
        #expect(IslandSceneryResolver.activeFestival(on: gregorianDate(2026, 10, 1), region: .simplifiedChinese, timeZone: utc) == .chinaNationalDay)
        #expect(IslandSceneryResolver.activeFestival(on: gregorianDate(2026, 4, 2), region: .japanese, timeZone: utc) == .hanami)
        #expect(IslandSceneryResolver.activeFestival(on: gregorianDate(2026, 7, 7), region: .japanese, timeZone: utc) == .tanabata)
        #expect(IslandSceneryResolver.activeFestival(on: gregorianDate(2026, 8, 15), region: .japanese, timeZone: utc) == .obon)
        #expect(IslandSceneryResolver.activeFestival(on: gregorianDate(2026, 7, 4), region: .english, timeZone: utc) == .independenceDayUS)
        #expect(IslandSceneryResolver.activeFestival(on: gregorianDate(2026, 11, 26), region: .english, timeZone: utc) == .thanksgiving)
        #expect(IslandSceneryResolver.activeFestival(on: gregorianDate(2026, 6, 21), region: .french, timeZone: utc) == .feteDeLaMusique)
        #expect(IslandSceneryResolver.activeFestival(on: gregorianDate(2026, 7, 14), region: .french, timeZone: utc) == .bastilleDay)
        #expect(IslandSceneryResolver.activeFestival(on: gregorianDate(2026, 9, 24), region: .german, timeZone: utc) == .oktoberfest)
        #expect(IslandSceneryResolver.activeFestival(on: gregorianDate(2026, 10, 3), region: .german, timeZone: utc) == .germanUnityDay)
        #expect(IslandSceneryResolver.activeFestival(on: gregorianDate(2026, 1, 6), region: .spanish, timeZone: utc) == .diaDeReyes)
        #expect(IslandSceneryResolver.activeFestival(on: gregorianDate(2026, 3, 18), region: .spanish, timeZone: utc) == .lasFallas)
        #expect(IslandSceneryResolver.activeFestival(on: gregorianDate(2026, 8, 26), region: .spanish, timeZone: utc) == .laTomatina)
        #expect(IslandSceneryResolver.activeFestival(on: gregorianDate(2026, 2, 17), region: .brazilianPortuguese, timeZone: utc) == .carnivalBrazil)
        #expect(IslandSceneryResolver.activeFestival(on: gregorianDate(2026, 6, 24), region: .brazilianPortuguese, timeZone: utc) == .festaJunina)
        #expect(IslandSceneryResolver.activeFestival(on: gregorianDate(2026, 2, 15), region: .italian, timeZone: utc) == .carnevaleVenezia)
        #expect(IslandSceneryResolver.activeFestival(on: gregorianDate(2026, 8, 15), region: .italian, timeZone: utc) == .ferragosto)
        #expect(IslandSceneryResolver.activeFestival(on: gregorianDate(2026, 4, 20), region: .dutch, timeZone: utc) == .tulipFestival)
        #expect(IslandSceneryResolver.activeFestival(on: gregorianDate(2026, 4, 27), region: .dutch, timeZone: utc) == .kingsDay)
        #expect(IslandSceneryResolver.activeFestival(on: gregorianDate(2026, 1, 7), region: .russian, timeZone: utc) == .orthodoxChristmas)
        #expect(IslandSceneryResolver.activeFestival(on: gregorianDate(2026, 2, 20), region: .russian, timeZone: utc) == .maslenitsa)
        #expect(IslandSceneryResolver.activeFestival(on: gregorianDate(2026, 4, 14), region: .thai, timeZone: utc) == .songkran)
        #expect(IslandSceneryResolver.activeFestival(on: chineseDate(gregorianYear: 2026, lunarMonth: 10, lunarDay: 15), region: .thai, timeZone: utc) == .loyKrathong)
        #expect(IslandSceneryResolver.activeFestival(on: gregorianDate(2026, 8, 17), region: .indonesian, timeZone: utc) == .indonesiaIndependenceDay)
        #expect(IslandSceneryResolver.activeFestival(on: gregorianDate(2026, 10, 2), region: .indonesian, timeZone: utc) == .batikDay)
        #expect(IslandSceneryResolver.activeFestival(on: gregorianDate(2026, 4, 15), region: .turkish, timeZone: utc) == .istanbulTulipFestival)
        #expect(IslandSceneryResolver.activeFestival(on: gregorianDate(2026, 10, 29), region: .turkish, timeZone: utc) == .republicDayTurkey)

        // Islamic Hijri festivals across Arab World, Indonesia, and Turkey.
        let eidFitr = hijriDate(gregorianYear: 2026, hijriMonth: 10, hijriDay: 1)
        let eidAdha = hijriDate(gregorianYear: 2026, hijriMonth: 12, hijriDay: 10)
        let ramadan = hijriDate(gregorianYear: 2026, hijriMonth: 9, hijriDay: 27)
        for region in [AppLanguage.arabic, .indonesian, .turkish] {
            #expect(IslandSceneryResolver.activeFestival(on: eidFitr, region: region, timeZone: utc) == .eidAlFitr)
            #expect(IslandSceneryResolver.activeFestival(on: eidAdha, region: region, timeZone: utc) == .eidAlAdha)
            #expect(IslandSceneryResolver.activeFestival(on: ramadan, region: region, timeZone: utc) == .ramadanNights)
        }
    }

    @Test
    func fullYearSweepCoversEveryFestivalInCatalog() {
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = utc
        let start = gregorianDate(2026, 1, 1)
        var observed: Set<IslandFestival> = []

        for offset in 0..<365 {
            let day = gregorian.date(byAdding: .day, value: offset, to: start)!
            for language in AppLanguage.allCases {
                let snapshot = IslandSceneryResolver.resolve(
                    date: day,
                    regionPreference: .followLanguage,
                    mode: .automatic,
                    currentLanguage: language,
                    timeZone: utc
                )
                #expect(snapshot.dayKey.count == 10)
                if let festival = snapshot.festival {
                    observed.insert(festival)
                }
            }
        }

        #expect(observed == Set(IslandFestival.allCases),
                "Every festival in IslandFestival.allCases must be reachable during a calendar year")
    }

    @Test
    func debugOverrideParsesSeasonsFestivalsDatesAndRejectsReleaseOrInvalid() {
        for raw in ["winter", "christmas", "2026-12-25"] {
            #expect(IslandSceneryDebug.parse(environment: ["ZISLA_DEBUG_ISLAND_SCENERY": raw], isDebugBuild: false, timeZone: utc) == nil)
        }
        for invalid in ["", "   ", "monsoon", "2026-02-30", "2026-13-01", "2026/12/25", "2026-1-5"] {
            #expect(IslandSceneryDebug.parse(environment: ["ZISLA_DEBUG_ISLAND_SCENERY": invalid], isDebugBuild: true, timeZone: utc) == nil)
        }

        let referenceDate = gregorianDate(2026, 12, 29)
        for season in IslandSeason.allCases {
            let parsed = IslandSceneryDebug.parse(
                environment: ["ZISLA_DEBUG_ISLAND_SCENERY": " \(season.rawValue.uppercased()) "],
                isDebugBuild: true,
                timeZone: utc
            )
            #expect(parsed == .season(season))
            let resolved = IslandSceneryDebug.resolve(date: referenceDate, currentLanguage: .english, override: parsed, timeZone: utc)
            #expect(resolved.season == season && resolved.festival == nil && resolved.region == .english)
        }

        let christmas = IslandSceneryDebug.parse(
            environment: ["ZISLA_DEBUG_ISLAND_SCENERY": "christmas"],
            isDebugBuild: true,
            timeZone: utc
        )
        #expect(christmas == .festival(.christmas))
        let christmasResolved = IslandSceneryDebug.resolve(date: gregorianDate(2026, 6, 15), currentLanguage: .english, override: christmas, timeZone: utc)
        #expect(christmasResolved.festival == .christmas && christmasResolved.season == .winter && christmasResolved.region == .english)

        let dateOverride = IslandSceneryDebug.parse(
            environment: ["ZISLA_DEBUG_ISLAND_SCENERY": "2026-12-25"],
            isDebugBuild: true,
            timeZone: utc
        )
        let resolvedChristmasDate = IslandSceneryDebug.resolve(date: referenceDate, currentLanguage: .english, override: dateOverride, timeZone: utc)
        #expect(resolvedChristmasDate.festival == .christmas && resolvedChristmasDate.season == .winter && resolvedChristmasDate.dayKey == "2026-12-25")

        let regularToday = IslandSceneryDebug.resolve(date: referenceDate, currentLanguage: .english, override: nil, timeZone: utc)
        #expect(regularToday.festival == nil && regularToday.season == .winter)
    }
}
