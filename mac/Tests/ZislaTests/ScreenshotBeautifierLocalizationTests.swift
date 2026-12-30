import Foundation
import Testing
import ZislaCore

@testable import Zisla

struct ScreenshotBeautifierLocalizationTests {
    @Test
    func everyLanguageTranslatesBeautifierKeysWithMatchingPlaceholders() throws {
        let keys = try Self.beautifierLocalizationKeys()
        #expect(keys.count >= 25, "Key scan missed beautifier strings; found \(keys.count)")
        #expect(AppLanguage.allCases.count == 17)

        for language in AppLanguage.allCases {
            let table = try #require(
                Self.stringsTable(for: language),
                "Unable to parse Localizable.strings for \(language.rawValue)"
            )
            for key in keys {
                let value = try #require(table[key], "Missing \(language.rawValue) translation for '\(key)'")
                #expect(!value.isEmpty)
                #expect(
                    Self.placeholders(in: value) == Self.placeholders(in: key),
                    "Placeholder mismatch for '\(key)' in \(language.rawValue): \(value)"
                )
                #expect(AppLocalization.string(key, language: language) == value)
            }
        }

        #expect(AppLocalization.string("美化", language: .english) == "Beautify")
        #expect(AppLocalization.string("美化", language: .arabic) == "تجميل")
        #expect(AppLocalization.string("窗口标题栏", language: .japanese) == "ウィンドウタイトルバー")
        #expect(AppLocalization.string("桌面壁纸", language: .korean) == "데스크톱 배경화면")
        #expect(AppLocalization.string("边距", language: .german) == "Innenabstand")
        #expect(AppLocalization.string("内描边", language: .french) == "Bordure interne")
        #expect(AppLocalization.string("素瓷", language: .traditionalChinese) == "素瓷")
        #expect(AppLocalization.string("动态或航拍壁纸暂不支持直接读取，请选择静态图片", language: .english) == "Dynamic or aerial wallpapers cannot be read directly. Choose a static image.")
        #expect(AppLocalization.format("输出尺寸 %ld × %ld", locale: AppLanguage.english.locale, [1200, 800]) == "Output 1,200 × 800")
        #expect(ScreenshotToolbarLayout.showsControlTitles(for: .simplifiedChinese))
    }

    private static let indirectKeys = ScreenshotBeautifierGradientPreset.allCases.map(\.titleKey)
        + ScreenshotBeautifierWindowChromeStyle.allCases.map(\.titleKey)
        + ["自动", "背景图片无效或不受支持，已回退默认背景", "无法读取桌面壁纸", "动态或航拍壁纸暂不支持直接读取，请选择静态图片", "已开启", "已关闭"]

    private static func beautifierLocalizationKeys() throws -> [String] {
        let pattern = try NSRegularExpression(
            pattern: #"(?:AppLocalization\.text|AppLocalizedText|AppLocalizedFormatText)\("((?:[^"\\]|\\.)*)""#
        )
        let titleKeyPattern = try NSRegularExpression(pattern: #"titleKey:\s*"((?:[^"\\]|\\.)*)""#)
        var keys = Set(indirectKeys)

        let controlsSource = try String(
            contentsOf: sourcesURL.appendingPathComponent("Zisla/ScreenshotBeautifierControls.swift"),
            encoding: .utf8
        )
        for regex in [pattern, titleKeyPattern] {
            for match in regex.matches(in: controlsSource, range: NSRange(controlsSource.startIndex..., in: controlsSource)) {
                guard let range = Range(match.range(at: 1), in: controlsSource) else { continue }
                keys.insert(String(controlsSource[range]))
            }
        }

        let editorSource = try String(
            contentsOf: sourcesURL.appendingPathComponent("Zisla/ScreenshotEditorView.swift"),
            encoding: .utf8
        )
        let buttonStart = try #require(editorSource.range(of: "private func beautifierButton"))
        let buttonSlice = String(editorSource[buttonStart.lowerBound...].prefix(900))
        for match in pattern.matches(in: buttonSlice, range: NSRange(buttonSlice.startIndex..., in: buttonSlice)) {
            guard let range = Range(match.range(at: 1), in: buttonSlice) else { continue }
            keys.insert(String(buttonSlice[range]))
        }
        return keys.sorted()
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

    private static var sourcesURL: URL {
        packageRootURL.appendingPathComponent("Sources", isDirectory: true)
    }

    private static var localizationURL: URL {
        packageRootURL
            .appendingPathComponent("Resources", isDirectory: true)
            .appendingPathComponent("Localization", isDirectory: true)
    }

    private static var packageRootURL: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }
}
