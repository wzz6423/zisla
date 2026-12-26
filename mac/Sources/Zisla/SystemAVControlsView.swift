import AppKit
import SwiftUI
import ZislaCore
import ZislaKit

struct SystemAVControlsView: View {
    @ObservedObject var service: SystemAVControls
    let settings: SystemAVControlSettings
    @Environment(\.locale) private var locale
    @Environment(\.islandControlStyle) private var controlStyle
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            MixerControlGrid {
                if settings.outputVolumeEnabled { outputRow }
                if settings.displayBrightnessEnabled { brightnessRow }
            }
            if settings.microphoneMuteEnabled { microphoneRow }
            if settings.externalDisplayControlsEnabled,
               settings.outputVolumeEnabled || settings.displayBrightnessEnabled,
               !Self.externalDisplayIDs().isEmpty {
                externalDisplays
            }
            if service.controlFailed { status("调整未生效", warning: true) }

        }
        .onAppear {
            service.setExternalDisplayIDs(Self.externalDisplayIDs())
            service.setMicrophoneMeterVisible(true)
        }
        .onDisappear {
            service.setExternalDisplayIDs(nil)
            service.setMicrophoneMeterVisible(false)
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)) { _ in
            service.setExternalDisplayIDs(Self.externalDisplayIDs())
        }
    }

    private var outputRow: some View {
        let output = service.output
        if controlStyle == .skeuomorphic {
            return AnyView(skeuomorphicLevelControl(
                "系统输出音量",
                symbol: "speaker.wave.2.fill",
                value: output?.level,
                writable: output?.canSetLevel == true,
                isMuted: output?.isMuted == true,
                accentColor: .zislaInfo,
                knobAccentColor: NSColor(calibratedRed: 0.24, green: 0.78, blue: 0.98, alpha: 1),
                knobIdentifier: "systemAV.knob.output",
                set: { value in
                    if let output { service.setOutput(value, expected: output.deviceID) }
                },
                trailingAccessory: {
                    if let output, let muted = output.isMuted {
                        MechanicalMuteButton(
                            isMuted: muted,
                            mutedSymbol: "speaker.slash.fill",
                            unmutedSymbol: "speaker.wave.2.fill",
                            isEnabled: output.canSetMute,
                            size: CGSize(width: 30, height: 22),
                            helpText: AppLocalization.string(muted ? "取消静音" : "静音", locale: locale),
                            accessibilityLabelText: AppLocalization.string(muted ? "取消静音" : "静音", locale: locale)
                        ) {
                            service.toggleOutputMute(expected: output.deviceID)
                        }
                        .accessibilityIdentifier("systemAV.mute.output")
                    }
                }
            ))
        }
        return AnyView(levelControl("系统输出音量", symbol: "speaker.wave.2.fill") {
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
                .buttonStyle(IslandPlainButtonStyle(addsSurface: true))
                .accessibilityLabel(AppLocalization.text(muted ? "取消静音" : "静音"))
                .help(AppLocalization.text(muted ? "取消静音" : "静音"))
                .disabled(!output.canSetMute)
            }
        })
    }

    private var brightnessRow: some View {
        let brightness = service.brightness
        if controlStyle == .skeuomorphic {
            return AnyView(skeuomorphicLevelControl(
                "屏幕亮度",
                symbol: "sun.max.fill",
                value: brightness?.level,
                writable: brightness?.canSetLevel == true,
                isMuted: false,
                accentColor: Color(red: 0.98, green: 0.74, blue: 0.22),
                knobAccentColor: NSColor(calibratedRed: 0.98, green: 0.74, blue: 0.22, alpha: 1),
                knobIdentifier: "systemAV.knob.brightness",
                set: { value in
                    if let brightness { service.setBrightness(value, expected: brightness.displayID) }
                },
                trailingAccessory: { EmptyView() }
            ))
        }
        return AnyView(levelControl("屏幕亮度", symbol: "sun.max.fill") {
            levelSlider("屏幕亮度", value: brightness?.level, writable: brightness?.canSetLevel == true) { value in
                if let brightness { service.setBrightness(value, expected: brightness.displayID) }
            }
        })
    }

    private func skeuomorphicLevelControl<Accessory: View>(
        _ title: String,
        symbol: String,
        value: Double?,
        writable: Bool,
        isMuted: Bool,
        accentColor: Color,
        knobAccentColor: NSColor,
        knobIdentifier: String,
        set: @escaping @MainActor @Sendable (Double) -> Void,
        @ViewBuilder trailingAccessory: () -> Accessory
    ) -> some View {
        HStack(spacing: 12) {
            if let value {
                MechanicalRotaryKnob(
                    value: value,
                    isEnabled: writable,
                    isMuted: isMuted,
                    accentColor: knobAccentColor,
                    accessibilityLabelText: AppLocalization.string(title, locale: locale)
                ) { next in
                    set(next)
                }
                .frame(width: 48, height: 48)
                .accessibilityIdentifier(knobIdentifier)
            }
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Label { AppLocalizedText(title) } icon: { Image(systemName: symbol) }
                        .font(.system(size: 12, weight: .medium))
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    if let value {
                        Text(value, format: .percent.precision(.fractionLength(0)))
                            .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                            .foregroundStyle(isMuted ? .tertiary : .secondary)
                            .contentTransition(.numericText())
                            .animation(reduceMotion ? nil : .snappy(duration: 0.16), value: Int((value * 100).rounded()))
                            .frame(minWidth: 34, alignment: .trailing)
                            .accessibilityHidden(true)
                    }
                    trailingAccessory()
                }
                if let value {
                    MechanicalFaderSlider(
                        title: AppLocalization.string(title, locale: locale),
                        value: value,
                        isEnabled: writable,
                        isMuted: isMuted,
                        accentColor: accentColor
                    ) { next in
                        set(next)
                    }
                } else {
                    HStack {
                        Spacer()
                        status("当前设备不支持")
                    }
                    .frame(minHeight: 22)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(Color.fillCard, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.strokeCard, lineWidth: 1)
        }
    }

    private func levelControl<Content: View>(
        _ title: String, symbol: String, @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label { AppLocalizedText(title) } icon: { Image(systemName: symbol) }
                .font(.system(size: 12, weight: .medium))
            HStack(spacing: 8) { content() }
                .frame(minHeight: 22)
        }
        .padding(12)
        .background(Color.fillCard, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.strokeCard, lineWidth: 1)
        }
    }

    private var microphoneRow: some View {
        let muted = service.input?.isMuted == true
        return controlRow("麦克风静音", symbol: muted ? "mic.slash.fill" : "mic.fill", tint: muted ? .zislaError : .primary) {
            MicrophoneLevelMeterView(spectrum: service.microphoneSpectrum, isMuted: muted)
            if let input = service.input {
                if controlStyle == .skeuomorphic {
                    MechanicalMicPlugButton(
                        isMuted: input.isMuted,
                        isEnabled: input.canSetMute,
                        helpText: AppLocalization.string(input.isMuted ? "取消静音" : "静音", locale: locale),
                        accessibilityLabelText: AppLocalization.string(input.isMuted ? "取消静音" : "静音", locale: locale)
                    ) {
                        service.toggleMicrophone()
                    }
                    .accessibilityIdentifier("systemAV.mute.microphone")
                } else {
                    Button {
                        service.toggleMicrophone()
                    } label: {
                        Image(systemName: input.isMuted ? "mic.slash.fill" : "mic.fill")
                            .foregroundStyle(input.isMuted ? Color.zislaWarning : .primary)
                            .frame(width: 26, height: 22)
                    }
                    .buttonStyle(IslandPlainButtonStyle(addsSurface: true))
                    .accessibilityLabel(AppLocalization.text(input.isMuted ? "取消静音" : "静音"))
                    .help(AppLocalization.text(input.isMuted ? "取消静音" : "静音"))
                    .disabled(!input.canSetMute)
                }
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
                externalDisplayRow(display)
            }
        }
    }

    func externalDisplayRow(_ display: ExternalDisplayLevels) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(displayName(display.displayID))
                .font(.system(size: 12, weight: .semibold))
            HStack(spacing: 16) {
                ForEach([ExternalDisplayControl.volume, .brightness], id: \.self) { control in
                    if let level = service.externalLevel(control, for: display) {
                        let key = control == .volume ? "音量" : "屏幕亮度"
                        HStack(spacing: 8) {
                            if controlStyle == .skeuomorphic {
                                MechanicalRotaryKnob(
                                    value: level,
                                    isEnabled: true,
                                    accentColor: control == .volume
                                        ? NSColor(calibratedRed: 0.24, green: 0.78, blue: 0.98, alpha: 1)
                                        : NSColor(calibratedRed: 0.98, green: 0.74, blue: 0.22, alpha: 1),
                                    accessibilityLabelText: AppLocalization.string(key, locale: locale)
                                ) {
                                    service.setExternalLevel($0, control: control, for: display)
                                }
                                .frame(width: 34, height: 34)
                            }
                            Image(systemName: control == .volume ? "speaker.wave.2.fill" : "sun.max.fill")
                                .foregroundStyle(.secondary)
                                .accessibilityHidden(true)
                            if controlStyle == .skeuomorphic {
                                MechanicalFaderSlider(
                                    title: AppLocalization.string(key, locale: locale),
                                    value: level,
                                    isEnabled: true,
                                    accentColor: control == .volume ? .zislaInfo : Color(red: 0.98, green: 0.74, blue: 0.22)
                                ) {
                                    service.setExternalLevel($0, control: control, for: display)
                                }
                                Text(level, format: .percent.precision(.fractionLength(0)))
                                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                                    .foregroundStyle(.secondary)
                                    .frame(width: 38, alignment: .trailing)
                                    .accessibilityHidden(true)
                            } else {
                                levelSlider(key, value: level, writable: true) {
                                    service.setExternalLevel($0, control: control, for: display)
                                }
                            }
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
            }
        }
        .padding(12)
        .background(Color.fillCard, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.strokeCard, lineWidth: 1)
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
        .background(Color.fillCard, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.strokeCard, lineWidth: 1)
        }
    }

    @ViewBuilder
    private func levelSlider(_ title: String, value: Double?, writable: Bool, set: @escaping @MainActor @Sendable (Double) -> Void) -> some View {
        if let value {
            Slider(value: Binding(get: { value }, set: { set($0) }), in: 0...1, step: 0.01)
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

struct MicrophoneLevelMeterView: View {
    @ObservedObject var spectrum: AudioSpectrumService
    var isMuted = false
    @Environment(\.islandControlStyle) private var controlStyle

    var body: some View {
        if spectrum.captureFailed {
            AppLocalizedText("未检测到可用的麦克风输入")
                .font(.system(size: 11))
                .foregroundStyle(Color.zislaWarning)
                .fixedSize(horizontal: false, vertical: true)
        } else {
            Group {
                if controlStyle == .skeuomorphic {
                    MechanicalMicrophoneMeterBar(rootMeanSquare: spectrum.rootMeanSquare, isMuted: isMuted)
                } else {
                    GeometryReader { geometry in
                        let segmentCount = Int(((geometry.size.width + 3) / 6).rounded(.up))
                        let activeCount = Self.activeSegmentCount(for: spectrum.rootMeanSquare, segmentCount: segmentCount)
                        HStack(spacing: 3) {
                            ForEach(0..<segmentCount, id: \.self) { index in
                                RoundedRectangle(cornerRadius: 1)
                                    .fill(index < activeCount ? Color.zislaSuccess : Color.secondary.opacity(0.25))
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 14)
                            }
                        }
                        .frame(height: 22)
                    }
                    .frame(height: 22)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(AppLocalization.text("麦克风输入音量"))
            .accessibilityValue(spectrum.rootMeanSquare.formatted(.percent.precision(.fractionLength(0))))
        }
    }

    static func activeSegmentCount(for rootMeanSquare: Float, segmentCount: Int) -> Int {
        guard rootMeanSquare.isFinite, rootMeanSquare > 0 else { return 0 }
        let level = min(max((20 * log10(rootMeanSquare) + 60) / 54, 0), 1)
        return Int((level * Float(segmentCount)).rounded(.up))
    }
}

struct SystemAVSettingsView: View {
    @ObservedObject var service: SystemAVControls
    @ObservedObject var mixer: ApplicationVolumeMixerService
    @ObservedObject var settingsStore: FeatureSettingsStore
    @Environment(\.locale) private var locale
    @Environment(\.colorScheme) private var colorScheme
    @State private var invalidShortcut = false

    private var settings: SystemAVControlSettings { settingsStore.settings.systemAVControls }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            settingsCard {
                setting("应用音量", symbol: "slider.horizontal.3", \.applicationVolumeMixingEnabled)
                    .disabled(!mixer.isSupported)
                if let error = mixer.errorMessage {
                    rowDivider
                    HStack(spacing: 8) {
                        Label(error, systemImage: "exclamationmark.triangle.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(Color.zislaWarning)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 8)
                        Button { mixer.retry() } label: { AppLocalizedText("重试") }
                            .buttonStyle(SettingsTintedButtonStyle())
                            .controlSize(.small)
                            .keepsIntrinsicWidth()
                    }
                    .padding(.leading, 46)
                    .padding(.trailing, 4)
                    .padding(.vertical, 8)
                    .settingsScrollTopRecede()
                }
            }

            settingsCard {
                setting("系统输出音量", symbol: "speaker.wave.2", \.systemAVControls.outputVolumeEnabled)
                rowDivider
                setting("屏幕亮度", symbol: "sun.max.fill", \.systemAVControls.displayBrightnessEnabled)
                rowDivider
                setting("外接显示器亮度与音量", symbol: "display", \.systemAVControls.externalDisplayControlsEnabled,
                        detail: "在显示器菜单中开启 DDC/CI，即可调节支持的亮度和扬声器音量。")
                rowDivider
                setting("麦克风静音", symbol: "mic.slash.fill", \.systemAVControls.microphoneMuteEnabled)
                if settings.microphoneMuteEnabled {
                    rowDivider
                    settingRow(symbol: "keyboard", title: "快捷键", isNested: true) {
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
                    if service.shortcutResult == .registrationFailed {
                        warning("无法注册麦克风静音快捷键")
                    }
                }
                rowDivider
                setting("摄像头占用提醒", symbol: "camera.fill", \.systemAVControls.cameraNoticeEnabled)
                rowDivider
                settingRow(symbol: "mic.fill", title: "麦克风占用提醒") {
                    HStack(spacing: 8) {
                        if !SystemAVHardware.microphoneUsageAvailable {
                            Text(verbatim: "macOS 14.4+")
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                        }
                        Toggle(isOn: Binding(
                            get: { settingsStore.settings.systemAVControls.microphoneNoticeEnabled },
                            set: { settingsStore.settings.systemAVControls.microphoneNoticeEnabled = $0 }
                        )) {
                            AppLocalizedText("麦克风占用提醒")
                        }
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .accessibilityIdentifier("麦克风占用提醒")
                    }
                }
                .disabled(!SystemAVHardware.microphoneUsageAvailable)
            }

            settingsCard {
                setting("在灵动岛显示音量和亮度", symbol: "rectangle.topthird.inset.filled",
                        \.systemAVControls.replacesSystemHUD,
                        detail: "按音量键或亮度键时显示当前数值。需要输入监控和辅助功能权限。")
                rowDivider
                setting("键盘背光反馈", symbol: "light.max", \.systemAVControls.keyboardBacklightHUDEnabled,
                        detail: "调节键盘背光时，在灵动岛显示亮度。仅支持可读取背光的键盘。")
                rowDivider
                setting("大写锁定反馈", symbol: "capslock.fill", \.systemAVControls.capsLockHUDEnabled,
                        detail: "切换 Caps Lock 时，在灵动岛显示开启或关闭状态。")
                if service.keyAccess == .unavailable {
                    warning("无法接收系统按键")
                }
                rowDivider
                settingRow(symbol: "sparkles.rectangle.stack", title: "显示样式") {
                    IslandOutlinedPicker(
                        selection: $settingsStore.settings.systemAVControls.hudStyle,
                        options: SystemAVHUDStyle.allCases,
                        title: { AppLocalization.text($0.titleKey) },
                        selectionID: "system-av-hud-style",
                        fontSize: 9,
                        height: SettingsControlMetrics.height(for: .regular)
                    )
                }
            }
        }
        .settingsSearchAnchor(.group(AppLocalization.string("系统音视频设置", locale: locale)))
    }

    private func settingsCard<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: 0) {
            content()
        }
        .padding(16)
        .background(
            Color.primary.opacity(colorScheme == .dark ? 0.045 : 0.025),
            in: RoundedRectangle(cornerRadius: 14, style: .continuous)
        )
    }

    private var rowDivider: some View {
        Divider().padding(.leading, 46)
    }

    private func settingRow<Trailing: View>(
        symbol: String? = nil,
        title: String,
        detail: String? = nil,
        isNested: Bool = false,
        @ViewBuilder trailing: () -> Trailing
    ) -> some View {
        HStack(spacing: 10) {
            if !isNested, let symbol {
                Image(systemName: symbol)
                    .font(.system(size: SettingsSection.badgeSymbolFontSize(for: symbol, base: 15, maxExtent: 24), weight: .medium))
                    .foregroundStyle(.white)
                    .skeuomorphicSymbolMotion(symbol)
                    .frame(width: 32, height: 32)
                    .background(SettingsSection.systemAV.iconColor(for: symbol), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(AppLocalization.string(title, locale: locale))
                    .font(.system(size: 13, weight: .medium))
                    .fitsLines(2)
                    .truncationMode(.tail)
                if let detail, !detail.isEmpty {
                    AppLocalizedText(detail)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .layoutPriority(1)
            Spacer(minLength: 8)
            trailing()
        }
        .padding(.leading, isNested || symbol == nil ? 46 : 4)
        .padding(.trailing, 4)
        .frame(maxWidth: .infinity, minHeight: 56)
        .skeuomorphicHoverGroup()
        .settingsScrollTopRecede()
        .settingsSearchAnchor(.row(AppLocalization.string(title, locale: locale)))
    }

    private func setting(
        _ title: String,
        symbol: String,
        _ keyPath: WritableKeyPath<FeatureSettings, Bool>,
        detail: String? = nil
    ) -> some View {
        settingRow(symbol: symbol, title: title, detail: detail) {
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
    }

    private func warning(_ title: String) -> some View {
        Label(AppLocalization.string(title, locale: locale), systemImage: "exclamationmark.triangle.fill")
            .font(.system(size: 10))
            .foregroundStyle(Color.zislaWarning)
            .frame(maxWidth: .infinity, minHeight: 30, alignment: .leading)
            .padding(.leading, 46)
            .padding(.trailing, 4)
    }
}
