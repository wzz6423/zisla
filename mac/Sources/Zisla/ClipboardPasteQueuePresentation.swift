import Foundation
import ZislaCore
import ZislaKit

@MainActor
enum ClipboardPasteQueuePresentation {
    enum ShortcutUpdateOutcome: Equatable {
        case cleared
        case saved(VoiceInputHotkeyPreset)
        case rejected(String)
    }

    static func stateText(_ state: ClipboardPasteQueue.State, locale: Locale) -> String {
        switch state {
        case .idle: AppLocalization.string("没有待粘贴的项目", locale: locale)
        case .collecting(let count): AppLocalization.format("正在收集（%ld 项）", locale: locale, [count])
        case .ready(let count): AppLocalization.format("待粘贴（%ld 项）", locale: locale, [count])
        case .pasting: AppLocalization.string("正在提交粘贴", locale: locale)
        }
    }

    static func collectionMessage(_ event: ClipboardPasteQueue.CollectionEvent, locale: Locale) -> String {
        switch event {
        case .started: AppLocalization.string("已开始收集", locale: locale)
        case .added(let count): AppLocalization.format("已加入队列，共 %ld 项", locale: locale, [count])
        case .stopped(let count): AppLocalization.format("已停止收集，共 %ld 项", locale: locale, [count])
        }
    }

    static func nextPasteMessage(content: ClipboardHistoryContent, remaining: Int, locale: Locale) -> String {
        let text = content.isImage ? AppLocalization.string("剪贴板图片", locale: locale) : content.previewText
        let prefix = text.prefix(32)
        let preview = prefix.split(whereSeparator: \.isWhitespace).joined(separator: " ")
            + (prefix.endIndex == text.endIndex ? "" : "…")
        return AppLocalization.format("下次粘贴（剩余 %ld 项）：%@", locale: locale, [remaining, preview])
    }

    static func feedbackKey(_ feedback: ClipboardPasteQueue.Feedback) -> String {
        switch feedback {
        case .permissionRequired: "顺序粘贴需要辅助功能权限"
        case .targetUnavailable: "请先选择要粘贴的应用"
        case .targetChanged: "粘贴目标已改变。请重新聚焦后重试"
        case .clipboardUnavailable: "无法准备剪贴板。项目仍在队列中"
        case .clipboardChanged: "剪贴板已更新。项目仍在队列中"
        case .pasteFailed: "无法提交粘贴。项目仍在队列中"
        case .restoreFailed: "无法恢复上一次复制的内容"
        case .submitted: "已发送粘贴请求"
        }
    }

    static func shortcutConflict(
        for hotkey: VoiceInputHotkeyPreset,
        excluding action: ClipboardPasteQueueShortcutAction? = nil,
        in settings: FeatureSettings
    ) -> String? {
        if let other = ClipboardPasteQueueShortcutAction.allCases.first(where: {
            $0 != action && settings.clipboardPasteQueueHotkey(for: $0)?.conflicts(with: hotkey) == true
        }) {
            return other.title
        }
        if let voice = settings.activeVoiceInputBindings.first(where: { hotkey.conflicts(with: $0.hotkey) }) {
            return voice.label
        }
        if settings.clipboardAssistantEnabled {
            if let trigger = settings.clipboardAssistantTriggerConfiguration.hotkey, hotkey.conflicts(with: trigger) {
                return "快速触发快捷键"
            }
            if let dismiss = settings.clipboardAssistantDismissConfiguration.hotkey, hotkey.conflicts(with: dismiss) {
                return "关闭弹窗快捷键"
            }
            if settings.contextNotesEnabled, hotkey.conflicts(with: settings.contextNoteHoldHotkey) { return "便签快捷键" }
        }
        if let screenshot = SettingsView.conflictingScreenshotAction(forGlobalHotkey: hotkey, in: settings) {
            return screenshot.name
        }
        if settings.screenRecordingEnabled,
           let recording = RecordingShortcutAction.allCases.first(where: { hotkey.conflicts(with: settings.screenRecordingHotkey(for: $0)) }) {
            return recording.title
        }
        return nil
    }

    static func shortcutValidationError(
        for candidate: VoiceInputHotkeyPreset,
        action: ClipboardPasteQueueShortcutAction,
        in settings: FeatureSettings,
        locale: Locale,
        isSystemShortcut: @MainActor (VoiceInputHotkeyPreset) -> Bool = GlobalHotkeyManager.isSystemShortcut
    ) -> String? {
        let actionTitle = AppLocalization.string(action.title, locale: locale)
        guard ClipboardPasteQueueShortcut.allows(candidate) else {
            return AppLocalization.string("请使用 Control、Shift、Command 和一个可用的字母键", locale: locale)
        }
        if let conflict = shortcutConflict(for: candidate, excluding: action, in: settings) {
            return AppLocalization.format(
                "%@快捷键与%@冲突，未保存",
                locale: locale,
                [actionTitle, AppLocalization.string(conflict, locale: locale)]
            )
        }
        if isSystemShortcut(candidate) {
            return systemShortcutConflictMessage(for: action, locale: locale)
        }
        return nil
    }

    static func systemShortcutConflictMessage(
        for action: ClipboardPasteQueueShortcutAction,
        locale: Locale
    ) -> String {
        AppLocalization.format(
            "%@快捷键与系统或其他应用冲突，未能启用",
            locale: locale,
            [AppLocalization.string(action.title, locale: locale)]
        )
    }

    static func applyShortcutChange(
        _ candidate: VoiceInputHotkeyPreset?,
        for action: ClipboardPasteQueueShortcutAction,
        settings: inout FeatureSettings,
        locale: Locale,
        isSystemShortcut: @MainActor (VoiceInputHotkeyPreset) -> Bool = GlobalHotkeyManager.isSystemShortcut,
        register: @MainActor (VoiceInputHotkeyPreset) -> GlobalHotkeyRegistrationResult = { _ in .registered }
    ) -> ShortcutUpdateOutcome {
        guard let candidate else {
            settings.setClipboardPasteQueueHotkey(nil, for: action)
            return .cleared
        }
        if let message = shortcutValidationError(
            for: candidate, action: action, in: settings, locale: locale, isSystemShortcut: isSystemShortcut
        ) {
            settings.setClipboardPasteQueueHotkey(nil, for: action)
            return .rejected(message)
        }
        let normalized = VoiceInputHotkeyPreset(
            keyCode: candidate.keyCode,
            carbonModifiers: candidate.carbonModifiers,
            keyDisplayName: candidate.keyDisplayName
        )
        if register(normalized) != .registered {
            settings.setClipboardPasteQueueHotkey(nil, for: action)
            return .rejected(systemShortcutConflictMessage(for: action, locale: locale))
        }
        settings.setClipboardPasteQueueHotkey(normalized, for: action)
        return .saved(normalized)
    }
}
