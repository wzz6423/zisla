import Foundation
import Testing
import ZislaCore
@testable import Zisla

struct ShelfLANTransferLocalizationTests {
    @Test func everyLanguageDefinesTheSettingsAndRuntimeCopy() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let source = try ["ShelfLANTransfer.swift", "ShelfModuleView.swift", "SettingsView.swift", "SettingsSearch.swift"].map {
            try String(contentsOf: root.appendingPathComponent("Sources/Zisla/" + $0), encoding: .utf8)
        }.joined(separator: "\n")
        let keys = [
            "局域网快传", "在中转站为所选文件生成一次性下载链接", "请将 Mac 连接到有 IPv4 地址的 Wi-Fi 或以太网",
            "快传失败，请检查局域网连接和防火墙后重试", "请选择文件、文件夹或暂存截图", "请在可信的同一局域网上使用。文件通过未加密的 HTTP 传输。",
            "正在准备快传", "在同一局域网扫码或打开链接。链接使用一次，10 分钟后失效。", "复制链接",
            "快传链接已使用", "快传链接已过期", "开始分享", "下载文件"
        ]
        #expect(AppLanguage.allCases.count == 17)
        for key in keys { #expect(source.contains("\"\(key)\"")) }
        for language in AppLanguage.allCases {
            let file = root.appendingPathComponent("Resources/Localization/\(language.rawValue).lproj/Localizable.strings")
            let table = try #require(PropertyListSerialization.propertyList(from: Data(contentsOf: file), format: nil) as? [String: String])
            for key in keys {
                let translation = try #require(table[key], "Missing \(language.rawValue) translation for \(key)")
                #expect(!translation.isEmpty)
                #expect(AppLocalization.string(key, language: language) == translation)
                if language != .simplifiedChinese { #expect(translation != key) }
                if language != .english { #expect(translation != AppLocalization.string(key, language: .english)) }
            }
        }
    }
}
