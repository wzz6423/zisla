import AppKit
import Carbon.HIToolbox
import SwiftUI
import UniformTypeIdentifiers
import ZislaCore
import ZislaKit

private enum AgentChatSubpage {
    case chat
    case automations
    case archived
}

struct AgentChatView: View {
    @ObservedObject var plugin: AgentChatPlugin
    let model: AppModel
    @State private var subpage: AgentChatSubpage = .chat
    @State private var activeDialog: AgentChatDialogRequest?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static let usesHorizontalSlideTransition = false

    var body: some View {
        ZStack {
            HStack(spacing: 0) {
                AgentChatSidebar(
                    plugin: plugin,
                    newChat: { project in
                        subpage = .chat
                        if plugin.isOrbit {
                            plugin.newBot(model: plugin.defaultModel(in: model.aiAgent.store.state))
                        } else {
                            plugin.newChat(model: plugin.defaultModel(in: model.aiAgent.store.state), project: project)
                        }
                    },
                    newBotInGroup: { group in
                        subpage = .chat
                        plugin.newBot(model: plugin.defaultModel(in: model.aiAgent.store.state), group: group)
                    },
                    archive: { chat in
                        plugin.archive(chat)
                    },
                    delete: { chat in
                        activeDialog = AgentChatDialogRequest(kind: .deleteChat(title: chat.title, isOrbit: plugin.isOrbit) {
                            plugin.remove(chat)
                        })
                    },
                    presentDialog: { activeDialog = $0 },
                    onOpenAutomations: plugin.isOrbit ? nil : {
                        subpage = subpage == .automations ? .chat : .automations
                    },
                    isAutomationsOpen: subpage == .automations,
                    onOpenArchived: plugin.isOrbit ? nil : {
                        subpage = subpage == .archived ? .chat : .archived
                    },
                    isArchivedOpen: subpage == .archived,
                    onSelectChat: { subpage = .chat }
                )
                Hairline()
                if subpage == .automations && !plugin.isOrbit {
                    AgentChatAutomationsView(
                        plugin: plugin,
                        store: model.aiAgent.store,
                        onSelectChat: { chat in
                            plugin.selected = chat
                            subpage = .chat
                        },
                        onBack: { subpage = .chat }
                    )
                } else if subpage == .archived && !plugin.isOrbit {
                    AgentChatArchivedView(
                        plugin: plugin,
                        presentDialog: { activeDialog = $0 },
                        onBack: { subpage = .chat }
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
                                          plugin.archive(plugin.selected)
                                      },
                                      delete: {
                                          let target = plugin.selected
                                          activeDialog = AgentChatDialogRequest(kind: .deleteChat(title: target.title, isOrbit: plugin.isOrbit) {
                                              plugin.remove(target)
                                          })
                                      },
                                      presentDialog: { activeDialog = $0 },
                                      lipReading: model.lipReading,
                                      isBlockedByDialog: activeDialog != nil)
                            .id(plugin.selected.id)
                            .transition((plugin.isOrbit || reduceMotion) ? .identity : .opacity)
                    }
                    .animation((plugin.isOrbit || reduceMotion) ? nil : .easeInOut(duration: 0.18), value: plugin.selected.id)
                }
                if !plugin.isOrbit, subpage == .chat {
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
            subpage = .chat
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
        case batchDeleteChats(count: Int, preview: String?, onConfirm: () -> Void)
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

    @MainActor
    static func batchDeletePreview(for targets: [AgentChatSession]) -> String? {
        let names = targets.prefix(3).map {
            $0.title.isEmpty ? AppLocalization.text("新建对话") : $0.title
        }
        guard !names.isEmpty else { return nil }
        let joined = names.joined(separator: ", ")
        return targets.count > 3 ? "\(joined)…" : joined
    }
}

struct AgentChatDialogOverlay: View {
    let request: AgentChatDialogRequest
    let dismiss: () -> Void
    @Environment(\.locale) private var locale
    @Environment(\.colorScheme) private var colorScheme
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
        case .deleteChat, .batchDeleteChats, .deleteGroup: "trash"
        case .groupName: "folder.badge.plus"
        }
    }

    private var isDestructive: Bool {
        switch request.kind {
        case .deleteChat, .batchDeleteChats, .deleteGroup: true
        case .groupName: false
        }
    }

    private var titleText: String {
        switch request.kind {
        case let .deleteChat(_, isOrbit, _):
            AppLocalization.string(isOrbit ? "删除 Bot 及其历史和记忆？" : "删除对话？", locale: locale)
        case let .batchDeleteChats(count, _, _):
            AppLocalization.format("删除 %ld 个对话？", locale: locale, [count])
        case .deleteGroup:
            AppLocalization.string("删除分组？", locale: locale)
        case let .groupName(titleKey, _, _, _, _):
            AppLocalization.string(titleKey, locale: locale)
        }
    }

    private var detailText: String? {
        switch request.kind {
        case let .deleteChat(title, _, _):
            title
        case let .batchDeleteChats(_, preview, _):
            if let preview, !preview.isEmpty {
                "\(preview)\n\(AppLocalization.string("删除后无法恢复。", locale: locale))"
            } else {
                AppLocalization.string("删除后无法恢复。", locale: locale)
            }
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
            // Keep the dismiss hit target fully transparent so no rectangular shadow crosses the island corners.
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture(perform: dismiss)

            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    Image(systemName: iconSymbol)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(isDestructive ? Color.red : Color.accentColor)
                        .frame(width: 26, height: 26)
                        .background(
                            (isDestructive ? Color.red : Color.accentColor).opacity(0.16),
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
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                        .lineSpacing(2)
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
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.primary)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 6)
                            .background {
                                ControlGlassBackground(isCapsule: true)
                                    .overlay {
                                        Capsule().strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.5)
                                    }
                            }
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .keyboardShortcut(.cancelAction)

                    switch request.kind {
                    case let .deleteChat(_, _, onConfirm),
                         let .batchDeleteChats(_, _, onConfirm),
                         let .deleteGroup(_, onConfirm):
                        Button(role: .destructive) {
                            dismiss()
                            onConfirm()
                        } label: {
                            Text(AppLocalization.string("删除", locale: locale))
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 6)
                                .background(Color.red.opacity(0.88), in: Capsule())
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    case .groupName:
                        Button(action: submitGroup) {
                            Text(AppLocalization.string("保存", locale: locale))
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(canSaveGroup ? Color.white : Color.secondary)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 6)
                                .background(
                                    canSaveGroup ? Color.accentColor : Color.primary.opacity(0.12),
                                    in: Capsule()
                                )
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .disabled(!canSaveGroup)
                        .keyboardShortcut(.defaultAction)
                    }
                }
            }
            .padding(16)
            .frame(width: 280)
            .background {
                let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
                // Use an opaque tinted card surface so vibrant avatars behind the dialog never bleed through.
                shape.fill(colorScheme == .dark ? Color(white: 0.13) : Color(white: 0.96))
                    .overlay {
                        shape.fill(
                            LinearGradient(
                                colors: [
                                    Color.white.opacity(colorScheme == .dark ? 0.08 : 0.35),
                                    Color.clear,
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                    }
                    .overlay {
                        shape.strokeBorder(Color.white.opacity(colorScheme == .dark ? 0.18 : 0.55), lineWidth: 0.75)
                    }
                    .shadow(color: .black.opacity(0.28), radius: 16, y: 6)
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

struct AgentChatArchivedView: View {
    @ObservedObject var plugin: AgentChatPlugin
    let presentDialog: (AgentChatDialogRequest) -> Void
    let onBack: () -> Void
    @Environment(\.locale) private var locale
    @State private var isSelecting = false
    @State private var selectedIDs: Set<UUID> = []

    private var selectedTargets: [AgentChatSession] {
        plugin.archived.filter { selectedIDs.contains($0.id) }
    }

    private var allSelected: Bool {
        !plugin.archived.isEmpty && selectedIDs.count == plugin.archived.count
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Button(action: onBack) {
                    Label(AppLocalization.text("返回"), systemImage: "chevron.backward")
                }
                .buttonStyle(SettingsTintedButtonStyle())
                AppLocalizedText("已归档的对话")
                    .font(.system(size: 13, weight: .semibold))
                if !plugin.archived.isEmpty {
                    Text(verbatim: "\(plugin.archived.count)")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                Spacer(minLength: 4)
                if !plugin.archived.isEmpty {
                    if isSelecting {
                        Button(AppLocalization.string(allSelected ? "取消全选" : "全选", locale: locale)) {
                            if allSelected {
                                selectedIDs.removeAll()
                            } else {
                                selectedIDs = Set(plugin.archived.map(\.id))
                            }
                        }
                        .buttonStyle(SettingsTintedButtonStyle())
                        Button(AppLocalization.string("取消", locale: locale)) {
                            isSelecting = false
                            selectedIDs.removeAll()
                        }
                        .buttonStyle(SettingsTintedButtonStyle())
                        Button(role: .destructive) {
                            let targets = selectedTargets
                            presentDialog(AgentChatDialogRequest(kind: .batchDeleteChats(
                                count: targets.count,
                                preview: AgentChatDialogRequest.batchDeletePreview(for: targets)
                            ) {
                                plugin.removeMany(targets)
                                selectedIDs.removeAll()
                                isSelecting = false
                            }))
                        } label: {
                            Text(verbatim: AppLocalization.format("删除所选 (%ld)", locale: locale, [selectedTargets.count]))
                                .foregroundStyle(selectedTargets.isEmpty ? Color.secondary : Color.red)
                        }
                        .buttonStyle(SettingsTintedButtonStyle())
                        .disabled(selectedTargets.isEmpty)
                    } else {
                        Button(AppLocalization.string("批量删除", locale: locale)) {
                            isSelecting = true
                            selectedIDs.removeAll()
                        }
                        .buttonStyle(SettingsTintedButtonStyle())
                    }
                }
            }
            .padding(.horizontal, 12)
            .frame(height: 32)
            Hairline()

            if plugin.archived.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "clock.arrow.circlepath")
                        .font(.system(size: 24))
                        .foregroundStyle(.secondary)
                    AppLocalizedText("暂无已归档的对话")
                        .font(.system(size: 13, weight: .medium))
                    AppLocalizedText("归档的对话会显示在这里，可随时恢复或批量删除。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(20)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 6) {
                        ForEach(plugin.archived) { chat in
                            archivedRow(chat)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                }
                .thinScrollChrome(scrollerStyle: .overlay)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onChange(of: plugin.archived.map(\.id)) { _, ids in
            let valid = Set(ids)
            selectedIDs.formIntersection(valid)
            if valid.isEmpty { isSelecting = false }
        }
    }

    @ViewBuilder
    private func archivedRow(_ chat: AgentChatSession) -> some View {
        let isSelected = selectedIDs.contains(chat.id)
        let title = chat.title.isEmpty ? AppLocalization.string("新建对话", locale: locale) : chat.title
        HStack(spacing: 10) {
            if isSelecting {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 14))
                    .foregroundStyle(isSelected ? Color.accentColor : Color.secondary)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: title)
                    .font(.system(size: 12.5, weight: .medium))
                    .lineLimit(1)
                if let project = chat.project {
                    Text(verbatim: project.path)
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
            Spacer(minLength: 4)
            if !isSelecting {
                Button(AppLocalization.string("取消归档", locale: locale)) {
                    plugin.unarchive(chat)
                }
                .buttonStyle(SettingsTintedButtonStyle())
                .font(.caption)
                Button(role: .destructive) {
                    presentDialog(AgentChatDialogRequest(kind: .deleteChat(title: chat.title, isOrbit: false) {
                        plugin.remove(chat)
                    }))
                } label: {
                    Image(systemName: "trash")
                }
                .buttonStyle(SettingsTintedButtonStyle())
                .accessibilityLabel(AppLocalization.string("删除", locale: locale))
                .help(AppLocalization.string("删除", locale: locale))
            }
        }
        .padding(10)
        .background { ControlGlassBackground(cornerRadius: 12, selected: isSelecting && isSelected) }
        .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .onTapGesture {
            guard isSelecting else { return }
            if !selectedIDs.insert(chat.id).inserted {
                selectedIDs.remove(chat.id)
            }
        }
    }
}

struct AgentChatRow: View {
    @ObservedObject var chat: AgentChatSession
    let isOrbit: Bool
    var hasAutomation: Bool = false
    var isSelected: Bool = false
    @Environment(\.colorScheme) private var colorScheme

    private var titleColor: Color {
        if chat.proposedNote != nil || chat.proposedMacAction != nil { return .orange }
        if isSelected { return colorScheme == .dark ? .white : .primary }
        return Color.primary.opacity(0.86)
    }

    var body: some View {
        HStack(spacing: isOrbit ? 8 : 6) {
            if isOrbit {
                OrbitAvatar(kind: chat.bot?.avatar ?? .star, data: chat.bot?.avatarData, working: chat.run != nil)
                    .frame(width: 26, height: 26)
                VStack(alignment: .leading, spacing: 1.5) {
                    Text(verbatim: chat.title.isEmpty ? AppLocalization.text("新建对话") : chat.title)
                        .font(.system(size: 11.5, weight: isSelected ? .semibold : .medium))
                        .lineLimit(1)
                        .foregroundStyle(titleColor)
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
                    .font(.system(size: 11.5, weight: isSelected ? .semibold : .medium))
                    .lineLimit(1)
                    .foregroundStyle(titleColor)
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
    var isBlockedByDialog: Bool = false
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
        lipReading: LipReadingPlugin? = nil,
        isBlockedByDialog: Bool = false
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
        self.isBlockedByDialog = isBlockedByDialog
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
        .onChange(of: isBlockedByDialog, initial: true) { _, blocked in
            if blocked { focused = false }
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
            .overlay(shape.strokeBorder((focused && !isBlockedByDialog) ? Color.accentColor : .secondary.opacity(0.25)))
            .disabled(isBlockedByDialog)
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
        let modelItems: [AgentComposerMenuItem] = models.map { option in
            .item(
                title: option.title(locale: locale),
                symbol: "cpu",
                isSelected: chat.model?.matches(option) == true
            ) {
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
            }
        }
        var effortItems: [AgentComposerMenuItem] = [
            .item(
                title: AppLocalization.text("开启"),
                symbol: "circle",
                isSelected: !chat.thinkingDisabled && chat.effort == nil
            ) {
                chat.thinkingDisabled = false
                chat.effort = nil
            },
            .item(
                title: AppLocalization.text("关闭"),
                symbol: "circle",
                isSelected: chat.thinkingDisabled
            ) {
                chat.thinkingDisabled = true
                chat.effort = nil
            },
        ]
        if chat.model?.reference.source != .local {
            effortItems.append(.divider)
            for level in AgentModelEffort.allCases {
                effortItems.append(.item(
                    title: level.displayName,
                    symbol: "circle",
                    isSelected: !chat.thinkingDisabled && chat.effort == level
                ) {
                    chat.thinkingDisabled = false
                    chat.effort = level
                })
            }
        }
        let defaultContextLabel = chat.model?.contextWindow.map {
            "\(AppLocalization.text("默认")) (\(AIContextWindowEstimator.formatTokens($0)))"
        } ?? AppLocalization.text("默认")
        var contextItems: [AgentComposerMenuItem] = [
            .item(title: defaultContextLabel, symbol: "circle", isSelected: chat.contextLimit == nil) {
                chat.contextLimit = nil
            },
            .divider,
        ]
        for size in AIContextWindowEstimator.presetLimits(maximum: chat.model?.contextWindow) {
            contextItems.append(.item(
                title: AIContextWindowEstimator.formatTokens(size),
                symbol: "circle",
                isSelected: chat.contextLimit == size
            ) {
                chat.contextLimit = size
            })
        }
        let permissionItems: [AgentComposerMenuItem] = AgentPermissionMode.allCases.map { mode in
            .item(
                title: AppLocalization.text(mode.displayName),
                symbol: permissionSymbol(mode),
                isSelected: chat.permissionMode == mode
            ) {
                chat.permissionMode = mode
            }
        }
        return HStack(spacing: 10) {
            AgentComposerMenu(
                items: modelItems,
                accessibilityLabelText: modelTitle,
                helpText: modelTitle
            ) {
                Label {
                    Text(verbatim: modelName).lineLimit(1).truncationMode(.middle)
                } icon: {
                    Image(systemName: "cpu")
                }
            }
            .disabled(models.isEmpty)

            AgentComposerMenu(
                items: effortItems,
                helpText: AppLocalization.text("思考强度")
            ) {
                Label(effortTitle, systemImage: Self.effortSymbol(thinkingDisabled: chat.thinkingDisabled))
                    .lineLimit(1)
            }

            AgentComposerMenu(
                items: contextItems,
                helpText: AppLocalization.text("上下文窗口")
            ) {
                Label("\(used)/\(limit)", systemImage: "square.3.layers.3d")
                    .monospacedDigit()
                    .lineLimit(1)
            }

            AgentComposerMenu(
                items: permissionItems,
                helpText: AppLocalization.text("权限")
            ) {
                Label(AppLocalization.text(chat.permissionMode.displayName), systemImage: permissionSymbol(chat.permissionMode))
                    .lineLimit(1)
            }

            Spacer(minLength: 0)

        }
        .controlSize(.small)
        .font(.system(size: 11))
        .foregroundStyle(.secondary)
        .padding(.horizontal, 4)
        .padding(.bottom, 2)
        .disabled(chat.run != nil)
    }

    static func effortSymbol(thinkingDisabled: Bool) -> String {
        thinkingDisabled ? "lightbulb.slash" : "lightbulb"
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
            .accessibilityAddTraits(.isButton)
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
        update(view, colorScheme: context.environment.colorScheme)
        return view
    }

    func updateNSView(_ view: NSTextView, context: Context) {
        context.coordinator.onSelectionChange = { selectedText = $0 }
        update(view, colorScheme: context.environment.colorScheme)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSTextView, context: Context) -> CGSize? {
        let attributed = Self.styledAttributedString(from: text, colorScheme: context.environment.colorScheme)
        return Self.measuredSize(for: attributed, proposedWidth: proposal.width ?? 400)
    }

    static func styledAttributedString(
        from text: AttributedString,
        colorScheme: ColorScheme,
        font: NSFont = .systemFont(ofSize: NSFont.systemFontSize)
    ) -> NSAttributedString {
        let styled = NSMutableAttributedString(attributedString: NSAttributedString(text))
        let fullRange = NSRange(location: 0, length: styled.length)
        guard fullRange.length > 0 else { return styled }
        let defaultColor: NSColor = colorScheme == .dark ? .white.withAlphaComponent(0.92) : .labelColor
        styled.enumerateAttribute(.font, in: fullRange) { value, range, _ in
            if value == nil {
                styled.addAttribute(.font, value: font, range: range)
            }
        }
        styled.enumerateAttribute(.foregroundColor, in: fullRange) { value, range, _ in
            if value == nil {
                styled.addAttribute(.foregroundColor, value: defaultColor, range: range)
            }
        }
        return styled
    }

    static func measuredSize(for attributed: NSAttributedString, proposedWidth: CGFloat) -> CGSize {
        let maxWidth = proposedWidth.isFinite ? max(1, proposedWidth) : 400
        let storage = NSTextStorage(attributedString: attributed)
        let layout = NSLayoutManager()
        let container = NSTextContainer(size: NSSize(width: maxWidth, height: .greatestFiniteMagnitude))
        container.lineFragmentPadding = 0
        layout.addTextContainer(container)
        storage.addLayoutManager(layout)
        layout.ensureLayout(for: container)
        let used = layout.usedRect(for: container)
        // Hug short text horizontally so user message bubbles do not stretch across the pane.
        let width = min(maxWidth, max(1, ceil(used.width) + 2))
        let height = max(18, ceil(used.height) + 2)
        return CGSize(width: width, height: height)
    }

    private func update(_ view: NSTextView, colorScheme: ColorScheme) {
        // Match the Dynamic Island's explicit color scheme instead of the host window's system appearance.
        view.appearance = NSAppearance(named: colorScheme == .dark ? .darkAqua : .aqua)
        let value = Self.styledAttributedString(from: text, colorScheme: colorScheme)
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

enum AgentComposerMenuLayout {
    static let pillHeight: CGFloat = 24
    static let cornerRadius: CGFloat = pillHeight / 2
    static let popupGap: CGFloat = 8
    static let dividerHeight: CGFloat = 9
    static let minimumPopupWidth: CGFloat = 60
    static let maximumPopupWidth: CGFloat = 360
    static let screenMargin: CGFloat = 4

    static func contentHeight(for items: [AgentComposerMenuItem]) -> CGFloat {
        items.reduce(0) { total, item in
            switch item {
            case .item: total + pillHeight
            case .divider: total + dividerHeight
            }
        }
    }

    static func popupFrame(
        anchorScreenFrame: CGRect,
        contentSize: CGSize,
        visibleScreenFrame: CGRect,
        isRightToLeft: Bool,
        gap: CGFloat = popupGap
    ) -> CGRect {
        let width = min(
            maximumPopupWidth,
            max(max(minimumPopupWidth, anchorScreenFrame.width), ceil(contentSize.width))
        )
        let height = max(pillHeight, ceil(contentSize.height))
        let minX = visibleScreenFrame.minX + screenMargin
        let maxX = max(minX, visibleScreenFrame.maxX - screenMargin - width)
        let rawX = isRightToLeft ? anchorScreenFrame.maxX - width : anchorScreenFrame.minX
        let x = min(max(rawX, minX), maxX)

        let minY = visibleScreenFrame.minY + screenMargin
        let maxY = max(minY, visibleScreenFrame.maxY - screenMargin - height)
        let yBelow = anchorScreenFrame.minY - gap - height
        let y: CGFloat
        if yBelow >= minY {
            y = min(yBelow, maxY)
        } else {
            let yAbove = anchorScreenFrame.maxY + gap
            y = min(max(yAbove, minY), maxY)
        }
        return CGRect(x: x, y: y, width: width, height: height)
    }
}

enum AgentComposerMenuItem {
    case item(title: String, symbol: String, isSelected: Bool, action: @MainActor () -> Void)
    case divider

    var isInteractive: Bool {
        if case .item = self { return true }
        return false
    }
}

@MainActor
private final class AgentComposerMenuState: ObservableObject {
    @Published var highlightedIndex: Int?
}

private struct AgentComposerMenuListView: View {
    let items: [AgentComposerMenuItem]
    @ObservedObject var state: AgentComposerMenuState
    let onSelect: @MainActor (Int) -> Void
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: AgentComposerMenuLayout.cornerRadius, style: .continuous)
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.offset) { index, entry in
                switch entry {
                case .divider:
                    Rectangle()
                        .fill(Color.primary.opacity(0.12))
                        .frame(height: 1)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                case .item(let title, let symbol, let isSelected, _):
                    Button {
                        onSelect(index)
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: isSelected ? "checkmark" : symbol)
                                .font(.system(size: 10.5, weight: isSelected ? .semibold : .regular))
                                .frame(width: 12)
                            Text(verbatim: title)
                                .font(.system(size: 11))
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                        .foregroundStyle(isSelected ? Color.primary : Color.secondary)
                        .padding(.horizontal, 9)
                        .frame(
                            maxWidth: .infinity,
                            minHeight: AgentComposerMenuLayout.pillHeight,
                            maxHeight: AgentComposerMenuLayout.pillHeight,
                            alignment: .leading
                        )
                        .background(
                            state.highlightedIndex == index
                                ? Color.primary.opacity(0.10)
                                : Color.clear
                        )
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .onHover { hovering in
                        if hovering {
                            state.highlightedIndex = index
                        } else if state.highlightedIndex == index {
                            state.highlightedIndex = nil
                        }
                    }
                }
            }
        }
        .background {
            ControlGlassBackground(
                cornerRadius: AgentComposerMenuLayout.cornerRadius,
                isCapsule: items.count == 1
            )
        }
        .clipShape(shape)
        .overlay(
            shape.strokeBorder(
                Color.primary.opacity(colorScheme == .dark ? 0.14 : 0.10),
                lineWidth: 0.5
            )
        )
    }
}

private struct AgentComposerMenu<LabelContent: View>: View {
    let items: [AgentComposerMenuItem]
    var accessibilityLabelText: String? = nil
    let helpText: String
    @ViewBuilder let label: () -> LabelContent
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.islandTransientWindowChanged) private var onTransientWindowChanged
    @Environment(\.islandVisualStyle) private var visualStyle
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        HStack(spacing: 4) {
            label()
            Image(systemName: "chevron.down")
                .font(.system(size: 8.5, weight: .semibold))
                .opacity(0.72)
        }
        .padding(.horizontal, 9)
        .frame(height: AgentComposerMenuLayout.pillHeight)
        .background { ControlGlassBackground(isCapsule: true) }
        .accessibilityHidden(true)
        .opacity(isEnabled ? 1 : 0.45)
        .overlay {
            AgentComposerMenuTrigger(
                items: items,
                isEnabled: isEnabled,
                isRightToLeft: layoutDirection == .rightToLeft,
                visualStyle: visualStyle,
                colorScheme: colorScheme,
                reduceMotion: reduceMotion,
                reduceTransparency: reduceTransparency,
                accessibilityLabelText: accessibilityLabelText,
                helpText: helpText,
                onTransientWindowChanged: onTransientWindowChanged
            )
        }
    }
}

private struct AgentComposerMenuTrigger: NSViewRepresentable {
    let items: [AgentComposerMenuItem]
    let isEnabled: Bool
    let isRightToLeft: Bool
    let visualStyle: IslandVisualStyle
    let colorScheme: ColorScheme
    let reduceMotion: Bool
    let reduceTransparency: Bool
    let accessibilityLabelText: String?
    let helpText: String
    let onTransientWindowChanged: IslandTransientWindowHandler

    func makeNSView(context: Context) -> AgentComposerMenuButton {
        AgentComposerMenuButton(frame: .zero)
    }

    func updateNSView(_ button: AgentComposerMenuButton, context: Context) {
        button.items = items
        button.isEnabled = isEnabled
        button.visualStyle = visualStyle
        button.colorScheme = colorScheme
        button.reduceMotion = reduceMotion
        button.reduceTransparency = reduceTransparency
        button.toolTip = helpText
        button.setAccessibilityHelp(helpText)
        button.setAccessibilityLabel(accessibilityLabelText ?? helpText)
        button.setAccessibilityEnabled(isEnabled)
        button.userInterfaceLayoutDirection = isRightToLeft ? .rightToLeft : .leftToRight
        button.onTransientWindowChanged = onTransientWindowChanged
    }

    static func dismantleNSView(_ button: AgentComposerMenuButton, coordinator: ()) {
        button.closeMenu()
    }
}

private final class AgentComposerMenuHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

@MainActor
final class AgentComposerMenuButton: NSButton {
    var items: [AgentComposerMenuItem] = []
    var visualStyle: IslandVisualStyle = .transparent
    var colorScheme: ColorScheme = .dark
    var reduceMotion = false
    var reduceTransparency = false
    var onTransientWindowChanged: IslandTransientWindowHandler = { _, _, _ in }

    private let transientWindowID = UUID()
    private(set) var popupPanel: NSPanel?
    private var popupState: AgentComposerMenuState?
    private var presentedItems: [AgentComposerMenuItem] = []
    private var localMouseMonitor: Any?
    private var globalMouseMonitor: Any?
    private var localKeyMonitor: Any?
    private var hostObservers: [NSObjectProtocol] = []

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        isBordered = false
        title = ""
        image = nil
        setAccessibilityRole(.popUpButton)
        target = self
        action = #selector(toggleMenu)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        if newWindow !== window { closeMenu() }
        super.viewWillMove(toWindow: newWindow)
    }

    @objc private func toggleMenu() {
        if popupPanel != nil {
            closeMenu()
            return
        }
        openMenu()
    }

    private func openMenu() {
        guard isEnabled, let hostWindow = window, !items.isEmpty else { return }
        let isRTL = userInterfaceLayoutDirection == .rightToLeft
        let state = AgentComposerMenuState()
        let currentItems = items

        let listView = AgentComposerMenuListView(
            items: currentItems,
            state: state,
            onSelect: { [weak self] index in
                self?.invokeItem(at: index, in: currentItems)
            }
        )
        .environment(\.islandVisualStyle, visualStyle)
        .environment(\.colorScheme, colorScheme)
        .environment(\.layoutDirection, isRTL ? .rightToLeft : .leftToRight)
        .environment(\._accessibilityReduceMotion, reduceMotion)
        .environment(\._accessibilityReduceTransparency, reduceTransparency)

        let measureHost = NSHostingView(rootView: listView.fixedSize(horizontal: true, vertical: false))
        measureHost.layoutSubtreeIfNeeded()
        let measuredWidth = measureHost.fittingSize.width
        let contentHeight = AgentComposerMenuLayout.contentHeight(for: currentItems)
        let anchorScreenFrame = hostWindow.convertToScreen(convert(bounds, to: nil))
        let visibleFrame = hostWindow.screen?.visibleFrame ?? NSScreen.main?.visibleFrame ?? anchorScreenFrame
        let frame = AgentComposerMenuLayout.popupFrame(
            anchorScreenFrame: anchorScreenFrame,
            contentSize: CGSize(width: measuredWidth, height: contentHeight),
            visibleScreenFrame: visibleFrame,
            isRightToLeft: isRTL
        )

        let panel = NSPanel(
            contentRect: frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .ignoresCycle]
        panel.level = NSWindow.Level(rawValue: max(hostWindow.level.rawValue + 1, NSWindow.Level.popUpMenu.rawValue))

        let hostingView = AgentComposerMenuHostingView(rootView: listView.frame(width: frame.width, height: frame.height))
        panel.contentView = hostingView
        panel.setFrame(frame, display: true)
        hostingView.layoutSubtreeIfNeeded()
        panel.invalidateShadow()
        panel.orderFront(nil)

        popupPanel = panel
        popupState = state
        presentedItems = currentItems
        onTransientWindowChanged(transientWindowID, panel, self)
        installMonitors(hostWindow: hostWindow, panel: panel)
    }

    private func invokeItem(at index: Int, in snapshot: [AgentComposerMenuItem]) {
        guard snapshot.indices.contains(index),
              case .item(_, _, _, let action) = snapshot[index] else { return }
        closeMenu()
        action()
    }

    private func moveHighlight(step: Int) {
        guard let state = popupState else { return }
        let interactive = presentedItems.indices.filter { presentedItems[$0].isInteractive }
        guard !interactive.isEmpty else { return }
        if let current = state.highlightedIndex, let pos = interactive.firstIndex(of: current) {
            let nextPos = (pos + step + interactive.count) % interactive.count
            state.highlightedIndex = interactive[nextPos]
        } else {
            state.highlightedIndex = step >= 0 ? interactive.first : interactive.last
        }
    }

    @discardableResult
    func handleKeyCode(_ keyCode: Int) -> Bool {
        guard popupPanel != nil else { return false }
        switch keyCode {
        case kVK_Escape:
            closeMenu()
            return true
        case kVK_DownArrow:
            moveHighlight(step: 1)
            return true
        case kVK_UpArrow:
            moveHighlight(step: -1)
            return true
        case kVK_Return, kVK_ANSI_KeypadEnter:
            if let index = popupState?.highlightedIndex {
                invokeItem(at: index, in: presentedItems)
            } else {
                closeMenu()
            }
            return true
        default:
            return false
        }
    }

    private func installMonitors(hostWindow: NSWindow, panel: NSPanel) {
        let center = NotificationCenter.default
        let closeNames: [Notification.Name] = [
            NSWindow.willCloseNotification,
            NSWindow.didMoveNotification,
            NSWindow.didResizeNotification,
            NSWindow.didResignKeyNotification,
        ]
        hostObservers = closeNames.map { name in
            center.addObserver(forName: name, object: hostWindow, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.closeMenu()
                }
            }
        }
        let mouseMask: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        localMouseMonitor = NSEvent.addLocalMonitorForEvents(matching: mouseMask) { [weak self, weak panel] event in
            guard let self, let panel else { return event }
            if event.window === panel { return event }
            if event.window === self.window {
                let point = self.convert(event.locationInWindow, from: nil)
                if self.bounds.contains(point) { return event }
            }
            self.closeMenu()
            return event
        }
        globalMouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: mouseMask) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.closeMenu()
            }
        }
        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            return self.handleKeyCode(Int(event.keyCode)) ? nil : event
        }
    }

    func closeMenu() {
        if let localMouseMonitor {
            NSEvent.removeMonitor(localMouseMonitor)
            self.localMouseMonitor = nil
        }
        if let globalMouseMonitor {
            NSEvent.removeMonitor(globalMouseMonitor)
            self.globalMouseMonitor = nil
        }
        if let localKeyMonitor {
            NSEvent.removeMonitor(localKeyMonitor)
            self.localKeyMonitor = nil
        }
        if !hostObservers.isEmpty {
            let center = NotificationCenter.default
            for observer in hostObservers { center.removeObserver(observer) }
            hostObservers.removeAll()
        }
        presentedItems = []
        guard let panel = popupPanel else { return }
        popupPanel = nil
        popupState = nil
        onTransientWindowChanged(transientWindowID, nil, nil)
        panel.orderOut(nil)
        panel.close()
    }
}
