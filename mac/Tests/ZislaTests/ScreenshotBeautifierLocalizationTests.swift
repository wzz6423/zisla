import Foundation
import Testing
import ZislaCore

@testable import Zisla

struct ScreenshotBeautifierLocalizationTests {
    @Test
    func everyLanguageTranslatesDeviceFrameKeysWithMatchingPlaceholders() throws {
        let keys = try Self.beautifierLocalizationKeys()
        #expect(keys.count >= 20, "Key scan missed device-frame strings; found \(keys.count)")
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

        #expect(AppLocalization.string("套壳", language: .english) == "Frame")
        #expect(AppLocalization.string("套壳", language: .arabic) == "إطار")
        #expect(AppLocalization.string("关闭套壳", language: .english) == "Turn Off Frame")
        #expect(AppLocalization.string("关闭套壳", language: .arabic) == "إيقاف الإطار")
        for language in AppLanguage.allCases {
            let table = try #require(Self.stringsTable(for: language))
            #expect(table["开启 Mac 套壳"] == nil, "Legacy toggle key should be removed from \(language.rawValue)")
        }
        #expect(AppLocalization.string("深空黑", language: .japanese) == "スペースブラック")
        #expect(AppLocalization.string("银色", language: .german) == "Silber")
        #expect(AppLocalization.string("午夜色", language: .french) == "Minuit")
        #expect(AppLocalization.string("星光色", language: .italian) == "Galassia")
        #expect(AppLocalization.string("天蓝色", language: .english) == "Sky Blue")
        #expect(AppLocalization.string("桃粉色", language: .english) == "Blush")
        #expect(AppLocalization.string("柑橘黄", language: .english) == "Citrus")
        #expect(AppLocalization.string("靛蓝色", language: .english) == "Indigo")
        #expect(AppLocalization.string("MacBook Pro 灵动岛", language: .english) == "MacBook Pro (Island)")
        #expect(AppLocalization.string("渐变", language: .korean) == "그라디언트")
        #expect(AppLocalization.string("素瓷", language: .traditionalChinese) == "素瓷")
        #expect(AppLocalization.format("输出尺寸 %ld × %ld", locale: AppLanguage.english.locale, [1200, 800]) == "Output 1,200 × 800")
        #expect(ScreenshotToolbarLayout.showsControlTitles(for: .simplifiedChinese))
    }

    @Test
    func beautifierKeysHaveNoDuplicatesAcrossAllLocales() throws {
        let keys = try Self.beautifierLocalizationKeys()
        let keyPattern = try NSRegularExpression(pattern: #"^\s*"((?:[^"\\]|\\.)*)"\s*="#, options: [.anchorsMatchLines])
        for language in AppLanguage.allCases {
            let url = Self.localizationURL
                .appendingPathComponent("\(language.rawValue).lproj", isDirectory: true)
                .appendingPathComponent("Localizable.strings")
            let content = try String(contentsOf: url, encoding: .utf8)
            var counts: [String: Int] = [:]
            for match in keyPattern.matches(in: content, range: NSRange(content.startIndex..., in: content)) {
                guard let range = Range(match.range(at: 1), in: content) else { continue }
                let key = String(content[range])
                counts[key, default: 0] += 1
            }
            for key in keys {
                #expect(counts[key] == 1, "Expected exactly 1 entry for '\(key)' in \(language.rawValue), got \(counts[key] ?? 0)")
            }
        }
    }

    private static let indirectKeys = ScreenshotMacDeviceModel.allCases.compactMap(\.titleKey)
        + ScreenshotBeautifierGradientPreset.allCases.map(\.titleKey)
        + ScreenshotMacDeviceFinish.allCases.map(\.titleKey)
        + ["已开启", "已关闭"]

    private static func beautifierLocalizationKeys() throws -> [String] {
        let pattern = try NSRegularExpression(
            pattern: #"(?:AppLocalization\.text|AppLocalizedText|AppLocalizedFormatText)\("((?:[^"\\]|\\.)*)""#
        )
        let titleKeyPattern = try NSRegularExpression(pattern: #"titleKey:\s*"((?:[^"\\]|\\.)*)""#)
        let returnKeyPattern = try NSRegularExpression(pattern: #"case \.(?:transparent|solid|gradient):\s*"((?:[^"\\]|\\.)*)""#)
        var keys = Set(indirectKeys)

        let controlsSource = try String(
            contentsOf: sourcesURL.appendingPathComponent("Zisla/ScreenshotBeautifierControls.swift"),
            encoding: .utf8
        )
        for regex in [pattern, titleKeyPattern, returnKeyPattern] {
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
