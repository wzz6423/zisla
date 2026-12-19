import SwiftUI
import ZislaCore
import ZislaKit

struct GlideSettingsView: View {
    let model: AppModel
    @ObservedObject var plugin: GlidePlugin
    @ObservedObject var store: AIAgentStore
    @Environment(\.colorScheme) private var colorScheme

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
                    if plugin.options.enabled {
                        Button(AppLocalization.text("打开"), action: plugin.toggle)
                    }
                    Toggle(AppLocalization.text("启用"), isOn: $plugin.options.enabled)
                        .toggleStyle(.switch)
                        .labelsHidden()
                        .accessibilityLabel(GlidePlugin.name)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
            }

            section("Glide") {
                card {
                    VStack(alignment: .leading, spacing: 0) {
                        row("使用模型") {
                            Picker(AppLocalization.text("使用模型"), selection: $plugin.options.model) {
                                Text(AppLocalization.text("选择 AI 模型")).tag(Optional<AIModelConfigurationReference>.none)
                                ForEach(GlidePlugin.Choice.available(in: store.state)) { choice in
                                    Text(verbatim: choice.title).tag(Optional(choice.id))
                                }
                            }
                            .labelsHidden()
                            .settingsGlassMenuPicker()
                        }
                        Divider()
                        VStack(alignment: .leading, spacing: 6) {
                            row("快捷键") {
                                HotkeyRecorder(hotkey: Binding(get: { plugin.options.hotkey }, set: { value in
                                    if let value { plugin.options.hotkey = value }
                                }))
                            }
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
                            Picker(AppLocalization.text("操作速度"), selection: $plugin.options.speed) {
                                ForEach(GlideOptions.Speed.allCases, id: \.self) { speed in
                                    AppLocalizedText(speed.title).tag(speed)
                                }
                            }
                            .labelsHidden()
                            .pickerStyle(.segmented)
                            .frame(maxWidth: 280)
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

            section("本地模型", localized: true) {
                card {
                    AIAgentModuleView(model: model, configurationScope: .localModels)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(6)
                }
            }

            section("远端模型与凭据", localized: true) {
                card {
                    AIAgentModuleView(model: model, configurationScope: .remoteModels)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(6)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .settingsSearchAnchor(.row(GlidePlugin.name))
    }

    private func section<Content: View>(
        _ title: String,
        localized: Bool = false,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Group {
                if localized {
                    AppLocalizedText(title)
                } else {
                    Text(verbatim: title)
                }
            }
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 4)
            content()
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
