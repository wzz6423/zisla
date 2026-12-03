import Foundation
import Testing
import ZislaCore

struct ShelfDropPresetLocalizationTests {
    @Test(arguments: AppLanguage.allCases)
    func settingsDestinationsAndResultsRenderWithTheRightPlaceholders(language: AppLanguage) throws {
        let resource = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Resources/Localization/\(language.rawValue).lproj/Localizable.strings")
        let table = try #require(try PropertyListSerialization.propertyList(from: Data(contentsOf: resource), format: nil) as? [String: String])
        for key in [
            "其他", "清空中转站", "清空中转站？", "将删除中转站中的全部条目，包括暂存截图和便签。Finder 中的原文件会保留。",
            "投放预设", "把文件拖到预设，或选中中转站的文件后点按预设", "添加投放预设", "编辑投放预设",
            "复制到文件夹", "选择目标文件夹", "修改", "未选择", "请重新为“%@”选择目标文件夹", "拖入文件以运行“%@”",
            "%@：已保存 %ld 个文件", "%@：已保存 %ld 个文件，%ld 项失败。%@", "%@：已取消，已保存 %ld 个文件",
            "移动到文件夹", "移到废纸篓", "缩放图片", "转换音频格式", "局域网快传", "最长边（像素）",
            "将所选原文件移到废纸篓？", "原文件将移到废纸篓。可以在 Finder 中还原。",
            "%@：已处理 %ld 个文件", "%@：已处理 %ld 个文件，%ld 项失败。%@", "%@：已取消，已处理 %ld 个文件",
            "请先在“其他”中开启局域网快传", "移动和废纸篓仅支持原文件",
        ] {
            let value = try #require(table[key], "Missing \(language.rawValue) translation for \(key)")
            #expect(!value.isEmpty)
            #expect(value.matches(of: /%@|%ld/).map(\.output) == key.matches(of: /%@|%ld/).map(\.output))
            if language != .simplifiedChinese && language != .traditionalChinese { #expect(value != key) }
            #expect(AppLocalization.string(key, language: language) == value)
        }
    }
}
