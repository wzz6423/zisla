import SwiftUI
import ZislaCore
import ZislaKit

struct AgentChatView: View {
    @ObservedObject var plugin: AgentChatPlugin
    let model: AppModel
    @State private var deleting: AgentChatSession?

    var body: some View {
        HStack(spacing: 0) {
            VStack(spacing: 10) {
                HStack {
                    AppLocalizedText(AgentChatPlugin.titleKey).font(.headline)
                    Spacer()
                    Button {
                        plugin.newChat(model: plugin.selected.model)
                    } label: {
                        Label(AppLocalization.text("新建对话"), systemImage: "square.and.pencil")
                    }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .keyboardShortcut("n")
                    .help(AppLocalization.text("新建对话"))
                }
                .padding(.horizontal, 10)
                .frame(height: 32)
                ScrollView {
                    LazyVStack(spacing: 3) {
                        ForEach(plugin.sessions) { chat in
                            Button { plugin.selected = chat } label: {
                                AgentChatRow(chat: chat)
                                    .padding(10)
                                    .background {
                                        if plugin.selected === chat {
                                            SettingsSelectionGlass(shape: RoundedRectangle(cornerRadius: 9), showsShadow: false)
                                        }
                                    }
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(plugin.selected === chat ? .isSelected : [])
                            .contextMenu {
                                Button(AppLocalization.text("删除"), role: .destructive) { deleting = chat }
                            }
                        }
                    }
                }
                AppLocalizedText("退出 Zisla 时清除对话")
                    .font(.caption).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .padding(10)
            .frame(width: 212)
            .background(.regularMaterial)
            Divider()
            AgentChatPane(chat: plugin.selected, store: model.aiAgent.store, model: model,
                          selectModel: { plugin.newChat(model: $0) }, delete: { deleting = plugin.selected })
                .id(plugin.selected.id)
        }
        .alert(AppLocalization.text("删除对话？"), isPresented: Binding(
            get: { deleting != nil }, set: { if !$0 { deleting = nil } }
        ), presenting: deleting) { chat in
            Button(AppLocalization.text("删除"), role: .destructive) { plugin.remove(chat) }
            Button(AppLocalization.text("取消"), role: .cancel) {}
        }
    }
}

private struct AgentChatRow: View {
    @ObservedObject var chat: AgentChatSession

    var body: some View {
        HStack(spacing: 8) {
            if chat.proposedNote != nil {
                Image(systemName: "hand.raised.fill").foregroundStyle(.orange)
            } else if chat.run != nil {
                ProgressView().controlSize(.small)
            } else {
                Image(systemName: "bubble.left").foregroundStyle(.secondary)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: chat.turns.first?.question ?? AppLocalization.text("新建对话"))
                    .fontWeight(.medium).lineLimit(1)
                HStack {
                    Text(verbatim: chat.model?.name ?? AppLocalization.text("选择 AI 模型")).lineLimit(1)
                    if !chat.steps.isEmpty {
                        Text("\(chat.steps.filter(\.done).count)/\(chat.steps.count)").monospacedDigit()
                    }
                }
                .font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
    }
}

private struct AgentChatPane: View {
    @ObservedObject var chat: AgentChatSession
    @ObservedObject var store: AIAgentStore
    let model: AppModel
    let selectModel: (AgentChatModel) -> Void
    let delete: () -> Void
    @Environment(\.locale) private var locale
    @State private var configuring = false
    @State private var showTasks = true
    @FocusState private var focused: Bool

    private var models: [AgentChatModel] { AgentChatModel.available(in: store.state) }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            if chat.turns.isEmpty {
                VStack(spacing: 14) {
                    Image(systemName: AgentChatPlugin.symbol).font(.system(size: 30)).foregroundStyle(Color.accentColor)
                    if models.isEmpty {
                        Button(AppLocalization.text("配置模型")) { configuring = true }
                            .buttonStyle(SettingsTintedButtonStyle())
                    } else {
                        starter("如何更改 Zisla 的界面语言？", symbol: "globe")
                        starter("帮我列一份周报准备清单", symbol: "checklist")
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                transcript
            }
            if let note = chat.proposedNote {
                noteApproval(note)
            } else if !chat.steps.isEmpty {
                DisclosureGroup(isExpanded: $showTasks) {
                    ScrollView {
                        VStack(alignment: .leading) {
                            ForEach(chat.steps.indices, id: \.self) { index in
                                Toggle(isOn: $chat.steps[index].done) {
                                    Text(verbatim: chat.steps[index].title).strikethrough(chat.steps[index].done)
                                }
                            }
                        }.frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(maxHeight: 112)
                    .disabled(chat.run != nil)
                } label: {
                    AppLocalizedText("任务清单").fontWeight(.medium)
                }
                .padding(.horizontal, 20)
            }
            composer
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .sheet(isPresented: $configuring) {
            VStack(alignment: .leading, spacing: 14) {
                ScrollView {
                    VStack(alignment: .leading) {
                        AppLocalizedText("本地模型").font(.headline)
                        AIAgentModuleView(model: model, configurationScope: .localModels)
                        AppLocalizedText("远端模型与凭据").font(.headline)
                        AIAgentModuleView(model: model, configurationScope: .remoteModels)
                    }
                }
                HStack {
                    Spacer()
                    Button(AppLocalization.text("完成")) { configuring = false }.keyboardShortcut(.cancelAction)
                }
            }
            .frame(width: 770, height: 380)
            .padding(20)
        }
    }

    private func starter(_ key: String, symbol: String) -> some View {
        let text = AppLocalization.string(key, locale: locale)
        return Button {
            chat.draft = text
            focused = true
        } label: {
            Label(text, systemImage: symbol)
        }
        .buttonStyle(.bordered)
    }

    private var header: some View {
        HStack(spacing: 12) {
            Menu {
                ForEach(models, id: \.self) { option in
                    Button {
                        if chat.turns.isEmpty { chat.model = option }
                        else if option != chat.model { selectModel(option) }
                    } label: {
                        Label(modelTitle(option), systemImage: chat.model == option ? "checkmark" : "cpu")
                    }
                }
                Divider()
                Button(AppLocalization.text("配置模型")) { configuring = true }
            } label: {
                Text(verbatim: chat.model.map(modelTitle) ?? AppLocalization.text("选择 AI 模型"))
                    .lineLimit(1).truncationMode(.middle)
            }
            .menuStyle(.borderlessButton)
            .fixedSize(horizontal: false, vertical: true)
            .disabled(chat.run != nil)
            Spacer(minLength: 4)
            Toggle(AppLocalization.text("工具调用"), isOn: $chat.toolsEnabled)
                .toggleStyle(.switch).controlSize(.small).disabled(chat.run != nil)
            Button(role: .destructive, action: delete) {
                Label(AppLocalization.text("删除"), systemImage: "trash")
            }
            .buttonStyle(.borderless).labelStyle(.iconOnly)
        }
        .padding(.horizontal, 18)
        .frame(height: 48)
    }

    private func modelTitle(_ option: AgentChatModel) -> String {
        let label = [option.name, URL(string: option.endpoint)?.host].compactMap { $0 }.joined(separator: " · ")
        return AppLocalization.format(option.reference.source == .local ? "本地 · %@" : "远端 · %@",
                                      locale: locale, [label])
    }

    private var transcript: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 20) {
                    ForEach(chat.turns) { turn in
                        Text(verbatim: turn.question)
                            .textSelection(.enabled)
                            .padding(.horizontal, 14).padding(.vertical, 10)
                            .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 14))
                            .padding(.leading, 40)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(turn.results, id: \.call.id) { result in
                                DisclosureGroup {
                                    Text(verbatim: result.call.input + "\n" + result.output)
                                        .font(.callout.monospaced()).textSelection(.enabled)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                } label: {
                                    Label(toolTitle(result.call.name), systemImage: "wrench.and.screwdriver")
                                        .foregroundStyle(.secondary)
                                }
                            }
                            if let answer = turn.answer {
                                Text(verbatim: answer).lineSpacing(4).textSelection(.enabled)
                                Button { model.copyContextNoteText(answer) } label: {
                                    Label(AppLocalization.text("复制"), systemImage: "doc.on.doc")
                                }
                                .buttonStyle(.borderless).font(.caption)
                            } else if let failure = turn.failure {
                                AppLocalizedText(failure.key).foregroundStyle(.secondary)
                            } else if chat.proposedNote == nil {
                                ProgressView(AppLocalization.text("正在处理")).controlSize(.small)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .id(turn.id)
                    }
                }
                .padding(20)
            }
            .onChange(of: chat.turns.last?.id, initial: true) { _, id in
                if let id { proxy.scrollTo(id, anchor: .top) }
            }
        }
    }

    private func toolTitle(_ name: AIChatTools.Name) -> String {
        switch name {
        case .currentTime: AppLocalization.text("时间")
        case .searchSettings: AppLocalization.text("搜索设置")
        case .updateTasks: AppLocalization.text("任务清单")
        case .createNote: AppLocalization.text("新建随记")
        }
    }

    private func noteApproval(_ text: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(AppLocalization.text("保存到系统备忘录？"), systemImage: "note.text").font(.headline)
            ScrollView {
                Text(verbatim: text).frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled)
            }
            .frame(maxHeight: 140)
            HStack {
                Spacer()
                Button(AppLocalization.text("取消")) { chat.decideNote(allow: false) }
                Button(AppLocalization.text("保存")) { chat.decideNote(allow: true) }
                    .buttonStyle(SettingsTintedButtonStyle())
            }
        }
        .padding(14)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
        .padding(.horizontal, 16)
    }

    private var composer: some View {
        VStack(alignment: .leading, spacing: 6) {
            if chat.tooLong {
                AppLocalizedFormatText("提示词最多 %ld 个字符", CommandPaletteSession.maximumPromptLength)
                    .foregroundStyle(.secondary)
            }
            HStack(alignment: .bottom, spacing: 10) {
                TextField(AppLocalization.text("输入 AI 提示词"), text: $chat.draft, axis: .vertical)
                    .textFieldStyle(.plain)
                    .lineLimit(2...7)
                    .focused($focused)
                    .disabled(chat.run != nil)
                    .onSubmit(send)
                if chat.run != nil {
                    Button(action: chat.stop) {
                        Label(AppLocalization.text("停止生成"), systemImage: "stop.circle.fill")
                    }
                    .keyboardShortcut(.cancelAction)
                    .disabled(chat.savingNote)
                } else {
                    Button(action: send) {
                        Label(AppLocalization.text("发送"), systemImage: "arrow.up.circle.fill")
                    }
                    .keyboardShortcut(.return, modifiers: .command)
                    .disabled(!chat.canSend)
                }
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
            .font(.body)
            .padding(12)
            .background(.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(focused ? Color.accentColor : .secondary.opacity(0.25)))
        }
        .padding(16)
    }

    private func send() {
        chat.send(locale: locale, complete: { option, instructions, messages, tools in
            try await option.complete(store: store, prompt: instructions, messages: messages, tools: tools)
        }, createNote: { text in
            guard model.settingsStore.settings.quickNotesEnabled else { return false }
            return await model.quickNotes.create(markdown: text)
        })
    }
}
