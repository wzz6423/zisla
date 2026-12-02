import Foundation
import Testing
import ZislaCore
import ZislaKit

struct ScriptStatusLocalizationTests {
    @Test
    func settingsStorageAndActionsUseLocalizedTextInEveryLanguage() throws {
        let mac = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let source = try String(contentsOf: mac.appendingPathComponent("Sources/Zisla/ScriptStatusActionButton.swift"), encoding: .utf8)
        let localizationCall = try NSRegularExpression(pattern: #"AppLocalization\.text\("([^"]+)""#)
        let matches = localizationCall.matches(in: source, range: NSRange(source.startIndex..., in: source))
        let keys = matches.compactMap { Range($0.range(at: 1), in: source).map { String(source[$0]) } } + [
            "脚本状态卡片", "在首页显示 zislactl 推送的状态", "无法读取脚本状态卡片", "脚本状态卡片已达到上限",
        ]
        #expect(matches.count == 11)
        #expect(AppLanguage.allCases.count == 17)

        for language in AppLanguage.allCases {
            let strings = mac.appendingPathComponent("Resources/Localization/\(language.rawValue).lproj/Localizable.strings")
            let table = try #require(NSDictionary(contentsOf: strings) as? [String: String])
            for key in keys {
                let value = try #require(table[key], "\(language.rawValue): \(key)")
                #expect(!value.isEmpty)
                #expect(AppLocalization.string(key, locale: language.locale) == value)
                #expect(value.matches(of: /%(?:ld|@)/).map(\.output) == key.matches(of: /%(?:ld|@)/).map(\.output))
            }
        }
        #expect(AppLocalization.string("脚本状态卡片", locale: Locale(identifier: "en")) == "Script Status Cards")
        #expect(AppLocalization.string("脚本状态卡片", locale: Locale(identifier: "ar")) == "بطاقات حالة البرامج النصية")
    }
}
