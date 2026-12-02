import Foundation
import Testing
import ZislaCore
import ZislaKit

@testable import Zisla

@MainActor
struct ClipboardPasteQueuePresentationTests {
    @Test
    func existingActiveBindingsTakePrecedenceOverTheQueue() {
        var settings = FeatureSettings.default
        let hotkey = ClipboardPasteQueueShortcut.defaultHotkey
        #expect(hotkey.keyCode == 35)
        #expect(hotkey.carbonModifiers == 0x1300)
        #expect(ClipboardPasteQueuePresentation.shortcutConflict(for: hotkey, in: settings) == nil)

        settings.voiceInputEnabled = true
        settings.voiceInputHotkeyPreset = hotkey
        #expect(ClipboardPasteQueuePresentation.shortcutConflict(for: hotkey, in: settings) == "语音输入")
        settings.voiceInputEnabled = false

        settings.clipboardAssistantEnabled = true
        settings.clipboardAssistantDismissConfiguration = .hotkey(hotkey)
        #expect(ClipboardPasteQueuePresentation.shortcutConflict(for: hotkey, in: settings) == "关闭弹窗快捷键")
        settings.clipboardAssistantEnabled = false

        settings.screenshotEnabled = true
        settings.screenshotHotkey = hotkey
        #expect(ClipboardPasteQueuePresentation.shortcutConflict(for: hotkey, in: settings) == "截图")
        settings.screenshotEnabled = false

        settings.screenRecordingEnabled = true
        let recording = RecordingShortcutAction.allCases[0]
        settings.screenRecordingHotkeys[String(recording.rawValue)] = hotkey
        #expect(ClipboardPasteQueuePresentation.shortcutConflict(for: hotkey, in: settings) == recording.title)
    }

    @Test(arguments: AppLanguage.allCases)
    func localizesQueueControlsStatesAndErrors(language: AppLanguage) throws {
        let settings = try Self.source("SettingsView.swift")
        let settingsStart = try #require(settings.range(of: "    private var clipboardPasteQueueControls:"))
        let settingsEnd = try #require(settings.range(of: "    private func featureToggle(", range: settingsStart.upperBound..<settings.endIndex))
        let statusMenu = try Self.source("ZislaApp.swift")
        let statusStart = try #require(statusMenu.range(of: "    func menuNeedsUpdate("))
        let statusEnd = try #require(statusMenu.range(of: "    private func syncMonitorStatusItems(", range: statusStart.upperBound..<statusMenu.endIndex))
        let toggle = try #require(settings.split(separator: "\n").first { $0.contains("keyPath: \\.clipboardPasteQueueEnabled") })
        let sources = try [
            Self.source("ClipboardPasteQueuePresentation.swift"),
            String(settings[settingsStart.lowerBound..<settingsEnd.lowerBound]),
            String(statusMenu[statusStart.lowerBound..<statusEnd.lowerBound]),
            String(toggle),
        ].joined(separator: "\n")
        let literals = try NSRegularExpression(pattern: #""([^"\n]*[一-龯][^"\n]*)""#)
        let keys = Set(literals.matches(in: sources, range: NSRange(sources.startIndex..., in: sources)).compactMap {
            Range($0.range(at: 1), in: sources).map { String(sources[$0]) }
        })
        #expect(keys.count >= 20)

        let table = try Self.table(language)
        let english = try Self.table(.english)
        let placeholders = try NSRegularExpression(pattern: #"%ld|%@"#)
        func formats(_ value: String) -> [String] {
            placeholders.matches(in: value, range: NSRange(value.startIndex..., in: value)).compactMap {
                Range($0.range, in: value).map { String(value[$0]) }
            }
        }
        for key in keys {
            let value = try #require(table[key], "\(language.rawValue) is missing \(key)")
            #expect(!value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            #expect(formats(value) == formats(key), "\(language.rawValue): \(key)")
            #expect(AppLocalization.string(key, language: language) == value)
            if language != .english { #expect(value != english[key], "\(language.rawValue) repeats English for \(key)") }
        }
        let count = String(format: "%ld", locale: language.locale, arguments: [17])
        #expect(ClipboardPasteQueuePresentation.stateText(.ready(17), locale: language.locale).contains(count))
    }

    private static var packageRoot: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
    }

    private static func source(_ filename: String) throws -> String {
        try String(contentsOf: packageRoot.appendingPathComponent("Sources/Zisla/" + filename), encoding: .utf8)
    }

    private static func table(_ language: AppLanguage) throws -> [String: String] {
        let url = packageRoot.appendingPathComponent("Resources/Localization/\(language.rawValue).lproj/Localizable.strings")
        return try #require(NSDictionary(contentsOf: url) as? [String: String])
    }
}
