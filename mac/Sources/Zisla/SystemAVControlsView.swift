import AppKit
import SwiftUI
import ZislaCore
import ZislaKit

struct SystemAVControlsView: View {
    @ObservedObject var service: SystemAVControls
    @ObservedObject var settingsStore: FeatureSettingsStore
    @Environment(\.locale) private var locale
    @State private var showsSettings = false
    @State private var invalidShortcut = false

    private var settings: SystemAVControlSettings { settingsStore.settings.systemAVControls }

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
            DisclosureGroup(isExpanded: $showsSettings) {
                systemSettings
                    .padding(.top, 8)
            } label: {
                Label {
                    AppLocalizedText("系统音视频设置")
                } icon: {
                    Image(systemName: "slider.horizontal.3")
                }
                .font(.system(size: 12, weight: .semibold))
            }
            .padding(12)
            .islandGlassSurface(.card, cornerRadius: 12)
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

    private var systemSettings: some View {
        VStack(alignment: .leading, spacing: 7) {
            setting("系统输出音量", \.outputVolumeEnabled)
            setting("屏幕亮度", \.displayBrightnessEnabled)
            setting("外接显示器 DDC/CI", \.externalDisplayControlsEnabled)
            setting("麦克风静音", \.microphoneMuteEnabled)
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
                    status("快捷键需包含修饰键", warning: true)
                }
                if service.shortcutResult == .inputMonitoringPermissionRequired {
                    permissionRow(.inputMonitoring)
                } else if service.shortcutResult == .registrationFailed {
                    status("无法注册麦克风静音快捷键", warning: true)
                }
            }
            setting("摄像头占用提醒", \.cameraNoticeEnabled)
            HStack {
                setting("麦克风占用提醒", \.microphoneNoticeEnabled)
                    .disabled(!SystemAVHardware.microphoneUsageAvailable)
                if !SystemAVHardware.microphoneUsageAvailable {
                    Text(verbatim: "macOS 14.4+").foregroundStyle(.secondary)
                }
            }
            setting("替换系统音量和亮度 HUD", \.replacesSystemHUD)
            setting("键盘背光反馈", \.keyboardBacklightHUDEnabled)
            setting("大写锁定反馈", \.capsLockHUDEnabled)
            switch service.keyAccess {
            case .inputMonitoringRequired: permissionRow(.inputMonitoring)
            case .accessibilityRequired: permissionRow(.accessibility)
            case .unavailable: status("无法接收系统按键", warning: true)
            case .inactive, .active: EmptyView()
            }
            Picker(selection: $settingsStore.settings.systemAVControls.hudStyle) {
                ForEach(SystemAVHUDStyle.allCases, id: \.self) { style in
                    AppLocalizedText(style.titleKey).tag(style)
                }
            } label: {
                AppLocalizedText("HUD 样式")
            }
            .pickerStyle(.segmented)
        }
        .font(.system(size: 12))
    }

    private func setting(_ title: String, _ keyPath: WritableKeyPath<SystemAVControlSettings, Bool>) -> some View {
        Toggle(isOn: Binding(get: { settings[keyPath: keyPath] },
                             set: { settingsStore.settings.systemAVControls[keyPath: keyPath] = $0 })) {
            AppLocalizedText(title)
        }
        .toggleStyle(.switch)
    }

    private func permissionRow(_ permission: OnboardingPermissionID) -> some View {
        HStack {
            status(permission == .accessibility ? "需要辅助功能权限" : "需要输入监控权限", warning: true)
            Spacer()
            Button(AppLocalization.text("打开设置")) { NSWorkspace.shared.open(permission.settingsURL) }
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
