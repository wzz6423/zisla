import Foundation
import Testing
import ZislaCore

struct ScreenshotColorHintLocalizationTests {
    @Test(arguments: AppLanguage.allCases)
    func copyHintIsTranslatedForEveryLanguage(language: AppLanguage) throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let source = try String(contentsOf: root.appendingPathComponent("Sources/Zisla/ScreenshotCapture.swift"), encoding: .utf8)
        let expression = try NSRegularExpression(pattern: #"AppLocalization\.text\("(按下 C 复制颜色)"\)"#)
        let match = try #require(expression.firstMatch(in: source, range: NSRange(source.startIndex..., in: source)))
        let key = String(source[try #require(Range(match.range(at: 1), in: source))])
        let tableURL = root.appendingPathComponent("Resources/Localization/\(language.rawValue).lproj/Localizable.strings")
        let table = try #require(NSDictionary(contentsOf: tableURL) as? [String: String])
        let value = try #require(table[key], "\(language.rawValue) is missing the color copy hint")

        #expect(value.contains("C"))
        #expect(AppLocalization.string(key, locale: language.locale) == value)
        if language != .simplifiedChinese {
            #expect(value != key)
        }
        if language != .english {
            #expect(value != AppLocalization.string(key, language: .english))
        }
        #expect(AppLanguage.allCases.count == 17)
    }

    @Test
    func copyHintUsesTheRequestedLocale() {
        #expect(AppLocalization.string("按下 C 复制颜色", language: .english) == "Press C to copy color")
        #expect(AppLocalization.string("按下 C 复制颜色", language: .traditionalChinese) == "按下 C 複製顏色")
        #expect(AppLocalization.string("按下 C 复制颜色", language: .arabic) == "اضغط C لنسخ اللون")
    }
}
