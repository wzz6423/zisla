import AppKit
import Foundation
import Testing
import ZislaCore
import ZislaKit

@testable import Zisla

struct ClipboardAssistantSavedContentLocalizationTests {
    private static let requiredKeys = [
        "随记与剪贴板匹配",
        "复制关键词时，检测随记和剪贴板中包含该文字的内容并复制结果",
        "匹配优先级",
        "同时命中随记和剪贴板历史时优先使用哪一项",
        "随记优先",
        "剪贴板优先",
        "来自随记",
        "来自剪贴板",
    ]

    private static let removedTextSnippetKeys = [
        "文本片段",
        "展开触发符",
        "新建文本片段",
        "还没有文本片段",
    ]

    @Test
    func everyLanguageTranslatesSavedContentMatchKeysWithoutEllipsisOrRemovedSnippetKeys() throws {
        #expect(AppLanguage.allCases.count == 17)
        let englishTable = try #require(Self.stringsTable(for: .english))

        for language in AppLanguage.allCases {
            let table = try #require(
                Self.stringsTable(for: language),
                "Unable to parse Localizable.strings for \(language.rawValue)"
            )
            for key in Self.requiredKeys {
                let value = try #require(table[key], "\(language.rawValue) is missing \(key)")
                #expect(!value.isEmpty, "\(language.rawValue) has empty translation for \(key)")
                #expect(!value.hasSuffix("…") && !value.hasSuffix("..."), "\(language.rawValue) trailing ellipsis in \(key)")
                #expect(AppLocalization.string(key, language: language) == value)
                if language != .simplifiedChinese && language != .traditionalChinese {
                    #expect(value != key, "\(language.rawValue) did not translate \(key)")
                }
                if language != .english {
                    #expect(value != englishTable[key], "\(language.rawValue) reused English fallback for \(key)")
                }
            }
            for removedKey in Self.removedTextSnippetKeys {
                #expect(table[removedKey] == nil, "\(language.rawValue) still contains removed key \(removedKey)")
            }
        }

        #expect(englishTable["随记与剪贴板匹配"] == "Quick Notes and Clipboard Match")
        #expect(englishTable["匹配优先级"] == "Match Priority")
        #expect(englishTable["随记优先"] == "Quick Notes First")
        #expect(englishTable["剪贴板优先"] == "Clipboard First")
        #expect(englishTable["来自随记"] == "From Quick Notes")
        #expect(englishTable["来自剪贴板"] == "From Clipboard")
    }

    @Test(arguments: AppLanguage.allCases)
    func settingsSearchFindsSavedContentMatchAndPriorityInEveryLanguage(language: AppLanguage) {
        let settings = FeatureSettings.default
        let priorityQuery = AppLocalization.string("匹配优先级", language: language)
        let priorityResults = SettingsSearchIndex.results(
            for: priorityQuery,
            settings: settings,
            locale: language.locale
        )
        #expect(priorityResults.contains {
            $0.section == .clipboardAssistant && $0.anchor == .row("匹配优先级")
        }, "Missing priority search hit in \(language.rawValue)")

        let kindQuery = AppLocalization.string("随记与剪贴板匹配", language: language)
        let kindResults = SettingsSearchIndex.results(
            for: kindQuery,
            settings: settings,
            locale: language.locale
        )
        #expect(kindResults.contains {
            $0.section == .clipboardAssistant && $0.anchor == .row("识别类型")
        }, "Missing kind search hit in \(language.rawValue)")
    }

    @Test
    @MainActor
    func detailTextAndDragTextRenderSavedContentMatchProperly() {
        let noteDetail = ClipboardAssistantDetail.savedContentMatch(source: .quickNotes, label: "Billing")
        #expect(
            ClipboardAssistantToastView.detailText(noteDetail, locale: AppLanguage.english.locale)
                == "From Quick Notes · Billing"
        )
        #expect(
            ClipboardAssistantToastView.detailText(noteDetail, locale: AppLanguage.simplifiedChinese.locale)
                == "来自随记 · Billing"
        )

        let clipboardDetail = ClipboardAssistantDetail.savedContentMatch(source: .clipboardHistory, label: nil)
        #expect(
            ClipboardAssistantToastView.detailText(clipboardDetail, locale: AppLanguage.english.locale)
                == "From Clipboard"
        )

        let detection = ClipboardAssistantDetector.savedContentMatchDetection(
            for: "tax",
            match: .init(source: .quickNotes, content: "Company tax ID: 12345", label: "Billing")
        )
        #expect(ClipboardAssistantToastView.dragText(for: detection) == "Company tax ID: 12345")
    }

    @Test
    @MainActor
    func appModelLookupGateAndSelfCopySuppressionPreventReTriggerLoop() throws {
        let allKinds = Set(ClipboardAssistantKind.allCases)
        #expect(AppModel.shouldLookupSavedContent(for: nil, enabledKinds: allKinds))
        #expect(AppModel.shouldLookupSavedContent(
            for: ClipboardAssistantDetection(kind: .text, title: "hello"),
            enabledKinds: allKinds
        ))
        #expect(AppModel.shouldLookupSavedContent(
            for: ClipboardAssistantDetection(kind: .nonSystemLanguageText, title: "hello"),
            enabledKinds: allKinds
        ))
        #expect(!AppModel.shouldLookupSavedContent(
            for: ClipboardAssistantDetection(kind: .url, title: "https://example.com"),
            enabledKinds: allKinds
        ))
        #expect(!AppModel.shouldLookupSavedContent(
            for: ClipboardAssistantDetection(kind: .math, title: "2 + 2 = 4"),
            enabledKinds: allKinds
        ))

        var disabledKinds = allKinds
        disabledKinds.remove(.savedContentMatch)
        #expect(!AppModel.shouldLookupSavedContent(for: nil, enabledKinds: disabledKinds))

        let pasteboard = NSPasteboard(name: .init("dev.wzz.zisla.tests.saved-content-suppress.\(UUID().uuidString)"))
        defer { pasteboard.releaseGlobally() }

        var suppressedChangeCount: Int?
        #expect(AppModel.writeClipboardAssistantText(
            "Matched full snippet",
            to: pasteboard,
            suppressedChangeCount: &suppressedChangeCount
        ))
        #expect(ClipboardHistoryPasteboard.readContent(from: pasteboard) == .text("Matched full snippet"))
        #expect(suppressedChangeCount == pasteboard.changeCount)
        #expect(AppModel.isAssistantPresentationSuppressed(
            changeCount: pasteboard.changeCount,
            suppressedChangeCount: suppressedChangeCount
        ))

        // A subsequent user copy advances changeCount and is no longer suppressed.
        #expect(ClipboardHistoryPasteboard.write(.text("next user keyword"), to: pasteboard))
        #expect(!AppModel.isAssistantPresentationSuppressed(
            changeCount: pasteboard.changeCount,
            suppressedChangeCount: suppressedChangeCount
        ))
    }

    private static func stringsTable(for language: AppLanguage) -> [String: String]? {
        let packageRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let url = packageRoot
            .appendingPathComponent("Resources/Localization/\(language.rawValue).lproj/Localizable.strings")
        return NSDictionary(contentsOf: url) as? [String: String]
    }
}
