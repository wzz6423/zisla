import Foundation
import ZislaCore
import ZislaKit

@MainActor
enum ClipboardPasteQueuePresentation {
    static func stateText(_ state: ClipboardPasteQueue.State, locale: Locale) -> String {
        switch state {
        case .idle: AppLocalization.string("没有待粘贴的项目", locale: locale)
        case .collecting(let count): AppLocalization.format("正在收集（%ld 项）", locale: locale, [count])
        case .ready(let count): AppLocalization.format("待粘贴（%ld 项）", locale: locale, [count])
        case .pasting: AppLocalization.string("正在提交粘贴", locale: locale)
        }
    }

    static func feedbackKey(_ feedback: ClipboardPasteQueue.Feedback) -> String {
        switch feedback {
        case .permissionRequired: "顺序粘贴需要辅助功能权限"
        case .targetUnavailable: "请聚焦支持粘贴的非敏感目标"
        case .targetChanged: "粘贴目标已改变。请重新聚焦后重试"
        case .clipboardUnavailable: "无法准备剪贴板。项目仍在队列中"
        case .clipboardChanged: "剪贴板已更新。项目仍在队列中"
        case .pasteFailed: "无法提交粘贴。项目仍在队列中"
        case .restoreFailed: "无法恢复上一次复制的内容"
        case .submitted: "已发送粘贴请求"
        }
    }

    static func shortcutConflict(for hotkey: VoiceInputHotkeyPreset, in settings: FeatureSettings) -> String? {
        if settings.voiceInputEnabled, hotkey.conflicts(with: settings.voiceInputHotkeyPreset) { return "语音输入" }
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
}
