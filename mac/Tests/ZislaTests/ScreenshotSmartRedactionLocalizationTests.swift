import Foundation
import Testing
import ZislaCore

@testable import Zisla

struct ScreenshotSmartRedactionLocalizationTests {
    private static let keys = [
        "智能打码", "电子邮箱", "电话号码", "IP 地址", "网址", "银行卡号", "访问密钥",
        "开始智能打码", "请至少选择一种识别内容", "正在查找敏感内容", "未找到匹配内容", "已遮盖 %ld 项内容", "智能打码失败：%@",
    ]

    @Test(arguments: AppLanguage.allCases)
    func sensitiveContentLabelsAndOutcomesResolveInEveryLanguage(language: AppLanguage) throws {
        let path = Self.localizationDirectory
            .appendingPathComponent("\(language.rawValue).lproj/Localizable.strings")
        let table = try #require(NSDictionary(contentsOf: path) as? [String: String])
        let english = try #require(NSDictionary(contentsOf: Self.localizationDirectory
                .appendingPathComponent("en.lproj/Localizable.strings")) as? [String: String])

        for key in Self.keys {
            let value = try #require(table[key], "\(language.rawValue) is missing \(key)")
            #expect(!value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            #expect(Self.placeholders(in: value) == Self.placeholders(in: key))
            #expect(AppLocalization.string(key, language: language) == value)
            if language != .simplifiedChinese {
                #expect(value != key, "\(language.rawValue) must author its translation")
            }
        }

        if language != .simplifiedChinese && language != .english {
            #expect(table["智能打码"] != english["智能打码"], "\(language.rawValue) must translate the redaction title")
        }
        #expect(AppLocalization.format("已遮盖 %ld 项内容", locale: AppLanguage.english.locale, [2]) == "Redacted 2 matches")
        #expect(AppLanguage.allCases.count == 17)
        #expect(language.isRightToLeft == (language == .arabic))
    }

    private static func placeholders(in text: String) -> [String] {
        let expression = try! NSRegularExpression(pattern: #"%(?:\d+\$)?[-+0 #]*(?:\d+|\*)?(?:\.(?:\d+|\*))?(?:hh|h|ll|l|q|z|t|j)?[@diuoxXfFeEgGaAcCsSp%]"#)
        return expression.matches(in: text, range: NSRange(text.startIndex..., in: text)).map {
            String(text[Range($0.range, in: text)!])
        }
    }

    private static var localizationDirectory: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Resources/Localization")
    }
}
