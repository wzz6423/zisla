import AppKit
import Foundation
import SwiftUI
import Testing
import ZislaCore
import ZislaKit

@testable import Zisla

/// Missing catalog entries silently fall back to Chinese, so validate every language table.
struct ClipboardAssistantLocalizationTests {
    private static let keys = ["应用程序", "打开应用", "无法打开应用"]

    @Test
    func everyLanguageTranslatesAssistantAppKeys() throws {
        for language in AppLanguage.allCases {
            let table = try #require(
                Self.stringsTable(for: language),
                "无法解析 \(language.rawValue) 的 Localizable.strings"
            )
            for key in Self.keys {
                let value = try #require(table[key], "\(language.rawValue) 缺少「\(key)」")
                #expect(!value.isEmpty, "\(language.rawValue) 的「\(key)」为空")
            }
        }
    }

    @Test
    func nonChineseTableProvidesConcreteTranslations() throws {
        let english = try #require(Self.stringsTable(for: .english))
        #expect(english["应用程序"] == "Applications")
        #expect(english["打开应用"] == "Open App")
    }

    @Test
    func quickActionsNameAndFolderActionTranslateEveryLanguage() throws {
        let detailKey = "复制、浏览器下载或 AirDrop 接收完成后显示下一步操作"

        #expect(AppLanguage.allCases.count == 17)
        for language in AppLanguage.allCases {
            let table = try #require(
                Self.stringsTable(for: language),
                "无法解析 \(language.rawValue) 的 Localizable.strings"
            )
            for key in ["快捷操作", detailKey, "打开文件夹"] {
                let value = try #require(table[key], "\(language.rawValue) 缺少「\(key)」")
                #expect(!value.isEmpty, "\(language.rawValue) 的「\(key)」为空")
                #expect(AppLocalization.string(key, language: language) == value)
                if language != .simplifiedChinese && language != .traditionalChinese {
                    #expect(value != key, "\(language.rawValue) 未翻译「\(key)」")
                }
            }
            #expect(table["复制助手"] == nil)
            #expect(table["复制后弹出识别结果和下一步操作"] == nil)
        }

        let english = try #require(Self.stringsTable(for: .english))
        #expect(english["快捷操作"] == "Quick Actions")
        #expect(english["打开文件夹"] == "Open Folder")
    }

    @Test
    func yuanbaoSearchMenuLabelTranslatesEveryLanguage() throws {
        let key = ClipboardAssistantSearchEngine.yuanbao.displayName
        #expect(key == "元宝搜索")
        for language in AppLanguage.allCases {
            let table = try #require(Self.stringsTable(for: language))
            let value = try #require(table[key], "\(language.rawValue) is missing \(key)")
            #expect(!value.isEmpty)
            #expect(AppLocalization.string(key, language: language) == value)
            if language != .simplifiedChinese {
                #expect(value != key)
            }
        }
        #expect(AppLocalization.string(key, language: .english) == "Yuanbao Search")
        #expect(AppLocalization.string(key, language: .traditionalChinese) == "元寶搜尋")
    }

    @Test
    func saveFileLocationSettingTranslatesEveryLanguage() throws {
        let key = "每次保存文件时选择位置"
        #expect(AppLanguage.allCases.count == 17)
        for language in AppLanguage.allCases {
            let table = try #require(
                Self.stringsTable(for: language),
                "无法解析 \(language.rawValue) 的 Localizable.strings"
            )
            let value = try #require(table[key], "\(language.rawValue) 缺少「\(key)」")
            #expect(!value.isEmpty)
            #expect(AppLocalization.string(key, language: language) == value)
            if language != .simplifiedChinese && language != .traditionalChinese {
                #expect(value != key, "\(language.rawValue) 未翻译「\(key)」")
            }
            #expect(table["每次保存图片时选择位置"] == nil)
        }
        let english = try #require(Self.stringsTable(for: .english))
        #expect(english[key] == "Choose a location whenever saving a file")
    }

    @Test
    func downloadFolderActionSettingTranslatesEveryLanguage() throws {
        let title = "下载与 AirDrop 完成提示"
        let detail = "完成后显示“打开文件夹”快捷操作"

        #expect(AppLanguage.allCases.count == 17)
        for language in AppLanguage.allCases {
            let table = try #require(
                Self.stringsTable(for: language),
                "无法解析 \(language.rawValue) 的 Localizable.strings"
            )
            for key in [title, detail] {
                let value = try #require(table[key], "\(language.rawValue) 缺少「\(key)」")
                #expect(!value.isEmpty)
                #expect(AppLocalization.string(key, language: language) == value)
                if language != .simplifiedChinese && language != .traditionalChinese {
                    #expect(value != key, "\(language.rawValue) 未翻译「\(key)」")
                }
            }
        }
        let english = try #require(Self.stringsTable(for: .english))
        #expect(english[title] == "Download and AirDrop Completion Prompts")
        #expect(english[detail] == "Show an Open Folder quick action when a file finishes")
    }

    @Test
    func foreignTextSettingNamesZislaGlobalLanguageInEveryLanguage() throws {
        let key = "非 Zisla 全局语言文本"
        let englishValue = "Text Not in Zisla’s Global Language"
        #expect(AppLanguage.allCases.count == 17)

        for language in AppLanguage.allCases {
            let table = try #require(Self.stringsTable(for: language))
            let value = try #require(table[key], "\(language.rawValue) is missing the app-language recognition title")
            #expect(value.contains("Zisla"))
            #expect(AppLocalization.string(key, language: language) == value)
            #expect(table["非当前系统语言文本"] == nil)
            if language != .simplifiedChinese {
                #expect(value != key, "\(language.rawValue) must translate the app-language recognition title")
            }
            if language != .english {
                #expect(value != englishValue, "\(language.rawValue) must not use the English fallback")
            }
        }

        #expect(AppLocalization.string(key, language: .english) == englishValue)
        #expect(AppLocalization.string(key, language: .traditionalChinese) == "非 Zisla 全域語言文字")
    }

    @Test @MainActor
    func shellCommandActionAndLaunchFailureTranslateInEveryLanguage() throws {
        let actionKey = ClipboardAssistantToastView.actionLabel(.runShellCommand("pwd"))
        #expect(actionKey == "前台执行")
        let backgroundKey = ClipboardAssistantToastView.actionLabel(.runShellCommandInBackground("pwd"))
        #expect(backgroundKey == "后台执行")
        let failureKey = "无法在终端运行命令"
        let backgroundFailureKey = "无法在后台运行命令"
        #expect(AppLanguage.allCases.count == 17)
        for language in AppLanguage.allCases {
            let table = try #require(Self.stringsTable(for: language))
            for key in [actionKey, backgroundKey, failureKey, backgroundFailureKey, "Shell 命令"] {
                let value = try #require(table[key], "\(language.rawValue) is missing \(key)")
                #expect(!value.isEmpty)
                #expect(AppLocalization.string(key, language: language) == value)
                if language != .simplifiedChinese {
                    #expect(value != key)
                }
                if language != .english {
                    #expect(value != AppLocalization.string(key, language: .english))
                }
            }
        }
        #expect(AppLocalization.string(actionKey, language: .english) == "Run in Foreground")
        #expect(AppLocalization.string(actionKey, language: .traditionalChinese) == "前景執行")
        #expect(AppLocalization.string(actionKey, language: .arabic) == "تشغيل في المقدمة")
        #expect(AppLocalization.string(backgroundKey, language: .english) == "Run in Background")
    }

    @Test
    func automationPermissionExplainsTerminalCommandsInEveryLanguage() throws {
        let key = "NSAppleEventsUsageDescription"
        var descriptions: [AppLanguage: String] = [:]
        for language in AppLanguage.allCases {
            let url = Self.localizationURL
                .appendingPathComponent("\(language.rawValue).lproj/InfoPlist.strings")
            let table = try #require(NSDictionary(contentsOf: url) as? [String: String])
            let value = try #require(table[key], "\(language.rawValue) is missing the automation permission purpose")
            #expect(value.contains("Mail.app"))
            #expect(value.contains("Terminal"))
            #expect(value.contains("iTerm"))
            descriptions[language] = value
        }
        #expect(descriptions.count == 17)
        #expect(Set(descriptions.values).count == 17)
        #expect(descriptions[.english]?.hasSuffix("It also runs commands you choose in Terminal or iTerm.") == true)
        #expect(descriptions[.simplifiedChinese]?.hasSuffix("还可在 Terminal 或 iTerm 中运行你选择的命令。") == true)
        let infoURL = Self.packageRootURL.appendingPathComponent("Resources/Info.plist")
        let info = try #require(NSDictionary(contentsOf: infoURL))
        #expect(info[key] as? String == descriptions[.simplifiedChinese])
    }

    /// Image and file examples describe clipboard payloads because copying a filename cannot create either type.
    @Test @MainActor
    func settingsExampleGroupsFollowTheirRecognitionControls() throws {
        let groups = SettingsView.clipboardAssistantExampleGroups
        let usage = SettingsView.clipboardAssistantUsageExamples
        #expect(Set(groups.keys).union(usage.keys) == Set(ClipboardAssistantKind.allCases))
        #expect(Set(groups.keys).isDisjoint(with: usage.keys))
        #expect(Set(usage.keys) == [.image, .file, .savedContentMatch])
        for (kind, examples) in groups {
            #expect(!examples.isEmpty)
            for group in examples {
                if kind == .appCannotOpen {
                    #expect(group.examples.isEmpty)
                    #expect(group.instructions.count == 4)
                    #expect(group.instructions.allSatisfy { !$0.isEmpty })
                } else {
                    #expect(!group.examples.isEmpty)
                    #expect(group.instructions.isEmpty)
                }
                #expect(group.examples.allSatisfy { !$0.isEmpty })
                #expect(Set(group.examples).count == group.examples.count)
            }
        }
        #expect(groups[.conversion]?.map(\.title) == ["单位换算", "金额换算", "汇率换算"])
        #expect(groups[.conversion]?[1].examples == ["1元 = ?角", "0.1角 = ?分", "1dollar = ?cent"])
        #expect(groups[.dateTime]?.map(\.title) == ["日期加减", "日期间隔", "跨时区时间"])
        let arithmetic = try #require(groups[.dateTime]?.first)
        #expect(Set(arithmetic.examples) == [
            "2026.10.28+15", "2026.10.28-15", "2026.10.28往后15天", "2026.10.28往前15天",
        ])
    }

    /// Checks catalogs directly so localization fallback cannot hide a missing translation.
    /// Foreign-language examples deliberately differ from the selected interface language.
    @Test @MainActor
    func settingsExampleTitlesAndLocalPhrasesTranslateEveryLanguage() throws {
        let groups = SettingsView.clipboardAssistantExampleGroups.values.flatMap { $0 }
        let titles = groups.map(\.title)
        let localExamples = [
            "2026.10.28往后15天", "2026.10.28往前15天",
            "1元 = ?角", "0.1角 = ?分", "1dollar = ?cent",
            "会议 2026-11-20 14:30-15:30", "Hello! How are you today?",
            "这是一段普通文本，可以搜索或保存。",
        ]
        let usageExamples = Array(SettingsView.clipboardAssistantUsageExamples.values)
        #expect(AppLanguage.allCases.count == 17)
        for language in AppLanguage.allCases {
            let table = try #require(Self.stringsTable(for: language))
            for key in titles + localExamples + usageExamples {
                let value = try #require(table[key], "\(language.rawValue) is missing \(key)")
                #expect(!value.isEmpty)
                #expect(AppLocalization.string(key, language: language) == value)
                if key != "Hello! How are you today?", language != .simplifiedChinese && language != .traditionalChinese {
                    #expect(value != key, "\(language.rawValue) did not translate \(key)")
                }
                if !titles.contains(key), key != "Hello! How are you today?", language != .english {
                    #expect(value != AppLocalization.string(key, language: .english))
                }
            }
            for group in groups {
                let examples = group.localizedExamples(language: language)
                #expect(examples.count == group.examples.count)
                for (key, example) in zip(group.examples, examples) {
                    if localExamples.contains(key) {
                        #expect(example == table[key])
                    } else {
                        #expect(example == key)
                    }
                }
            }
        }
        #expect(AppLocalization.string(localExamples[0], language: .english) == "2026.10.28 add 15days")
        #expect(AppLocalization.string(localExamples[1], language: .english) == "2026.10.28 subtract 15days")
        #expect(AppLocalization.string("Hello! How are you today?", language: .english) == "你好，今天过得怎么样？")
        #expect(AppLocalization.string("Hello! How are you today?", language: .arabic) == "Hello! How are you today?")
    }

    @Test(arguments: AppLanguage.allCases) @MainActor
    func displayedMoneyExamplesOfferImmediateCopyableResults(language: AppLanguage) throws {
        let group = try #require(SettingsView.clipboardAssistantExampleGroups[.conversion]?.first {
            $0.title == "金额换算"
        }, "Money conversion examples must appear under the conversion control")
        let expectedAmounts: [Double] = language == .simplifiedChinese || language == .traditionalChinese
            ? [10, 1, 100] : [100, 1, 10]
        let examples = group.localizedExamples(language: language)
        #expect(examples.count == expectedAmounts.count)
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.locale = language.locale
        for (example, expectedAmount) in zip(examples, expectedAmounts) {
            let result = try #require(ClipboardAssistantDetector.detect(
                text: example, enabledKinds: [.conversion], preferredCurrencyCode: "CNY", locale: language.locale
            ), "\(language.rawValue) cannot recognize the displayed money example: \(example)")
            let conversion = try #require(result.moneyConversion)
            #expect(conversion.source.currencyCode == conversion.target.currencyCode)
            #expect(abs(conversion.amount * conversion.unitRate(from: 1) - expectedAmount) < 0.000001)
            let expected = try #require(formatter.string(from: NSNumber(value: expectedAmount)))
                + " " + conversion.target.name
            #expect(result.title == expected, "\(language.rawValue) shows the wrong amount for \(example)")
            #expect(result.action == .copyText(expected))
            #expect(result.actions.count == 2)
            guard case .mathExpression = result.detail else {
                Issue.record("Same-currency examples must finish without a live exchange request: \(example)")
                continue
            }
        }
    }

    /// Fixed UTC fixtures make date results independent of the machine's clock and time zone.
    /// Restricting detection to the owning control prevents unrelated recognizers from making an example pass.
    @Test(arguments: AppLanguage.allCases) @MainActor
    func displayedSettingsExamplesUseTheirControlAndCorrectDateResult(language: AppLanguage) throws {
        let utc = try #require(TimeZone(secondsFromGMT: 0))
        let now = Date(timeIntervalSince1970: 1_790_035_200)
        let arithmeticResults = [
            "2026.10.28+15": "2026-11-12", "2026.10.28-15": "2026-10-13",
            "2026.10.28往后15天": "2026-11-12", "2026.10.28往前15天": "2026-10-13",
        ]
        for kind in [ClipboardAssistantKind.conversion, .dateTime] {
            let groups = try #require(SettingsView.clipboardAssistantExampleGroups[kind])
            for group in groups {
                for (key, example) in zip(group.examples, group.localizedExamples(language: language)) {
                    let result = try #require(ClipboardAssistantDetector.detect(
                        text: example, enabledKinds: [kind], preferredCurrencyCode: "CNY",
                        now: now, timeZone: utc, locale: language.locale
                    ), "\(language.rawValue) cannot recognize the displayed \(group.title) example: \(example)")
                    #expect(result.kind == kind)
                    #expect(ClipboardAssistantDetector.detect(
                        text: example, enabledKinds: kind == .dateTime ? [.conversion] : [.dateTime],
                        preferredCurrencyCode: "CNY", now: now, timeZone: utc, locale: language.locale
                    ) == nil)
                    if group.title == "日期加减" {
                        let expected = try #require(arithmeticResults[key])
                        #expect(result.action == .copyText(expected))
                    } else if group.title == "日期间隔" {
                        let expected = AppLocalization.format("%@ 天", locale: language.locale, ["14"])
                        #expect(result.action == .copyText(expected))
                    } else if kind == .dateTime {
                        guard case .copyText(let text) = result.action else {
                            Issue.record("Time-zone examples must provide a copyable result")
                            continue
                        }
                        #expect(!text.isEmpty)
                    }
                }
            }
        }
    }

    /// Competing recognizers catch examples that would be claimed by a different kind.
    /// Application and shell fixtures keep classification independent of installed software.
    @Test(arguments: AppLanguage.allCases) @MainActor
    func displayedTextExamplesRecognizeTheirKindAndRespectDisabledControls(language: AppLanguage) throws {
        let utc = try #require(TimeZone(secondsFromGMT: 0))
        let now = Date(timeIntervalSince1970: 1_790_035_200)
        let applications = [
            InstalledApplication(bundleIdentifier: "com.apple.Safari", displayName: "Safari", matchKeys: ["safari"]),
            InstalledApplication(bundleIdentifier: "com.apple.TextEdit", displayName: "TextEdit", matchKeys: ["textedit"]),
        ]
        for (kind, groups) in SettingsView.clipboardAssistantExampleGroups where kind != .conversion && kind != .dateTime {
            for example in groups.flatMap({ $0.localizedExamples(language: language) }) {
                let result = try #require(ClipboardAssistantDetector.detect(
                    text: example, enabledKinds: Set(ClipboardAssistantKind.allCases),
                    now: now, timeZone: utc, locale: language.locale, countryCode: "US",
                    installedApplications: applications, shellCommandExists: { ["pwd", "ls", "git"].contains($0) }
                ), "\(language.rawValue) cannot recognize the displayed \(kind) example: \(example)")
                #expect(result.kind == kind, "\(language.rawValue) classified \(example) as \(result.kind) instead of \(kind)")
                #expect(!result.actions.isEmpty)
                #expect(ClipboardAssistantDetector.detect(
                    text: example, enabledKinds: [], now: now, timeZone: utc,
                    locale: language.locale, countryCode: "US", installedApplications: applications,
                    shellCommandExists: { ["pwd", "ls", "git"].contains($0) }
                ) == nil, "Disabled controls must not recognize \(example)")
                if kind == .meeting {
                    guard case .editCalendarEvent(let draft) = result.action else {
                        Issue.record("Meeting examples must open an editable calendar draft")
                        continue
                    }
                    var calendar = Calendar(identifier: .gregorian)
                    calendar.timeZone = utc
                    #expect(draft.startDate == calendar.date(from: DateComponents(year: 2026, month: 11, day: 20, hour: 14, minute: 30)))
                    #expect(draft.endDate == draft.startDate.addingTimeInterval(3_600))
                } else if kind == .nonSystemLanguageText {
                    #expect(result.action == .translate(example))
                } else if kind == .shellCommand {
                    #expect(result.action == .runShellCommand(example))
                } else if kind == .text {
                    #expect(result.action == .search(example))
                }
            }
        }
    }

    /// In-memory media fixtures distinguish clipboard payloads from look-alike filenames without touching user files.
    @Test @MainActor
    func mediaUsageExamplesMatchImageAndFileContentWithoutTreatingFilenamesAsMedia() throws {
        let bitmap = try #require(NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: 2, pixelsHigh: 2, bitsPerSample: 8,
            samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
            bytesPerRow: 8, bitsPerPixel: 32
        ))
        let data = try #require(bitmap.representation(using: .png, properties: [:]))
        let image = ClipboardHistoryContent.image(data)
        #expect(ClipboardAssistantDetector.detect(content: image, enabledKinds: [.image])?.action == .saveImage(data))
        #expect(ClipboardAssistantDetector.detect(content: image, enabledKinds: [.file]) == nil)
        #expect(ClipboardAssistantDetector.detect(content: .image(Data()), enabledKinds: [.image]) == nil)
        let fileURL = URL(fileURLWithPath: "/zisla-test-fixtures/example.pdf")
        let file = ClipboardHistoryContent.file(ClipboardFileReference(url: fileURL, displayName: "example.pdf", bookmark: Data()))
        #expect(ClipboardAssistantDetector.detect(content: file, enabledKinds: [.file])?.action == .revealInFinder(fileURL))
        #expect(ClipboardAssistantDetector.detect(content: file, enabledKinds: [.image]) == nil)
        for text in ["example.png", "example.pdf", ""] {
            #expect(ClipboardAssistantDetector.detect(text: text, enabledKinds: [.image, .file]) == nil)
        }
        #expect(SettingsView.clipboardAssistantUsageExamples[.image]?.contains("截图") == true)
        #expect(SettingsView.clipboardAssistantUsageExamples[.file]?.contains("Finder") == true)
    }

    /// An offscreen, nonactivating host checks accessibility and copy callbacks without changing clipboard content or focus.
    @Test(.serialized, arguments: [AppLanguage.simplifiedChinese, .english, .arabic], [ClipboardAssistantKind.text, .conversion, .appCannotOpen]) @MainActor
    func exampleRowsShowRelevantHeadingsAndCopyDisplayedContent(language: AppLanguage, kind: ClipboardAssistantKind) async throws {
        let groups = try #require(SettingsView.clipboardAssistantExampleGroups[kind])
        let examples = groups.flatMap { $0.localizedExamples(language: language) }
        var copied: [String] = []
        let releaseAccessibility = EnhancedAccessibilityTestScope.acquire()
        defer { releaseAccessibility() }
        let host = NSHostingView(rootView: SettingsView.clipboardAssistantExamples(groups, language: language) { copied.append($0) }
            .environment(\.locale, language.locale)
            .environment(\.layoutDirection, language.isRightToLeft ? .rightToLeft : .leftToRight))
        host.sizingOptions = []
        let panel = NSPanel(contentRect: .init(x: -100_000, y: -100_000, width: 520, height: 500),
                            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        panel.contentView = host
        defer { panel.contentView = nil; panel.close() }
        for _ in 0..<4 {
            host.layoutSubtreeIfNeeded()
            await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
        }
        var labels: [String] = []
        var buttons: [NSObject] = []
        /// Collects both label and value text so assertions cover either accessibility representation.
        func visit(_ object: NSObject) {
            func value(_ key: String) -> Any? {
                object.responds(to: NSSelectorFromString(key)) ? object.value(forKey: key) : nil
            }
            if let label = value("accessibilityLabel") as? String { labels.append(label) }
            if let text = value("accessibilityValue") as? String { labels.append(text) }
            if value("accessibilityRole") as? String == NSAccessibility.Role.button.rawValue { buttons.append(object) }
            for child in value("accessibilityChildren") as? [NSObject] ?? [] { visit(child) }
        }
        visit(host)
        #expect(Set(examples).isSubset(of: Set(labels)), "Every displayed example must be accessible in \(language.rawValue)")
        for group in groups {
            let title = AppLocalization.string(group.title, language: language)
            #expect(labels.contains(title) == (groups.count > 1 || !group.instructions.isEmpty), "Grouped examples and instructions need headings: \(title)")
            for instruction in group.instructions {
                #expect(labels.contains(AppLocalization.string(instruction, language: language)), "Usage instructions must be accessible in \(language.rawValue)")
            }
        }
        #expect(buttons.count == examples.count)
        #expect(copied.isEmpty)
        let press = NSSelectorFromString("accessibilityPerformPress")
        for button in buttons {
            #expect(button.value(forKey: "accessibilityLabel") as? String == AppLocalization.string("复制", language: language))
            try #require(button.responds(to: press))
            _ = button.perform(press)
        }
        #expect(copied == examples, "Copy buttons must return the complete displayed content")
        #expect(!panel.isVisible && !panel.isKeyWindow)
    }

    @Test(arguments: AppLanguage.allCases) @MainActor
    func settingsExampleCategoriesAreSearchableInEveryLanguage(language: AppLanguage) {
        var settings = FeatureSettings.default
        settings.clipboardAssistantEnabled = true
        for groups in SettingsView.clipboardAssistantExampleGroups.values {
            for group in groups {
                let title = AppLocalization.string(group.title, language: language)
                #expect(SettingsSearchIndex.results(for: title, settings: settings, locale: language.locale).contains {
                    $0.section == .clipboardAssistant && $0.anchor == .row("识别类型")
                }, "\(language.rawValue) cannot find the \(title) examples")
            }
        }
    }

    private static func stringsTable(for language: AppLanguage) -> [String: String]? {
        let url = localizationURL
            .appendingPathComponent("\(language.rawValue).lproj", isDirectory: true)
            .appendingPathComponent("Localizable.strings")
        return NSDictionary(contentsOf: url) as? [String: String]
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
