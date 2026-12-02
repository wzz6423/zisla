import AppKit
import SwiftUI
import ZislaCore
import ZislaKit

struct SystemAVControlsView: View {
    @ObservedObject var service: SystemAVControls
    let settings: SystemAVControlSettings
    @Environment(\.locale) private var locale

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if settings.outputVolumeEnabled { outputRow }
            if settings.displayBrightnessEnabled {
                controlRow("屏幕亮度", symbol: "sun.max.fill") {
                    levelSlider("屏幕亮度", value: service.brightness?.level, writable: service.brightness?.canSetLevel == true) { value in
                        if let brightness = service.brightness { service.setBrightness(value, expected: brightness.displayID) }
                    }
                }
            }
            if settings.microphoneMuteEnabled { microphoneRow }
            if settings.externalDisplayControlsEnabled && (settings.outputVolumeEnabled || settings.displayBrightnessEnabled) {
                externalDisplays
            }
            if service.controlFailed { status("调整未生效", warning: true) }

        }
        .onAppear { service.setExternalDisplayIDs(Self.externalDisplayIDs()) }
        .onDisappear { service.setExternalDisplayIDs(nil) }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)) { _ in
            service.setExternalDisplayIDs(Self.externalDisplayIDs())
        }
    }

    private var outputRow: some View {
        let output = service.output
        return controlRow("系统输出音量", symbol: "speaker.wave.2.fill") {
            levelSlider("系统输出音量", value: output?.level, writable: output?.canSetLevel == true) { value in
                if let output { service.setOutput(value, expected: output.deviceID) }
            }
            if let output, let muted = output.isMuted {
                Button {
                    service.toggleOutputMute(expected: output.deviceID)
                } label: {
                    Image(systemName: muted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                        .foregroundStyle(muted ? Color.zislaWarning : .primary)
                        .frame(width: 26, height: 22)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(AppLocalization.text(muted ? "取消静音" : "静音"))
                .help(AppLocalization.text(muted ? "取消静音" : "静音"))
                .disabled(!output.canSetMute)
            }
        }
    }

    private var microphoneRow: some View {
        let muted = service.input?.isMuted == true
        return controlRow("麦克风静音", symbol: muted ? "mic.slash.fill" : "mic.fill", tint: muted ? .zislaError : .primary) {
            Spacer()
            if let input = service.input {
                status(input.isMuted ? "已开启" : "已关闭")
                Button(input.isMuted ? AppLocalization.text("取消静音") : AppLocalization.text("静音")) {
                    service.toggleMicrophone()
                }
                .disabled(!input.canSetMute)
            } else {
                status("当前设备不支持")
            }
        }
    }

    @ViewBuilder
    private var externalDisplays: some View {
        if service.externalScanInProgress {
            status("正在检测显示器")
        } else if service.externalDisplays.isEmpty {
            HStack {
                status("未检测到支持 DDC/CI 的显示器")
                Spacer()
                Button { service.reloadExternalDisplays() } label: { AppLocalizedText("重试") }
            }
        } else {
            ForEach(service.externalDisplays) { display in
                VStack(alignment: .leading, spacing: 10) {
                    Text(displayName(display.displayID)).font(.system(size: 12, weight: .semibold))
                    ForEach([ExternalDisplayControl.brightness, .volume], id: \.self) { control in
                        if let level = service.externalLevel(control, for: display) {
                            let key = control == .volume ? "音量" : "屏幕亮度"
                            HStack {
                                AppLocalizedText(key).frame(width: 132, alignment: .leading)
                                levelSlider(key, value: level, writable: true) {
                                    service.setExternalLevel($0, control: control, for: display)
                                }
                            }
                        }
                    }
                }
                .padding(12)
                .islandGlassSurface(.card, cornerRadius: 12)
            }
        }
    }

    private func controlRow<Content: View>(
        _ title: String, symbol: String, tint: Color = .primary, @ViewBuilder content: () -> Content
    ) -> some View {
        HStack(spacing: 12) {
            Label {
                AppLocalizedText(title)
            } icon: {
                Image(systemName: symbol).foregroundStyle(tint)
            }
            .frame(width: 175, alignment: .leading)
            content()
        }
        .padding(12)
        .islandGlassSurface(.card, cornerRadius: 12)
    }

    @ViewBuilder
    private func levelSlider(_ title: String, value: Double?, writable: Bool, set: @escaping @MainActor @Sendable (Double) -> Void) -> some View {
        if let value {
            Slider(value: Binding(get: { value }, set: set), in: 0...1, step: 0.01)
                .accessibilityLabel(AppLocalization.text(title))
                .accessibilityValue(value.formatted(.percent.precision(.fractionLength(0))))
                .disabled(!writable)
            Text(value, format: .percent.precision(.fractionLength(0)))
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundStyle(.secondary)
                .frame(width: 46, alignment: .trailing)
                .accessibilityHidden(true)
        } else {
            Spacer()
            status("当前设备不支持")
        }
    }

    private func status(_ key: String, warning: Bool = false) -> some View {
        AppLocalizedText(key)
            .font(.system(size: 11))
            .foregroundStyle(warning ? Color.zislaWarning : .secondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private static func externalDisplayIDs() -> [CGDirectDisplayID] {
        NSScreen.screens.compactMap { ScreenSnapshot(screen: $0)?.displayID }
            .filter { CGDisplayIsBuiltin($0) == 0 }.sorted()
    }

    private func displayName(_ identifier: CGDirectDisplayID) -> String {
        NSScreen.screens.first { ScreenSnapshot(screen: $0)?.displayID == identifier }?.localizedName
            ?? AppLocalization.string("外接显示器", locale: locale)
    }
}

struct SystemAVSettingsView: View {
    @ObservedObject var service: SystemAVControls
    @ObservedObject var mixer: ApplicationVolumeMixerService
    @ObservedObject var settingsStore: FeatureSettingsStore
    var openPermissionSettings: @MainActor (URL) -> Void = { _ = NSWorkspace.shared.open($0) }
    @Environment(\.locale) private var locale
    @State private var invalidShortcut = false

    private var settings: SystemAVControlSettings { settingsStore.settings.systemAVControls }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            setting("应用音量", \.applicationVolumeMixingEnabled)
                .disabled(!mixer.isSupported)
            permissionRow(.systemAudio, title: OnboardingPermissionID.systemAudio.titleKey)
                .disabled(!mixer.isSupported || !settingsStore.settings.applicationVolumeMixingEnabled)
            if let error = mixer.errorMessage {
                HStack {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(Color.zislaWarning)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    Button { mixer.retry() } label: { AppLocalizedText("重试") }
                }
            }
            Divider()
            setting("系统输出音量", \.systemAVControls.outputVolumeEnabled)
            setting("屏幕亮度", \.systemAVControls.displayBrightnessEnabled)
            setting("外接显示器 DDC/CI", \.systemAVControls.externalDisplayControlsEnabled)
            setting("麦克风静音", \.systemAVControls.microphoneMuteEnabled)
            if settings.microphoneMuteEnabled {
                HStack {
                    AppLocalizedText("快捷键")
                    Spacer()
                    HotkeyRecorder(hotkey: Binding(
                        get: { settings.microphoneMuteShortcut },
                        set: { hotkey in
                            guard let hotkey else { return }
                            invalidShortcut = hotkey.carbonModifiers == 0
                            if !invalidShortcut { settingsStore.settings.systemAVControls.microphoneMuteShortcut = hotkey }
                        }
                    ))
                }
                if invalidShortcut {
                    warning("快捷键需包含修饰键")
                }
                if service.shortcutResult == .inputMonitoringPermissionRequired && service.keyAccess != .inputMonitoringRequired {
                    permissionRow(.inputMonitoring, title: "需要输入监控权限")
                } else if service.shortcutResult == .registrationFailed {
                    warning("无法注册麦克风静音快捷键")
                }
            }
            setting("摄像头占用提醒", \.systemAVControls.cameraNoticeEnabled)
            HStack {
                setting("麦克风占用提醒", \.systemAVControls.microphoneNoticeEnabled)
                    .disabled(!SystemAVHardware.microphoneUsageAvailable)
                if !SystemAVHardware.microphoneUsageAvailable {
                    Text(verbatim: "macOS 14.4+").foregroundStyle(.secondary)
                }
            }
            Divider()
            setting("替换系统音量和亮度 HUD", \.systemAVControls.replacesSystemHUD)
            setting("键盘背光反馈", \.systemAVControls.keyboardBacklightHUDEnabled)
            setting("大写锁定反馈", \.systemAVControls.capsLockHUDEnabled)
            switch service.keyAccess {
            case .inputMonitoringRequired: permissionRow(.inputMonitoring, title: "需要输入监控权限")
            case .accessibilityRequired: permissionRow(.accessibility, title: "需要辅助功能权限")
            case .unavailable: warning("无法接收系统按键")
            case .inactive, .active: EmptyView()
            }
            HStack {
                AppLocalizedText("HUD 样式")
                Spacer()
                Picker(selection: $settingsStore.settings.systemAVControls.hudStyle) {
                    ForEach(SystemAVHUDStyle.allCases, id: \.self) { style in
                        AppLocalizedText(style.titleKey).tag(style)
                    }
                } label: {
                    AppLocalizedText("HUD 样式")
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .fixedSize()
            }
            .settingsSearchAnchor(.row(AppLocalization.string("HUD 样式", locale: locale)))
        }
        .font(.system(size: 13))
        .padding(.horizontal, 4)
        .padding(.top, 12)
        .disabled(!settingsStore.settings.volumeMixerEnabled)
    }

    private func setting(_ title: String, _ keyPath: WritableKeyPath<FeatureSettings, Bool>) -> some View {
        HStack {
            AppLocalizedText(title)
            Spacer()
            Toggle(isOn: Binding(
                get: { settingsStore.settings[keyPath: keyPath] },
                set: { settingsStore.settings[keyPath: keyPath] = $0 }
            )) {
                AppLocalizedText(title)
            }
            .labelsHidden()
            .toggleStyle(.switch)
            .accessibilityIdentifier(title)
        }
        .settingsSearchAnchor(.row(AppLocalization.string(title, locale: locale)))
    }

    private func permissionRow(_ permission: OnboardingPermissionID, title: String) -> some View {
        HStack {
            AppLocalizedText(title)
            Spacer()
            Button { openPermissionSettings(permission.settingsURL) } label: {
                AppLocalizedText("打开设置")
            }
            .accessibilityHint(AppLocalization.string(title, locale: locale))
            .accessibilityIdentifier("permission-\(permission.rawValue)")
        }
        .settingsSearchAnchor(.row(AppLocalization.string(title, locale: locale)))
    }

    private func warning(_ title: String) -> some View {
        AppLocalizedText(title)
            .foregroundStyle(Color.zislaWarning)
            .fixedSize(horizontal: false, vertical: true)
    }
}
