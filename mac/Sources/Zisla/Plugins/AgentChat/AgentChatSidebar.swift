import AppKit
import SwiftUI
import ZislaCore
import ZislaKit

struct AgentChatSidebar: View {
    @ObservedObject var plugin: AgentChatPlugin
    let newChat: (URL?) -> Void
    var newBotInGroup: (String?) -> Void = { _ in }
    var archive: (AgentChatSession) -> Void = { _ in }
    let delete: (AgentChatSession) -> Void
    var presentDialog: (AgentChatDialogRequest) -> Void = { _ in }
    var onOpenAutomations: (() -> Void)? = nil
    @StateObject private var pulse = SettingsSidebarFocusPulse()
    @State private var collapsed: Set<URL> = []
    @State private var collapsedGroups: Set<String> = []
    @State private var renaming: AgentChatSession?
    @State private var name = ""
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private struct SelectionBounds: PreferenceKey {
        static var defaultValue: Anchor<CGRect>? { nil }
        static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
            value = nextValue() ?? value
        }
    }

    var body: some View {
        VStack(spacing: 4) {
            HStack(spacing: 6) {
                AppLocalizedText(plugin.titleKey).font(.system(size: 12, weight: .semibold))
                Spacer()
                if !plugin.isOrbit, let onOpenAutomations {
                    Button(action: onOpenAutomations) { Image(systemName: "clock.arrow.circlepath") }
                        .buttonStyle(.plain)
                        .help(AppLocalization.text("定时任务"))
                        .accessibilityLabel(AppLocalization.text("定时任务"))
                }
                if plugin.isOrbit {
                    Button {
                        presentDialog(AgentChatDialogRequest(kind: .groupName(
                            titleKey: "新建分组",
                            initial: "",
                            existingGroups: plugin.botGroups,
                            excluding: nil
                        ) { created in
                            if let group = plugin.createGroup(created) {
                                collapsedGroups.remove(group)
                            }
                        }))
                    } label: { Image(systemName: "folder.badge.plus") }
                        .buttonStyle(.plain)
                        .help(AppLocalization.text("新建分组"))
                        .accessibilityLabel(AppLocalization.text("新建分组"))
                } else {
                    Button { chooseFolder(for: nil) } label: { Image(systemName: "folder.badge.plus") }
                        .buttonStyle(.plain)
                        .help(AppLocalization.text("选择文件夹"))
                        .accessibilityLabel(AppLocalization.text("选择文件夹"))
                }
                MechanicalCircularActionButton(
                    flatSymbol: "plus", iconAnimation: .penOnPaper, accentColor: .accentColor,
                    help: AppLocalization.text(plugin.isOrbit ? "新建 Bot" : "新建对话"), action: { newChat(nil) }
                )
                .keyboardShortcut("n")
            }
            .padding(.horizontal, 9)
            .frame(height: 28)
            if plugin.storageFailed {
                AppLocalizedText("无法保存对话").font(.caption).foregroundStyle(.orange)
            }
            list
        }
        .frame(width: 166)
        .alert(AppLocalization.text("重命名"), isPresented: Binding(
            get: { renaming != nil }, set: { if !$0 { renaming = nil } }
        ), presenting: renaming) { chat in
            TextField(AppLocalization.text("名称"), text: $name)
            Button(AppLocalization.text("取消"), role: .cancel) {}
            Button(AppLocalization.text("保存")) { plugin.rename(chat, to: name) }
                .keyboardShortcut(.defaultAction)
        }
    }

    private var list: some View {
        let raised = pulse.isRaised && !reduceMotion
        let groups = Dictionary(grouping: plugin.sessions, by: \.project)
        let pinned = plugin.pinnedBot
        let remainingBots = plugin.isOrbit ? plugin.sessions.filter { $0.id != pinned?.id } : []
        let botSections = Dictionary(grouping: remainingBots, by: { $0.bot?.group })
        return ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 2) {
                    if plugin.isOrbit {
                        if let pinned {
                            pinnedBotCard(pinned)
                            if !remainingBots.isEmpty || !plugin.botGroups.isEmpty {
                                Divider()
                                    .opacity(0.45)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                            }
                        }
                        ForEach(plugin.botGroups, id: \.self) { group in
                            botGroupHeader(group)
                            if !collapsedGroups.contains(group) {
                                ForEach(botSections[group] ?? []) { row($0) }
                            }
                        }
                        if !plugin.botGroups.isEmpty, !(botSections[nil] ?? []).isEmpty {
                            AppLocalizedText("未分组").font(.caption).foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.leading, 10).padding(.top, 7)
                        }
                        ForEach(botSections[nil] ?? []) { row($0) }
                    } else {
                        ForEach(plugin.projects, id: \.self) { project in
                            folder(project)
                            if !collapsed.contains(project) {
                                ForEach(groups[project] ?? []) { row($0) }
                            }
                        }
                        if !plugin.projects.isEmpty, groups[nil] != nil {
                            AppLocalizedText("对话").font(.caption).foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.leading, 10).padding(.top, 7)
                        }
                        ForEach(groups[nil] ?? []) { row($0) }
                    }
                }
                .padding(.trailing, 6)
                .background(SidebarDocumentWidth(scrollersHidden: raised) { pulse.observeScrollOffset($0) }
                    .frame(width: 0, height: 0))
            }
            .scrollIndicators(.visible)
            .thinScrollChrome(scrollerStyle: .overlay, softensEdges: true)
            .backgroundPreferenceValue(SelectionBounds.self) { anchor in
                if let anchor {
                    GeometryReader { geometry in
                        let rect = geometry[anchor]
                        SettingsSidebarSelection(raised: raised, glowColor: .accentColor)
                            .frame(width: raised ? geometry.size.width : rect.width, height: rect.height)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .animation(reduceMotion ? nil : .smooth(duration: raised ? 0.32 : 0.56), value: raised)
                            .position(x: geometry.size.width / 2, y: rect.midY)
                            .animation(reduceMotion ? nil : ZislaMotion.selection, value: plugin.selected.id)
                    }
                    .clipped().allowsHitTesting(false).accessibilityHidden(true)
                }
            }
            .onChange(of: plugin.selected.id, initial: true) { _, id in
                if plugin.isOrbit {
                    if plugin.selected.id != plugin.pinnedBotID,
                       let group = plugin.selected.bot?.group {
                        collapsedGroups.remove(group)
                    }
                } else if let folder = plugin.selected.project {
                    collapsed.remove(folder)
                }
                proxy.scrollTo(id)
            }
        }
    }

    private func folderTitle(_ folder: URL) -> String {
        let name = folder.lastPathComponent
        return plugin.projects.contains { $0 != folder && $0.lastPathComponent == name } ? folder.path : name
    }

    private func folder(_ project: URL) -> some View {
        HStack(spacing: 5) {
            Button {
                if !collapsed.insert(project).inserted { collapsed.remove(project) }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: collapsed.contains(project) ? "folder" : "folder.open")
                    Text(verbatim: folderTitle(project)).lineLimit(1).truncationMode(.middle)
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .help(project.path)
            .contextMenu {
                Button(AppLocalization.text("移除")) { plugin.removeProject(project) }
            }
            Button { newChat(project) } label: { Image(systemName: "plus") }
                .help(AppLocalization.text("新建对话"))
                .accessibilityLabel(AppLocalization.text("新建对话"))
        }
        .buttonStyle(.plain)
        .font(.system(size: 11, weight: .medium))
        .foregroundStyle(.secondary)
        .padding(.horizontal, 9)
        .frame(height: 25)
    }

    private func pinnedBotCard(_ chat: AgentChatSession) -> some View {
        let selected = plugin.selected === chat
        return Button {
            pulse.select(reduceMotion: reduceMotion)
            plugin.selected = chat
        } label: {
            VStack(spacing: 5) {
                OrbitAvatar(kind: chat.bot?.avatar ?? .star, data: chat.bot?.avatarData, working: chat.run != nil)
                    .frame(width: 46, height: 46)
                    .overlay(alignment: .bottomTrailing) {
                        ZStack {
                            Circle()
                                .fill(Color.orange)
                                .overlay {
                                    Circle().strokeBorder(Color.white.opacity(0.65), lineWidth: 1.5)
                                }
                            Image(systemName: "star.fill")
                                .font(.system(size: 7.5, weight: .bold))
                                .foregroundStyle(.white)
                        }
                        .frame(width: 15, height: 15)
                        .offset(x: 1, y: 1)
                    }
                HStack(spacing: 4) {
                    Text(verbatim: chat.title.isEmpty ? AppLocalization.text("新建对话") : chat.title)
                        .font(.system(size: 11.5, weight: .semibold))
                        .lineLimit(1)
                        .foregroundStyle(chat.proposedNote != nil || chat.proposedMacAction != nil ? .orange : .primary)
                    if chat.run != nil {
                        AgentChatRunningIndicator()
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .padding(.horizontal, 8)
            .contentShape(Rectangle())
        }
        .id(chat.id)
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .anchorPreference(key: SelectionBounds.self, value: .bounds) { selected ? $0 : nil }
        .contextMenu {
            Button(AppLocalization.text("取消置顶")) { plugin.unpinBot() }
            botMoveToGroupMenu(for: chat)
            Divider()
            Button(AppLocalization.text("删除"), role: .destructive) { delete(chat) }
        }
    }

    private func botMoveToGroupMenu(for chat: AgentChatSession) -> some View {
        Menu(AppLocalization.text("移动到分组")) {
            ForEach(plugin.botGroups, id: \.self) { group in
                Button {
                    collapsedGroups.remove(group)
                    plugin.moveBot(chat, toGroup: group)
                } label: {
                    Label(group, systemImage: chat.bot?.group == group ? "checkmark" : "folder")
                }
            }
            if !plugin.botGroups.isEmpty { Divider() }
            Button(AppLocalization.text("新建分组…")) {
                presentDialog(AgentChatDialogRequest(kind: .groupName(
                    titleKey: "新建分组",
                    initial: "",
                    existingGroups: plugin.botGroups,
                    excluding: nil
                ) { created in
                    collapsedGroups.remove(created)
                    plugin.moveBot(chat, toGroup: created)
                }))
            }
            if chat.bot?.group != nil {
                Button(AppLocalization.text("移出分组")) { plugin.moveBot(chat, toGroup: nil) }
            }
        }
    }

    private func botGroupHeader(_ group: String) -> some View {
        HStack(spacing: 5) {
            Button {
                if !collapsedGroups.insert(group).inserted { collapsedGroups.remove(group) }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: collapsedGroups.contains(group) ? "chevron.right" : "chevron.down")
                        .font(.system(size: 9, weight: .semibold))
                    Text(verbatim: group).lineLimit(1).truncationMode(.tail)
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .contextMenu {
                Button(AppLocalization.text("新建 Bot")) { newBotInGroup(group) }
                Button(AppLocalization.text("重命名分组")) {
                    presentDialog(AgentChatDialogRequest(kind: .groupName(
                        titleKey: "重命名分组",
                        initial: group,
                        existingGroups: plugin.botGroups,
                        excluding: group
                    ) { renamed in
                        if plugin.renameGroup(group, to: renamed),
                           collapsedGroups.remove(group) != nil {
                            collapsedGroups.insert(renamed)
                        }
                    }))
                }
                Divider()
                Button(AppLocalization.text("删除分组"), role: .destructive) {
                    presentDialog(AgentChatDialogRequest(kind: .deleteGroup(name: group) {
                        collapsedGroups.remove(group)
                        plugin.removeGroup(group)
                    }))
                }
            }
            Button { newBotInGroup(group) } label: { Image(systemName: "plus") }
                .help(AppLocalization.text("新建 Bot"))
                .accessibilityLabel(AppLocalization.text("新建 Bot"))
        }
        .buttonStyle(.plain)
        .font(.system(size: 11, weight: .medium))
        .foregroundStyle(.secondary)
        .padding(.horizontal, 9)
        .frame(height: 25)
    }

    @ViewBuilder private func row(_ chat: AgentChatSession) -> some View {
        let selected = plugin.selected === chat
        Button {
            pulse.select(reduceMotion: reduceMotion)
            plugin.selected = chat
        } label: {
            AgentChatRow(
                chat: chat,
                isOrbit: plugin.isOrbit,
                hasAutomation: !plugin.isOrbit && plugin.automations.contains { $0.isEnabled && $0.sessionID == chat.id }
            )
            .padding(.horizontal, 9).padding(.vertical, 7)
            .contentShape(Rectangle())
        }
        .id(chat.id)
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .anchorPreference(key: SelectionBounds.self, value: .bounds) { selected ? $0 : nil }
        .contextMenu {
            if plugin.isOrbit {
                Button(AppLocalization.text("置顶")) { plugin.pinBot(chat) }
                botMoveToGroupMenu(for: chat)
            } else {
                Button(AppLocalization.text("重命名")) {
                    name = chat.title
                    renaming = chat
                }
                Menu(AppLocalization.text("移动到文件夹")) {
                    ForEach(plugin.projects, id: \.self) { folder in
                        Button(folderTitle(folder)) { move(chat, to: folder) }
                    }
                    Button(AppLocalization.text("选择文件夹")) { chooseFolder(for: chat) }
                    if chat.project != nil {
                        Button(AppLocalization.text("移出文件夹")) { plugin.move(chat, to: nil) }
                    }
                }
                Button(AppLocalization.text("归档")) { archive(chat) }
            }
            Divider()
            Button(AppLocalization.text("删除"), role: .destructive) { delete(chat) }
        }
    }

    private func move(_ chat: AgentChatSession, to folder: URL) {
        collapsed.remove(folder)
        plugin.move(chat, to: folder)
    }

    private func chooseFolder(for chat: AgentChatSession?) {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        WindowPlacement.prepareModal(panel, on: WindowPlacement.screenUnderMouse())
        guard panel.runModal() == .OK, let folder = panel.url else { return }
        if let chat {
            move(chat, to: folder)
        } else {
            if plugin.selected.bot != nil || !plugin.selected.turns.isEmpty || !plugin.selected.draft.isEmpty || plugin.selected.project != nil {
                newChat(nil)
            }
            move(plugin.selected, to: folder)
        }
    }
}

struct ArchivedChats: View {
    @ObservedObject var plugin: AgentChatPlugin
    @State private var pendingDeletion: AgentChatSession?

    var body: some View {
        ForEach(plugin.archived) { chat in
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(verbatim: chat.title).lineLimit(1)
                    if let project = chat.project {
                        Text(verbatim: project.path)
                            .font(.caption).foregroundStyle(.secondary)
                            .lineLimit(1).truncationMode(.middle)
                    }
                }
                Spacer()
                Button(AppLocalization.text("取消归档")) { plugin.unarchive(chat) }
                    .buttonStyle(SettingsTintedButtonStyle())
                Button(AppLocalization.text("删除")) {
                    pendingDeletion = chat
                }
                .buttonStyle(SettingsTintedButtonStyle())
            }
            .padding(.vertical, 8)
        }
        .alert(
            AppLocalization.text("删除对话？"),
            isPresented: Binding(get: { pendingDeletion != nil }, set: { if !$0 { pendingDeletion = nil } }),
            presenting: pendingDeletion
        ) { chat in
            Button(AppLocalization.text("取消"), role: .cancel) {}
            Button(AppLocalization.text("删除"), role: .destructive) { plugin.remove(chat) }
        } message: { chat in
            Text(verbatim: chat.title)
        }
    }
}
