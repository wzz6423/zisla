import Foundation
import Testing
import ZislaCore

struct ScreenshotRegionLocalizationTests {
    private static let keys = [
        "智能框选", "正在识别区域",
        "未找到可识别区域", "已识别 %ld 个区域", "区域识别失败：%@",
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
        #expect(AppLocalization.string("智能框选", language: .english) == "Smart region selection")
        #expect(AppLocalization.string("圆角", language: .traditionalChinese) == "圓角")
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
