import Foundation
import Testing
import ZislaCore
import ZislaKit

@testable import Zisla

struct VoiceTranslationAndStyleLocalizationTests {
    @Test
    func everyLanguageTranslatesVoiceTranslationAndAppStyleKeys() throws {
        let keys = try Self.expectedKeys()
        #expect(keys.count >= 35)
        #expect(AppLanguage.allCases.count == 17)

        let englishTable = try #require(Self.stringsTable(for: .english))
        for language in AppLanguage.allCases {
            let table = try #require(
                Self.stringsTable(for: language),
                "Unable to parse Localizable.strings for \(language.rawValue)"
            )
            for key in keys {
                let value = try #require(table[key], "\(language.rawValue) is missing \"\(key)\"")
                #expect(!value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                #expect(
                    Self.placeholders(in: value) == Self.placeholders(in: key),
                    "\(language.rawValue) mismatched placeholders for \"\(key)\": \(value)"
                )
                #expect(AppLocalization.string(key, locale: language.locale) == value)
                if language != .english && language != .simplifiedChinese && key != "%ld / %ld" {
                    #expect(value != englishTable[key], "\(language.rawValue) copied English for \"\(key)\"")
                }
            }
        }

        #expect(AppLocalization.string("语音直译", locale: Locale(identifier: "en")) == "Direct Voice Translation")
        #expect(AppLocalization.string("按应用切换风格", locale: Locale(identifier: "en")) == "Per-App Style")
        #expect(AppLocalization.string("语音直译", locale: Locale(identifier: "ar")) == "الترجمة الصوتية المباشرة")
        #expect(AppLocalization.string("按应用切换风格", locale: Locale(identifier: "ja")) == "アプリ別スタイル")
    }

    @Test
    @MainActor
    func searchFindsTranslationAndAppStyleInEnglishAndArabic() {
        for language in [AppLanguage.english, .arabic, .simplifiedChinese] {
            let translationQuery = AppLocalization.string("语音直译", language: language)
            let styleQuery = AppLocalization.string("按应用切换风格", language: language)
            let translationResults = SettingsSearchIndex.results(
                for: translationQuery, settings: .default, locale: language.locale
            )
            let styleResults = SettingsSearchIndex.results(
                for: styleQuery, settings: .default, locale: language.locale
            )
            #expect(translationResults.contains { $0.section == .voice && $0.anchor == .group("语音直译") })
            #expect(styleResults.contains { $0.section == .voice && $0.anchor == .group("按应用切换风格") })
        }
    }

    private static let indirectKeys: [String] = [
        "语音直译快捷键",
        "默认忠实",
        "轻松聊天",
        "正式邮件",
        "技术代码",
        "精简笔记",
        "自定义",
        "保持现有忠实清理，不额外调整语气",
        "语气自然轻松，去掉多余停顿词，适合即时聊天",
        "措辞礼貌清晰、结构规整，适合邮件与正式沟通",
        "优先保留英文术语、标识符、命令、路径与数字写法",
        "精简重复口语并保持要点清晰，适合记录笔记",
        "使用自定义偏好提示（不超过 300 字）",
        "正在录音并直译为 %@",
        "正在准备直译为 %@",
        "正在直译为 %@…",
        "正在直译为 %@",
        "语音转写完成；请先配置语音整理模型以启用直译",
        "语音直译结果已保存",
        "语音直译完成；记录保存失败",
        "语音转写完成；直译失败",
        "直译（%@）：%@",
        "翻译",
        "直译",
        "应用风格",
    ]

    private static func expectedKeys() throws -> [String] {
        var keys = Set(indirectKeys)
        let viewSource = try String(
            contentsOf: packageRootURL.appendingPathComponent("Sources/Zisla/VoiceTranslationAndStyleSettingsView.swift"),
            encoding: .utf8
        )
        let patterns = [
            #"AppLocalization\.(?:string|format)\("((?:[^"\\]|\\.)*)""#,
            #"AppLocalizedText\("((?:[^"\\]|\\.)*)""#,
            #"(?:title|detail):\s*"((?:[^"\\]|\\.)*)""#,
            #"groupCard\("((?:[^"\\]|\\.)*)""#,
        ]
        for pattern in patterns {
            let regex = try NSRegularExpression(pattern: pattern)
            for match in regex.matches(in: viewSource, range: NSRange(viewSource.startIndex..., in: viewSource)) {
                guard let range = Range(match.range(at: 1), in: viewSource) else { continue }
                let candidate = String(viewSource[range])
                if !candidate.isEmpty {
                    keys.insert(candidate)
                }
            }
        }
        return keys.sorted()
    }

    private static func stringsTable(for language: AppLanguage) -> [String: String]? {
        let url = packageRootURL
            .appendingPathComponent("Resources/Localization/\(language.rawValue).lproj/Localizable.strings")
        return NSDictionary(contentsOf: url) as? [String: String]
    }

    private static func placeholders(in text: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: #"%(?:ld|@|\d*\.?\d*[fd])"#) else { return [] }
        return regex
            .matches(in: text, range: NSRange(text.startIndex..., in: text))
            .compactMap { Range($0.range, in: text).map { String(text[$0]) } }
            .sorted()
    }

    private static var packageRootURL: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }
}
