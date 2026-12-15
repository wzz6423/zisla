import AppKit
import Foundation
import Testing
import ZislaCore
import ZislaKit

@testable import Zisla

@MainActor
struct ClipboardPasteQueuePresentationTests {
    @Test
    func existingActiveBindingsAndSiblingQueueActionsTakePrecedence() {
        var settings = FeatureSettings.default
        let hotkey = ClipboardPasteQueueShortcut.defaultHotkey
        #expect(hotkey.keyCode == 35)
        #expect(hotkey.carbonModifiers == 0x1300)
        #expect(ClipboardPasteQueuePresentation.shortcutConflict(for: hotkey, excluding: .pasteNext, in: settings) == nil)

        // Sibling paste-queue actions must not share the same shortcut.
        #expect(ClipboardPasteQueuePresentation.shortcutConflict(for: hotkey, excluding: .toggleCollection, in: settings) == "粘贴下一项")
        let startHotkey = VoiceInputHotkeyPreset(keyCode: 1, carbonModifiers: 0x1300, keyDisplayName: "S")
        settings.setClipboardPasteQueueHotkey(startHotkey, for: .toggleCollection)
        #expect(ClipboardPasteQueuePresentation.shortcutConflict(for: startHotkey, excluding: .toggleCollection, in: settings) == nil)
        #expect(ClipboardPasteQueuePresentation.shortcutConflict(for: startHotkey, excluding: .clear, in: settings) == "开始或停止收集")
        settings.setClipboardPasteQueueHotkey(nil, for: .toggleCollection)

        settings.voiceInputEnabled = true
        settings.voiceInputHotkeyPreset = hotkey
        #expect(ClipboardPasteQueuePresentation.shortcutConflict(for: hotkey, excluding: .pasteNext, in: settings) == "语音输入")
        settings.voiceInputEnabled = false

        settings.clipboardAssistantEnabled = true
        settings.clipboardAssistantDismissConfiguration = .hotkey(hotkey)
        #expect(ClipboardPasteQueuePresentation.shortcutConflict(for: hotkey, excluding: .pasteNext, in: settings) == "关闭弹窗快捷键")
        settings.clipboardAssistantEnabled = false

        settings.screenshotEnabled = true
        settings.screenshotHotkey = hotkey
        #expect(ClipboardPasteQueuePresentation.shortcutConflict(for: hotkey, excluding: .pasteNext, in: settings) == "截图")
        settings.screenshotEnabled = false

        settings.screenRecordingEnabled = true
        let recording = RecordingShortcutAction.allCases[0]
        settings.screenRecordingHotkeys[String(recording.rawValue)] = hotkey
        #expect(ClipboardPasteQueuePresentation.shortcutConflict(for: hotkey, excluding: .pasteNext, in: settings) == recording.title)
    }

    @Test
    func applyShortcutChangeAutoClearsAndReportsErrorOnEveryRejection() {
        let locale = Locale(identifier: "zh-Hans")
        let validL = VoiceInputHotkeyPreset(
            keyCode: 37,
            carbonModifiers: 0x1300,
            keyDisplayName: "L",
            modifierSides: [.leftControl, .leftShift, .leftCommand]
        )
        let normalizedL = VoiceInputHotkeyPreset(keyCode: 37, carbonModifiers: 0x1300, keyDisplayName: "L")

        // Valid combo strips modifierSides and saves.
        var settings = FeatureSettings.default
        let saved = ClipboardPasteQueuePresentation.applyShortcutChange(
            validL, for: .toggleCollection, settings: &settings, locale: locale, isSystemShortcut: { _ in false }, register: { _ in .registered }
        )
        #expect(saved == .saved(normalizedL))
        #expect(settings.clipboardPasteQueueToggleHotkey == normalizedL)

        // Invalid combo clears the existing shortcut instead of retaining it.
        let invalid = VoiceInputHotkeyPreset.commandShiftV
        let invalidOutcome = ClipboardPasteQueuePresentation.applyShortcutChange(
            invalid, for: .toggleCollection, settings: &settings, locale: locale, isSystemShortcut: { _ in false }
        )
        #expect(invalidOutcome == .rejected("请使用 Control、Shift、Command 和一个可用的字母键"))
        #expect(settings.clipboardPasteQueueToggleHotkey == nil)

        // Sibling conflict clears only the target action and keeps the existing sibling intact.
        let siblingOutcome = ClipboardPasteQueuePresentation.applyShortcutChange(
            ClipboardPasteQueueShortcut.defaultHotkey,
            for: .toggleCollection,
            settings: &settings,
            locale: locale,
            isSystemShortcut: { _ in false }
        )
        #expect(siblingOutcome == .rejected("开始或停止收集快捷键与粘贴下一项冲突，未保存"))
        #expect(settings.clipboardPasteQueueToggleHotkey == nil)
        #expect(settings.clipboardPasteQueueHotkey == ClipboardPasteQueueShortcut.defaultHotkey)

        // Conflict with another Zisla shortcut clears the previously saved shortcut.
        settings.voiceInputEnabled = true
        settings.voiceInputHotkeyPreset = normalizedL
        let zislaConflict = ClipboardPasteQueuePresentation.applyShortcutChange(
            normalizedL, for: .pasteNext, settings: &settings, locale: locale, isSystemShortcut: { _ in false }
        )
        #expect(zislaConflict == .rejected("粘贴下一项快捷键与语音输入冲突，未保存"))
        #expect(settings.clipboardPasteQueueHotkey == nil)
        settings.voiceInputEnabled = false

        // System shortcut conflict clears and reports unavailability.
        settings.setClipboardPasteQueueHotkey(normalizedL, for: .clear)
        let systemConflict = ClipboardPasteQueuePresentation.applyShortcutChange(
            normalizedL, for: .clear, settings: &settings, locale: locale, isSystemShortcut: { _ in true }
        )
        #expect(systemConflict == .rejected("清空队列快捷键与系统或其他应用冲突，未能启用"))
        #expect(settings.clipboardPasteQueueClearHotkey == nil)

        // Runtime registration failure clears and reports unavailability.
        settings.setClipboardPasteQueueHotkey(normalizedL, for: .clear)
        let regFailure = ClipboardPasteQueuePresentation.applyShortcutChange(
            normalizedL,
            for: .clear,
            settings: &settings,
            locale: locale,
            isSystemShortcut: { _ in false },
            register: { _ in .registrationFailed }
        )
        #expect(regFailure == .rejected("清空队列快捷键与系统或其他应用冲突，未能启用"))
        #expect(settings.clipboardPasteQueueClearHotkey == nil)

        // Explicit clear sets nil without emitting an error.
        settings.setClipboardPasteQueueHotkey(normalizedL, for: .toggleCollection)
        let cleared = ClipboardPasteQueuePresentation.applyShortcutChange(
            nil, for: .toggleCollection, settings: &settings, locale: locale, isSystemShortcut: { _ in false }
        )
        #expect(cleared == .cleared)
        #expect(settings.clipboardPasteQueueToggleHotkey == nil)
    }

    @Test
    func appModelEmitsDynamicIslandNoticeAndAutoClearsOnShortcutFailure() throws {
        let locale = Locale(identifier: "zh-Hans")
        let validS = VoiceInputHotkeyPreset(keyCode: 1, carbonModifiers: 0x1300, keyDisplayName: "S")
        let validK = VoiceInputHotkeyPreset(keyCode: 40, carbonModifiers: 0x1300, keyDisplayName: "K")

        // Recording an invalid shortcut auto-clears, unregisters, and writes the Dynamic Island transient notice.
        var settings = FeatureSettings.default
        settings.clipboardPasteQueueEnabled = true
        settings.clipboardPasteQueueHotkey = ClipboardPasteQueueShortcut.defaultHotkey
        var notice: String?
        var registered: [VoiceInputHotkeyPreset] = []
        var unregisteredCount = 0

        AppModel.applyClipboardPasteQueueShortcut(
            .commandShiftV,
            for: .pasteNext,
            settings: &settings,
            locale: locale,
            transientMessage: &notice,
            isSystemShortcut: { _ in false },
            register: { hotkey in
                registered.append(hotkey)
                return .registered
            },
            unregister: { unregisteredCount += 1 }
        )
        #expect(settings.clipboardPasteQueueHotkey == nil)
        #expect(registered.isEmpty)
        #expect(unregisteredCount == 1)
        #expect(notice == "请使用 Control、Shift、Command 和一个可用的字母键")

        // Explicit clear unregisters without emitting an error notice.
        notice = nil
        settings.clipboardPasteQueueToggleHotkey = validS
        AppModel.applyClipboardPasteQueueShortcut(
            nil,
            for: .toggleCollection,
            settings: &settings,
            locale: locale,
            transientMessage: &notice,
            isSystemShortcut: { _ in false },
            register: { _ in .registered },
            unregister: { unregisteredCount += 1 }
        )
        #expect(settings.clipboardPasteQueueToggleHotkey == nil)
        #expect(unregisteredCount == 2)
        #expect(notice == nil)

        // Sync while disabled unregisters all managers without erasing saved shortcuts or alerting.
        settings.clipboardPasteQueueEnabled = false
        settings.clipboardPasteQueueToggleHotkey = validS
        settings.clipboardPasteQueueHotkey = ClipboardPasteQueueShortcut.defaultHotkey
        settings.clipboardPasteQueueClearHotkey = validK
        var unregisteredAllCount = 0
        let disabledRejections = AppModel.syncClipboardPasteQueueShortcuts(
            settings: settings,
            locale: locale,
            transientMessage: &notice,
            isSystemShortcut: { _ in false },
            register: { _, _ in .registered },
            unregister: { _ in },
            unregisterAll: { unregisteredAllCount += 1 }
        )
        #expect(unregisteredAllCount == 1)
        #expect(disabledRejections.isEmpty)
        #expect(notice == nil)

        // Sync while enabled registers valid actions and rejects/unregisters/alerts failing ones.
        settings.clipboardPasteQueueEnabled = true
        var syncedActions: [ClipboardPasteQueueShortcutAction] = []
        var unregisteredActions: [ClipboardPasteQueueShortcutAction] = []
        let enabledRejections = AppModel.syncClipboardPasteQueueShortcuts(
            settings: settings,
            locale: locale,
            transientMessage: &notice,
            isSystemShortcut: { _ in false },
            register: { _, action in
                if action == .clear { return .registrationFailed }
                syncedActions.append(action)
                return .registered
            },
            unregister: { unregisteredActions.append($0) },
            unregisterAll: { unregisteredAllCount += 1 }
        )
        #expect(syncedActions == [.toggleCollection, .pasteNext])
        #expect(unregisteredActions == [.clear])
        #expect(enabledRejections.map(\.0) == [.clear])
        #expect(enabledRejections.map(\.1) == [validK])
        #expect(notice == "清空队列快捷键与系统或其他应用冲突，未能启用")

        // Verify AppModel wires both paths into transientMessage and cleans up on stop().
        let appModelSource = try Self.source("AppModel.swift")
        #expect(appModelSource.contains("Self.applyClipboardPasteQueueShortcut("))
        #expect(appModelSource.contains("Self.syncClipboardPasteQueueShortcuts("))
        #expect(appModelSource.contains("unregisterAllClipboardPasteQueueHotkeys()"))
    }

    @Test
    func hotkeyRecorderResetsTitleWhenRecordedShortcutIsAutoCleared() throws {
        _ = NSApplication.shared
        let locale = Locale(identifier: "zh-Hans")
        let window = SettingsWindow(contentRect: .zero, styleMask: [.titled], backing: .buffered, defer: false)
        window.alphaValue = 0

        for initial: VoiceInputHotkeyPreset? in [nil, ClipboardPasteQueueShortcut.defaultHotkey] {
            var stored = initial
            let recorder = HotkeyRecorderButton(hotkey: stored, locale: locale)
            window.contentView = recorder
            let click = try #require(NSEvent.mouseEvent(
                with: .leftMouseDown,
                location: .zero,
                modifierFlags: [],
                timestamp: 0,
                windowNumber: window.windowNumber,
                context: nil,
                eventNumber: 0,
                clickCount: 1,
                pressure: 1
            ))
            recorder.mouseDown(with: click)
            defer { recorder.stopRecording() }
            var recordingDuringCallback: Bool?
            recorder.onRecord = { [weak recorder] candidate in
                recordingDuringCallback = recorder?.isRecording
                var settings = FeatureSettings.default
                settings.clipboardPasteQueueToggleHotkey = stored
                _ = ClipboardPasteQueuePresentation.applyShortcutChange(
                    candidate, for: .toggleCollection, settings: &settings, locale: locale, isSystemShortcut: { _ in false }
                )
                stored = settings.clipboardPasteQueueToggleHotkey
                recorder?.hotkey = stored
            }
            let invalidKey = try #require(NSEvent.keyEvent(
                with: .keyDown,
                location: .zero,
                modifierFlags: .command,
                timestamp: 0,
                windowNumber: window.windowNumber,
                context: nil,
                characters: "v",
                charactersIgnoringModifiers: "v",
                isARepeat: false,
                keyCode: 9
            ))
            #expect(window.performKeyEquivalent(with: invalidKey))
            #expect(recordingDuringCallback == false)
            #expect(!recorder.isRecording)
            #expect(stored == nil)
            #expect(recorder.hotkey == nil)
            #expect(recorder.title == "点击录制")
        }
    }

    @Test
    func informationPageShowsThreeShortcutRowsWithoutQueueActionButtonsOrInlineError() throws {
        let settings = try Self.source("SettingsView.swift")
        let start = try #require(settings.range(of: "    private var clipboardPasteQueueControls:"))
        let end = try #require(settings.range(of: "    private func featureToggle(", range: start.upperBound..<settings.endIndex))
        let block = String(settings[start.lowerBound..<end.lowerBound])

        let pageStart = try #require(settings.range(of: "        case .informationOthers:"))
        let pageEnd = try #require(settings.range(of: "        case .permissions:", range: pageStart.upperBound..<settings.endIndex))
        let page = settings[pageStart.lowerBound..<pageEnd.lowerBound]
        #expect(page.contains("otherSettingsContent"))
        #expect(page.contains("commandPaletteSettings"))
        #expect(page.contains("clipboardPasteQueueControls"))
        #expect(ClipboardPasteQueueShortcutAction.allCases == [.toggleCollection, .pasteNext, .clear])
        #expect(block.contains("ClipboardPasteQueueShortcutAction.allCases"))
        #expect(block.contains("xmark.circle.fill"))
        #expect(!block.contains("队列状态"))
        #expect(!block.contains("clipboardPasteQueue.toggleCollection"))
        #expect(!block.contains("clipboardPasteQueue.start"))
        #expect(!block.contains("clipboardPasteQueue.finish"))
        #expect(!block.contains("clipboardPasteQueue.cancel"))
        #expect(!block.contains("Color.zislaWarning"))
        #expect(!settings.contains("pasteQueueHotkeyValidationMessage"))
    }

    @Test
    func nextPastePreviewShowsOneLineOrOnlyTheFileName() {
        let locale = Locale(identifier: "zh-Hans")
        let text = ClipboardPasteQueuePresentation.nextPasteMessage(
            content: .text("  项目\r\n\t100% %@  "), remaining: 2, locale: locale
        )
        #expect(text == "下次粘贴（剩余 2 项）：项目 100% %@")
        let file = ClipboardFileReference(url: URL(fileURLWithPath: "/private/fixture/notes.txt"),
                                          displayName: "notes.txt", bookmark: Data())
        let name = ClipboardPasteQueuePresentation.nextPasteMessage(content: .file(file), remaining: 1, locale: locale)
        #expect(name == "下次粘贴（剩余 1 项）：notes.txt")
    }

    @Test(arguments: ["", String(repeating: "长文", count: 10_000)])
    func nextPastePreviewTruncatesOnlyBeyondTheCharacterLimit(suffix: String) {
        let prefix = String(repeating: "字", count: 31) + "👩🏽‍💻"
        let message = ClipboardPasteQueuePresentation.nextPasteMessage(
            content: .text(prefix + suffix), remaining: 1, locale: AppLanguage.english.locale
        )
        #expect(message == "Next paste (1 left): " + prefix + (suffix.isEmpty ? "" : "…"))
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
            Self.coreSource("ClipboardPasteQueueShortcut.swift"),
            Self.source("ClipboardPasteQueuePresentation.swift"),
            String(settings[settingsStart.lowerBound..<settingsEnd.lowerBound]),
            String(statusMenu[statusStart.lowerBound..<statusEnd.lowerBound]),
            String(toggle),
        ].joined(separator: "\n")
        let literals = try NSRegularExpression(pattern: #""([^"\n]*[一-龯][^"\n]*)""#)
        let keys = Set(literals.matches(in: sources, range: NSRange(sources.startIndex..., in: sources)).compactMap {
            Range($0.range(at: 1), in: sources).map { String(sources[$0]) }
        })
        #expect(keys.count >= 21)
        #expect(keys.contains("开始收集"))
        #expect(keys.contains("开始或停止收集"))
        #expect(keys.contains("粘贴下一项"))
        #expect(keys.contains("清空队列"))
        #expect(keys.contains("已开始收集"))
        #expect(keys.contains("已加入队列，共 %ld 项"))
        #expect(keys.contains("已停止收集，共 %ld 项"))
        #expect(keys.contains("下次粘贴（剩余 %ld 项）：%@"))
        #expect(ClipboardPasteQueuePresentation.feedbackKey(.targetUnavailable) == "请先选择要粘贴的应用")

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
            #expect(!value.hasSuffix("...") && !value.hasSuffix("…"), "\(language.rawValue): \(key) must not end with ellipsis")
            #expect(formats(value) == formats(key), "\(language.rawValue): \(key)")
            #expect(AppLocalization.string(key, language: language) == value)
            if language != .english { #expect(value != english[key], "\(language.rawValue) repeats English for \(key)") }
        }
        let count = String(format: "%ld", locale: language.locale, arguments: [17])
        let image = try #require(table["剪贴板图片"])
        let format = try #require(table["下次粘贴（剩余 %ld 项）：%@"])
        let preview = ClipboardPasteQueuePresentation.nextPasteMessage(
            content: .image(Data([1])), remaining: 17, locale: language.locale
        )
        #expect(preview == String(format: format, locale: language.locale, arguments: [17, image]))
        #expect(ClipboardPasteQueuePresentation.stateText(.ready(17), locale: language.locale).contains(count))
        #expect(ClipboardPasteQueuePresentation.collectionMessage(.started, locale: language.locale) == table["已开始收集"])
        #expect(ClipboardPasteQueuePresentation.collectionMessage(.added(17), locale: language.locale).contains(count))
        let zero = String(format: "%ld", locale: language.locale, arguments: [0])
        #expect(ClipboardPasteQueuePresentation.collectionMessage(.stopped(0), locale: language.locale).contains(zero))
    }

    private static var packageRoot: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
    }

    private static func source(_ filename: String) throws -> String {
        try String(contentsOf: packageRoot.appendingPathComponent("Sources/Zisla/" + filename), encoding: .utf8)
    }

    private static func coreSource(_ filename: String) throws -> String {
        try String(contentsOf: packageRoot.appendingPathComponent("Sources/ZislaCore/" + filename), encoding: .utf8)
    }

    private static func table(_ language: AppLanguage) throws -> [String: String] {
        let url = packageRoot.appendingPathComponent("Resources/Localization/\(language.rawValue).lproj/Localizable.strings")
        return try #require(NSDictionary(contentsOf: url) as? [String: String])
    }
}
