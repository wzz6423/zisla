import Foundation
import Testing
import ZislaCore
import ZislaKit

@testable import Zisla

struct SystemAVLocalizationTests {
    @Test
    func everyLanguageTranslatesSystemAVControlsAndAlerts() throws {
        let macRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let literal = try NSRegularExpression(pattern: #""([^"\n]*\p{Han}[^"\n]*)""#)
        let existingKeys: Set = ["已开启", "已关闭", "音量", "取消静音", "静音", "快捷键", "打开设置", "重试"]
        var keys: Set = ["系统音视频设置", "调节系统音量和亮度，管理摄像头和麦克风提醒。",
                         "应用音量", "调整未生效", "麦克风已取消静音", OnboardingPermissionID.systemAudio.titleKey]
        for name in ["Zisla/SystemAVControlsView.swift", "Zisla/SystemAVControls.swift",
                     "Zisla/SystemAVHUDPresenter.swift", "ZislaCore/SystemAVControlSettings.swift"] {
            let source = try String(contentsOf: macRoot.appendingPathComponent("Sources/\(name)"), encoding: .utf8)
            for match in literal.matches(in: source, range: NSRange(source.startIndex..., in: source)) {
                if let range = Range(match.range(at: 1), in: source) { keys.insert(String(source[range])) }
            }
        }
        keys.subtract(existingKeys)
        let languages = AppLanguage.allCases
        #expect(languages.count == 17)
        for language in languages {
            let path = "Resources/Localization/\(language.rawValue).lproj/Localizable.strings"
            let table = try #require(NSDictionary(contentsOf: macRoot.appendingPathComponent(path)) as? [String: String])
            for key in keys {
                let value = try #require(table[key], "Missing \(key) in \(language.rawValue)")
                #expect(!value.isEmpty)
                if language != .simplifiedChinese,
                   key != "使用中" || ![AppLanguage.traditionalChinese, .japanese].contains(language) {
                    #expect(value != key)
                }
                #expect(AppLocalization.string(key, locale: language.locale) == value)
            }
        }
        #expect(AppLocalization.string(SystemAVUsage.camera.title, locale: AppLanguage.english.locale) == "Camera in Use")
        #expect(AppLocalization.string("使用中", locale: AppLanguage.english.locale) == "In Use")
        #expect(AppLocalization.string(SystemAVHUDStyle.compactExpanded.titleKey, locale: Locale(identifier: "ar")) == "موسّع بإيجاز")
    }
}
