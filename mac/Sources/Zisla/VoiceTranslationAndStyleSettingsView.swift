import AppKit
import SwiftUI
import ZislaCore
import ZislaKit

struct VoiceTranslationSettingsView: View {
    @ObservedObject var model: AppModel
    @ObservedObject private var settingsStore: FeatureSettingsStore
    let conflictMessage: (VoiceInputHotkeyPreset, String, String) -> String?

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.locale) private var locale
    @State private var translationHotkeyValidationMessage: String?

    init(
        model: AppModel,
        conflictMessage: @escaping (VoiceInputHotkeyPreset, String, String) -> String?
    ) {
        self.model = model
        settingsStore = model.settingsStore
        self.conflictMessage = conflictMessage
    }

    private var hasConfiguredModel: Bool {
        model.selectedVoiceModelConfiguration != nil
    }

    var body: some View {
        translationGroup
    }

    private var translationGroup: some View {
        groupCard("语音直译") {
            settingRow(
                symbol: "globe",
                title: "启用语音直译",
                detail: "根据当前识别结果直接翻译为目标语言"
            ) {
                Toggle("", isOn: $settingsStore.settings.voiceTranslationEnabled)
                    .labelsHidden()
                    .toggleStyle(.switch)
            }
            if settingsStore.settings.voiceTranslationEnabled {
                rowDivider
                settingRow(
                    title: "目标语言",
                    detail: "直译时输出的目标语言",
                    isNested: true
                ) {
                    Picker(
                        "",
                        selection: $settingsStore.settings.voiceTranslationTargetLanguage
                    ) {
                        ForEach(VoiceTranslationTargetLanguage.allCases) { language in
                            Text(language.nativeDisplayName).tag(language)
                        }
                    }
                    .labelsHidden()
                    .settingsGlassMenuPicker()
                    .keepsIntrinsicWidth()
                }
                rowDivider
                settingRow(
                    title: "直译快捷键",
                    detail: "按下后将本次语音直接翻译为目标语言",
                    isNested: true
                ) {
                    HStack(spacing: 4) {
                        HotkeyRecorder(
                            hotkey: Binding(
                                get: { settingsStore.settings.voiceTranslationHotkey },
                                set: { newValue in
                                    guard let newValue else {
                                        translationHotkeyValidationMessage = nil
                                        settingsStore.settings.voiceTranslationHotkey = nil
                                        return
                                    }
                                    if let message = conflictMessage(newValue, "语音直译快捷键", "语音直译快捷键") {
                                        translationHotkeyValidationMessage = message
                                        return
                                    }
                                    translationHotkeyValidationMessage = nil
                                    settingsStore.settings.voiceTranslationHotkey = newValue
                                }
                            )
                        )
                        if settingsStore.settings.voiceTranslationHotkey != nil {
                            Button {
                                translationHotkeyValidationMessage = nil
                                settingsStore.settings.voiceTranslationHotkey = nil
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                            .help(AppLocalization.string("清除快捷键", locale: locale))
                        }
                    }
                }
                if let translationHotkeyValidationMessage {
                    Label(translationHotkeyValidationMessage, systemImage: "exclamationmark.triangle.fill")
                        .font(.system(size: 10))
                        .foregroundStyle(Color.zislaWarning)
                        .padding(.leading, 46)
                        .frame(maxWidth: .infinity, minHeight: 30, alignment: .leading)
                }
                if !hasConfiguredModel {
                    rowDivider
                    settingRow(
                        symbol: "sparkles",
                        title: "将自动使用内置与系统翻译",
                        detail: "配置上方「语音整理模型」可提升直译质量并保留个人热词",
                        isNested: true
                    ) {
                        EmptyView()
                    }
                }
            }
        }
    }

    private func groupCard<Content: View>(
        _ title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                AppLocalizedText(title)
                    .font(.system(size: 13, weight: .semibold))
                Spacer()
            }
            .settingsScrollTopRecede()
            VStack(spacing: 0) {
                content()
            }
        }
        .padding(16)
        .background(
            Color.primary.opacity(colorScheme == .dark ? 0.045 : 0.025),
            in: RoundedRectangle(cornerRadius: 14, style: .continuous)
        )
        .settingsSearchAnchor(.group(AppLocalization.string(title, locale: locale)))
    }

    private func settingRow<Trailing: View>(
        symbol: String? = nil,
        title: String,
        detail: String,
        isNested: Bool = false,
        @ViewBuilder trailing: () -> Trailing
    ) -> some View {
        voiceSettingRow(symbol: symbol, title: title, detail: detail, isNested: isNested, locale: locale, trailing: trailing)
    }

    private var rowDivider: some View {
        voiceRowDivider
    }
}

/// Embedded inside the Voice Cleanup Model settings group and shown only when an AI cleanup model is selected.
struct VoiceAppStyleSettingsRows: View {
    @ObservedObject var model: AppModel
    @ObservedObject private var settingsStore: FeatureSettingsStore
    @Environment(\.locale) private var locale

    init(model: AppModel) {
        self.model = model
        settingsStore = model.settingsStore
    }

    private var runningCandidateApps: [NSRunningApplication] {
        let existing = Set(settingsStore.settings.voiceAppStyleRules.map { $0.bundleIdentifier.lowercased() })
        let currentBundleID = Bundle.main.bundleIdentifier?.lowercased()
        var seen = Set<String>()
        return NSWorkspace.shared.runningApplications
            .filter { app in
                guard app.activationPolicy == .regular,
                      let bundleID = app.bundleIdentifier?.trimmingCharacters(in: .whitespacesAndNewlines),
                      !bundleID.isEmpty else { return false }
                let normalized = bundleID.lowercased()
                return normalized != currentBundleID
                    && !existing.contains(normalized)
                    && seen.insert(normalized).inserted
            }
            .sorted { ($0.localizedName ?? $0.bundleIdentifier ?? "") < ($1.localizedName ?? $1.bundleIdentifier ?? "") }
    }

    var body: some View {
        VStack(spacing: 0) {
            voiceSettingRow(
                symbol: "app.badge.checkmark",
                title: "按应用切换风格",
                detail: "根据开始录音时的前台应用自动切换整理风格",
                locale: locale
            ) {
                Toggle("", isOn: $settingsStore.settings.voiceAppStyleEnabled)
                    .labelsHidden()
                    .toggleStyle(.switch)
            }
            if settingsStore.settings.voiceAppStyleEnabled {
                voiceRowDivider
                HStack(spacing: 8) {
                    Button {
                        addApplicationFromPanel()
                    } label: {
                        Label(AppLocalization.string("添加应用", locale: locale), systemImage: "plus")
                    }
                    .buttonStyle(SettingsTintedButtonStyle())
                    .controlSize(.small)

                    Menu {
                        let candidates = runningCandidateApps
                        if candidates.isEmpty {
                            Text(AppLocalization.string("暂无运行中且未添加的应用", locale: locale))
                        } else {
                            ForEach(candidates, id: \.processIdentifier) { app in
                                Button {
                                    guard let bundleID = app.bundleIdentifier else { return }
                                    let name = app.localizedName ?? SettingsView.appDisplayName(forBundleIdentifier: bundleID)
                                    addRule(bundleIdentifier: bundleID, appName: name)
                                } label: {
                                    Text(app.localizedName ?? app.bundleIdentifier ?? "")
                                }
                            }
                        }
                    } label: {
                        Label(AppLocalization.string("从运行中应用添加", locale: locale), systemImage: "app.dashed")
                    }
                    .settingsTintedMenuButton()
                    .controlSize(.small)

                    Spacer(minLength: 8)
                }
                .padding(.leading, 46)
                .padding(.trailing, 4)
                .frame(maxWidth: .infinity, minHeight: 42)

                if settingsStore.settings.voiceAppStyleRules.isEmpty {
                    voiceRowDivider
                    HStack(spacing: 8) {
                        Image(systemName: "square.stack.3d.up")
                            .foregroundStyle(.secondary)
                        VStack(alignment: .leading, spacing: 2) {
                            AppLocalizedText("尚未添加应用规则")
                                .font(.system(size: 11, weight: .medium))
                            AppLocalizedText("未匹配的应用将保持默认忠实整理")
                                .font(.system(size: 10))
                                .foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.leading, 46)
                    .padding(.vertical, 10)
                } else {
                    ForEach($settingsStore.settings.voiceAppStyleRules) { $rule in
                        voiceRowDivider
                        ruleRow($rule)
                    }
                }
            }
        }
    }

    private func ruleRow(_ rule: Binding<VoiceAppStyleRule>) -> some View {
        let currentRule = rule.wrappedValue
        let icon = SettingsView.appIcon(forBundleIdentifier: currentRule.bundleIdentifier)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Group {
                    if let icon {
                        Image(nsImage: icon)
                            .resizable()
                            .scaledToFit()
                    } else {
                        Image(systemName: "app")
                            .font(.system(size: 12, weight: .semibold))
                    }
                }
                .frame(width: 24, height: 24)

                VStack(alignment: .leading, spacing: 2) {
                    Text(currentRule.appName.isEmpty ? currentRule.bundleIdentifier : currentRule.appName)
                        .font(.system(size: 12, weight: .medium))
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Text(currentRule.bundleIdentifier)
                        .font(.system(size: 9, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                .layoutPriority(1)

                Spacer(minLength: 8)

                Picker(AppLocalization.string("风格预设", locale: locale), selection: rule.preset) {
                    ForEach(VoiceAppStylePreset.allCases) { preset in
                        AppLocalizedText(preset.titleKey).tag(preset)
                    }
                }
                .labelsHidden()
                .settingsGlassMenuPicker()
                .keepsIntrinsicWidth()

                Toggle("", isOn: rule.isEnabled)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.small)

                IconButton(
                    symbol: "trash",
                    help: AppLocalization.format("删除%@", locale: locale, [currentRule.appName.isEmpty ? currentRule.bundleIdentifier : currentRule.appName]),
                    size: .compact
                ) {
                    settingsStore.settings.voiceAppStyleRules.removeAll { $0.id == currentRule.id }
                }
            }

            if currentRule.preset == .custom {
                let instructionBinding = Binding<String>(
                    get: { rule.wrappedValue.customInstruction ?? "" },
                    set: { newValue in
                        let capped = String(newValue.prefix(VoiceAppStyleRule.maxCustomInstructionLength))
                        rule.wrappedValue.customInstruction = capped.isEmpty ? nil : capped
                    }
                )
                VStack(alignment: .leading, spacing: 4) {
                    TextField(
                        AppLocalization.string("输入自定义语气、精简度或标点偏好（不超过 300 字）", locale: locale),
                        text: instructionBinding,
                        axis: .vertical
                    )
                    .textFieldStyle(SettingsGlassTextFieldStyle())
                    .lineLimit(2...4)
                    .accessibilityLabel(AppLocalization.string("自定义风格说明", locale: locale))

                    HStack(spacing: 8) {
                        AppLocalizedText("自定义说明仅作为不可信偏好提示，无法覆盖输出格式或安全边界")
                            .font(.system(size: 9))
                            .foregroundStyle(.secondary)
                        Spacer(minLength: 8)
                        Text(
                            AppLocalization.format(
                                "%ld / %ld",
                                locale: locale,
                                [(rule.wrappedValue.customInstruction ?? "").count, VoiceAppStyleRule.maxCustomInstructionLength]
                            )
                        )
                        .font(.system(size: 9, design: .monospaced))
                        .foregroundStyle(.secondary)
                    }
                }
                .padding(.leading, 34)
            }
        }
        .padding(.leading, 46)
        .padding(.trailing, 4)
        .padding(.vertical, 10)
    }

    private func addApplicationFromPanel() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.treatsFilePackagesAsDirectories = false
        panel.allowedContentTypes = [.applicationBundle]
        panel.directoryURL = URL(fileURLWithPath: "/Applications", isDirectory: true)
        panel.prompt = AppLocalization.string("添加", locale: locale)
        WindowPlacement.prepareModal(panel, on: WindowPlacement.screenUnderMouse())

        guard panel.runModal() == .OK,
              let url = panel.url,
              let bundle = Bundle(url: url),
              let bundleID = bundle.bundleIdentifier?.trimmingCharacters(in: .whitespacesAndNewlines),
              !bundleID.isEmpty else {
            return
        }
        let appName = (bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
            ?? (bundle.object(forInfoDictionaryKey: kCFBundleNameKey as String) as? String)
            ?? url.deletingPathExtension().lastPathComponent
        addRule(bundleIdentifier: bundleID, appName: appName)
    }

    private func addRule(bundleIdentifier: String, appName: String) {
        let normalized = bundleIdentifier.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !normalized.isEmpty,
              !settingsStore.settings.voiceAppStyleRules.contains(where: { $0.bundleIdentifier.lowercased() == normalized }) else {
            return
        }
        settingsStore.settings.voiceAppStyleRules.append(
            VoiceAppStyleRule(bundleIdentifier: bundleIdentifier, appName: appName, preset: .defaultFaithful)
        )
    }
}

@MainActor
private var voiceRowDivider: some View {
    Divider().padding(.leading, 46)
}

@MainActor
private func voiceSettingRow<Trailing: View>(
    symbol: String? = nil,
    title: String,
    detail: String,
    isNested: Bool = false,
    locale: Locale,
    @ViewBuilder trailing: () -> Trailing
) -> some View {
    HStack(spacing: 10) {
        if !isNested, let symbol {
            Image(systemName: symbol)
                .font(.system(size: SettingsSection.badgeSymbolFontSize(for: symbol, base: 15, maxExtent: 24), weight: .medium))
                .foregroundStyle(.white)
                .skeuomorphicSymbolMotion(symbol)
                .frame(width: 32, height: 32)
                .background(SettingsSection.voice.iconColor(for: symbol), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        VStack(alignment: .leading, spacing: 2) {
            Text(AppLocalization.string(title, locale: locale))
                .font(.system(size: 13, weight: .medium))
                .fitsLines(2)
                .truncationMode(.tail)
            if !detail.isEmpty {
                AppLocalizedText(detail)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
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
