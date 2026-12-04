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
            "ApplicationLock.swift", "ApplicationLockSettingsView.swift",
        ].map {
            try String(contentsOf: macRoot.appendingPathComponent("Sources/Zisla/" + $0), encoding: .utf8)
        }.joined(separator: "\n")
        let pattern = try NSRegularExpression(pattern: #""([^"\n]*\p{Han}[^"\n]*)""#)
        let literals = pattern.matches(in: source, range: NSRange(source.startIndex..., in: source)).compactMap {
            Range($0.range(at: 1), in: source).map { String(source[$0]) }
        }
        let keys = Set(literals).union([
            SettingsSection.deviceAuthentication.title, SettingsSection.deviceAuthentication.subtitle,
            SettingsSearchIndex.deviceAuthenticationEnableTitle, "锁定 Zisla 内容", "立即锁定", "人脸识别",
            "锁定后，从 Zisla 菜单栏图标解锁。",
            "锁定后隐藏灵动岛、桌面固定、快捷操作、侧翼通知、便签、随记编辑器和设置，由 macOS 验证解锁。",
            "按随机提示转头、闭眼和睁眼。通过本机活体校验后，macOS 仍会验证身份。",
        ])
        #expect(keys.isSuperset(of: ["应用锁", "系统验证", "添加应用", "验证方式", "取消加锁"]))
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
        let matches = result.filter { $0.section == .features && $0.anchor == .row("启用 Zisla 内容锁") }
        let match = try #require(matches.first)
        #expect(matches.count == 1)
        if query != "密码" { #expect(result.first == match) }

        let input = SettingsInput()
        input.settingsQuery = query
        input.select(match.section, searchTarget: match.anchor)
        #expect(input.selection == .features)
        #expect(input.searchTarget == .row("启用 Zisla 内容锁"))
        #expect(!input.isSearching)
    }

    @Test(arguments: AppLanguage.allCases) @MainActor
    func deviceLockSettingsCanBeFoundInEveryLanguage(language: AppLanguage) {
        let enableKey = "启用 Zisla 内容锁"
        let settings = FeatureSettings.default
        for key in ["Zisla 内容锁", "人脸识别", "立即锁定"] {
            let query = AppLocalization.string(key, language: language)
            let result = SettingsSearchIndex.results(for: query, settings: settings, locale: language.locale, displayCount: 1)
            #expect(result.first?.section == .features)
            #expect(result.first?.anchor == .row(enableKey))
        }

        let destinations: [(String, SettingsSection, SettingsSearchAnchor)] = [
            (enableKey, .features, .row(enableKey)),
            ("Zisla 内容锁", .deviceAuthentication, .group("锁定与解锁")),
            ("人脸识别", .deviceAuthentication, .row("摄像头校验")),
            ("立即锁定", .deviceAuthentication, .row("锁定 Zisla 内容")),
        ]
        for (key, section, anchor) in destinations {
            let query = AppLocalization.string(key, language: language)
            let result = SettingsSearchIndex.results(for: query, settings: settings, locale: language.locale, displayCount: 1,
                                                     deviceAuthenticationEnabled: true)
            #expect(result.first?.section == section)
            #expect(result.first?.anchor == anchor)
        }
    }

    @Test
    func faceRemovalRemainsSearchableWhenTheLockIsOff() {
        let settings = FeatureSettings.default
        let locale = AppLanguage.english.locale
        let deleteMatches = SettingsSearchIndex.results(for: "Remove Face Enrollment", settings: settings, locale: locale,
                                                        displayCount: 1, deviceAuthenticationFaceEnrolled: true)
        #expect(deleteMatches.first?.section == .deviceAuthentication)
        #expect(deleteMatches.first?.anchor == .row("摄像头校验"))
        let lockMatches = SettingsSearchIndex.results(for: "Lock Now", settings: settings, locale: locale,
                                                      displayCount: 1, deviceAuthenticationFaceEnrolled: true)
        #expect(lockMatches.first?.section == .features)
        #expect(lockMatches.first?.anchor == .row("启用 Zisla 内容锁"))
    }
}
