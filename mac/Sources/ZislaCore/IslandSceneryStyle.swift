import Foundation

/// Region whose cultural landmarks and local festivals decorate the Dynamic Island.
public enum IslandSceneryRegion: String, Codable, CaseIterable, Sendable, Equatable, Hashable {
    case followLanguage = "followLanguage"
    case chinaMainland = "zh-Hans"
    case taiwanHongKong = "zh-Hant"
    case englishWorld = "en"
    case japan = "ja"
    case korea = "ko"
    case france = "fr"
    case germany = "de"
    case spain = "es"
    case brazil = "pt-BR"
    case italy = "it"
    case netherlands = "nl"
    case russia = "ru"
    case arabWorld = "ar"
    case thailand = "th"
    case indonesia = "id"
    case vietnam = "vi"
    case turkey = "tr"

    public var title: String {
        switch self {
        case .followLanguage: "跟随界面语言"
        case .chinaMainland: "中国大陆"
        case .taiwanHongKong: "中国港澳台"
        case .englishWorld: "英语地区"
        case .japan: "日本"
        case .korea: "韩国"
        case .france: "法国"
        case .germany: "德国"
        case .spain: "西班牙"
        case .brazil: "巴西"
        case .italy: "意大利"
        case .netherlands: "荷兰"
        case .russia: "俄罗斯"
        case .arabWorld: "阿拉伯地区"
        case .thailand: "泰国"
        case .indonesia: "印度尼西亚"
        case .vietnam: "越南"
        case .turkey: "土耳其"
        }
    }

    public func resolvedLanguage(currentLanguage: AppLanguage) -> AppLanguage {
        switch self {
        case .followLanguage: currentLanguage
        case .chinaMainland: .simplifiedChinese
        case .taiwanHongKong: .traditionalChinese
        case .englishWorld: .english
        case .japan: .japanese
        case .korea: .korean
        case .france: .french
        case .germany: .german
        case .spain: .spanish
        case .brazil: .brazilianPortuguese
        case .italy: .italian
        case .netherlands: .dutch
        case .russia: .russian
        case .arabWorld: .arabic
        case .thailand: .thai
        case .indonesia: .indonesian
        case .vietnam: .vietnamese
        case .turkey: .turkish
        }
    }

    public static func forLanguage(_ language: AppLanguage) -> Self {
        switch language {
        case .simplifiedChinese: .chinaMainland
        case .traditionalChinese: .taiwanHongKong
        case .english: .englishWorld
        case .japanese: .japan
        case .korean: .korea
        case .french: .france
        case .german: .germany
        case .spanish: .spain
        case .brazilianPortuguese: .brazil
        case .italian: .italy
        case .dutch: .netherlands
        case .russian: .russia
        case .arabic: .arabWorld
        case .thai: .thailand
        case .indonesian: .indonesia
        case .vietnamese: .vietnam
        case .turkish: .turkey
        }
    }
}

/// Meteorological season used for left-side foliage and ambient particles.
public enum IslandSeason: String, Codable, CaseIterable, Sendable, Equatable, Hashable {
    case spring
    case summer
    case autumn
    case winter

    public var title: String {
        switch self {
        case .spring: "春季"
        case .summer: "夏季"
        case .autumn: "秋季"
        case .winter: "冬季"
        }
    }

    public static func current(
        for date: Date,
        region: AppLanguage,
        timeZone: TimeZone = .current
    ) -> IslandSeason {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let month = calendar.component(.month, from: date)
        let northern: IslandSeason = switch month {
        case 3...5: .spring
        case 6...8: .summer
        case 9...11: .autumn
        default: .winter
        }
        guard region == .brazilianPortuguese else { return northern }
        switch northern {
        case .spring: return .autumn
        case .summer: return .winter
        case .autumn: return .spring
        case .winter: return .summer
        }
    }
}

/// Controls whether the Dynamic Island scenery follows the calendar or pins a specific season.
public enum IslandSceneryMode: String, Codable, CaseIterable, Sendable, Equatable, Hashable {
    case automatic
    case spring
    case summer
    case autumn
    case winter

    public var title: String {
        switch self {
        case .automatic: "自动"
        case .spring: "春季"
        case .summer: "夏季"
        case .autumn: "秋季"
        case .winter: "冬季"
        }
    }

    public var fixedSeason: IslandSeason? {
        switch self {
        case .automatic: nil
        case .spring: .spring
        case .summer: .summer
        case .autumn: .autumn
        case .winter: .winter
        }
    }
}

/// Visual particle family associated with each festival backdrop.
public enum IslandFestivalParticleStyle: String, Codable, Sendable, Equatable, Hashable {
    case lanterns
    case snowSparkles
    case cherryPetals
    case confetti
    case goldenSparks
    case waterDroplets
    case autumnLeaves
}

/// Global and regional local festivals recognized by the Dynamic Island scenery engine.
public enum IslandFestival: String, Codable, CaseIterable, Sendable, Equatable, Hashable {
    // Global festivals
    case newYear = "new-year"
    case christmas = "christmas"
    case halloween = "halloween"
    case valentinesDay = "valentines-day"

    // Chinese / East Asian lunar & regional festivals
    case springFestival = "spring-festival"
    case lanternFestival = "lantern-festival"
    case dragonBoatFestival = "dragon-boat"
    case qixiFestival = "qixi"
    case midAutumnFestival = "mid-autumn"
    case chinaNationalDay = "china-national-day"

    // Japan
    case shogatsu = "shogatsu"
    case hanami = "hanami"
    case tanabata = "tanabata"
    case obon = "obon"

    // Korea
    case seollal = "seollal"
    case chuseok = "chuseok"

    // English / US
    case independenceDayUS = "us-independence-day"
    case thanksgiving = "thanksgiving"

    // France
    case bastilleDay = "bastille-day"
    case feteDeLaMusique = "fete-de-la-musique"

    // Germany
    case oktoberfest = "oktoberfest"
    case germanUnityDay = "german-unity-day"

    // Spain
    case diaDeReyes = "dia-de-reyes"
    case lasFallas = "las-fallas"
    case laTomatina = "la-tomatina"

    // Brazil
    case carnivalBrazil = "brazil-carnival"
    case festaJunina = "festa-junina"

    // Italy
    case carnevaleVenezia = "venice-carnival"
    case ferragosto = "ferragosto"

    // Netherlands
    case tulipFestival = "dutch-tulip-season"
    case kingsDay = "kings-day"

    // Russia
    case orthodoxChristmas = "orthodox-christmas"
    case maslenitsa = "maslenitsa"

    // Islamic / Arab / Indonesia / Turkey shared calendar festivals
    case ramadanNights = "ramadan-nights"
    case eidAlFitr = "eid-al-fitr"
    case eidAlAdha = "eid-al-adha"

    // Thailand
    case songkran = "songkran"
    case loyKrathong = "loy-krathong"

    // Indonesia
    case indonesiaIndependenceDay = "indonesia-independence-day"
    case batikDay = "batik-day"

    // Vietnam
    case tet = "tet"
    case tetTrungThu = "tet-trung-thu"

    // Turkey
    case istanbulTulipFestival = "istanbul-tulip-festival"
    case republicDayTurkey = "turkey-republic-day"

    public var title: String {
        switch self {
        case .newYear: "元旦"
        case .christmas: "圣诞节"
        case .halloween: "万圣节"
        case .valentinesDay: "情人节"
        case .springFestival: "春节"
        case .lanternFestival: "元宵节"
        case .dragonBoatFestival: "端午节"
        case .qixiFestival: "七夕节"
        case .midAutumnFestival: "中秋节"
        case .chinaNationalDay: "国庆节"
        case .shogatsu: "日本正月"
        case .hanami: "樱花季"
        case .tanabata: "日本七夕祭"
        case .obon: "盂兰盆节"
        case .seollal: "韩国春节"
        case .chuseok: "秋夕"
        case .independenceDayUS: "美国独立日"
        case .thanksgiving: "感恩节"
        case .bastilleDay: "巴士底日"
        case .feteDeLaMusique: "法国音乐节"
        case .oktoberfest: "慕尼黑啤酒节"
        case .germanUnityDay: "德国统一日"
        case .diaDeReyes: "三王节"
        case .lasFallas: "法雅节"
        case .laTomatina: "番茄节"
        case .carnivalBrazil: "巴西狂欢节"
        case .festaJunina: "巴西六月节"
        case .carnevaleVenezia: "威尼斯狂欢节"
        case .ferragosto: "圣母升天夏日节"
        case .tulipFestival: "荷兰郁金香季"
        case .kingsDay: "国王节"
        case .orthodoxChristmas: "东正教圣诞节"
        case .maslenitsa: "谢肉节"
        case .ramadanNights: "斋月灯笼夜"
        case .eidAlFitr: "开斋节"
        case .eidAlAdha: "宰牲节"
        case .songkran: "宋干节"
        case .loyKrathong: "水灯节"
        case .indonesiaIndependenceDay: "印度尼西亚独立日"
        case .batikDay: "蜡染日"
        case .tet: "越南春节"
        case .tetTrungThu: "越南中秋灯笼节"
        case .istanbulTulipFestival: "伊斯坦布尔郁金香节"
        case .republicDayTurkey: "土耳其共和国日"
        }
    }

    public var particleStyle: IslandFestivalParticleStyle {
        switch self {
        case .springFestival, .lanternFestival, .midAutumnFestival, .obon, .loyKrathong,
             .ramadanNights, .eidAlFitr, .eidAlAdha, .tet, .tetTrungThu, .festaJunina:
            .lanterns
        case .christmas, .orthodoxChristmas:
            .snowSparkles
        case .hanami, .tulipFestival, .istanbulTulipFestival, .valentinesDay, .qixiFestival:
            .cherryPetals
        case .songkran, .dragonBoatFestival, .ferragosto:
            .waterDroplets
        case .thanksgiving, .chuseok, .oktoberfest, .halloween:
            .autumnLeaves
        case .newYear, .shogatsu, .seollal, .tanabata, .diaDeReyes, .maslenitsa, .batikDay:
            .goldenSparks
        case .chinaNationalDay, .independenceDayUS, .bastilleDay, .feteDeLaMusique,
             .germanUnityDay, .lasFallas, .laTomatina, .carnivalBrazil, .carnevaleVenezia,
             .kingsDay, .indonesiaIndependenceDay, .republicDayTurkey:
            .confetti
        }
    }
}

/// Resolved snapshot describing what the Dynamic Island scenery should render at a point in time.
public struct IslandScenerySnapshot: Equatable, Hashable, Sendable {
    public let region: AppLanguage
    public let season: IslandSeason
    public let festival: IslandFestival?
    public let dayKey: String

    public init(
        region: AppLanguage,
        season: IslandSeason,
        festival: IslandFestival?,
        dayKey: String
    ) {
        self.region = region
        self.season = season
        self.festival = festival
        self.dayKey = dayKey
    }
}

/// Debug-only environment override (`ZISLA_DEBUG_ISLAND_SCENERY`) accepting a season,
/// festival raw value, or strict `YYYY-MM-DD` Gregorian date.
public enum IslandSceneryDebug {
    public enum Override: Equatable, Sendable {
        case season(IslandSeason)
        case festival(IslandFestival)
        case date(Date)
    }

    public static var activeOverride: Override? {
        #if DEBUG
            parse(environment: ProcessInfo.processInfo.environment, isDebugBuild: true)
        #else
            nil
        #endif
    }

    public static func parse(
        environment: [String: String],
        isDebugBuild: Bool,
        timeZone: TimeZone = .current
    ) -> Override? {
        guard isDebugBuild,
              let raw = environment["ZISLA_DEBUG_ISLAND_SCENERY"]?
                  .trimmingCharacters(in: .whitespacesAndNewlines)
                  .lowercased(),
              !raw.isEmpty else {
            return nil
        }
        if let season = IslandSeason(rawValue: raw) {
            return .season(season)
        }
        if let festival = IslandFestival(rawValue: raw) {
            return .festival(festival)
        }
        if let date = parseISODate(raw, timeZone: timeZone) {
            return .date(date)
        }
        return nil
    }

    public static func resolve(
        date: Date,
        currentLanguage: AppLanguage,
        override: Override?,
        timeZone: TimeZone = .current
    ) -> IslandScenerySnapshot {
        switch override {
        case nil:
            return IslandSceneryResolver.resolve(
                date: date,
                regionPreference: .followLanguage,
                mode: .automatic,
                currentLanguage: currentLanguage,
                timeZone: timeZone
            )
        case .season(let season):
            return IslandScenerySnapshot(
                region: currentLanguage,
                season: season,
                festival: nil,
                dayKey: formattedDayKey(date, timeZone: timeZone)
            )
        case .festival(let festival):
            return IslandScenerySnapshot(
                region: currentLanguage,
                season: defaultSeason(for: festival, fallbackDate: date, region: currentLanguage, timeZone: timeZone),
                festival: festival,
                dayKey: formattedDayKey(date, timeZone: timeZone)
            )
        case .date(let overrideDate):
            return IslandSceneryResolver.resolve(
                date: overrideDate,
                regionPreference: .followLanguage,
                mode: .automatic,
                currentLanguage: currentLanguage,
                timeZone: timeZone
            )
        }
    }

    private static func parseISODate(_ raw: String, timeZone: TimeZone) -> Date? {
        let bytes = Array(raw.utf8)
        guard bytes.count == 10, bytes[4] == 45, bytes[7] == 45 else { return nil }
        let digitIndices = [0, 1, 2, 3, 5, 6, 8, 9]
        guard digitIndices.allSatisfy({ bytes[$0] >= 48 && bytes[$0] <= 57 }),
              let year = Int(raw.prefix(4)),
              let month = Int(raw.dropFirst(5).prefix(2)),
              let day = Int(raw.suffix(2)),
              (1...12).contains(month),
              (1...31).contains(day) else {
            return nil
        }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        var components = DateComponents()
        components.calendar = calendar
        components.timeZone = timeZone
        components.year = year
        components.month = month
        components.day = day
        components.hour = 12
        guard let date = calendar.date(from: components) else { return nil }
        let roundTrip = calendar.dateComponents([.year, .month, .day], from: date)
        guard roundTrip.year == year, roundTrip.month == month, roundTrip.day == day else { return nil }
        return date
    }

    private static func formattedDayKey(_ date: Date, timeZone: TimeZone) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    private static func defaultSeason(
        for festival: IslandFestival,
        fallbackDate: Date,
        region: AppLanguage,
        timeZone: TimeZone
    ) -> IslandSeason {
        switch festival {
        case .christmas, .orthodoxChristmas, .newYear, .shogatsu, .springFestival, .lanternFestival,
             .seollal, .tet, .diaDeReyes, .maslenitsa:
            .winter
        case .hanami, .tulipFestival, .istanbulTulipFestival, .songkran, .kingsDay, .lasFallas,
             .valentinesDay, .carnivalBrazil, .carnevaleVenezia:
            .spring
        case .independenceDayUS, .bastilleDay, .feteDeLaMusique, .festaJunina, .dragonBoatFestival,
             .qixiFestival, .tanabata, .obon, .ferragosto, .laTomatina, .indonesiaIndependenceDay:
            .summer
        case .halloween, .thanksgiving, .midAutumnFestival, .chinaNationalDay, .chuseok, .oktoberfest,
             .germanUnityDay, .batikDay, .loyKrathong, .tetTrungThu, .republicDayTurkey:
            .autumn
        case .ramadanNights, .eidAlFitr, .eidAlAdha:
            IslandSeason.current(for: fallbackDate, region: region, timeZone: timeZone)
        }
    }
}

/// Pure, deterministic seasonal and festival calendar resolver for all 17 supported regions.
public enum IslandSceneryResolver {
    public static func resolve(
        date: Date,
        regionPreference: IslandSceneryRegion,
        mode: IslandSceneryMode,
        currentLanguage: AppLanguage,
        timeZone: TimeZone = .current
    ) -> IslandScenerySnapshot {
        let region = regionPreference.resolvedLanguage(currentLanguage: currentLanguage)
        let season = mode.fixedSeason ?? IslandSeason.current(for: date, region: region, timeZone: timeZone)
        let festival = mode == .automatic
            ? activeFestival(on: date, region: region, timeZone: timeZone)
            : nil

        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = timeZone
        let parts = gregorian.dateComponents([.year, .month, .day], from: date)
        let dayKey = String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)

        return IslandScenerySnapshot(
            region: region,
            season: season,
            festival: festival,
            dayKey: dayKey
        )
    }

    public static func activeFestival(
        on date: Date,
        region: AppLanguage,
        timeZone: TimeZone = .current
    ) -> IslandFestival? {
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = timeZone
        let g = gregorian.dateComponents([.year, .month, .day, .weekday], from: date)
        guard let year = g.year, let month = g.month, let day = g.day else { return nil }

        // Region-specific local festivals take priority over generic global festivals.
        if let local = localFestival(
            on: date,
            year: year,
            month: month,
            day: day,
            region: region,
            gregorian: gregorian,
            timeZone: timeZone
        ) {
            return local
        }

        return globalFestival(month: month, day: day, region: region)
    }

    private static func localFestival(
        on date: Date,
        year: Int,
        month: Int,
        day: Int,
        region: AppLanguage,
        gregorian: Calendar,
        timeZone: TimeZone
    ) -> IslandFestival? {
        switch region {
        case .simplifiedChinese, .traditionalChinese:
            if let lunar = chineseLunarFestival(on: date, timeZone: timeZone) {
                return lunar
            }
            if region == .simplifiedChinese, month == 10, (1...3).contains(day) {
                return .chinaNationalDay
            }
            return nil

        case .japanese:
            if month == 1, (1...3).contains(day) { return .shogatsu }
            if (month == 3 && day >= 25) || (month == 4 && day <= 10) { return .hanami }
            if month == 7, day == 7 { return .tanabata }
            if month == 8, (13...16).contains(day) { return .obon }
            return nil

        case .korean:
            return koreanLunarFestival(on: date, timeZone: timeZone)

        case .english:
            if month == 7, day == 4 { return .independenceDayUS }
            if month == 11, let thanksgivingDay = nthWeekday(weekday: 5, ordinal: 4, month: 11, year: year, calendar: gregorian),
               day == thanksgivingDay {
                return .thanksgiving
            }
            return nil

        case .french:
            if month == 6, day == 21 { return .feteDeLaMusique }
            if month == 7, day == 14 { return .bastilleDay }
            return nil

        case .german:
            if (month == 9 && day >= 19) || (month == 10 && day <= 2) { return .oktoberfest }
            if month == 10, day == 3 { return .germanUnityDay }
            return nil

        case .spanish:
            if month == 1, (5...6).contains(day) { return .diaDeReyes }
            if month == 3, (15...19).contains(day) { return .lasFallas }
            if month == 8, let tomatinaDay = lastWeekday(weekday: 4, month: 8, year: year, calendar: gregorian),
               day == tomatinaDay {
                return .laTomatina
            }
            return nil

        case .brazilianPortuguese:
            if isInOffsetWindow(date: date, anchor: gregorianEaster(year: year, calendar: gregorian),
                                startOffsetDays: -51, endOffsetDays: -47, calendar: gregorian) {
                return .carnivalBrazil
            }
            if month == 6, (23...24).contains(day) { return .festaJunina }
            return nil

        case .italian:
            if isInOffsetWindow(date: date, anchor: gregorianEaster(year: year, calendar: gregorian),
                                startOffsetDays: -57, endOffsetDays: -47, calendar: gregorian) {
                return .carnevaleVenezia
            }
            if month == 8, day == 15 { return .ferragosto }
            return nil

        case .dutch:
            if month == 4, day == 27 { return .kingsDay }
            if month == 4, (15...26).contains(day) { return .tulipFestival }
            return nil

        case .russian:
            if month == 1, (6...7).contains(day) { return .orthodoxChristmas }
            if isInOffsetWindow(date: date, anchor: orthodoxEasterInGregorian(year: year, calendar: gregorian),
                                startOffsetDays: -55, endOffsetDays: -49, calendar: gregorian) {
                return .maslenitsa
            }
            return nil

        case .arabic:
            return islamicFestival(on: date, timeZone: timeZone)

        case .thai:
            if month == 4, (13...15).contains(day) { return .songkran }
            if isLunarDate(on: date, month: 10, days: 14...15, timeZone: timeZone) { return .loyKrathong }
            return nil

        case .indonesian:
            if let hijri = islamicFestival(on: date, timeZone: timeZone) { return hijri }
            if month == 8, day == 17 { return .indonesiaIndependenceDay }
            if month == 10, day == 2 { return .batikDay }
            return nil

        case .vietnamese:
            return vietnameseLunarFestival(on: date, timeZone: timeZone)

        case .turkish:
            if let hijri = islamicFestival(on: date, timeZone: timeZone) { return hijri }
            if month == 4, (10...20).contains(day) { return .istanbulTulipFestival }
            if month == 10, day == 29 { return .republicDayTurkey }
            return nil
        }
    }

    private static let halloweenRegions: Set<AppLanguage> = [
        .english, .french, .german, .spanish, .italian, .dutch, .japanese, .korean, .brazilianPortuguese,
    ]

    private static func globalFestival(month: Int, day: Int, region: AppLanguage) -> IslandFestival? {
        if (month == 12 && day == 31) || (month == 1 && (1...2).contains(day)) {
            return .newYear
        }
        if month == 12, (24...26).contains(day) {
            return .christmas
        }
        if month == 10, (30...31).contains(day), halloweenRegions.contains(region) {
            return .halloween
        }
        if month == 2, day == 14 {
            return .valentinesDay
        }
        return nil
    }

    // MARK: - Chinese / East Asian Lunar Calendar

    private static func chineseLunarComponents(on date: Date, timeZone: TimeZone) -> (month: Int, day: Int, isLeap: Bool, isEve: Bool)? {
        var calendar = Calendar(identifier: .chinese)
        calendar.timeZone = timeZone
        let parts = calendar.dateComponents([.month, .day, .isLeapMonth], from: date)
        guard let month = parts.month, let day = parts.day else { return nil }
        let isLeap = parts.isLeapMonth ?? false
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: date)
        let tomorrowParts = tomorrow.map { calendar.dateComponents([.month, .day, .isLeapMonth], from: $0) }
        let isEve = tomorrowParts?.month == 1 && tomorrowParts?.day == 1 && (tomorrowParts?.isLeapMonth ?? false) == false
        return (month, day, isLeap, isEve)
    }

    private static func chineseLunarFestival(on date: Date, timeZone: TimeZone) -> IslandFestival? {
        guard let lunar = chineseLunarComponents(on: date, timeZone: timeZone), !lunar.isLeap else { return nil }
        if lunar.isEve || (lunar.month == 1 && (1...7).contains(lunar.day)) {
            return .springFestival
        }
        if lunar.month == 1 && (14...15).contains(lunar.day) {
            return .lanternFestival
        }
        if lunar.month == 5 && lunar.day == 5 {
            return .dragonBoatFestival
        }
        if lunar.month == 7 && lunar.day == 7 {
            return .qixiFestival
        }
        if lunar.month == 8 && (14...15).contains(lunar.day) {
            return .midAutumnFestival
        }
        return nil
    }

    private static func koreanLunarFestival(on date: Date, timeZone: TimeZone) -> IslandFestival? {
        guard let lunar = chineseLunarComponents(on: date, timeZone: timeZone), !lunar.isLeap else { return nil }
        if lunar.isEve || (lunar.month == 1 && (1...2).contains(lunar.day)) {
            return .seollal
        }
        if lunar.month == 8 && (14...16).contains(lunar.day) {
            return .chuseok
        }
        return nil
    }

    private static func vietnameseLunarFestival(on date: Date, timeZone: TimeZone) -> IslandFestival? {
        guard let lunar = chineseLunarComponents(on: date, timeZone: timeZone), !lunar.isLeap else { return nil }
        if lunar.isEve || (lunar.month == 1 && (1...5).contains(lunar.day)) {
            return .tet
        }
        if lunar.month == 8 && (14...15).contains(lunar.day) {
            return .tetTrungThu
        }
        return nil
    }

    private static func isLunarDate(on date: Date, month targetMonth: Int, days: ClosedRange<Int>, timeZone: TimeZone) -> Bool {
        guard let lunar = chineseLunarComponents(on: date, timeZone: timeZone), !lunar.isLeap else { return false }
        return lunar.month == targetMonth && days.contains(lunar.day)
    }

    // MARK: - Islamic Hijri Calendar

    private static func islamicFestival(on date: Date, timeZone: TimeZone) -> IslandFestival? {
        var calendar = Calendar(identifier: .islamicUmmAlQura)
        calendar.timeZone = timeZone
        let parts = calendar.dateComponents([.month, .day], from: date)
        guard let month = parts.month, let day = parts.day else { return nil }
        if month == 10, (1...3).contains(day) { return .eidAlFitr }
        if month == 12, (10...12).contains(day) { return .eidAlAdha }
        if month == 9, (1...3).contains(day) || day == 27 { return .ramadanNights }
        return nil
    }

    // MARK: - Movable Gregorian / Easter Dates

    private static func nthWeekday(weekday: Int, ordinal: Int, month: Int, year: Int, calendar: Calendar) -> Int? {
        guard let firstOfMonth = calendar.date(from: DateComponents(year: year, month: month, day: 1)) else { return nil }
        let firstWeekday = calendar.component(.weekday, from: firstOfMonth)
        let delta = (weekday - firstWeekday + 7) % 7
        return 1 + delta + (ordinal - 1) * 7
    }

    private static func lastWeekday(weekday: Int, month: Int, year: Int, calendar: Calendar) -> Int? {
        guard let firstOfMonth = calendar.date(from: DateComponents(year: year, month: month, day: 1)),
              let range = calendar.range(of: .day, in: .month, for: firstOfMonth) else { return nil }
        let lastDay = range.count
        guard let lastDate = calendar.date(from: DateComponents(year: year, month: month, day: lastDay)) else { return nil }
        let lastWeekday = calendar.component(.weekday, from: lastDate)
        let delta = (lastWeekday - weekday + 7) % 7
        return lastDay - delta
    }

    /// Anonymous Gregorian Easter algorithm (Meeus/Jones/Butcher).
    static func gregorianEaster(year: Int, calendar: Calendar) -> Date? {
        let a = year % 19
        let b = year / 100
        let c = year % 100
        let d = b / 4
        let e = b % 4
        let f = (b + 8) / 25
        let g = (b - f + 1) / 3
        let h = (19 * a + b - d - g + 15) % 30
        let i = c / 4
        let k = c % 4
        let l = (32 + 2 * e + 2 * i - h - k) % 7
        let m = (a + 11 * h + 22 * l) / 451
        let month = (h + l - 7 * m + 114) / 31
        let day = ((h + l - 7 * m + 114) % 31) + 1
        return calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))
    }

    /// Meeus Julian Easter algorithm converted to the proleptic Gregorian calendar.
    static func orthodoxEasterInGregorian(year: Int, calendar: Calendar) -> Date? {
        let a = year % 4
        let b = year % 7
        let c = year % 19
        let d = (19 * c + 15) % 30
        let e = (2 * a + 4 * b - d + 34) % 7
        let julianMonth = (d + e + 114) / 31
        let julianDay = ((d + e + 114) % 31) + 1
        let centuryOffset = (year / 100) - (year / 400) - 2
        guard let julianAsGregorian = calendar.date(from: DateComponents(year: year, month: julianMonth, day: julianDay, hour: 12)) else {
            return nil
        }
        return calendar.date(byAdding: .day, value: centuryOffset, to: julianAsGregorian)
    }

    private static func isInOffsetWindow(
        date: Date,
        anchor: Date?,
        startOffsetDays: Int,
        endOffsetDays: Int,
        calendar: Calendar
    ) -> Bool {
        guard let anchor else { return false }
        let dayStart = calendar.startOfDay(for: date)
        let anchorStart = calendar.startOfDay(for: anchor)
        guard let delta = calendar.dateComponents([.day], from: anchorStart, to: dayStart).day else { return false }
        return (startOffsetDays...endOffsetDays).contains(delta)
    }
}
