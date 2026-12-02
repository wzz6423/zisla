import Foundation
import Testing
import ZislaCore
@testable import Zisla

struct TextSnippetLocalizationTests {
    @Test
    func snippetInterfaceUsesAuthoredTranslationsInAllLanguages() throws {
        let mac = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let expression = try NSRegularExpression(
            pattern: #"(?:AppLocalized(?:Format)?Text|AppLocalization\.(?:text|string))\("([^"]+)""#
        )
        let files = ["TextSnippetSettingsView.swift", "TextSnippetPicker.swift"]
        var keys: Set<String> = [
            "文本片段", "在本机保存和插入常用文本", "请填写名称和文本", "短码已存在",
            "短码必须为 1 到 32 个英文字母、数字、连字符或下划线",
        ]
        for file in files {
            let url = mac.appending(path: "Sources/Zisla/\(file)")
            let source = try String(contentsOf: url, encoding: .utf8)
            for match in expression.matches(in: source, range: NSRange(source.startIndex..., in: source)) {
                let range = try #require(Range(match.range(at: 1), in: source))
                keys.insert(String(source[range]))
            }
        }
        #expect(keys.count >= 24)
        #expect(AppLanguage.allCases.count == 17)
        for language in AppLanguage.allCases {
            let url = mac.appending(path: "Resources/Localization/\(language.rawValue).lproj/Localizable.strings")
            let table = try #require(NSDictionary(contentsOf: url) as? [String: String])
            for key in keys {
                let value = try #require(table[key], "\(language.rawValue) lacks \(key)")
                #expect(!value.isEmpty)
                #expect(value.components(separatedBy: "%@").count == key.components(separatedBy: "%@").count)
                #expect(AppLocalization.string(key, language: language) == value)
            }
        }
        #expect(AppLocalization.string("文本片段", language: .english) == "Text Snippets")
        #expect(AppLocalization.string("文本片段", language: .arabic) == "مقتطفات النص")
    }
}

extension TextSnippetLocalizationTests {
    @Test
    func snippetInputNeverRequiresReadingTheClipboardOrWholeField() throws {
        let mac = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let files = [
            "Zisla/TextSnippetPicker.swift", "ZislaKit/TextSnippetInput.swift", "ZislaKit/TextSnippetExpansionMonitor.swift",
        ]
        for file in files {
            let source = try String(contentsOf: mac.appending(path: "Sources/\(file)"), encoding: .utf8)
            for api in ["NSPasteboard", "ClipboardHistoryPasteboard", "kAXValueAttribute", ".deliver(", ".post("] {
                #expect(!source.contains(api), "\(file) uses \(api)")
            }
        }
    }
}
