import Foundation
import Testing
import ZislaCore
import ZislaKit

@testable import Zisla

/// Ensures every runtime localization key used by teleprompter voice follow exists
/// across all 17 `AppLanguage` tables with matching placeholders.
struct TeleprompterLocalizationTests {
    private static let newVoiceFollowKeys = [
        "开启语音跟随",
        "停止语音跟随",
        "正在准备语音跟随…",
        "静音已暂停",
        "语音识别已停止，请重新开启",
        "语音识别",
        "语音 + 唇语",
        "纯唇语",
        "识别模式",
        "正在综合识别",
        "正在唇语跟随",
        "正在聆听（仅语音，未启用 LipSense）",
    ]

    private static let reusedKeys = [
        "正在聆听",
        "当前语音识别不可用",
        "未检测到可用的麦克风输入",
        "未获得麦克风权限。请在系统设置的“隐私与安全性 > 麦克风”中允许 zisla。",
        "未获得语音识别权限。请在系统设置的“隐私与安全性 > 语音识别”中允许 zisla。",
        "未获得摄像头权限。请在系统设置的“隐私与安全性 > 摄像头”中允许 zisla。",
        "请先在「设置 → 插件」中启用 LipSense",
        "请先在「设置 → 语音输入」中下载当前语言模型",
        "无法开启摄像头",
    ]

    @Test
    func everyLanguageTranslatesVoiceFollowKeysWithMatchingPlaceholders() throws {
        #expect(AppLanguage.allCases.count == 17)
        let keys = Self.newVoiceFollowKeys + Self.reusedKeys

        for language in AppLanguage.allCases {
            let table = try #require(
                Self.stringsTable(for: language),
                "Unable to load Localizable.strings for \(language.rawValue)"
            )
            for key in keys {
                let value = try #require(table[key], "\(language.rawValue) is missing '\(key)'")
                #expect(!value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                #expect(
                    Self.placeholders(in: value) == Self.placeholders(in: key),
                    "\(language.rawValue) placeholder mismatch for '\(key)': '\(value)'"
                )
            }
            if language != .simplifiedChinese {
                for key in Self.newVoiceFollowKeys {
                    #expect(
                        table[key] != key,
                        "\(language.rawValue) must translate '\(key)' instead of repeating Chinese"
                    )
                }
            }
        }
    }

    @Test
    func localizedLookupUsesRequestedLocale() {
        #expect(AppLocalization.string("开启语音跟随", locale: Locale(identifier: "en")) == "Enable Voice Follow")
        #expect(AppLocalization.string("停止语音跟随", locale: Locale(identifier: "ja")) == "音声フォローを停止")
        #expect(AppLocalization.string("静音已暂停", locale: Locale(identifier: "ar")) == "متوقف مؤقتًا عند الصمت")
        #expect(AppLocalization.string("开启语音跟随", locale: Locale(identifier: "zh-Hant")) == "開啟語音跟隨")
        #expect(AppLocalization.string("开启语音跟随", locale: Locale(identifier: "zh-Hans")) == "开启语音跟随")
        #expect(AppLocalization.string("语音 + 唇语", locale: Locale(identifier: "en")) == "Voice + Lip Reading")
        #expect(AppLocalization.string("纯唇语", locale: Locale(identifier: "ja")) == "読唇のみ")
        #expect(AppLocalization.string("正在综合识别", locale: Locale(identifier: "ar")) == "تتبّع الصوت والشفاه")
    }

    private static func stringsTable(for language: AppLanguage) -> [String: String]? {
        let url = localizationURL
            .appendingPathComponent("\(language.rawValue).lproj", isDirectory: true)
            .appendingPathComponent("Localizable.strings")
        return NSDictionary(contentsOf: url) as? [String: String]
    }

    private static func placeholders(in text: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: #"%(?:ld|@|\d*\.?\d*[fd])"#) else { return [] }
        return regex
            .matches(in: text, range: NSRange(text.startIndex..., in: text))
            .compactMap { Range($0.range, in: text).map { String(text[$0]) } }
            .sorted()
    }

    private static var localizationURL: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Resources", isDirectory: true)
            .appendingPathComponent("Localization", isDirectory: true)
    }
}
