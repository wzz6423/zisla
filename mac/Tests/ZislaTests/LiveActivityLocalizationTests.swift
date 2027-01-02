import Foundation
import Testing
import ZislaCore
import ZislaKit
@testable import Zisla

struct LiveActivityLocalizationTests {
    private static let acronymKeysAllowedSameAsSource: Set<String> = ["AI"]
    private static let sharedTradSimplifiedKeys: Set<String> = ["效率", "工具", "版本"]
    private static let latinAndEnglishLikeAcronymLocales: Set<AppLanguage> = [
        .english, .indonesian, .japanese, .korean, .dutch, .thai, .vietnamese, .traditionalChinese, .simplifiedChinese,
    ]

    private static let newKeys: [String] = [
        "AI",
        "效率",
        "开发",
        "媒体",
        "系统",
        "工具",
        "全部分类",
        "插件分类",
        "详情",
        "标签",
        "能力声明",
        "插件 ID",
        "版本",
        "开源许可",
        "本机安装",
        "已启用",
        "未启用",
        "已安装",
        "未安装",
        "实时活动",
        "让外部脚本和本地工具将实时进度与状态推送到灵动岛。",
        "本机 HTTP 接口",
        "仅监听 127.0.0.1，需携带访问令牌（默认关闭）。",
        "接入方式",
        "实时活动 SDK",
        "Unix 套接字路径",
        "无法切换本机 HTTP 服务状态。",
        "访问令牌",
        "显示",
        "隐藏",
        "轮换令牌",
        "已轮换",
        "无法轮换访问令牌。",
        "命令行示例",
        "HTTP 示例",
        "复制",
        "已复制",
        "关闭",
        "打开设置",
        "试用",
        "删除",
        "访问插件",
        "查看源码",
        "开源许可 %@",
    ]

    @Test(arguments: AppLanguage.allCases)
    func everyLanguageTranslatesLiveActivityAndMarketplaceKeys(language: AppLanguage) throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let url = root.appendingPathComponent("Resources/Localization/\(language.rawValue).lproj/Localizable.strings")
        let table = try #require(NSDictionary(contentsOf: url) as? [String: String])

        for key in Self.newKeys {
            let localized = AppLocalization.string(key, language: language)
            #expect(!localized.isEmpty, "\(language) empty for \(key)")
            #expect(table[key] == localized, "\(language) missing \(key)")

            let expectedPlaceholders = key.matches(of: /%(?:\d+\$)?(?:@|ld|\.\d+f)/).map { String($0.0) }
            let actualPlaceholders = localized.matches(of: /%(?:\d+\$)?(?:@|ld|\.\d+f)/).map { String($0.0) }
            #expect(actualPlaceholders == expectedPlaceholders, "\(language) placeholder mismatch for \(key): \(localized)")

            if language != .simplifiedChinese {
                let allowsSame = (Self.acronymKeysAllowedSameAsSource.contains(key)
                    && Self.latinAndEnglishLikeAcronymLocales.contains(language))
                    || (language == .traditionalChinese && Self.sharedTradSimplifiedKeys.contains(key))
                if !allowsSame {
                    #expect(localized != key, "Missing \(language) translation for \(key)")
                }
            }
        }

        // Verify concrete non-Chinese sample rendering by locale.
        if language == .english {
            #expect(AppLocalization.string("实时活动", language: language) == "Live Activity")
            #expect(AppLocalization.string("全部分类", language: language) == "All Categories")
            #expect(AppLocalization.string("已轮换", language: language) == "Rotated")
        } else if language == .arabic {
            #expect(AppLocalization.string("实时活动", language: language) == "النشاط المباشر")
            #expect(AppLocalization.string("已轮换", language: language) == "تم التدوير")
        }
    }
}
