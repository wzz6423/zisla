import Foundation
import Testing
import ZislaCore

@testable import Zisla

struct MediaBluetoothLockScreenLocalizationTests {
    private static let keys: [String] = [
        // Media polish
        "关闭随机播放", "开启随机播放", "关闭重复播放", "列表循环", "单曲循环",
        "当前播放器不支持倍速控制", "播放倍速：%@",
        // Bluetooth controls
        "关闭", "通透模式", "降噪", "自适应", "聆听模式",
        "需要蓝牙权限", "无法访问蓝牙设备", "蓝牙操作超时",
        "连接失败", "断开失败", "当前设备不支持聆听模式", "切换聆听模式失败",
        "连接", "断开", "连接中", "断开中", "打开系统设置",
        // Lock screen polish
        "锁屏番茄钟卡片", "仅在番茄钟进行中或暂停时显示倒计时，不显示自定义名称",
        "锁屏 AI 任务状态", "仅显示供应商图标、状态与数量，不显示提示词或回复内容",
        "锁屏蓝牙设备电量", "显示已连接蓝牙配件的电量徽章",
        "已暂停", "进行中", "%@ · %ld",
    ]

    @Test(arguments: AppLanguage.allCases)
    func everyLanguageTranslatesAllNewKeysWithMatchingPlaceholders(language: AppLanguage) throws {
        #expect(AppLanguage.allCases.count == 17)
        let table = try Self.table(for: language)
        let english = try Self.table(for: .english)

        for key in Self.keys {
            let value = try #require(table[key], "Missing '\(key)' in \(language.rawValue)")
            #expect(!value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                    "Empty '\(key)' in \(language.rawValue)")
            #expect(Self.placeholders(in: value) == Self.placeholders(in: key),
                    "Placeholder mismatch for '\(key)' in \(language.rawValue): \(value)")
            if language == .english {
                #expect(value.range(of: #"[\u4E00-\u9FFF]"#, options: .regularExpression) == nil,
                        "Chinese text leaked into English for '\(key)': \(value)")
            }
            if language != .english,
               language != .simplifiedChinese,
               language != .traditionalChinese,
               key != "%@ · %ld" {
                #expect(value != english[key],
                        "Untranslated English copied for '\(key)' in \(language.rawValue)")
            }
            #expect(AppLocalization.string(key, locale: language.locale) == value)
        }
        #expect(table["允许脚本控制倍速"] == nil, "Removed key leaked in \(language.rawValue)")
    }

    @Test
    func concreteTranslationsResolveCorrectly() {
        #expect(AppLocalization.string("降噪", language: .english) == "Noise Cancellation")
        #expect(AppLocalization.string("锁屏番茄钟卡片", language: .english) == "Lock Screen Pomodoro Card")
        #expect(AppLocalization.string("连接", language: .arabic) == "اتصال")
        #expect(AppLocalization.string("锁屏 AI 任务状态", language: .traditionalChinese) == "鎖定畫面 AI 任務狀態")
        #expect(AppLocalization.format("播放倍速：%@", locale: Locale(identifier: "en"), ["1.5x"]) == "Playback Speed: 1.5x")
        #expect(AppLocalization.format("%@ · %ld", locale: Locale(identifier: "ja"), ["実行中", 2]) == "実行中 · 2")
    }

    private static func placeholders(in text: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: #"%(?:\d+\$)?(?:ld|lu|lld|llu|@|\d*\.?\d*[fd])"#) else {
            return []
        }
        return regex.matches(in: text, range: NSRange(text.startIndex..., in: text))
            .compactMap { Range($0.range, in: text).map { String(text[$0]) } }
    }

    private static func table(for language: AppLanguage) throws -> [String: String] {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Resources/Localization/\(language.rawValue).lproj/Localizable.strings")
        return try #require(NSDictionary(contentsOf: url) as? [String: String])
    }
}
