import AppKit
import SwiftUI
import UniformTypeIdentifiers
import ZislaCore
import ZislaKit

struct OrbitEditor: View {
    let chat: AgentChatSession
    let plugin: AgentChatPlugin
    var presentDialog: ((AgentChatDialogRequest) -> Void)? = nil
    let dismiss: () -> Void
    @State private var presets: [OrbitPreset] = []
    @State private var selection: OrbitPreset?
    @State private var name = ""
    @State private var bot = OrbitBot()
    @State private var avatarData: Data?
    @State private var input = ""
    @State private var next = Date.now.addingTimeInterval(3600)
    @State private var daily = false
    @State private var loading = false
    @State private var errorKey: String?
    @State private var source: String?
    @State private var memoryScope: OrbitMemoryEntry.Scope = .bot
    @State private var memorySearch = ""
    @State private var newMemoryDraft = ""
    @Environment(\.locale) private var locale

    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var hasDuplicateName: Bool {
        !trimmedName.isEmpty && plugin.hasBot(named: trimmedName, excluding: chat)
    }

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Button(AppLocalization.text("取消")) {
                    plugin.cancelNewBot(chat)
                    dismiss()
                }
                .buttonStyle(SettingsTintedButtonStyle())
                Spacer()
                Button(action: reload) {
                    Image(systemName: "arrow.clockwise")
                        .frame(width: 14, height: 14)
                }
                .buttonStyle(SettingsTintedButtonStyle())
                .help(AppLocalization.text("刷新"))
                .accessibilityLabel(AppLocalization.text("刷新"))
                Button(AppLocalization.text("保存"), action: save)
                    .buttonStyle(SettingsTintedButtonStyle())
                    .disabled(loading || trimmedName.isEmpty || hasDuplicateName ||
                        input.count > CommandPaletteSession.maximumPromptLength ||
                        bot.instructions.utf8.count > 65536 || (bot.memory?.utf8.count ?? 0) > 65536)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach([true, false], id: \.self) { official in
                        AppLocalizedText(official ? "官方助手" : "第三方助手").font(.caption).foregroundStyle(.secondary)
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 102), spacing: 6)], alignment: .leading) {
                            ForEach(presets.filter { $0.official == official }) { preset in
                                Button {
                                    loading = true
                                    errorKey = nil
                                    selection = preset
                                } label: {
                                    HStack(spacing: 5) {
                                        OrbitAvatar(kind: preset.avatar).frame(width: 24, height: 24)
                                        Text(verbatim: preset.name).lineLimit(1)
                                        if !preset.url.isFileURL { Image(systemName: "arrow.up.right") }
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(5)
                                    .background(.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 9))
                                }
                                .buttonStyle(.plain).help(preset.name + "\n" + preset.url.absoluteString)
                            }
                        }
                    }
                    if loading { ProgressView().controlSize(.small) }
                    if let errorKey { AppLocalizedText(errorKey).foregroundStyle(.orange) }
                    if let source { Text(verbatim: source).font(.caption).foregroundStyle(.secondary).textSelection(.enabled) }
                    Divider()
                    HStack(spacing: 6) {
                        TextField(AppLocalization.text("名称"), text: $name)
                            .textFieldStyle(.plain)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 6)
                            .background { ControlGlassBackground(cornerRadius: 8) }
                        Button(action: chooseAvatar) {
                            Group {
                                if let avatarData {
                                    OrbitAvatar(kind: bot.avatar, data: avatarData)
                                } else {
                                    Image(systemName: "photo.badge.plus")
                                        .font(.system(size: 13))
                                }
                            }
                            .frame(width: 23, height: 23)
                            .padding(2)
                            .background { ControlGlassBackground(isCapsule: true) }
                            .overlay { if avatarData != nil { Circle().stroke(Color.accentColor, lineWidth: 1.5) } }
                        }
                        .buttonStyle(.plain)
                        .help(AppLocalization.text("选择头像图片"))
                        .accessibilityLabel(AppLocalization.text("选择头像图片"))
                        .onDrop(of: [.fileURL], isTargeted: nil, perform: handleAvatarDrop)
                        ForEach(OrbitBot.Avatar.allCases, id: \.self) { kind in
                            Button {
                                bot.avatar = kind
                                avatarData = nil
                            } label: {
                                OrbitAvatar(kind: kind).frame(width: 23, height: 23).padding(2)
                                    .overlay { if avatarData == nil && bot.avatar == kind { Circle().stroke(Color.accentColor, lineWidth: 1.5) } }
                            }
                            .buttonStyle(.plain).accessibilityLabel(kind.rawValue)
                        }
                    }
                    if hasDuplicateName {
                        AppLocalizedText("Bot 名称已存在")
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }
                    HStack(spacing: 8) {
                        AppLocalizedText("所属分组").font(.caption).foregroundStyle(.secondary)
                        Menu {
                            Button {
                                bot.group = nil
                            } label: {
                                Label(AppLocalization.text("未分组"), systemImage: bot.group == nil ? "checkmark" : "circle")
                            }
                            if !plugin.botGroups.isEmpty { Divider() }
                            ForEach(plugin.botGroups, id: \.self) { group in
                                Button {
                                    bot.group = group
                                } label: {
                                    Label(group, systemImage: bot.group == group ? "checkmark" : "folder")
                                }
                            }
                            Divider()
                            Button(AppLocalization.text("新建分组…")) {
                                presentDialog?(AgentChatDialogRequest(kind: .groupName(
                                    titleKey: "新建分组",
                                    initial: "",
                                    existingGroups: plugin.botGroups,
                                    excluding: nil
                                ) { created in
                                    bot.group = created
                                }))
                            }
                        } label: {
                            HStack(spacing: 6) {
                                Text(verbatim: bot.group ?? AppLocalization.text("未分组"))
                                    .lineLimit(1)
                                    .truncationMode(.tail)
                                Image(systemName: "chevron.up.chevron.down")
                                    .font(.system(size: 9, weight: .semibold))
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background { ControlGlassBackground(cornerRadius: 8) }
                        }
                        .buttonStyle(.plain)
                        Spacer()
                    }
                    AppLocalizedText("助手指令").font(.caption).foregroundStyle(.secondary)
                    TextEditor(text: $bot.instructions).scrollContentBackground(.hidden)
                        .frame(minHeight: 88).padding(8)
                        .background { ControlGlassBackground(cornerRadius: 8) }
                    AppLocalizedText("长期记忆").font(.caption).foregroundStyle(.secondary)
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 12) {
                            Toggle(AppLocalization.string("自动记忆", locale: locale), isOn: $bot.autoMemoryEnabled)
                            Toggle(AppLocalization.string("共享记忆", locale: locale), isOn: $bot.usesSharedMemory)
                            Toggle(AppLocalization.string("隐私模式", locale: locale), isOn: $bot.isPrivateMode)
                        }
                        .toggleStyle(.checkbox)
                        .font(.caption)
                        HStack(spacing: 6) {
                            ForEach(OrbitMemoryEntry.Scope.allCases, id: \.self) { scope in
                                let active = memoryScope == scope
                                Button {
                                    memoryScope = scope
                                } label: {
                                    Text(verbatim: memoryScopeLabel(scope))
                                        .font(.caption)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 3)
                                        .foregroundStyle(active ? Color.accentColor : Color.secondary)
                                        .background { ControlGlassBackground(isCapsule: true, selected: active) }
                                }
                                .buttonStyle(.plain)
                            }
                            Spacer(minLength: 4)
                            if !filteredMemories.isEmpty {
                                Button(AppLocalization.string("清空记忆", locale: locale), role: .destructive) {
                                    clearCurrentScopeMemories()
                                }
                                .buttonStyle(.borderless)
                                .font(.caption)
                            }
                        }
                        TextField(AppLocalization.string("搜索记忆", locale: locale), text: $memorySearch)
                            .textFieldStyle(.plain)
                            .font(.caption)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background { ControlGlassBackground(cornerRadius: 8) }
                        if !bot.isPrivateMode {
                            HStack(spacing: 6) {
                                TextField(AppLocalization.string("添加一条记忆", locale: locale), text: $newMemoryDraft)
                                    .textFieldStyle(.plain)
                                    .font(.caption)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 5)
                                    .background { ControlGlassBackground(cornerRadius: 8) }
                                    .onSubmit(addMemoryEntry)
                                Button(action: addMemoryEntry) {
                                    Image(systemName: "plus")
                                        .frame(width: 24, height: 24)
                                        .background { ControlGlassBackground(isCapsule: true) }
                                }
                                .buttonStyle(.plain)
                                .disabled(newMemoryDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                                .accessibilityLabel(AppLocalization.string("添加一条记忆", locale: locale))
                            }
                        }
                        if filteredMemories.isEmpty {
                            Text(verbatim: AppLocalization.string("暂无记忆", locale: locale))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .padding(.vertical, 4)
                        } else {
                            VStack(alignment: .leading, spacing: 4) {
                                ForEach(filteredMemories) { entry in
                                    HStack(spacing: 6) {
                                        Text(verbatim: entry.dayKey ?? entry.category.rawValue)
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                            .padding(.horizontal, 5)
                                            .padding(.vertical, 1)
                                            .background(Color.primary.opacity(0.08), in: Capsule())
                                        Text(verbatim: entry.content)
                                            .font(.caption)
                                            .lineLimit(2)
                                        Spacer(minLength: 4)
                                        Button {
                                            forgetMemoryEntry(entry)
                                        } label: {
                                            Text(verbatim: AppLocalization.string("忘记", locale: locale))
                                                .font(.caption2)
                                        }
                                        .buttonStyle(.borderless)
                                        .foregroundStyle(.secondary)
                                    }
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 5)
                                    .background { ControlGlassBackground(cornerRadius: 8, interactive: false) }
                                }
                            }
                        }
                        AppLocalizedText("核心备注").font(.caption2).foregroundStyle(.secondary)
                        TextEditor(text: Binding(
                            get: { bot.memory ?? "" },
                            set: { bot.memory = $0.isEmpty ? nil : $0 }
                        ))
                        .scrollContentBackground(.hidden)
                        .frame(minHeight: 60).padding(8)
                        .background { ControlGlassBackground(cornerRadius: 8) }
                    }
                    if !plugin.botSkills.isEmpty {
                        AppLocalizedText("共享技能").font(.caption).foregroundStyle(.secondary)
                        VStack(alignment: .leading, spacing: 6) {
                            ForEach(plugin.botSkills) { skill in
                                let attached = bot.skillNames.contains {
                                    $0.caseInsensitiveCompare(skill.name) == .orderedSame
                                }
                                HStack(spacing: 8) {
                                    Button {
                                        if attached {
                                            bot.skillNames.removeAll { $0.caseInsensitiveCompare(skill.name) == .orderedSame }
                                        } else {
                                            bot.skillNames.append(skill.name)
                                        }
                                    } label: {
                                        HStack(spacing: 6) {
                                            Image(systemName: attached ? "checkmark.circle.fill" : "circle")
                                                .foregroundStyle(attached ? Color.accentColor : Color.secondary)
                                            Text(verbatim: skill.name)
                                                .font(.caption)
                                            Spacer(minLength: 0)
                                        }
                                        .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                    Button(role: .destructive) {
                                        _ = plugin.removeSkill(named: skill.name)
                                        bot.skillNames.removeAll { $0.caseInsensitiveCompare(skill.name) == .orderedSame }
                                    } label: {
                                        Image(systemName: "trash").font(.caption)
                                    }
                                    .buttonStyle(.plain)
                                    .foregroundStyle(.secondary)
                                    .accessibilityLabel(AppLocalization.text("删除"))
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 6)
                                .background { ControlGlassBackground(cornerRadius: 8) }
                            }
                        }
                    }
                    TextField(AppLocalization.text("定时任务"), text: $input, axis: .vertical)
                        .textFieldStyle(.plain)
                        .lineLimit(1...3)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                        .background { ControlGlassBackground(cornerRadius: 8) }
                    if !input.isEmpty {
                        HStack {
                            DatePicker("", selection: $next).labelsHidden()
                            Toggle(AppLocalization.text("每天"), isOn: $daily)
                        }
                        if input.count > CommandPaletteSession.maximumPromptLength {
                            AppLocalizedFormatText("提示词最多 %ld 个字符", CommandPaletteSession.maximumPromptLength)
                        }
                    }
                }
                .padding(.trailing, 7)
            }
            .thinScrollChrome(softensEdges: true)
        }
        .padding(12)
        .onAppear {
            name = chat.name
            bot = chat.bot ?? OrbitBot()
            avatarData = bot.avatarData
            if let routine = bot.routine {
                input = routine.input
                next = routine.next
                daily = routine.daily
            }
            reload()
        }
        .task(id: selection?.id) {
            guard let preset = selection else { return }
            do {
                let text = try await preset.instructions()
                try Task.checkCancellation()
                bot.instructions = text
                bot.avatar = preset.avatar
                avatarData = nil
                name = preset.name
                source = preset.url.isFileURL ? preset.url.lastPathComponent : preset.url.absoluteString
            } catch {
                guard !Task.isCancelled else { return }
                errorKey = "无法加载助手预设"
            }
            loading = false
            selection = nil
        }
    }

    private var filteredMemories: [OrbitMemoryEntry] {
        let pool: [OrbitMemoryEntry]
        switch memoryScope {
        case .shared:
            pool = plugin.sharedMemories
        case .bot:
            pool = bot.memoryEntries.filter { $0.scope == .bot }
        case .daily:
            pool = bot.memoryEntries.filter { $0.scope == .daily }
        }
        let query = memorySearch.trimmingCharacters(in: .whitespacesAndNewlines)
        let sorted = pool.sorted { $0.updatedAt > $1.updatedAt }
        guard !query.isEmpty else { return sorted }
        return sorted.filter {
            $0.content.localizedCaseInsensitiveContains(query)
                || $0.tags.contains { $0.localizedCaseInsensitiveContains(query) }
        }
    }

    private func memoryScopeLabel(_ scope: OrbitMemoryEntry.Scope) -> String {
        switch scope {
        case .bot: AppLocalization.string("Bot 记忆", locale: locale)
        case .shared: AppLocalization.string("共享记忆", locale: locale)
        case .daily: AppLocalization.string("每日日志", locale: locale)
        }
    }

    private func addMemoryEntry() {
        guard !bot.isPrivateMode else { return }
        let draft = newMemoryDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !draft.isEmpty else { return }
        if memoryScope == .shared {
            if plugin.rememberMemory(draft, scope: .shared, category: .fact, source: .user, for: chat) != nil {
                newMemoryDraft = ""
            }
        } else {
            var copy = bot.memoryEntries
            if OrbitMemory.upsert(draft, scope: memoryScope, category: .fact, source: .user, into: &copy) != nil {
                bot.memoryEntries = copy
                newMemoryDraft = ""
            }
        }
    }

    private func forgetMemoryEntry(_ entry: OrbitMemoryEntry) {
        if entry.scope == .shared {
            _ = plugin.forgetMemory(id: entry.id, scope: .shared, for: chat)
        } else {
            bot.memoryEntries.removeAll { $0.id == entry.id }
        }
    }

    private func clearCurrentScopeMemories() {
        if memoryScope == .shared {
            plugin.clearMemories(scope: .shared, for: chat)
        } else {
            bot.memoryEntries.removeAll { $0.scope == memoryScope }
        }
    }

    private func reload() {
        errorKey = nil
        do {
            presets = try OrbitPreset.bundled()
            let folder = OrbitPreset.userFolder
            if FileManager.default.fileExists(atPath: folder.appendingPathComponent("third-party.json").path) {
                let existing = Set(presets.map(\.url))
                presets += try OrbitPreset.load(folder: folder, official: false).filter { !existing.contains($0.url) }
            }
        } catch {
            errorKey = "无法加载助手预设"
        }
    }

    private func chooseAvatar() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image, .gif]
        panel.allowsMultipleSelection = false
        WindowPlacement.prepareModal(panel, on: WindowPlacement.screenUnderMouse())
        guard panel.runModal() == .OK, let url = panel.url else { return }
        loadAvatar(from: url)
    }

    private func handleAvatarDrop(_ providers: [NSItemProvider]) -> Bool {
        guard let provider = providers.first(where: { $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) }) else {
            return false
        }
        provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
            let url: URL?
            if let data = item as? Data {
                url = URL(dataRepresentation: data, relativeTo: nil)
            } else {
                url = item as? URL
            }
            guard let url else { return }
            Task { @MainActor in
                loadAvatar(from: url)
            }
        }
        return true
    }

    private func loadAvatar(from url: URL) {
        do {
            avatarData = try OrbitBot.readAvatar(url)
            errorKey = nil
        } catch {
            errorKey = "图片无效"
        }
    }

    private func save() {
        let task = input.trimmingCharacters(in: .whitespacesAndNewlines)
        bot.routine = task.isEmpty ? nil : OrbitBot.Routine(input: task, next: next, daily: daily)
        bot.avatarData = avatarData
        if plugin.configure(chat, name: name, bot: bot) {
            dismiss()
        } else {
            errorKey = plugin.hasBot(named: name, excluding: chat) ? "Bot 名称已存在" : "无法保存 Bot"
        }
    }
}
