import AppKit
import SwiftUI
import UniformTypeIdentifiers
import ZislaCore
import ZislaKit

struct AgentChatView: View {
    @ObservedObject var plugin: AgentChatPlugin
    let model: AppModel
    @State private var deleting: AgentChatSession?
    @State private var showAutomations = false

    var body: some View {
        HStack(spacing: 0) {
            AgentChatSidebar(
                plugin: plugin,
                newChat: { project in
                    showAutomations = false
                    plugin.newChat(model: plugin.defaultModel(in: model.aiAgent.store.state), project: project)
                },
                delete: { deleting = $0 },
                onOpenAutomations: plugin.isOrbit ? nil : { showAutomations.toggle() }
            )
            Hairline()
            if showAutomations && !plugin.isOrbit {
                AgentChatAutomationsView(
                    plugin: plugin,
                    store: model.aiAgent.store,
                    model: model,
                    onSelectChat: { chat in
                        plugin.selected = chat
                        showAutomations = false
                    },
                    onBack: { showAutomations = false }
                )
            } else {
                ZStack {
                    AgentChatPane(plugin: plugin, chat: plugin.selected, store: model.aiAgent.store, model: model,
                                  selectModel: { plugin.newChat(model: $0, project: plugin.selected.project) },
                                  archive: { plugin.archive(plugin.selected) }, delete: { deleting = plugin.selected })
                        .id(plugin.selected.id)
                        .transition(plugin.isOrbit ? .identity : .asymmetric(
                            insertion: .move(edge: .trailing).combined(with: .opacity),
                            removal: .move(edge: .leading).combined(with: .opacity)
                        ))
                }
                .animation(plugin.isOrbit ? nil : .snappy(duration: 0.24), value: plugin.selected.id)
            }
            if !plugin.isOrbit, !showAutomations {
                sessionNavigationShortcuts
            }
        }
        .alert(AppLocalization.text("删除对话？"), isPresented: Binding(
            get: { deleting != nil }, set: { if !$0 { deleting = nil } }
        ), presenting: deleting) { chat in
            Button(AppLocalization.text("删除"), role: .destructive) { plugin.remove(chat) }
            Button(AppLocalization.text("取消"), role: .cancel) {}
        }
    }

    private var sessionNavigationShortcuts: some View {
        Group {
            Button("") { plugin.selectSession(at: 0) }
                .keyboardShortcut("1", modifiers: .command)
            Button("") { plugin.selectSession(at: 1) }
                .keyboardShortcut("2", modifiers: .command)
            Button("") { plugin.selectSession(at: 2) }
                .keyboardShortcut("3", modifiers: .command)
            Button("") { plugin.selectSession(at: 3) }
                .keyboardShortcut("4", modifiers: .command)
            Button("") { plugin.selectAdjacentSession(by: -1) }
                .keyboardShortcut(.upArrow, modifiers: .command)
            Button("") { plugin.selectAdjacentSession(by: 1) }
                .keyboardShortcut(.downArrow, modifiers: .command)
        }
        .frame(width: 0, height: 0)
        .opacity(0)
        .accessibilityHidden(true)
    }
}

struct AgentChatRow: View {
    @ObservedObject var chat: AgentChatSession
    let isOrbit: Bool
    var hasAutomation: Bool = false

    var body: some View {
        HStack(spacing: 8) {
            if chat.proposedNote != nil || chat.proposedMacAction != nil {
                Image(systemName: "hand.raised.fill").foregroundStyle(.orange)
            } else if isOrbit {
                OrbitAvatar(kind: chat.bot?.avatar ?? .star, working: chat.run != nil).frame(width: 26, height: 26)
            } else if chat.run != nil {
                ProgressView().controlSize(.small)
            } else if hasAutomation {
                Image(systemName: "clock.arrow.circlepath").foregroundStyle(.secondary)
            } else {
                Image(systemName: "bubble.left").foregroundStyle(.secondary)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: chat.title)
                    .font(.system(size: 11, weight: .medium)).lineLimit(1)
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

private struct AgentChatPendingAttachment: Identifiable {
    enum Source {
        case file(URL)
        case image(Data, name: String, contentTypeIdentifier: String)
    }

    let id = UUID()
    let source: Source
}

private struct AgentChatPane: View {
    @ObservedObject var plugin: AgentChatPlugin
    @ObservedObject var chat: AgentChatSession
    @ObservedObject var store: AIAgentStore
    let model: AppModel
    let selectModel: (AgentChatModel) -> Void
    let archive: () -> Void
    let delete: () -> Void
    @Environment(\.locale) private var locale
    @State private var showTasks = true
    @State private var editing = false
    @State private var issue: String?
    @State private var pendingAttachment: AgentChatPendingAttachment?
    @StateObject private var voice = OrbitVoice()
    @FocusState private var focused: Bool

    private var models: [AgentChatModel] { AgentChatModel.available(in: store.state) }

    var body: some View {
        VStack(spacing: 0) {
            if editing {
                OrbitEditor(chat: chat, plugin: plugin) { editing = false }
            } else {
                header
                Hairline()
                if chat.turns.isEmpty { emptyState } else { transcript }
                if let note = chat.proposedNote {
                    noteApproval(note)
                } else if let action = chat.proposedMacAction {
                    macActionApproval(action)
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
                        .thinScrollChrome(scrollerStyle: .overlay)
                        .frame(maxHeight: 86)
                        .disabled(chat.run != nil)
                    } label: {
                        AppLocalizedText("任务清单").fontWeight(.medium)
                    }
                    .padding(.horizontal, 12)
                }
                if chat.turns.isEmpty || keepsComposerNearShortTranscript {
                    Spacer(minLength: 0)
                }
                composer
            }
        }
        .onReceive(voice.input.$transcript.removeDuplicates()) { text in
            voice.heard(text, chat: chat) { plugin.send(chat, using: model) }
        }
        .onReceive(voice.input.$errorDescription.compactMap { $0 }) { error in
            issue = error
            voice.stop()
        }
        .onChange(of: chat.run == nil) { _, idle in
            if idle { voice.finished(chat.turns.last) }
        }
        .onDisappear { voice.stop() }
        .task(id: pendingAttachment?.id) {
            guard let pendingAttachment else { return }
            do {
                let attachment: OrbitAttachment
                switch pendingAttachment.source {
                case let .file(file):
                    attachment = try await OrbitAttachment.read(file)
                case let .image(data, name, contentTypeIdentifier):
                    attachment = try OrbitAttachment.readImage(
                        data, name: name, contentTypeIdentifier: contentTypeIdentifier
                    )
                }
                try Task.checkCancellation()
                chat.attachment = attachment
                issue = nil
            } catch {
                guard !Task.isCancelled else { return }
                issue = AppLocalization.text("无法读取附件")
            }
            self.pendingAttachment = nil
        }
        .onPasteCommand(of: [.fileURL, .png, .tiff, .jpeg]) { _ in
            pasteAttachment()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onChange(of: models, initial: true) { _, updated in
            plugin.selectDefaultModelIfNeeded(in: store.state)
            if let current = chat.model, let refreshed = updated.first(where: { current.matches($0) }), refreshed != current {
                chat.model = refreshed
            }
        }
        .onChange(of: plugin.options.model) { _, _ in
            plugin.selectDefaultModelIfNeeded(in: store.state)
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

    private var emptyState: some View {
        VStack(spacing: 14) {
            if plugin.isOrbit {
                OrbitAvatar(kind: chat.bot?.avatar ?? .star).frame(width: 64, height: 64)
                Button { editing = true } label: {
                    Label(chat.name.isEmpty ? AppLocalization.text("选择助手") : chat.name, systemImage: "slider.horizontal.3")
                }.buttonStyle(.borderless)
            } else {
                Image(systemName: AgentChatPlugin.symbol).font(.system(size: 30)).foregroundStyle(Color.accentColor)
            }
            if models.isEmpty {
                AppLocalizedText("请先在「设置 → AI」中添加模型。")
                    .foregroundStyle(.secondary)
            } else {
                starter("如何更改 Zisla 的界面语言？", symbol: "globe")
                starter("帮我列一份周报准备清单", symbol: "checklist")
            }
        }
        .frame(maxWidth: .infinity, alignment: .top)
        .padding(.top, 12)
    }

    private var keepsComposerNearShortTranscript: Bool {
        chat.turns.count <= 1
            && chat.turns.reduce(0) { $0 + $1.question.count + ($1.answer?.count ?? 0) } <= 600
    }

    private func quoteSelection(_ text: String, action: AgentChatSession.QuoteAction) {
        chat.draft = AgentChatSession.quotedSelection(
            text, action: action, actionLabel: AppLocalization.text(action == .comment ? "评论" : "回复")
        )
        focused = true
    }

    private var header: some View {
        HStack(spacing: 12) {
            Menu {
                ForEach(models, id: \.self) { option in
                    Button {
                        if chat.turns.isEmpty { chat.model = option }
                        else if chat.model?.matches(option) != true { selectModel(option) }
                    } label: {
                        Label(option.title(locale: locale), systemImage: chat.model?.matches(option) == true ? "checkmark" : "cpu")
                    }
                }
            } label: {
                Text(verbatim: chat.model?.title(locale: locale) ?? AppLocalization.text("选择 AI 模型"))
                    .lineLimit(1).truncationMode(.middle)
            }
            .menuStyle(.borderlessButton)
            .fixedSize(horizontal: false, vertical: true)
            .disabled(chat.run != nil || models.isEmpty)
            Spacer(minLength: 4)
            if plugin.isOrbit {
                Button {
                    voice.stop()
                    editing = true
                } label: {
                    Label(AppLocalization.text("助手"), systemImage: chat.bot?.routine == nil ? "slider.horizontal.3" : "clock.badge")
                }
                .buttonStyle(.borderless).labelStyle(.iconOnly)
                .disabled(chat.run != nil)
                .help(AppLocalization.text("助手指令"))
            }
            Button(action: archive) {
                Label(AppLocalization.text("归档"), systemImage: "archivebox")
            }
            .buttonStyle(.borderless).labelStyle(.iconOnly)
            .help(AppLocalization.text("归档"))
            Button(role: .destructive, action: delete) {
                Label(AppLocalization.text("删除"), systemImage: "trash")
            }
            .buttonStyle(.borderless).labelStyle(.iconOnly)
        }
        .padding(.horizontal, 12)
        .frame(height: 32)
    }

    private var transcript: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(chat.turns) { turn in
                        if let file = turn.attachment {
                            Label(file.name, systemImage: "paperclip").font(.caption).foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity, alignment: .trailing)
                        }
                        Group {
                            if plugin.isOrbit {
                                Text(verbatim: turn.question).textSelection(.enabled)
                            } else {
                                AgentChatSelectableMessage(
                                    text: AttributedString(turn.question),
                                    onComment: { quoteSelection($0, action: .comment) },
                                    onReply: { quoteSelection($0, action: .reply) },
                                    onFork: { plugin.fork(chat, through: turn.id) }
                                )
                            }
                        }
                        .padding(.horizontal, 14).padding(.vertical, 10)
                        .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 14))
                        .padding(.leading, 40)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        VStack(alignment: .leading, spacing: 8) {
                            AgentChatActivity(turn: turn, running: turn.id == chat.turns.last?.id ? chat.currentCall : nil)
                            if let answer = turn.answer {
                                Group {
                                    if plugin.isOrbit {
                                        AgentChatAnswer(answer: answer)
                                    } else {
                                        AgentChatSelectableAnswer(
                                            answer: answer,
                                            onComment: { quoteSelection($0, action: .comment) },
                                            onReply: { quoteSelection($0, action: .reply) },
                                            onFork: { plugin.fork(chat, through: turn.id) }
                                        )
                                    }
                                }
                                HStack {
                                    Button { model.copyContextNoteText(answer) } label: {
                                        Label(AppLocalization.text("复制"), systemImage: "doc.on.doc")
                                    }
                                    if plugin.isOrbit {
                                        Button {
                                            if voice.speaking { voice.stop() } else { voice.speak(answer) }
                                        } label: {
                                            Label(AppLocalization.text("朗读"), systemImage: "speaker.wave.2")
                                        }.disabled(voice.mode != nil)
                                    }
                                }.buttonStyle(.borderless).font(.caption)
                            } else if let failure = turn.failure {
                                AppLocalizedText(failure.key).foregroundStyle(.secondary)

                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .id(turn.id)
                    }
                }
                .padding(12)
            }
            .scrollIndicators(.visible)
            .thinScrollChrome(scrollerStyle: .overlay, softensEdges: true)
            .fixedSize(horizontal: false, vertical: keepsComposerNearShortTranscript)
            .onChange(of: chat.turns.last?.id, initial: true) { _, id in
                if let id { proxy.scrollTo(id, anchor: .top) }
            }
        }
    }

    private func macActionApproval(_ instruction: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(AppLocalization.text("使用 Glider 操作电脑？"), systemImage: "cursorarrow.motionlines").font(.headline)
            ScrollView {
                Text(verbatim: instruction).frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled)
            }
            .thinScrollChrome(scrollerStyle: .overlay)
            .frame(maxHeight: 100)
            HStack {
                Spacer()
                Button(AppLocalization.text("取消")) { chat.decideMacAction(allow: false) }
                Button(AppLocalization.text("执行")) { chat.decideMacAction(allow: true) }
                    .buttonStyle(SettingsTintedButtonStyle())
            }
        }
        .padding(14)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
        .padding(.horizontal, 16)
    }

    private func noteApproval(_ text: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(AppLocalization.text("保存到系统备忘录？"), systemImage: "note.text").font(.headline)
            ScrollView {
                Text(verbatim: text).frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled)
            }
            .thinScrollChrome(scrollerStyle: .overlay)
            .frame(maxHeight: 100)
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
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        return VStack(alignment: .leading, spacing: 6) {
            if let issue {
                HStack {
                    Text(verbatim: issue).font(.caption).foregroundStyle(.orange)
                    Button { self.issue = nil } label: { Image(systemName: "xmark") }.buttonStyle(.plain)
                }
            }
            if let attachment = chat.attachment {
                HStack {
                    Label(attachment.name, systemImage: "paperclip").lineLimit(1).truncationMode(.middle)
                    Button { chat.attachment = nil } label: { Image(systemName: "xmark.circle.fill") }.buttonStyle(.plain)
                }.font(.caption)
            }
            if chat.tooLong {
                AppLocalizedFormatText("提示词最多 %ld 个字符", CommandPaletteSession.maximumPromptLength)
                    .foregroundStyle(.secondary)
            }
            HStack(alignment: .bottom, spacing: 10) {
                if plugin.isOrbit { orbitActions }
                TextField(AppLocalization.text("输入 AI 提示词"), text: $chat.draft, axis: .vertical)
                    .textFieldStyle(.plain)
                    .lineLimit(1...5)
                    .frame(minHeight: 38)
                    .focused($focused)
                    .disabled(chat.run != nil || models.isEmpty || voice.mode != nil)
                    .onSubmit(send)
                if chat.run != nil {
                    Button(action: chat.stop) {
                        Label(AppLocalization.text("停止生成"), systemImage: "stop.circle.fill")
                    }
                    .keyboardShortcut(.cancelAction)
                    .disabled(chat.savingNote)
                } else {
                    IslandSendButton(send: send)
                        .keyboardShortcut(.return, modifiers: .command)
                        .disabled(!chat.canSend || models.isEmpty || pendingAttachment != nil)
                }
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
            .font(.body)
            .padding(12)
            .background(.primary.opacity(0.05), in: shape)
            .overlay(shape.strokeBorder(focused ? Color.accentColor : .secondary.opacity(0.25)))
            composerControls
        }
        .padding(.top, 8)
        .padding(.leading, 10)
    }

    private var composerControls: some View {
        let used = AIContextWindowEstimator.formatTokens(chat.estimatedContextTokens)
        let limit = AIContextWindowEstimator.formatTokens(chat.effectiveContextLimit)
        return HStack(spacing: 10) {
            Button(action: pickFile) {
                Label(AppLocalization.text("添加附件"), systemImage: "paperclip")
            }
            .buttonStyle(.borderless)
            .help(AppLocalization.text("添加附件"))
            .disabled(chat.run != nil || pendingAttachment != nil)

            Menu {
                Button {
                    chat.thinkingDisabled = false
                    chat.effort = nil
                } label: {
                    Label(AppLocalization.text("开启"), systemImage: !chat.thinkingDisabled && chat.effort == nil ? "checkmark" : "circle")
                }
                Button {
                    chat.thinkingDisabled = true
                    chat.effort = nil
                } label: {
                    Label(AppLocalization.text("关闭"), systemImage: chat.thinkingDisabled ? "checkmark" : "circle")
                }
                if chat.model?.reference.source != .local {
                    Divider()
                    ForEach(AgentModelEffort.allCases, id: \.self) { level in
                        Button {
                            chat.thinkingDisabled = false
                            chat.effort = level
                        } label: {
                            Label(level.displayName, systemImage: !chat.thinkingDisabled && chat.effort == level ? "checkmark" : "circle")
                        }
                    }
                }
            } label: {
                Label(effortTitle, systemImage: chat.thinkingDisabled ? "bolt.slash" : "brain")
                    .lineLimit(1)
            }
            .help(AppLocalization.text("思考强度"))

            Menu {
                Button {
                    chat.contextLimit = nil
                } label: {
                    let defaultLabel = chat.model?.contextWindow.map {
                        "\(AppLocalization.text("默认")) (\(AIContextWindowEstimator.formatTokens($0)))"
                    } ?? AppLocalization.text("默认")
                    Label(defaultLabel, systemImage: chat.contextLimit == nil ? "checkmark" : "circle")
                }
                Divider()
                ForEach(AIContextWindowEstimator.presetLimits(maximum: chat.model?.contextWindow), id: \.self) { size in
                    Button {
                        chat.contextLimit = size
                    } label: {
                        Label(AIContextWindowEstimator.formatTokens(size), systemImage: chat.contextLimit == size ? "checkmark" : "circle")
                    }
                }
            } label: {
                Label("\(used)/\(limit)", systemImage: "rectangle.3.group")
                    .monospacedDigit()
                    .lineLimit(1)
            }
            .help(AppLocalization.text("上下文窗口"))

            Menu {
                ForEach(AgentPermissionMode.allCases, id: \.self) { mode in
                    Button {
                        chat.permissionMode = mode
                    } label: {
                        Label(AppLocalization.text(mode.displayName), systemImage: chat.permissionMode == mode ? "checkmark" : permissionSymbol(mode))
                    }
                }
            } label: {
                Label(AppLocalization.text(chat.permissionMode.displayName), systemImage: permissionSymbol(chat.permissionMode))
                    .lineLimit(1)
            }
            .help(AppLocalization.text("权限"))

            Spacer(minLength: 4)

            Button(action: handOffToGlider) {
                Label(AppLocalization.text("交给 Glider"), systemImage: "cursorarrow.motionlines")
                    .lineLimit(1)
            }
            .buttonStyle(.borderless)
            .disabled(chat.run != nil || chat.prompt.isEmpty || chat.attachment != nil || chat.prompt.count > 4000)
        }
        .menuStyle(.borderlessButton)
        .controlSize(.small)
        .font(.system(size: 11))
        .foregroundStyle(.secondary)
        .padding(.horizontal, 4)
        .padding(.bottom, 2)
        .disabled(chat.run != nil)
    }

    private var effortTitle: String {
        if chat.thinkingDisabled { return AppLocalization.text("关闭") }
        if let effort = chat.effort { return effort.displayName }
        return AppLocalization.text("开启")
    }

    private func permissionSymbol(_ mode: AgentPermissionMode) -> String {
        switch mode {
        case .askEveryTime: "shield"
        case .autoApprove: "checkmark.shield"
        case .fullAccess: "lock.open"
        }
    }

    private func handOffToGlider() {
        if !model.glide.preview(chat.prompt) {
            issue = AppLocalization.text("请先启用并配置 Glider，确保没有其他桌面任务。")
        }
    }

    @ViewBuilder private var orbitActions: some View {
        if voice.mode != nil || voice.speaking {
            Button { voice.stop() } label: {
                Label(AppLocalization.text("停止"), systemImage: "stop.circle.fill").foregroundStyle(.red)
            }.keyboardShortcut("d")
        } else {
            Menu {
                Button(AppLocalization.text("添加附件"), systemImage: "paperclip", action: pickFile)
                Button(AppLocalization.text("语音对话"), systemImage: "waveform") { voice.begin(.conversation, chat: chat) }
                    .disabled(!chat.draft.isEmpty || chat.attachment != nil || chat.model == nil)
                Button(AppLocalization.text("会议便签"), systemImage: "person.2") { voice.begin(.meeting, chat: chat) }
                Button(AppLocalization.text("交给 Glider"), systemImage: "cursorarrow.motionlines", action: handOffToGlider)
                    .disabled(chat.prompt.isEmpty || chat.attachment != nil || chat.prompt.count > 4000)
                if plugin.sessions.count > 1 {
                    Divider()
                    ForEach(plugin.sessions.filter { $0 !== chat && !$0.name.isEmpty }) { other in
                        Button("@" + other.name) { chat.draft = "@" + other.name + " " + chat.draft; focused = true }
                    }
                }
            } label: {
                Image(systemName: "plus.circle").font(.system(size: 16))
            }
            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
            .disabled(chat.run != nil || pendingAttachment != nil)
            Button { voice.begin(.dictation, chat: chat) } label: {
                Label(AppLocalization.text("语音输入"), systemImage: "mic")
            }
            .keyboardShortcut("d")
            .disabled(chat.run != nil || pendingAttachment != nil)
        }
    }

    private func pickFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [
            .plainText, .sourceCode, .pdf, .image, .jpeg, .png, .tiff, .heic, .json,
            UTType(filenameExtension: "md") ?? .text,
        ]
        panel.allowsMultipleSelection = false
        WindowPlacement.prepareModal(panel, on: WindowPlacement.screenUnderMouse())
        if panel.runModal() == .OK, let url = panel.url {
            pendingAttachment = AgentChatPendingAttachment(source: .file(url))
        }
    }

    private func pasteAttachment() {
        let pasteboard = NSPasteboard.general
        if let url = pasteboard.readObjects(
            forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]
        )?.compactMap({ $0 as? URL }).first {
            pendingAttachment = AgentChatPendingAttachment(source: .file(url))
            return
        }
        for type in [NSPasteboard.PasteboardType.png, .tiff, NSPasteboard.PasteboardType("public.jpeg")] {
            if let data = pasteboard.data(forType: type) {
                let identifier = type.rawValue
                let ext = UTType(identifier)?.preferredFilenameExtension ?? "img"
                pendingAttachment = AgentChatPendingAttachment(
                    source: .image(data, name: "Pasted Image.\(ext)", contentTypeIdentifier: identifier)
                )
                return
            }
        }
    }

    private func send() {
        guard plugin.options.enabled, pendingAttachment == nil else { return }
        voice.stop()
        issue = nil
        if let target = plugin.recipient(for: chat.prompt), target !== chat {
            guard target.run == nil, target.draft.isEmpty, target.attachment == nil else {
                issue = AppLocalization.text("助手正在工作或已有草稿")
                return
            }
            target.draft = String(chat.prompt.dropFirst(target.name.count + 2))
            target.attachment = chat.attachment
            chat.draft = ""
            chat.attachment = nil
            plugin.selected = target
            // A different model can have a different destination. Review the draft there first.
            if target.model != chat.model { return }
        }
        plugin.send(plugin.selected, using: model)
    }
}

private struct AgentChatAnswer: View {
    let answer: String
    @State private var rendered: AttributedString?

    var body: some View {
        Text(rendered ?? AttributedString(answer))
            .lineSpacing(4).textSelection(.enabled)
            .task(id: answer) {
                rendered = try? AttributedString(markdown: answer, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))
            }
    }
}

private struct AgentChatSelectableAnswer: View {
    let answer: String
    let onComment: (String) -> Void
    let onReply: (String) -> Void
    let onFork: () -> Void
    @State private var rendered: AttributedString?

    var body: some View {
        AgentChatSelectableMessage(
            text: rendered ?? AttributedString(answer), onComment: onComment, onReply: onReply, onFork: onFork
        )
        .task(id: answer) {
            rendered = try? AttributedString(
                markdown: answer, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)
            )
        }
    }
}

private struct AgentChatSelectableMessage: View {
    let text: AttributedString
    let onComment: (String) -> Void
    let onReply: (String) -> Void
    let onFork: () -> Void
    @State private var selectedText = ""

    var body: some View {
        AgentChatSelectableText(text: text, selectedText: $selectedText)
            .contextMenu {
                if !selectedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Button(AppLocalization.text("评论")) { onComment(selectedText) }
                    Button(AppLocalization.text("回复")) { onReply(selectedText) }
                }
                Button(AppLocalization.text("从此处分叉"), action: onFork)
            }
    }
}

enum AgentChatTextSelection {
    static func text(in source: String, range: NSRange) -> String {
        let value = source as NSString
        guard range.location != NSNotFound, range.length > 0, NSMaxRange(range) <= value.length else { return "" }
        return value.substring(with: range)
    }
}

struct AgentChatSelectableText: NSViewRepresentable {
    let text: AttributedString
    @Binding var selectedText: String

    func makeCoordinator() -> Coordinator {
        Coordinator { selectedText = $0 }
    }

    func makeNSView(context: Context) -> NSTextView {
        let view = NSTextView(frame: .zero)
        view.isEditable = false
        view.isSelectable = true
        view.isRichText = true
        view.drawsBackground = false
        view.textContainerInset = .zero
        view.textContainer?.lineFragmentPadding = 0
        view.textContainer?.widthTracksTextView = true
        view.textContainer?.heightTracksTextView = false
        view.isHorizontallyResizable = false
        view.isVerticallyResizable = false
        view.minSize = .zero
        view.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        view.delegate = context.coordinator
        update(view)
        return view
    }

    func updateNSView(_ view: NSTextView, context: Context) {
        context.coordinator.onSelectionChange = { selectedText = $0 }
        update(view)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSTextView, context: Context) -> CGSize? {
        let proposedWidth = proposal.width ?? 400
        let width = proposedWidth.isFinite ? max(1, proposedWidth) : 400
        let storage = NSTextStorage(attributedString: NSAttributedString(text))
        let layout = NSLayoutManager()
        let container = NSTextContainer(size: NSSize(width: width, height: .greatestFiniteMagnitude))
        container.lineFragmentPadding = 0
        layout.addTextContainer(container)
        storage.addLayoutManager(layout)
        layout.ensureLayout(for: container)
        return CGSize(width: width, height: max(18, ceil(layout.usedRect(for: container).height) + 2))
    }

    private func update(_ view: NSTextView) {
        let value = NSAttributedString(text)
        guard view.textStorage?.isEqual(to: value) != true else { return }
        view.textStorage?.setAttributedString(value)
    }

    @MainActor
    final class Coordinator: NSObject, NSTextViewDelegate {
        var onSelectionChange: (String) -> Void

        init(onSelectionChange: @escaping (String) -> Void) {
            self.onSelectionChange = onSelectionChange
        }

        func textViewDidChangeSelection(_ notification: Notification) {
            guard let view = notification.object as? NSTextView else { return }
            onSelectionChange(AgentChatTextSelection.text(in: view.string, range: view.selectedRange()))
        }
    }
}
