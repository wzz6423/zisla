import AppKit
import SwiftUI
import UniformTypeIdentifiers
import ZislaCore
import ZislaKit

struct AgentChatView: View {
    @ObservedObject var plugin: AgentChatPlugin
    let model: AppModel
    @State private var showAutomations = false
    @State private var activeDialog: AgentChatDialogRequest?

    var body: some View {
        ZStack {
            HStack(spacing: 0) {
                AgentChatSidebar(
                    plugin: plugin,
                    newChat: { project in
                        showAutomations = false
                        if plugin.isOrbit {
                            plugin.newBot(model: plugin.defaultModel(in: model.aiAgent.store.state))
                        } else {
                            plugin.newChat(model: plugin.defaultModel(in: model.aiAgent.store.state), project: project)
                        }
                    },
                    newBotInGroup: { group in
                        showAutomations = false
                        plugin.newBot(model: plugin.defaultModel(in: model.aiAgent.store.state), group: group)
                    },
                    archive: { chat in
                        activeDialog = AgentChatDialogRequest(kind: .archiveChat(title: chat.title) {
                            plugin.archive(chat)
                        })
                    },
                    delete: { chat in
                        activeDialog = AgentChatDialogRequest(kind: .deleteChat(title: chat.title, isOrbit: plugin.isOrbit) {
                            plugin.remove(chat)
                        })
                    },
                    presentDialog: { activeDialog = $0 },
                    onOpenAutomations: plugin.isOrbit ? nil : { showAutomations.toggle() }
                )
                Hairline()
                if showAutomations && !plugin.isOrbit {
                    AgentChatAutomationsView(
                        plugin: plugin,
                        store: model.aiAgent.store,
                        onSelectChat: { chat in
                            plugin.selected = chat
                            showAutomations = false
                        },
                        onBack: { showAutomations = false }
                    )
                } else {
                    ZStack {
                        AgentChatPane(plugin: plugin, chat: plugin.selected, store: model.aiAgent.store,
                                      submit: { plugin.send($0, using: model) }, copyAnswer: model.copyContextNoteText,
                                      selectModel: {
                                          if plugin.isOrbit {
                                              plugin.selected.model = $0
                                          } else {
                                              plugin.newChat(model: $0, project: plugin.selected.project)
                                          }
                                      },
                                      archive: {
                                          let target = plugin.selected
                                          activeDialog = AgentChatDialogRequest(kind: .archiveChat(title: target.title) {
                                              plugin.archive(target)
                                          })
                                      },
                                      delete: {
                                          let target = plugin.selected
                                          activeDialog = AgentChatDialogRequest(kind: .deleteChat(title: target.title, isOrbit: plugin.isOrbit) {
                                              plugin.remove(target)
                                          })
                                      },
                                      presentDialog: { activeDialog = $0 },
                                      lipReading: model.lipReading)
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
            .allowsHitTesting(activeDialog == nil)

            if let dialog = activeDialog {
                AgentChatDialogOverlay(request: dialog, dismiss: { activeDialog = nil })
                    .id(dialog.id)
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
            }
        }
        .animation(.snappy(duration: 0.18), value: activeDialog?.id)
        .onChange(of: plugin.selected.id) {
            showAutomations = false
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

struct AgentChatDialogRequest: Identifiable {
    enum Kind {
        case deleteChat(title: String, isOrbit: Bool, onConfirm: () -> Void)
        case archiveChat(title: String, onConfirm: () -> Void)
        case deleteGroup(name: String, onConfirm: () -> Void)
        case groupName(
            titleKey: String,
            initial: String,
            existingGroups: [String],
            excluding: String?,
            onConfirm: (String) -> Void
        )
    }

    let id = UUID()
    let kind: Kind
}

struct AgentChatDialogOverlay: View {
    let request: AgentChatDialogRequest
    let dismiss: () -> Void
    @Environment(\.locale) private var locale
    @State private var text: String
    @FocusState private var isInputFocused: Bool

    init(request: AgentChatDialogRequest, dismiss: @escaping () -> Void) {
        self.request = request
        self.dismiss = dismiss
        if case let .groupName(_, initial, _, _, _) = request.kind {
            _text = State(initialValue: initial)
        } else {
            _text = State(initialValue: "")
        }
    }

    private var iconSymbol: String {
        switch request.kind {
        case .deleteChat, .deleteGroup: "trash"
        case .archiveChat: "archivebox"
        case .groupName: "folder.badge.plus"
        }
    }

    private var isDestructive: Bool {
        switch request.kind {
        case .deleteChat, .deleteGroup: true
        case .archiveChat, .groupName: false
        }
    }

    private var titleText: String {
        switch request.kind {
        case let .deleteChat(_, isOrbit, _):
            AppLocalization.string(isOrbit ? "删除 Bot 及其历史和记忆？" : "删除对话？", locale: locale)
        case .archiveChat:
            AppLocalization.string("归档对话？", locale: locale)
        case .deleteGroup:
            AppLocalization.string("删除分组？", locale: locale)
        case let .groupName(titleKey, _, _, _, _):
            AppLocalization.string(titleKey, locale: locale)
        }
    }

    private var detailText: String? {
        switch request.kind {
        case let .deleteChat(title, _, _), let .archiveChat(title, _):
            title
        case let .deleteGroup(name, _):
            AppLocalization.format("分组“%@”中的 Bot 会移回未分组，不会被删除。", locale: locale, [name])
        case .groupName:
            nil
        }
    }

    private var normalizedGroupName: String? {
        AgentChatPlugin.normalizedGroupName(text)
    }

    private var isDuplicateGroup: Bool {
        guard case let .groupName(_, _, existingGroups, excluding, _) = request.kind,
              let normalized = normalizedGroupName else { return false }
        return existingGroups.contains { group in
            group != excluding && group.caseInsensitiveCompare(normalized) == .orderedSame
        }
    }

    private var canSaveGroup: Bool {
        normalizedGroupName != nil && !isDuplicateGroup
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.42)
                .contentShape(Rectangle())
                .onTapGesture(perform: dismiss)

            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 10) {
                    Image(systemName: iconSymbol)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(isDestructive ? Color.red : Color.accentColor)
                        .frame(width: 28, height: 28)
                        .background(
                            (isDestructive ? Color.red : Color.accentColor).opacity(0.18),
                            in: Circle()
                        )
                    Text(verbatim: titleText)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }

                if let detailText {
                    Text(verbatim: detailText)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if case .groupName = request.kind {
                    VStack(alignment: .leading, spacing: 6) {
                        TextField(AppLocalization.string("分组名称", locale: locale), text: $text)
                            .textFieldStyle(SettingsGlassTextFieldStyle())
                            .focused($isInputFocused)
                            .onSubmit(submitGroup)
                            .accessibilityLabel(AppLocalization.string("分组名称", locale: locale))
                        if isDuplicateGroup {
                            Text(verbatim: AppLocalization.string("分组名称已存在", locale: locale))
                                .font(.caption)
                                .foregroundStyle(.orange)
                        }
                    }
                    .onAppear { isInputFocused = true }
                }

                HStack(spacing: 8) {
                    Spacer(minLength: 0)
                    Button(role: .cancel, action: dismiss) {
                        Text(AppLocalization.string("取消", locale: locale))
                    }
                    .buttonStyle(SettingsTintedButtonStyle())
                    .keyboardShortcut(.cancelAction)

                    switch request.kind {
                    case let .deleteChat(_, _, onConfirm), let .deleteGroup(_, onConfirm):
                        Button(role: .destructive) {
                            dismiss()
                            onConfirm()
                        } label: {
                            Text(AppLocalization.string("删除", locale: locale))
                                .foregroundStyle(.red)
                        }
                        .buttonStyle(SettingsTintedButtonStyle())
                    case let .archiveChat(_, onConfirm):
                        Button {
                            dismiss()
                            onConfirm()
                        } label: {
                            Text(AppLocalization.string("归档", locale: locale))
                        }
                        .buttonStyle(SettingsTintedButtonStyle(selected: true))
                        .keyboardShortcut(.defaultAction)
                    case .groupName:
                        Button(action: submitGroup) {
                            Text(AppLocalization.string("保存", locale: locale))
                        }
                        .buttonStyle(SettingsTintedButtonStyle(selected: canSaveGroup))
                        .disabled(!canSaveGroup)
                        .keyboardShortcut(.defaultAction)
                    }
                }
            }
            .padding(16)
            .frame(width: 296)
            .background {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(.ultraThinMaterial)
                    .overlay {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(Color.black.opacity(0.28))
                    }
                    .overlay {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.18), lineWidth: 1)
                    }
                    .shadow(color: .black.opacity(0.35), radius: 22, y: 10)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func submitGroup() {
        guard case let .groupName(_, _, _, _, onConfirm) = request.kind,
              canSaveGroup,
              let normalized = normalizedGroupName else { return }
        dismiss()
        onConfirm(normalized)
    }
}

struct AgentChatRow: View {
    @ObservedObject var chat: AgentChatSession
    let isOrbit: Bool
    var hasAutomation: Bool = false

    var body: some View {
        HStack(spacing: isOrbit ? 8 : 6) {
            if isOrbit {
                OrbitAvatar(kind: chat.bot?.avatar ?? .star, data: chat.bot?.avatarData, working: chat.run != nil)
                    .frame(width: 26, height: 26)
                VStack(alignment: .leading, spacing: 1.5) {
                    Text(verbatim: chat.title.isEmpty ? AppLocalization.text("新建对话") : chat.title)
                        .font(.system(size: 11.5, weight: .medium))
                        .lineLimit(1)
                        .foregroundStyle(chat.proposedNote != nil || chat.proposedMacAction != nil ? .orange : .primary)
                    let preview = chat.orbitSidebarPreview
                    if !preview.isEmpty {
                        Text(verbatim: preview)
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
            } else {
                if chat.project != nil {
                    Image(systemName: "folder")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.secondary)
                        .accessibilityLabel(AppLocalization.text("项目"))
                }
                Text(verbatim: chat.title.isEmpty ? AppLocalization.text("新建对话") : chat.title)
                    .font(.system(size: 11, weight: .medium))
                    .lineLimit(1)
                    .foregroundStyle(chat.proposedNote != nil || chat.proposedMacAction != nil ? .orange : .primary)
            }
            Spacer(minLength: 0)
            if chat.run != nil {
                AgentChatRunningIndicator()
            }
        }
    }
}

struct AgentChatRunningIndicator: View {
    @State private var isAnimating = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Circle()
            .trim(from: 0.08, to: 0.82)
            .stroke(Color.accentColor, style: StrokeStyle(lineWidth: 1.8, lineCap: .round))
            .frame(width: 11, height: 11)
            .rotationEffect(.degrees(isAnimating ? 360 : 0))
            .animation(reduceMotion ? nil : .linear(duration: 0.9).repeatForever(autoreverses: false), value: isAnimating)
            .onAppear { isAnimating = true }
            .accessibilityLabel(AppLocalization.text("正在工作"))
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

struct AgentChatPane: View {
    @ObservedObject var plugin: AgentChatPlugin
    @ObservedObject var chat: AgentChatSession
    @ObservedObject var store: AIAgentStore
    let submit: (AgentChatSession) -> Void
    let copyAnswer: (String) -> Void
    let selectModel: (AgentChatModel) -> Void
    let archive: () -> Void
    let delete: () -> Void
    let presentDialog: (AgentChatDialogRequest) -> Void
    @Environment(\.locale) private var locale
    @State private var showTasks = true
    @State private var editing = false
    @State private var issue: String?
    @State private var pendingModelSwitch: AgentChatModel?
    @State private var pendingAttachment: AgentChatPendingAttachment?
    @StateObject private var voice: OrbitVoice
    @FocusState private var focused: Bool

    init(
        plugin: AgentChatPlugin,
        chat: AgentChatSession,
        store: AIAgentStore,
        submit: @escaping (AgentChatSession) -> Void,
        copyAnswer: @escaping (String) -> Void,
        selectModel: @escaping (AgentChatModel) -> Void,
        archive: @escaping () -> Void,
        delete: @escaping () -> Void,
        presentDialog: @escaping (AgentChatDialogRequest) -> Void = { _ in },
        lipReading: LipReadingPlugin? = nil
    ) {
        _plugin = ObservedObject(wrappedValue: plugin)
        _chat = ObservedObject(wrappedValue: chat)
        _store = ObservedObject(wrappedValue: store)
        self.submit = submit
        self.copyAnswer = copyAnswer
        self.selectModel = selectModel
        self.archive = archive
        self.delete = delete
        self.presentDialog = presentDialog
        _voice = StateObject(wrappedValue: OrbitVoice(lipReading: lipReading))
    }

    private var models: [AgentChatModel] { AgentChatModel.available(in: store.state) }
    private var hasSavedBot: Bool { !plugin.isOrbit || plugin.sessions.contains(where: { $0 === chat }) }

    var body: some View {
        VStack(spacing: 0) {
            if editing {
                OrbitEditor(chat: chat, plugin: plugin, presentDialog: presentDialog) { editing = false }
            } else if !hasSavedBot {
                emptyOrbitWelcome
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
                composer
            }
        }
        .onAppear {
            if plugin.pendingBotID == chat.id { editing = true }
        }
        .onChange(of: plugin.pendingBotID) { _, id in
            if id == chat.id { editing = true }
        }
        .onReceive(voice.input.$transcript.removeDuplicates()) { text in
            voice.heard(text, chat: chat) { submit(chat) }
        }
        .onReceive(voice.input.$errorDescription.compactMap { $0 }) { error in
            issue = error
            voice.stop()
        }
        .onChange(of: chat.run == nil) { _, idle in
            if idle { voice.finished(chat.turns.last) }
        }
        .onDisappear { voice.stop() }
        .alert(
            pendingModelSwitch.map { AppLocalization.text("允许 %@ 接收此 Bot 的历史消息和记忆？", $0.title(locale: locale)) } ?? "",
            isPresented: Binding(get: { pendingModelSwitch != nil }, set: { if !$0 { pendingModelSwitch = nil } }),
            presenting: pendingModelSwitch
        ) { option in
            Button(AppLocalization.text("取消"), role: .cancel) {}
            Button(AppLocalization.text("继续")) {
                chat.model = option
            }
            .keyboardShortcut(.defaultAction)
        }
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

    private var emptyOrbitWelcome: some View {
        VStack(spacing: 14) {
            OrbitAvatar(kind: .star).frame(width: 64, height: 64)
            Button {
                plugin.newBot(model: plugin.defaultModel(in: store.state))
            } label: {
                Label(AppLocalization.text("新建 Bot"), systemImage: "plus")
            }
            .buttonStyle(SettingsTintedButtonStyle())
            if models.isEmpty {
                AppLocalizedText("请先在「设置 → AI」中添加模型。")
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
    }

    private var emptyState: some View {
        VStack(spacing: 14) {
            if plugin.isOrbit {
                OrbitAvatar(kind: chat.bot?.avatar ?? .star, data: chat.bot?.avatarData).frame(width: 64, height: 64)
            } else {
                Image(systemName: AgentChatPlugin.symbol).font(.system(size: 30)).foregroundStyle(Color.accentColor)
            }
            if models.isEmpty {
                AppLocalizedText("请先在「设置 → AI」中添加模型。")
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
    }

    private func quoteSelection(_ text: String, action: AgentChatSession.QuoteAction) {
        chat.draft = AgentChatSession.quotedSelection(
            text, action: action, actionLabel: AppLocalization.text(action == .comment ? "评论" : "回复")
        )
        focused = true
    }

    private var header: some View {
        HStack(spacing: 12) {
            Spacer(minLength: 4)
            if plugin.isOrbit {
                Button {
                    voice.stop()
                    editing = true
                } label: {
                    Label(AppLocalization.text("助手"), systemImage: chat.bot?.routine == nil ? "slider.horizontal.3" : "clock.badge")
                }
                .buttonStyle(SettingsTintedButtonStyle()).labelStyle(.iconOnly)
                .disabled(chat.run != nil)
                .help(AppLocalization.text("助手指令"))
            }
            if !plugin.isOrbit {
                Button(action: archive) {
                    Label(AppLocalization.text("归档"), systemImage: "archivebox")
                }
                .buttonStyle(SettingsTintedButtonStyle()).labelStyle(.iconOnly)
                .help(AppLocalization.text("归档"))
            }
            Button(role: .destructive, action: delete) {
                Label(AppLocalization.text("删除"), systemImage: "trash")
            }
            .buttonStyle(SettingsTintedButtonStyle()).labelStyle(.iconOnly)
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
                                    Button { copyAnswer(answer) } label: {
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
            .onChange(of: chat.turns.last?.id, initial: true) { _, id in
                if let id { proxy.scrollTo(id, anchor: .top) }
            }
        }
    }

    private func macActionApproval(_ instruction: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(
                AppLocalization.text(chat.usesBuiltInComputerUse ? "允许当前模型查看目标窗口并操作电脑？" : "使用 Glider 操作电脑？"),
                systemImage: "cursorarrow.motionlines"
            ).font(.headline)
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
            HStack(spacing: 8) {
                attachmentButton
                    .disabled(chat.run != nil || pendingAttachment != nil || voice.mode != nil || voice.speaking)
                TextField(AppLocalization.text("输入 AI 提示词"), text: $chat.draft, axis: .vertical)
                    .textFieldStyle(.plain)
                    .lineLimit(1...5)
                    .focused($focused)
                    .disabled(chat.run != nil || models.isEmpty || voice.mode != nil)
                    .onSubmit(send)
                voiceButton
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
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background { ControlGlassBackground(cornerRadius: 14) }
            .overlay(shape.strokeBorder(focused ? Color.accentColor : .secondary.opacity(0.25)))
            composerControls
        }
        .padding(.top, 8)
        .padding(.leading, 10)
    }

    private var composerControls: some View {
        let used = AIContextWindowEstimator.formatTokens(chat.estimatedContextTokens)
        let limit = AIContextWindowEstimator.formatTokens(chat.effectiveContextLimit)
        let modelName = chat.model?.name ?? AppLocalization.text("选择 AI 模型")
        let modelTitle = chat.model?.title(locale: locale) ?? modelName
        return HStack(spacing: 10) {
            Menu {
                ForEach(models, id: \.self) { option in
                    Button {
                        if plugin.isOrbit {
                            guard chat.model?.matches(option) != true else { return }
                            if chat.turns.isEmpty && (chat.bot?.memory?.isEmpty ?? true) {
                                chat.model = option
                            } else {
                                pendingModelSwitch = option
                            }
                        } else if chat.turns.isEmpty {
                            chat.model = option
                        } else if chat.model?.matches(option) != true {
                            selectModel(option)
                        }
                    } label: {
                        Label(option.title(locale: locale), systemImage: chat.model?.matches(option) == true ? "checkmark" : "cpu")
                    }
                }
            } label: {
                Label {
                    Text(verbatim: modelName).lineLimit(1).truncationMode(.middle)
                } icon: {
                    Image(systemName: "cpu")
                }
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background { ControlGlassBackground(isCapsule: true) }
            .accessibilityLabel(modelTitle)
            .help(modelTitle)
            .disabled(models.isEmpty)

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
                Label(effortTitle, systemImage: chat.thinkingDisabled ? "brain" : "brain.head.profile")
                    .lineLimit(1)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background { ControlGlassBackground(isCapsule: true) }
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
                Label("\(used)/\(limit)", systemImage: "square.3.layers.3d")
                    .monospacedDigit()
                    .lineLimit(1)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background { ControlGlassBackground(isCapsule: true) }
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
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background { ControlGlassBackground(isCapsule: true) }
            .help(AppLocalization.text("权限"))

            Spacer(minLength: 0)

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

    @ViewBuilder private var attachmentButton: some View {
        if plugin.isOrbit {
            Menu {
                Button(AppLocalization.text("添加附件"), systemImage: "paperclip", action: pickFile)
                Button(AppLocalization.text("语音对话"), systemImage: "waveform") { voice.begin(.conversation, chat: chat) }
                    .disabled(!chat.draft.isEmpty || chat.attachment != nil || chat.model == nil)
                Button(AppLocalization.text("会议便签"), systemImage: "person.2") { voice.begin(.meeting, chat: chat) }
                if plugin.sessions.count > 1 {
                    Divider()
                    ForEach(plugin.sessions.filter { $0 !== chat && !$0.name.isEmpty }) { other in
                        Button("@" + other.name) { chat.draft = "@" + other.name + " " + chat.draft; focused = true }
                    }
                }
            } label: {
                Image(systemName: "plus").font(.system(size: 13, weight: .semibold))
                    .frame(width: 28, height: 28)
                    .accessibilityLabel(AppLocalization.text("更多操作"))
            }
            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
            .background { ControlGlassBackground(isCapsule: true) }
        } else {
            Button(action: pickFile) {
                Image(systemName: "plus")
                    .font(.system(size: 13, weight: .semibold))
                    .frame(width: 28, height: 28)
            }
            .help(AppLocalization.text("添加附件"))
            .background { ControlGlassBackground(isCapsule: true) }
        }
    }

    @ViewBuilder private var voiceButton: some View {
        if voice.mode != nil || voice.speaking {
            Button { Task { await voice.finishInput() } } label: {
                Image(systemName: "stop.fill")
                    .foregroundStyle(.red)
                    .frame(width: 28, height: 28)
            }
            .keyboardShortcut("d")
            .help(AppLocalization.text("停止"))
            .background { ControlGlassBackground(isCapsule: true) }
        } else {
            Button { voice.begin(.dictation, chat: chat) } label: {
                Image(systemName: "mic")
                    .frame(width: 28, height: 28)
            }
            .keyboardShortcut("d")
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(AppLocalization.text("语音输入"))
            .help(AppLocalization.text("语音输入"))
            .disabled(chat.run != nil || pendingAttachment != nil)
            .background { ControlGlassBackground(isCapsule: true) }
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
        if voice.mode != nil && !voice.isSubmittingVoice {
            Task {
                await voice.finishInput()
                send()
            }
            return
        }
        if !voice.isSubmittingVoice { voice.stop() }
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
        submit(plugin.selected)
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
