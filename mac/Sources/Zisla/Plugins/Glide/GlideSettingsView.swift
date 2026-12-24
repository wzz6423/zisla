import AppKit
import SwiftUI
import UniformTypeIdentifiers
import ZislaCore
import ZislaKit

struct GlideSettingsView: View {
    @ObservedObject var plugin: GlidePlugin
    @ObservedObject var store: AIAgentStore
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.islandVisualStyle) private var visualStyle
    @Environment(\.islandHaptic) private var haptic
    @State private var modelSource: AIModelConfigurationSource = .local
    @State private var skillImportError: String?
    @State private var gemmaProgress: Int?
    @State private var gemmaDownload: Task<Void, Never>?

    private var availableChoices: [GlidePlugin.Choice] {
        GlidePlugin.Choice.available(in: store.state, source: modelSource)
    }

    private var configuredChoices: [GlidePlugin.Choice] {
        availableChoices.filter { !$0.isGemma }
    }

    private var modelSelection: Binding<AIModelConfigurationReference?> {
        Binding(
            get: {
                guard let current = plugin.options.model, current.source == modelSource else { return nil }
                return current
            },
            set: { plugin.options.model = $0 }
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            card {
                HStack(spacing: 12) {
                    Image(systemName: "cursorarrow.motionlines")
                        .font(.title2)
                        .foregroundStyle(Color(nsColor: .systemBlue))
                    AppLocalizedText("用语音或文字操作 Mac。任务期间，只向所选模型发送目标应用窗口画面和指令。Glider 仅向该应用发送输入，不移动系统指针或切换焦点。无法确认目标窗口时，任务会停止。")
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 12)
                    Toggle(AppLocalization.text("启用"), isOn: $plugin.options.enabled)
                        .toggleStyle(.switch)
                        .labelsHidden()
                        .accessibilityLabel(GlidePlugin.name)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
            }

            card {
                VStack(alignment: .leading, spacing: 0) {
                    recommendedModelRow
                    Divider()
                    row("使用模型") {
                        DraggableGlassSelector(
                            selection: $modelSource,
                            options: [.local, .channel],
                            selectionID: "glide-model-source-selection",
                            usesLiquidGlass: visualStyle == .transparent,
                            accessibilityLabel: { AppLocalization.text($0 == .local ? "本地模型" : "远端模型") },
                            onDragSelectionChange: { haptic(.alignment) }
                        ) { source, isActive in
                            glassOption(source == .local ? "本地模型" : "远端模型", isActive: isActive)
                        }
                    }
                    Divider()
                    row("选择 AI 模型") {
                        if configuredChoices.isEmpty {
                            AppLocalizedText(modelSource == .local ? "尚未配置本地模型" : "尚未配置远端模型")
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                        } else {
                            Picker(AppLocalization.text("选择 AI 模型"), selection: modelSelection) {
                                Text(AppLocalization.text("选择 AI 模型")).tag(Optional<AIModelConfigurationReference>.none)
                                ForEach(configuredChoices) { choice in
                                    Text(verbatim: choice.title).tag(Optional(choice.id))
                                }
                            }
                            .labelsHidden()
                            .settingsGlassMenuPicker()
                        }
                    }
                    Divider()
                    shortcutRow
                    Divider()
                    row("操作速度") {
                        DraggableGlassSelector(
                            selection: $plugin.options.speed,
                            options: Array(GlideOptions.Speed.allCases),
                            selectionID: "glide-speed-selection",
                            usesLiquidGlass: visualStyle == .transparent,
                            accessibilityLabel: { AppLocalization.text($0.title) },
                            onDragSelectionChange: { haptic(.alignment) }
                        ) { speed, isActive in
                            glassOption(speed.title, isActive: isActive)
                        }
                    }
                    Divider()
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 3) {
                            AppLocalizedText("展示操作光标")
                                .font(.system(size: 13))
                            AppLocalizedText("操作时在屏幕上显示光标和当前步骤提示")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 12)
                        Toggle(AppLocalization.text("展示操作光标"), isOn: $plugin.options.showCursor)
                            .toggleStyle(.switch)
                            .labelsHidden()
                            .accessibilityLabel(AppLocalization.text("展示操作光标"))
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                }
            }

            skillsCard
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onAppear {
            if let source = plugin.options.model?.source {
                modelSource = source
            }
        }
        .onChange(of: plugin.options.model) { _, next in
            if let source = next?.source {
                modelSource = source
            }
        }
        .settingsSearchAnchor(.row(GlidePlugin.name))
        .onDisappear { gemmaDownload?.cancel() }
    }

    private func downloadGemma() {
        guard gemmaDownload == nil else { return }
        gemmaProgress = 0
        gemmaDownload = Task { @MainActor in
            do {
                try await GlideGemma.install { gemmaProgress = $0 }
            } catch {}
            gemmaDownload = nil
        }
    }

    private var recommendedModelRow: some View {
        guard modelSource == .local, GlideGemma.executable != nil else { return AnyView(EmptyView()) }
        return AnyView(HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: GlideGemma.name)
                    .font(.system(size: 13))
                AppLocalizedText("推荐")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if GlideGemma.isInstalled {
                Button(
                    AppLocalization.text("使用模型")
                ) {
                    plugin.options.model = GlideGemma.reference
                }
                .buttonStyle(.borderless)
            } else if gemmaDownload != nil {
                Text(verbatim: AppLocalization.text("正在下载 %ld%%", gemmaProgress ?? 0))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Button(AppLocalization.text("取消")) { gemmaDownload?.cancel() }
                    .buttonStyle(.borderless)
            } else {
                Button(AppLocalization.text("下载"), action: downloadGemma)
                    .buttonStyle(.borderless)
            }
        }
        .padding(.vertical, 11))
    }

    var shortcutRow: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                AppLocalizedText("快捷键")
                    .font(.system(size: 13))
                AppLocalizedText("按住快捷键 1 秒可使用语音，按住 2 秒可打字或使用语音。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if let issue = plugin.hotkeyIssue {
                    Text(verbatim: issue)
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }
            Spacer(minLength: 0)
            HotkeyRecorder(hotkey: Binding(get: { plugin.options.hotkey }, set: { value in
                if let value { plugin.options.hotkey = value }
            }))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private var skillsCard: some View {
        card {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top, spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        AppLocalizedText("应用操控 Skill")
                            .font(.system(size: 13, weight: .semibold))
                        AppLocalizedText("添加应用操控方案或快捷键技巧，Glider 操作对应应用时会自动参考。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 12)
                    Button(AppLocalization.text("导入 Skill")) {
                        importSkills()
                    }
                    .buttonStyle(SettingsTintedButtonStyle())
                    .keepsIntrinsicWidth()
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)

                if let skillImportError {
                    Text(verbatim: skillImportError)
                        .font(.caption)
                        .foregroundStyle(.orange)
                        .padding(.horizontal, 16)
                        .padding(.bottom, 10)
                }

                ForEach($plugin.options.skills) { skill in
                    Divider()
                    skillRow(skill)
                }
            }
        }
    }

    private func skillRow(_ binding: Binding<GlideSkill>) -> some View {
        let skill = binding.wrappedValue
        return HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(verbatim: skill.name)
                        .font(.system(size: 12.5, weight: .medium))
                        .lineLimit(1)
                    if skill.appMatchers.isEmpty {
                        Text(AppLocalization.text("通用"))
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1)
                            .background(Color.primary.opacity(0.06), in: Capsule())
                    } else {
                        ForEach(skill.appMatchers.prefix(3), id: \.self) { app in
                            Text(verbatim: app)
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1)
                                .background(Color.primary.opacity(0.06), in: Capsule())
                        }
                    }
                }
                Text(verbatim: skill.instructions)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            Spacer(minLength: 8)
            Toggle(skill.name, isOn: binding.isEnabled)
                .toggleStyle(.switch)
                .labelsHidden()
                .fixedSize()
            Button(role: .destructive) {
                plugin.options.skills.removeAll { $0.id == skill.id }
            } label: {
                Image(systemName: "trash")
                    .frame(width: 24, height: 24)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .help(AppLocalization.text("删除"))
            .accessibilityLabel(Text(AppLocalization.text("删除") + " " + skill.name))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private func importSkills() {
        skillImportError = nil
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = GlideSkill.supportedFileExtensions.sorted().compactMap { UTType(filenameExtension: $0) }
        WindowPlacement.prepareModal(panel, on: WindowPlacement.screenUnderMouse())
        guard panel.runModal() == .OK, !panel.urls.isEmpty else { return }
        var imported: [GlideSkill] = []
        for url in panel.urls {
            if let skills = try? GlideSkill.importFromURL(url) {
                imported.append(contentsOf: skills)
            }
        }
        guard !imported.isEmpty else {
            skillImportError = AppLocalization.text("无法导入 Skill 文件")
            return
        }
        plugin.options.skills = GlideSkill.merge(imported, into: plugin.options.skills)
    }

    private func card<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                Color.primary.opacity(colorScheme == .dark ? 0.045 : 0.025),
                in: RoundedRectangle(cornerRadius: 14)
            )
    }

    private func glassOption(_ key: String, isActive: Bool) -> some View {
        Text(AppLocalization.text(key))
            .fitsSingleLine()
            .font(.system(size: 11, weight: isActive ? .semibold : .medium))
            .foregroundStyle(isActive ? Color.primary : Color.secondary)
            .padding(.horizontal, 12)
            .frame(minHeight: 24)
            .skeuomorphicHoverGroup()
    }

    private func row<Control: View>(_ titleKey: String, @ViewBuilder control: () -> Control) -> some View {
        HStack(spacing: 12) {
            AppLocalizedText(titleKey)
                .font(.system(size: 13))
            Spacer(minLength: 12)
            control()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }
}
