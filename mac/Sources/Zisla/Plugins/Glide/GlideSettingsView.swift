import SwiftUI
import ZislaCore
import ZislaKit

struct GlideSettingsView: View {
    @ObservedObject var plugin: GlidePlugin
    @ObservedObject var store: AIAgentStore
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.islandVisualStyle) private var visualStyle
    @Environment(\.islandHaptic) private var haptic
    @State private var modelSource: AIModelConfigurationSource = .local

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
                    VStack(alignment: .leading, spacing: 6) {
                        row("快捷键") {
                            HotkeyRecorder(hotkey: Binding(get: { plugin.options.hotkey }, set: { value in
                                if let value { plugin.options.hotkey = value }
                            }))
                        }
                        AppLocalizedText("按住快捷键 1 秒可使用语音，按住 2 秒可打字或使用语音。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 16)
                            .padding(.bottom, 10)
                        if let issue = plugin.hotkeyIssue {
                            Text(verbatim: issue)
                                .font(.caption)
                                .foregroundStyle(.orange)
                                .padding(.horizontal, 16)
                                .padding(.bottom, 10)
                        }
                    }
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
                    VStack(alignment: .leading, spacing: 8) {
                        AppLocalizedText("自定义指令")
                            .font(.system(size: 13))
                        TextField(AppLocalization.text("自定义指令"), text: $plugin.options.instructions, axis: .vertical)
                            .lineLimit(1...4)
                            .textFieldStyle(SettingsGlassTextFieldStyle())
                        AppLocalizedText("按 ⌘D 切换语音，1 秒内按两次 Esc 停止任务。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                }
            }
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
