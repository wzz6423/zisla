import Foundation
import Testing
import ZislaCore

@testable import Zisla

struct IslandGestureLocalizationTests {
    static let keys: Set<String> = [
        "触控板手势",
        "切换功能页",
        "控制媒体播放",
        "关闭临时提示",
        "在展开态顶部区域双指左右滑动切换上一个或下一个功能",
        "在收起态媒体胶囊上双指左右滑动切换上一首或下一首",
        "在收起态临时提示上双指左右滑动立即关闭",
    ]
    static let removedKeys: Set<String> = [
        "展开与收起",
        "在收起态双指下滑展开，在展开态顶部双指上滑收起",
    ]

    @Test(arguments: AppLanguage.allCases)
    func everyLanguageTranslatesIslandGestureKeysWithoutFallback(language: AppLanguage) throws {
        #expect(AppLanguage.allCases.count == 17)
        let localized = try table(for: language)
        let english = try table(for: .english)

        for key in Self.keys {
            let value = try #require(localized[key], "Missing \(language.rawValue): \(key)")
            #expect(!value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            #expect(!value.contains("%"), "Unexpected placeholder in \(key)")
            #expect(
                AppLocalization.string(key, language: language) == value,
                "Requested locale must render its own table for \(key)"
            )
            if ![AppLanguage.simplifiedChinese, .traditionalChinese, .japanese].contains(language) {
                #expect(value.range(of: #"[\u4E00-\u9FFF]"#, options: .regularExpression) == nil)
            }
            if language == .japanese {
                #expect(value != key, "Japanese must provide its own translation for \(key)")
            }
            if ![AppLanguage.english, .simplifiedChinese, .traditionalChinese].contains(language) {
                #expect(value != english[key], "Copied English in \(language.rawValue): \(key)")
            }
        }
        for removedKey in Self.removedKeys {
            #expect(localized[removedKey] == nil, "Removed key still present in \(language.rawValue): \(removedKey)")
        }
    }

    @Test
    func settingsSearchIndexesGestureControlsInEnglishAndArabic() {
        let items = SettingsSearchIndex.items(settings: .default, displayCount: 1)
        for title in ["触控板手势", "切换功能页", "控制媒体播放", "关闭临时提示"] {
            #expect(items.contains { $0.section == .general && $0.title == title })
        }
        #expect(!items.contains { $0.title == "展开与收起" })
        #expect(
            !SettingsSearchIndex.results(
                for: "Trackpad Gestures",
                settings: .default,
                locale: Locale(identifier: "en"),
                displayCount: 1
            ).isEmpty
        )
        let arabicTitle = AppLocalization.string("触控板手势", language: .arabic)
        #expect(arabicTitle != "触控板手势")
        #expect(
            !SettingsSearchIndex.results(
                for: arabicTitle,
                settings: .default,
                locale: AppLanguage.arabic.locale,
                displayCount: 1
            ).isEmpty
        )
    }

    private func table(for language: AppLanguage) throws -> [String: String] {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Resources/Localization/\(language.rawValue).lproj/Localizable.strings")
        return try #require(NSDictionary(contentsOf: url) as? [String: String])
    }
}
