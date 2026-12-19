import SwiftUI
import ZislaCore
import ZislaKit

struct GlideSettingsView: View {
    let model: AppModel
    @ObservedObject var plugin: GlidePlugin
    @ObservedObject var store: AIAgentStore

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "cursorarrow.motionlines")
                    .font(.title2)
                    .foregroundStyle(Color.accentColor)
                Text(verbatim: GlidePlugin.name).font(.headline)
                Spacer()
                if plugin.options.enabled {
                    Button(AppLocalization.text("打开"), action: plugin.toggle)
                }
                Toggle(AppLocalization.text("启用"), isOn: $plugin.options.enabled)
                    .toggleStyle(.switch).labelsHidden()
                    .accessibilityLabel(GlidePlugin.name)
            }
            AppLocalizedText("用语音或文字操作 Mac。任务期间，插件会将当前显示器画面和指令发送给所选模型，并控制鼠标和键盘。")
                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if plugin.options.enabled {
                Divider()
                HStack {
                    Picker(AppLocalization.text("使用模型"), selection: $plugin.options.model) {
                        Text(AppLocalization.text("选择 AI 模型")).tag(Optional<AIModelConfigurationReference>.none)
                        ForEach(GlidePlugin.Choice.available(in: store.state)) { choice in
                            Text(verbatim: choice.title).tag(Optional(choice.id))
                        }
                    }
                    .settingsGlassMenuPicker()
                    Spacer()
                    AppLocalizedText("快捷键")
                    HotkeyRecorder(hotkey: Binding(get: { plugin.options.hotkey }, set: { value in
                        if let value { plugin.options.hotkey = value }
                    }))
                }
                if let issue = plugin.hotkeyIssue {
                    Text(verbatim: issue).font(.caption).foregroundStyle(.orange)
                }
                Picker(AppLocalization.text("操作速度"), selection: $plugin.options.speed) {
                    ForEach(GlideOptions.Speed.allCases, id: \.self) { speed in
                        AppLocalizedText(speed.title).tag(speed)
                    }
                }
                .pickerStyle(.segmented)
                TextField(AppLocalization.text("自定义指令"), text: $plugin.options.instructions, axis: .vertical)
                    .lineLimit(1...3)
                    .textFieldStyle(SettingsGlassTextFieldStyle())
                AppLocalizedText("按 ⌘D 切换语音，1 秒内按两次 Esc 停止任务。")
                    .font(.caption).foregroundStyle(.secondary)
                DisclosureGroup(AppLocalization.text("本地模型")) {
                    AIAgentModuleView(model: model, configurationScope: .localModels)
                }
                DisclosureGroup(AppLocalization.text("远端模型与凭据")) {
                    AIAgentModuleView(model: model, configurationScope: .remoteModels)
                }
            }
        }
        .padding(16)
        .background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 14))
        .settingsSearchAnchor(.row(GlidePlugin.name))
    }
}
