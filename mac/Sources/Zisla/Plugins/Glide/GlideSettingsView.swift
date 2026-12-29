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
    @State private var modelSource: AIModelConfigurationSource
    @State private var skillImportError: String?
    private let showsGemmaDownload: Bool
    private let isGemmaInstalled: () -> Bool

    init(
        plugin: GlidePlugin,
        store: AIAgentStore,
        showsGemmaDownload: Bool = GlideGemma.executable != nil,
        isGemmaInstalled: @escaping () -> Bool = { GlideGemma.isInstalled }
    ) {
        self.plugin = plugin
        self.store = store
        self.showsGemmaDownload = showsGemmaDownload
        self.isGemmaInstalled = isGemmaInstalled
        _modelSource = State(initialValue: plugin.options.model?.source ?? .local)
    }

    private var availableChoices: [GlidePlugin.Choice] {
        GlidePlugin.Choice.available(in: store.state, source: modelSource)
    }

    private var configuredChoices: [GlidePlugin.Choice] {
        availableChoices.filter { !$0.isGemma || isGemmaInstalled() }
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
                    if showsGemmaDownload {
                        recommendedModelRow
                        Divider()
                    }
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
                    row("操作审批") {
                        DraggableGlassSelector(
                            selection: $plugin.options.approvalMode,
                            options: Array(GlideOptions.ApprovalMode.allCases),
                            selectionID: "glide-approval-mode-selection",
                            usesLiquidGlass: visualStyle == .transparent,
                            accessibilityLabel: { AppLocalization.text($0.title) },
                            onDragSelectionChange: { haptic(.alignment) }
                        ) { mode, isActive in
                            glassOption(mode.title, isActive: isActive)
                        }
                    }
                    Divider()
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 3) {
                            AppLocalizedText("展示操作光标")
                                .font(.system(size: 13))
                            AppLocalizedText("操作时在屏幕上显示光标")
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

            blockedAppsCard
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
    }

    private var recommendedModelRow: some View {
        let installed = isGemmaInstalled()
        let failed = installed ? plugin.gemmaUpdateFailed : plugin.gemmaDownloadFailed
        return HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: GlideGemma.name)
                    .font(.system(size: 12.5, weight: .medium))
                    .lineLimit(2)
                Text(verbatim: plugin.gemmaUpdateFailed ? AppLocalization.text("更新失败")
                    : installed ? AppLocalization.text("下载完成")
                    : plugin.gemmaDownloadFailed ? AppLocalization.text("下载失败")
                    : AppLocalization.text("推荐") + " · \(GlideGemma.displaySize)")
                    .font(.caption)
                    .foregroundStyle(plugin.gemmaUpdateFailed ? Color.red : Color.secondary)
            }
            Spacer(minLength: 8)
            UpdateProgressCapsule.modelDownload(
                progress: plugin.gemmaDownloadProgress,
                installed: installed,
                failed: failed,
                start: { plugin.startGemmaDownload() },
                update: { plugin.startGemmaUpdate() },
                cancel: plugin.cancelGemmaDownload
            )
            .fixedSize()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    var shortcutRow: some View {
        HStack(alignment: .top, spacing: 12) {
            AppLocalizedText("快捷键")
                .font(.system(size: 13))
                .frame(minHeight: HotkeyRecorder.controlHeight, alignment: .leading)
            Spacer(minLength: 8)
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 10) {
                    AppLocalizedText("语音")
                        .font(.caption)
                        .frame(width: 84, alignment: .leading)
                    HotkeyRecorder(hotkey: Binding(get: { plugin.options.hotkey }, set: { value in
                        if let value { plugin.options.hotkey = value }
                    }))
                }
                HStack(spacing: 10) {
                    AppLocalizedText("文字")
                        .font(.caption)
                        .frame(width: 84, alignment: .leading)
                    HotkeyRecorder(hotkey: Binding(get: { plugin.options.textHotkey }, set: { value in
                        if let value { plugin.options.textHotkey = value }
                    }))
                }
                HStack(spacing: 10) {
                    AppLocalizedText("选择目标")
                        .font(.caption)
                        .frame(width: 84, alignment: .leading)
                    HotkeyRecorder(hotkey: Binding(get: { plugin.options.pickHotkey }, set: { value in
                        if let value { plugin.options.pickHotkey = value }
                    }))
                }
                if let issue = plugin.hotkeyIssue {
                    Text(verbatim: issue)
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }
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

    private var blockedAppsCard: some View {
        card {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top, spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        AppLocalizedText("禁止操作的应用")
                            .font(.system(size: 13, weight: .semibold))
                        AppLocalizedText("阻止 Glider 截屏、启动或操控列表中的应用。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 12)
                    Button(AppLocalization.text("添加应用")) {
                        addBlockedApps()
                    }
                    .buttonStyle(SettingsTintedButtonStyle())
                    .keepsIntrinsicWidth()
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)

                ForEach(plugin.options.blockedBundleIdentifiers, id: \.self) { bundleID in
                    Divider()
                    blockedAppRow(bundleID)
                }
            }
        }
    }

    private func blockedAppRow(_ bundleID: String) -> some View {
        let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)
        let displayName = blockedAppDisplayName(for: bundleID, url: appURL)
        return HStack(spacing: 10) {
            if let appURL {
                Image(nsImage: NSWorkspace.shared.icon(forFile: appURL.path))
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 24, height: 24)
            } else {
                Image(systemName: "app.dashed")
                    .font(.system(size: 16))
                    .foregroundStyle(.secondary)
                    .frame(width: 24, height: 24)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: displayName)
                    .font(.system(size: 12.5, weight: .medium))
                    .lineLimit(1)
                Text(verbatim: bundleID)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer(minLength: 8)
            Button(role: .destructive) {
                plugin.options.removeBlockedApp(bundleIdentifier: bundleID)
            } label: {
                Image(systemName: "trash")
                    .frame(width: 24, height: 24)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .help(AppLocalization.text("删除"))
            .accessibilityLabel(Text(AppLocalization.text("删除") + " " + displayName))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private func blockedAppDisplayName(for bundleID: String, url: URL?) -> String {
        guard let url else { return bundleID }
        if let bundle = Bundle(url: url),
           let name = bundle.localizedInfoDictionary?["CFBundleDisplayName"] as? String
               ?? bundle.infoDictionary?["CFBundleDisplayName"] as? String
               ?? bundle.localizedInfoDictionary?["CFBundleName"] as? String
               ?? bundle.infoDictionary?["CFBundleName"] as? String,
           !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return name
        }
        let name = FileManager.default.displayName(atPath: url.path)
        return name.hasSuffix(".app") ? String(name.dropLast(4)) : name
    }

    private func addBlockedApps() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = [.applicationBundle]
        panel.directoryURL = URL(fileURLWithPath: "/Applications", isDirectory: true)
        WindowPlacement.prepareModal(panel, on: WindowPlacement.screenUnderMouse())
        guard panel.runModal() == .OK, !panel.urls.isEmpty else { return }
        for url in panel.urls {
            guard let bundleID = Bundle(url: url)?.bundleIdentifier else { continue }
            _ = plugin.options.addBlockedApp(bundleIdentifier: bundleID)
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
