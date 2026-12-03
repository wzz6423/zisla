import Foundation
import Testing
import ZislaCore

@testable import Zisla

struct DeviceAuthenticationLocalizationTests {
    @Test
    func allLocalesProvideTheContentLockStringsAndCameraPermissionReason() throws {
        let macRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let source = try [
            "DeviceAuthenticationLock.swift", "DeviceAuthenticationView.swift",
            "DeviceFaceCamera.swift", "DeviceFaceChallenge.swift",
        ].map {
            try String(contentsOf: macRoot.appendingPathComponent("Sources/Zisla/" + $0), encoding: .utf8)
        }.joined(separator: "\n")
        let pattern = try NSRegularExpression(pattern: #""([^"\n]*\p{Han}[^"\n]*)""#)
        let literals = pattern.matches(in: source, range: NSRange(source.startIndex..., in: source)).compactMap {
            Range($0.range(at: 1), in: source).map { String(source[$0]) }
        }
        let keys = Set(literals).union([
            "Zisla 内容锁", "启用 Zisla 内容锁", "锁定 Zisla 内容", "立即锁定",
            "打开设置", "人脸识别", "启用后，可以登记本机人脸。点「立即锁定」，再用 Zisla 菜单栏图标解锁。",
            "隐藏灵动岛、桌面固定、快捷操作、侧翼通知、便签、随记编辑器和设置，由 macOS 验证解锁。",
            "本机比对不同角度的人脸。通过后仍由 macOS 验证。",
        ])
        #expect(keys.count == 34)
        #expect(AppLanguage.allCases.count == 17)
        let englishTable = macRoot.appendingPathComponent("Resources/Localization/en.lproj/InfoPlist.strings")
        let englishPermission = try #require(NSDictionary(contentsOf: englishTable)?["NSCameraUsageDescription"] as? String)
        #expect(englishPermission.contains("face enrollment or verification"))
        for language in AppLanguage.allCases {
            let folder = macRoot.appendingPathComponent("Resources/Localization/\(language.rawValue).lproj")
            let table = try #require(NSDictionary(contentsOf: folder.appendingPathComponent("Localizable.strings")) as? [String: String])
            let permissions = try #require(
                NSDictionary(contentsOf: folder.appendingPathComponent("InfoPlist.strings")) as? [String: String]
            )
            let cameraReason = try #require(permissions["NSCameraUsageDescription"])
            #expect(!cameraReason.isEmpty)
            if language != .english { #expect(cameraReason != englishPermission) }
            for key in keys {
                let translation = try #require(table[key], "Missing \(key) in \(language.rawValue)")
                #expect(!translation.isEmpty)
                #expect(AppLocalization.string(key, language: language) == translation)
                if language != .simplifiedChinese && !(language == .traditionalChinese && key == "取消") {
                    #expect(translation != key)
                }
                if language != .english && language != .simplifiedChinese {
                    #expect(translation != AppLocalization.string(key, language: .english))
                }
            }
        }
    }

    @Test(arguments: ["内容锁", "解锁", "人脸识别", "面部识别", "Touch ID", "密码", "Face Unlock"]) @MainActor
    func commonSearchTermsFindTheEnableSwitchWithDefaultSettings(query: String) throws {
        let locale = AppLanguage.simplifiedChinese.locale
        let settings = FeatureSettings(lockScreenInfoEnabled: false)
        let result = SettingsSearchIndex.results(for: query, settings: settings, locale: locale, displayCount: 1)
        let matches = result.filter { $0.section == .notifications && $0.anchor == .row("启用 Zisla 内容锁") }
        let match = try #require(matches.first)
        #expect(matches.count == 1)
        if query != "密码" { #expect(result.first == match) }

        let input = SettingsInput()
        input.settingsQuery = query
        input.select(match.section, searchTarget: match.anchor)
        #expect(input.selection == .notifications)
        #expect(input.searchTarget == .row("启用 Zisla 内容锁"))
        #expect(!input.isSearching)
    }

    @Test(arguments: AppLanguage.allCases) @MainActor
    func deviceLockSettingsCanBeFoundInEveryLanguage(language: AppLanguage) {
        for key in ["Zisla 内容锁", "人脸识别"] {
            let query = AppLocalization.string(key, language: language)
            let result = SettingsSearchIndex.results(for: query, settings: .default, locale: language.locale, displayCount: 1)
            #expect(result.first?.section == .notifications)
            let title = AppLocalization.string("启用 Zisla 内容锁", language: language)
            #expect(result.first?.anchor.localized(locale: language.locale) == .row(title))
        }
    }
}
