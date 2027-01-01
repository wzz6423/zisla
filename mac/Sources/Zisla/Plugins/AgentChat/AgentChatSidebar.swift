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
    var isAutomationsOpen: Bool = false
    var onOpenArchived: (() -> Void)? = nil
    var isArchivedOpen: Bool = false
    var onSelectChat: (() -> Void)? = nil
    @StateObject private var pulse = SettingsSidebarFocusPulse()
    @State private var collapsed: Set<URL> = []
    @State private var collapsedGroups: Set<String> = []
    @State private var showHiddenBots = false
    @State private var renaming: AgentChatSession?
    @State private var name = ""
    @State private var isSelecting = false
    @State private var selectedIDs: Set<UUID> = []
    @Environment(\.locale) private var locale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static func usesAccentSelectionGlow(isOrbit: Bool, selectedID: UUID, pinnedBotID: UUID?) -> Bool {
        !(isOrbit && selectedID == pinnedBotID)
    }

    static func focusDepth(rowIndex: Int, focusedIndex: Int?) -> CGFloat {
        focusedIndex.map { min(1, CGFloat(abs(rowIndex - $0)) / 4) } ?? 0
    }

    private var selectedTargets: [AgentChatSession] {
        plugin.sessions.filter { selectedIDs.contains($0.id) }
    }

    private var allSelected: Bool {
        !plugin.sessions.isEmpty && selectedIDs.count == plugin.sessions.count
    }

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
                if !plugin.isOrbit, let onOpenArchived {
                    Button(action: onOpenArchived) {
                        Image(systemName: "clock.arrow.circlepath")
                            .foregroundStyle(isArchivedOpen ? Color.accentColor : Color.primary)
                    }
                    .buttonStyle(.plain)
                    .help(AppLocalization.string("已归档的对话", locale: locale))
                    .accessibilityLabel(AppLocalization.string("已归档的对话", locale: locale))
                }
                if !plugin.isOrbit, let onOpenAutomations {
                    Button(action: onOpenAutomations) {
                        Image(systemName: "clock")
                            .foregroundStyle(isAutomationsOpen ? Color.accentColor : Color.primary)
                    }
                    .buttonStyle(.plain)
                    .help(AppLocalization.string("定时任务", locale: locale))
                    .accessibilityLabel(AppLocalization.string("定时任务", locale: locale))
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
                        .help(AppLocalization.string("新建分组", locale: locale))
                        .accessibilityLabel(AppLocalization.string("新建分组", locale: locale))
                } else {
                    Button { chooseFolder(for: nil) } label: { Image(systemName: "folder.badge.plus") }
                        .buttonStyle(.plain)
                        .help(AppLocalization.string("选择文件夹", locale: locale))
                        .accessibilityLabel(AppLocalization.string("选择文件夹", locale: locale))
                }
                MechanicalCircularActionButton(
                    flatSymbol: "plus", iconAnimation: .penOnPaper, accentColor: .accentColor,
                    help: AppLocalization.string(plugin.isOrbit ? "新建 Bot" : "新建对话", locale: locale),
                    action: { newChat(nil) }
                )
                .keyboardShortcut("n")
            }
            .padding(.horizontal, 9)
            .frame(height: 28)
            if plugin.storageFailed {
                AppLocalizedText("无法保存对话").font(.caption).foregroundStyle(.orange)
            }
            list
            if !plugin.isOrbit && isSelecting {
                selectionFooter
            }
        }
        .frame(width: 166)
        .onChange(of: plugin.sessions.map(\.id)) { _, ids in
            let valid = Set(ids)
            selectedIDs.formIntersection(valid)
            if valid.isEmpty { isSelecting = false }
        }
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
        let pinned = plugin.pinnedBot.flatMap { $0.bot?.isHidden == true ? nil : $0 }
        let remainingBots = plugin.isOrbit ? plugin.sessions.filter { $0.id != pinned?.id && $0.bot?.isHidden != true } : []
        let hiddenBots = plugin.isOrbit ? plugin.sessions.filter { $0.bot?.isHidden == true } : []
        let botSections = Dictionary(grouping: remainingBots, by: { $0.bot?.group })
        let visibleIDs: [UUID] = {
            var ids: [UUID] = []
            if plugin.isOrbit {
                if let pinned { ids.append(pinned.id) }
                for group in plugin.botGroups where !collapsedGroups.contains(group) {
                    ids.append(contentsOf: (botSections[group] ?? []).map(\.id))
                }
                ids.append(contentsOf: (botSections[nil] ?? []).map(\.id))
                if showHiddenBots {
                    ids.append(contentsOf: hiddenBots.map(\.id))
                }
            } else {
                for project in plugin.projects where !collapsed.contains(project) {
                    ids.append(contentsOf: (groups[project] ?? []).map(\.id))
                }
                ids.append(contentsOf: (groups[nil] ?? []).map(\.id))
            }
            return ids
        }()
        let rowIndices = Dictionary(uniqueKeysWithValues: visibleIDs.enumerated().map { ($0.element, $0.offset) })
        let isPinnedBotSelected = !Self.usesAccentSelectionGlow(
            isOrbit: plugin.isOrbit,
            selectedID: plugin.selected.id,
            pinnedBotID: plugin.pinnedBotID
        )
        let focusedIndex: Int? = (raised && !isSelecting && !isPinnedBotSelected) ? rowIndices[plugin.selected.id] : nil
        return ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 2) {
                    if plugin.isOrbit {
                        if let pinned {
                            pinnedBotCard(pinned, depth: Self.focusDepth(rowIndex: rowIndices[pinned.id] ?? 0, focusedIndex: focusedIndex))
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
                                ForEach(botSections[group] ?? []) { chat in
                                    row(chat, depth: Self.focusDepth(rowIndex: rowIndices[chat.id] ?? 0, focusedIndex: focusedIndex))
                                }
                            }
                        }
                        if !plugin.botGroups.isEmpty, !(botSections[nil] ?? []).isEmpty {
                            AppLocalizedText("未分组").font(.caption).foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.leading, 10).padding(.top, 7)
                        }
                        ForEach(botSections[nil] ?? []) { chat in
                            row(chat, depth: Self.focusDepth(rowIndex: rowIndices[chat.id] ?? 0, focusedIndex: focusedIndex))
                        }
                        if !hiddenBots.isEmpty {
                            Button {
                                showHiddenBots.toggle()
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: showHiddenBots ? "chevron.down" : "chevron.right")
                                        .font(.system(size: 9, weight: .semibold))
                                    AppLocalizedText("已隐藏的 Bot")
                                    Spacer(minLength: 0)
                                    Text(verbatim: "\(hiddenBots.count)")
                                        .monospacedDigit()
                                }
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 9)
                                .padding(.top, 8)
                                .frame(height: 24)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            if showHiddenBots {
                                ForEach(hiddenBots) { chat in
                                    row(chat, depth: Self.focusDepth(rowIndex: rowIndices[chat.id] ?? 0, focusedIndex: focusedIndex))
                                }
                            }
                        }
                    } else {
                        ForEach(plugin.projects, id: \.self) { project in
                            folder(project)
                            if !collapsed.contains(project) {
                                ForEach(groups[project] ?? []) { chat in
                                    row(chat, depth: Self.focusDepth(rowIndex: rowIndices[chat.id] ?? 0, focusedIndex: focusedIndex))
                                }
                            }
                        }
                        if !plugin.projects.isEmpty, groups[nil] != nil {
                            AppLocalizedText("对话").font(.caption).foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.leading, 10).padding(.top, 7)
                        }
                        ForEach(groups[nil] ?? []) { chat in
                            row(chat, depth: Self.focusDepth(rowIndex: rowIndices[chat.id] ?? 0, focusedIndex: focusedIndex))
                        }
                    }
                }
                .padding(.trailing, 6)
                .background(SidebarDocumentWidth(scrollersHidden: raised) { pulse.observeScrollOffset($0) }
                    .frame(width: 0, height: 0))
                .animation(reduceMotion ? nil : .smooth(duration: raised ? 0.18 : 0.36), value: raised)
            }
            .scrollIndicators(.visible)
            .thinScrollChrome(softensEdges: true)
            .background(ToolOperationFocusDismissMonitor(isActive: raised) { pulse.dismiss() })
            .backgroundPreferenceValue(SelectionBounds.self) { anchor in
                if let anchor, !isSelecting {
                    GeometryReader { geometry in
                        let rect = geometry[anchor]
                        SettingsSidebarSelection(raised: raised, glowColor: isPinnedBotSelected ? nil : .accentColor)
                            .frame(width: raised ? geometry.size.width : rect.width, height: rect.height)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .animation(reduceMotion ? nil : .smooth(duration: raised ? 0.32 : 0.56), value: raised)
                            .position(x: geometry.size.width / 2, y: rect.midY)
                            .animation(reduceMotion ? nil : ZislaMotion.selection, value: plugin.selected.id)
                    }
                    .clipped().allowsHitTesting(false).accessibilityHidden(true)
                }
            }
            .onAppear { pulse.observeScrollOffset(0) }
            .onChange(of: plugin.selected.id, initial: true) { oldID, id in
                if oldID != id, !isSelecting {
                    pulse.select(reduceMotion: reduceMotion)
                }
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

    private func pinnedBotCard(_ chat: AgentChatSession, depth: CGFloat = 0) -> some View {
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
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .padding(.horizontal, 8)
            .contentShape(Rectangle())
        }
        .id(chat.id)
        .buttonStyle(.plain)
        .blur(radius: depth > 0 ? depth * 2.9 : 0)
        .opacity(1 - depth * 0.46)
        .animation(selected || reduceMotion ? nil : ZislaMotion.selection, value: selected)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .anchorPreference(key: SelectionBounds.self, value: .bounds) { selected ? $0 : nil }
        .contextMenu {
            Button(AppLocalization.text("取消置顶")) { plugin.unpinBot() }
            Button(AppLocalization.text("复制 Bot")) { _ = plugin.duplicateBot(chat) }
            Button(AppLocalization.text("从侧栏隐藏")) { plugin.setBotHidden(chat, hidden: true) }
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

    @ViewBuilder private func row(_ chat: AgentChatSession, depth: CGFloat = 0) -> some View {
        let selected = plugin.selected === chat
        let isChecked = selectedIDs.contains(chat.id)
        Button {
            if !plugin.isOrbit && isSelecting {
                if !selectedIDs.insert(chat.id).inserted {
                    selectedIDs.remove(chat.id)
                }
            } else {
                pulse.select(reduceMotion: reduceMotion)
                plugin.selected = chat
                onSelectChat?()
            }
        } label: {
            HStack(spacing: 6) {
                if !plugin.isOrbit && isSelecting {
                    Image(systemName: isChecked ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 13))
                        .foregroundStyle(isChecked ? Color.accentColor : Color.secondary)
                }
                AgentChatRow(
                    chat: chat,
                    isOrbit: plugin.isOrbit,
                    hasAutomation: !plugin.isOrbit && plugin.automations.contains { $0.isEnabled && $0.sessionID == chat.id },
                    isSelected: !isSelecting && selected
                )
            }
            .padding(.horizontal, 9).padding(.vertical, 7)
            .background {
                AgentChatSidebarRowHoverSurface(isSelected: selected)
            }
            .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        }
        .id(chat.id)
        .buttonStyle(.plain)
        .blur(radius: depth > 0 ? depth * 2.9 : 0)
        .opacity(1 - depth * 0.46)
        .animation(selected || reduceMotion ? nil : ZislaMotion.selection, value: selected)
        .accessibilityAddTraits((!plugin.isOrbit && isSelecting ? isChecked : selected) ? .isSelected : [])
        .anchorPreference(key: SelectionBounds.self, value: .bounds) { selected ? $0 : nil }
        .contextMenu {
            if plugin.isOrbit {
                Button(AppLocalization.text("置顶")) { plugin.pinBot(chat) }
                Button(AppLocalization.text("复制 Bot")) { _ = plugin.duplicateBot(chat) }
                if chat.bot?.isHidden == true {
                    Button(AppLocalization.text("取消隐藏")) { plugin.setBotHidden(chat, hidden: false) }
                } else {
                    Button(AppLocalization.text("从侧栏隐藏")) { plugin.setBotHidden(chat, hidden: true) }
                }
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
                Button(AppLocalization.text("批量删除")) {
                    isSelecting = true
                    selectedIDs = [chat.id]
                }
            }
            Divider()
            Button(AppLocalization.text("删除"), role: .destructive) { delete(chat) }
        }
    }

    private var selectionFooter: some View {
        VStack(spacing: 6) {
            Hairline()
            HStack(spacing: 6) {
                Text(verbatim: AppLocalization.format("已选择 %ld 项", locale: locale, [selectedTargets.count]))
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer(minLength: 0)
                Button(AppLocalization.string(allSelected ? "取消全选" : "全选", locale: locale)) {
                    if allSelected {
                        selectedIDs.removeAll()
                    } else {
                        selectedIDs = Set(plugin.sessions.map(\.id))
                    }
                }
                .buttonStyle(.plain)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(Color.accentColor)
            }
            HStack(spacing: 6) {
                Button(AppLocalization.string("取消", locale: locale)) {
                    isSelecting = false
                    selectedIDs.removeAll()
                }
                .buttonStyle(SettingsTintedButtonStyle())
                .font(.system(size: 11))
                Spacer(minLength: 0)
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
                    Text(AppLocalization.string("删除", locale: locale))
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(selectedTargets.isEmpty ? Color.secondary : Color.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(
                            selectedTargets.isEmpty ? Color.primary.opacity(0.12) : Color.red.opacity(0.88),
                            in: Capsule()
                        )
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .disabled(selectedTargets.isEmpty)
            }
        }
        .padding(.horizontal, 8)
        .padding(.bottom, 6)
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

private struct AgentChatSidebarRowHoverSurface: View {
    let isSelected: Bool
    @State private var isHovered = false

    var body: some View {
        RoundedRectangle(cornerRadius: 7, style: .continuous)
            .fill(!isSelected && isHovered ? Color.fillControl : Color.clear)
            .onHover { isHovered = $0 }
    }
}

struct ArchivedChats: View {
    @ObservedObject var plugin: AgentChatPlugin
    @Environment(\.locale) private var locale
    @State private var isSelecting = false
    @State private var selectedIDs: Set<UUID> = []
    @State private var pendingDeletionTargets: [AgentChatSession]?

    private var selectedTargets: [AgentChatSession] {
        plugin.archived.filter { selectedIDs.contains($0.id) }
    }

    private var allSelected: Bool {
        !plugin.archived.isEmpty && selectedIDs.count == plugin.archived.count
    }

    private var alertTitle: String {
        guard let targets = pendingDeletionTargets, targets.count > 1 else {
            return AppLocalization.string("删除对话？", locale: locale)
        }
        return AppLocalization.format("删除 %ld 个对话？", locale: locale, [targets.count])
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if !plugin.archived.isEmpty {
                HStack(spacing: 8) {
                    if isSelecting {
                        Text(verbatim: AppLocalization.format("已选择 %ld 项", locale: locale, [selectedTargets.count]))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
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
                            pendingDeletionTargets = selectedTargets
                        } label: {
                            Text(verbatim: AppLocalization.format("删除所选 (%ld)", locale: locale, [selectedTargets.count]))
                                .foregroundStyle(selectedTargets.isEmpty ? Color.secondary : Color.red)
                        }
                        .buttonStyle(SettingsTintedButtonStyle())
                        .disabled(selectedTargets.isEmpty)
                    } else {
                        Spacer()
                        Button(AppLocalization.string("批量删除", locale: locale)) {
                            isSelecting = true
                            selectedIDs.removeAll()
                        }
                        .buttonStyle(SettingsTintedButtonStyle())
                    }
                }
                .padding(.bottom, 2)
            }

            ForEach(plugin.archived) { chat in
                let isSelected = selectedIDs.contains(chat.id)
                HStack(spacing: 12) {
                    if isSelecting {
                        Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                            .font(.system(size: 14))
                            .foregroundStyle(isSelected ? Color.accentColor : Color.secondary)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(verbatim: chat.title).lineLimit(1)
                        if let project = chat.project {
                            Text(verbatim: project.path)
                                .font(.caption).foregroundStyle(.secondary)
                                .lineLimit(1).truncationMode(.middle)
                        }
                    }
                    Spacer()
                    if !isSelecting {
                        Button(AppLocalization.string("取消归档", locale: locale)) { plugin.unarchive(chat) }
                            .buttonStyle(SettingsTintedButtonStyle())
                        Button(AppLocalization.string("删除", locale: locale)) {
                            pendingDeletionTargets = [chat]
                        }
                        .buttonStyle(SettingsTintedButtonStyle())
                    }
                }
                .padding(.vertical, 8)
                .contentShape(Rectangle())
                .onTapGesture {
                    guard isSelecting else { return }
                    if !selectedIDs.insert(chat.id).inserted {
                        selectedIDs.remove(chat.id)
                    }
                }
            }
        }
        .onChange(of: plugin.archived.map(\.id)) { _, ids in
            let valid = Set(ids)
            selectedIDs.formIntersection(valid)
            if valid.isEmpty { isSelecting = false }
        }
        .alert(
            alertTitle,
            isPresented: Binding(
                get: { pendingDeletionTargets != nil },
                set: { if !$0 { pendingDeletionTargets = nil } }
            ),
            presenting: pendingDeletionTargets
        ) { targets in
            Button(AppLocalization.string("取消", locale: locale), role: .cancel) {}
            Button(AppLocalization.string("删除", locale: locale), role: .destructive) {
                plugin.removeMany(targets)
                selectedIDs.removeAll()
                isSelecting = false
            }
        } message: { targets in
            if targets.count > 1 {
                let note = AppLocalization.string("删除后无法恢复。", locale: locale)
                if let preview = AgentChatDialogRequest.batchDeletePreview(for: targets) {
                    Text(verbatim: "\(preview)\n\(note)")
                } else {
                    Text(verbatim: note)
                }
            } else if let first = targets.first {
                Text(verbatim: first.title)
            }
        }
    }
}
