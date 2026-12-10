import Foundation
import Testing
import ZislaCore

struct ScreenshotRegionLocalizationTests {
    private static let keys = [
        "区域", "智能框选", "标注圆角", "批注（可选）", "识别区域", "正在识别区域",
        "未找到可识别区域", "已识别 %ld 个区域", "区域识别失败：%@", "识别候选",
    ]

    @Test(arguments: AppLanguage.allCases)
    func smartRegionLabelsAndStatesResolveFromAuthoredLanguageResources(language: AppLanguage) throws {
        let table = try #require(NSDictionary(contentsOf: Self.packageRoot.appendingPathComponent(
            "Resources/Localization/\(language.rawValue).lproj/Localizable.strings"
        )) as? [String: String])
        let english = try #require(NSDictionary(contentsOf: Self.packageRoot.appendingPathComponent(
            "Resources/Localization/en.lproj/Localizable.strings"
        )) as? [String: String])
        for key in Self.keys {
            let value = try #require(table[key], "\(language.rawValue) is missing \(key)")
            #expect(!value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            #expect(Self.placeholders(in: value) == Self.placeholders(in: key))
            #expect(AppLocalization.string(key, locale: language.locale) == value)
            if language != .simplifiedChinese {
                #expect(value != key, "\(language.rawValue) must author its translation")
                if language != .english {
                    #expect(value != english[key], "\(language.rawValue) must not fall back to English")
                }
            }
        }
        #expect(AppLanguage.allCases.count == 17)
        #expect(language.isRightToLeft == (language == .arabic))
    }

    @Test
    func regionActionsUseTheRequestedLocaleAndPreserveFormatting() {
        #expect(AppLocalization.string("区域", language: .english) == "Smart region")
        #expect(AppLocalization.string("批注（可选）", language: .traditionalChinese) == "批註（選填）")
        #expect(AppLocalization.string("识别区域", language: .arabic) == "التعرّف على المناطق")
        #expect(AppLocalization.format("已识别 %ld 个区域", locale: AppLanguage.english.locale, [3]) == "Detected 3 regions")
    }

    private static func placeholders(in text: String) -> [String] {
        let expression = try! NSRegularExpression(pattern: #"%(?:\d+\$)?[-+0 #]*(?:\d+|\*)?(?:\.(?:\d+|\*))?(?:hh|h|ll|l|q|z|t|j)?[@diuoxXfFeEgGaAcCsSp%]"#)
        return expression.matches(in: text, range: NSRange(text.startIndex..., in: text)).map {
            String(text[Range($0.range, in: text)!])
        }
    }

    private static var packageRoot: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    }
}
