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
    @State private var editingSkill: GlideSkill?
    @State private var isCreatingSkill = false
    @State private var skillImportError: String?

    private var availableChoices: [GlidePlugin.Choice] {
        GlidePlugin.Choice.available(in: store.state, source: modelSource)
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
                    AppLocalizedText("用语音或文字操作 Mac。任务期间，插件会将当前显示器画面和指令发送给所选模型，并控制鼠标和键盘。")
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
                        if availableChoices.isEmpty {
                            AppLocalizedText(modelSource == .local ? "尚未配置本地模型" : "尚未配置远端模型")
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                        } else {
                            Picker(AppLocalization.text("选择 AI 模型"), selection: modelSelection) {
                                Text(AppLocalization.text("选择 AI 模型")).tag(Optional<AIModelConfigurationReference>.none)
                                ForEach(availableChoices) { choice in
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
                    Divider()
                    VStack(alignment: .leading, spacing: 8) {
                        AppLocalizedText("自定义指令")
                            .font(.system(size: 13))
                        TextField(AppLocalization.text("自定义指令"), text: $plugin.options.instructions, axis: .vertical)
                            .lineLimit(1...4)
                            .textFieldStyle(SettingsGlassTextFieldStyle())
                        AppLocalizedText("按 ⌘D 切换语音，按一次 Esc 关闭 Glider 并停止任务。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                }
            }

            skillsCard
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .sheet(isPresented: $isCreatingSkill) {
            GlideSkillEditorSheet(skill: nil) { created in
                saveSkill(created)
                isCreatingSkill = false
            } onCancel: {
                isCreatingSkill = false
            }
        }
        .sheet(item: $editingSkill) { skill in
            GlideSkillEditorSheet(skill: skill) { updated in
                saveSkill(updated)
                editingSkill = nil
            } onCancel: {
                editingSkill = nil
            }
        }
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
                    HStack(spacing: 8) {
                        Button(AppLocalization.text("导入 Markdown")) {
                            importSkillMarkdown()
                        }
                        .keepsIntrinsicWidth()
                        .disabled(plugin.options.skills.count >= GlideSkill.maxCount)
                        Button(AppLocalization.text("添加 Skill")) {
                            skillImportError = nil
                            isCreatingSkill = true
                        }
                        .buttonStyle(SettingsTintedButtonStyle())
                        .keepsIntrinsicWidth()
                        .disabled(plugin.options.skills.count >= GlideSkill.maxCount)
                    }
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

                ForEach(plugin.options.skills) { skill in
                    Divider()
                    skillRow(skill)
                }
            }
        }
    }

    private func skillRow(_ skill: GlideSkill) -> some View {
        HStack(spacing: 10) {
            Toggle("", isOn: Binding(
                get: { skill.isEnabled },
                set: { enabled in
                    if let index = plugin.options.skills.firstIndex(where: { $0.id == skill.id }) {
                        plugin.options.skills[index].isEnabled = enabled
                    }
                }
            ))
            .labelsHidden()
            .toggleStyle(.switch)
            .accessibilityLabel(skill.name)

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
            Button(AppLocalization.text("编辑")) {
                skillImportError = nil
                editingSkill = skill
            }
            .buttonStyle(.borderless)
            .keepsIntrinsicWidth()
            Button(role: .destructive) {
                plugin.options.skills.removeAll { $0.id == skill.id }
            } label: {
                Image(systemName: "trash")
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(AppLocalization.text("删除"))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private func saveSkill(_ skill: GlideSkill) {
        if let index = plugin.options.skills.firstIndex(where: { $0.id == skill.id }) {
            plugin.options.skills[index] = skill
        } else if plugin.options.skills.count < GlideSkill.maxCount {
            plugin.options.skills.append(skill)
        }
    }

    private func importSkillMarkdown() {
        skillImportError = nil
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [UTType(filenameExtension: "md") ?? .plainText, .plainText]
        panel.allowsMultipleSelection = false
        WindowPlacement.prepareModal(panel, on: WindowPlacement.screenUnderMouse())
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let data = try Data(contentsOf: url)
            let fallbackName = url.deletingPathExtension().lastPathComponent
            let skill = try GlideSkill.parseMarkdown(data, fallbackName: fallbackName)
            saveSkill(skill)
        } catch {
            skillImportError = AppLocalization.text("无法导入 Skill 文件")
        }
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

private struct GlideSkillEditorSheet: View {
    let existing: GlideSkill?
    let onSave: (GlideSkill) -> Void
    let onCancel: () -> Void

    @State private var name = ""
    @State private var appsText = ""
    @State private var instructions = ""
    @State private var didLoad = false

    init(skill: GlideSkill?, onSave: @escaping (GlideSkill) -> Void, onCancel: @escaping () -> Void) {
        existing = skill
        self.onSave = onSave
        self.onCancel = onCancel
    }

    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !instructions.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                AppLocalizedText(existing == nil ? "添加 Skill" : "编辑 Skill")
                    .font(.system(size: 14, weight: .semibold))
                Spacer()
                Button(AppLocalization.text("取消"), action: onCancel)
                Button(AppLocalization.text("保存")) {
                    let skill = GlideSkill(
                        id: existing?.id ?? UUID(),
                        name: name,
                        appMatchers: GlideSkill.parseAppMatchers(appsText),
                        instructions: instructions,
                        isEnabled: existing?.isEnabled ?? true
                    )
                    onSave(skill)
                }
                .buttonStyle(SettingsTintedButtonStyle())
                .disabled(!canSave)
            }

            VStack(alignment: .leading, spacing: 6) {
                AppLocalizedText("名称")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
                TextField(AppLocalization.text("例如 QQ 音乐操控技巧"), text: $name)
                    .textFieldStyle(SettingsGlassTextFieldStyle())
            }

            VStack(alignment: .leading, spacing: 6) {
                AppLocalizedText("适用应用")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
                TextField(AppLocalization.text("应用名称或 Bundle ID，逗号分隔 · 留空则对所有应用生效"), text: $appsText)
                    .textFieldStyle(SettingsGlassTextFieldStyle())
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    AppLocalizedText("操控方案与技巧")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text(verbatim: "\(instructions.count)/\(GlideSkill.maxInstructionsLength)")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                TextEditor(text: $instructions)
                    .font(.system(size: 12))
                    .frame(minHeight: 160)
                    .padding(6)
                    .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 8))
                    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.primary.opacity(0.12)))
                    .onChange(of: instructions) { _, next in
                        if next.count > GlideSkill.maxInstructionsLength {
                            instructions = String(next.prefix(GlideSkill.maxInstructionsLength))
                        }
                    }
            }
        }
        .padding(18)
        .frame(width: 520)
        .onAppear {
            guard !didLoad else { return }
            didLoad = true
            if let existing {
                name = existing.name
                appsText = existing.appMatchers.joined(separator: ", ")
                instructions = existing.instructions
            }
        }
    }
}
