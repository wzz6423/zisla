import Foundation
import Testing
import ZislaCore

struct CommandPaletteLocalizationTests {
    @Test
    func everyLanguageDefinesAndRendersTheCommandPaletteKeys() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let filenames = [
            "Zisla/CommandPaletteController.swift",
            "Zisla/CommandPaletteCatalog.swift",
            "Zisla/CommandPaletteWindow.swift",
            "Zisla/SettingsView.swift",
            "ZislaKit/AppleShortcutService.swift",
        ]
        let sources = try filenames.map {
            try String(contentsOf: root.appendingPathComponent("Sources/" + $0), encoding: .utf8)
        }.joined()
        let keys = [
            "命令面板", "命令面板快捷键", "请录制包含 ⌘、⌃ 或 ⌥ 的组合键", "搜索命令", "没有匹配的命令",
            "命令正在运行", "正在读取 Apple 快捷指令", "输入 AI 提示词", "提示词最多 %ld 个字符",
            "运行", "返回", "Apple 快捷指令", "无法读取 Apple 快捷指令", "无法运行 Apple 快捷指令",
            "快捷指令已完成", "此 AI CLI 登录档案已不可用", "开关", "随记编辑器",
        ]
        #expect(AppLanguage.allCases.count == 17)
        for language in AppLanguage.allCases {
            let url = root.appendingPathComponent("Resources/Localization/\(language.rawValue).lproj/Localizable.strings")
            let translations = try #require(NSDictionary(contentsOf: url) as? [String: String])
            for key in keys {
                #expect(sources.contains("\"\(key)\""))
                let translation = try #require(translations[key], "\(language.rawValue) missing \(key)")
                #expect(!translation.isEmpty)
                #expect(translation.components(separatedBy: "%ld").count == key.components(separatedBy: "%ld").count)
                #expect(AppLocalization.string(key, language: language) == translation)
            }
        }
        #expect(AppLocalization.string("命令面板", language: .english) == "Command Palette")
        #expect(AppLocalization.string("命令面板", language: .arabic) == "لوحة الأوامر")
        #expect(AppLocalization.string("Apple 快捷指令", language: .traditionalChinese) == "Apple 捷徑")
    }
}
