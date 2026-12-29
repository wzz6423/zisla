import AppKit
import SwiftUI
import UniformTypeIdentifiers
import ZislaCore
import ZislaKit

struct OrbitEditor: View {
    enum Tab: String, CaseIterable, Identifiable {
        case basic, memory, routine
        var id: String { rawValue }
        var labelKey: String {
            switch self {
            case .basic: "基本信息"
            case .memory: "记忆与技能"
            case .routine: "定时任务"
            }
        }
    }

    enum RoutineScheduleKind: String, CaseIterable, Identifiable {
        case once, interval, daily, weekly
        var id: String { rawValue }
        var labelKey: String {
            switch self {
            case .once: "单次"
            case .interval: "每隔"
            case .daily: "每天"
            case .weekly: "每周"
            }
        }
    }

    let chat: AgentChatSession
    let plugin: AgentChatPlugin
    var presentDialog: ((AgentChatDialogRequest) -> Void)? = nil
    let dismiss: () -> Void
    @State private var presets: [OrbitPreset] = []
    @State private var selection: OrbitPreset?
    @State private var activeTab: Tab = .basic
    @State private var showPresets = false
    @State private var name = ""
    @State private var bot = OrbitBot()
    @State private var avatarData: Data?
    @State private var routineEnabled = false
    @State private var routineKind: RoutineScheduleKind = .daily
    @State private var input = ""
    @State private var onceDate = Date.now.addingTimeInterval(3600)
    @State private var intervalMinutes = 60
    @State private var timeOfDay = Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: Date()) ?? Date()
    @State private var weekdays: Set<Int> = [2]
    @State private var loading = false
    @State private var errorKey: String?
    @State private var source: String?
    @State private var memoryScope: OrbitMemoryEntry.Scope = .bot
    @State private var memorySearch = ""
    @State private var newMemoryDraft = ""
    @FocusState private var nameFieldFocused: Bool
    @Environment(\.locale) private var locale

    private var isNewBot: Bool {
        plugin.pendingBotID == chat.id || !plugin.sessions.contains(where: { $0 === chat })
    }

    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var trimmedRoutineInput: String { input.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var hasDuplicateName: Bool {
        !trimmedName.isEmpty && plugin.hasBot(named: trimmedName, excluding: chat)
    }

    private var hasValidRoutine: Bool {
        guard !isNewBot, routineEnabled else { return true }
        return !trimmedRoutineInput.isEmpty
            && trimmedRoutineInput.count <= CommandPaletteSession.maximumPromptLength
            && (routineKind != .weekly || !weekdays.isEmpty)
    }

    private var canSave: Bool {
        !loading
            && !trimmedName.isEmpty
            && !hasDuplicateName
            && bot.instructions.utf8.count <= 65536
            && (bot.memory?.utf8.count ?? 0) <= 65536
            && hasValidRoutine
    }

    static func buildRoutine(
        enabled: Bool,
        input: String,
        kind: RoutineScheduleKind,
        onceDate: Date,
        intervalMinutes: Int,
        timeOfDay: Date,
        weekdays: Set<Int>,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> OrbitBot.Routine? {
        let task = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard enabled, !task.isEmpty else { return nil }
        let components = calendar.dateComponents([.hour, .minute], from: timeOfDay)
        let hour = components.hour ?? 9
        let minute = components.minute ?? 0
        let schedule: AgentChatAutomation.Schedule = switch kind {
        case .once:
            .once(onceDate)
        case .interval:
            .intervalMinutes(intervalMinutes)
        case .daily:
            .daily(hour: hour, minute: minute)
        case .weekly:
            .weekly(weekdays: Array(weekdays.filter { (1...7).contains($0) }).sorted(), hour: hour, minute: minute)
        }
        return OrbitBot.Routine(input: task, schedule: schedule, now: now, calendar: calendar)
    }

    var body: some View {
        VStack(spacing: 8) {
            headerBar
            ScrollView {
                Group {
                    if isNewBot {
                        createBotContent
                    } else {
                        switch activeTab {
                        case .basic:
                            basicTabContent
                        case .memory:
                            memoryTabContent
                        case .routine:
                            routineTabContent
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
            loadRoutine(bot.routine)
            nameFieldFocused = isNewBot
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

    private var headerBar: some View {
        HStack(spacing: 8) {
            Button {
                plugin.cancelNewBot(chat)
                dismiss()
            } label: {
                AppLocalizedText("取消")
            }
            .buttonStyle(SettingsTintedButtonStyle())
            Spacer(minLength: 4)
            if isNewBot {
                AppLocalizedText("新建 Bot")
                    .font(.system(size: 13, weight: .semibold))
            } else {
                HStack(spacing: 4) {
                    ForEach(Tab.allCases) { tab in
                        let selected = activeTab == tab
                        Button {
                            activeTab = tab
                        } label: {
                            HStack(spacing: 4) {
                                AppLocalizedText(tab.labelKey)
                                    .font(.system(size: 11.5, weight: selected ? .semibold : .regular))
                                if tab == .routine, routineEnabled {
                                    Circle()
                                        .fill(Color.accentColor)
                                        .frame(width: 5, height: 5)
                                }
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                        }
                        .buttonStyle(SettingsTintedButtonStyle(selected: selected))
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
            }
            Spacer(minLength: 4)
            Button(action: save) {
                AppLocalizedText(isNewBot ? "创建" : "保存")
            }
            .buttonStyle(SettingsTintedButtonStyle(selected: canSave))
            .disabled(!canSave)
        }
    }

    private var createBotContent: some View {
        VStack(alignment: .leading, spacing: 14) {
            avatarHeroSection
            nameAndGroupSection(showCompactRow: false)
            instructionsSection(minHeight: 76)
            presetSection
            if let errorKey {
                AppLocalizedText(errorKey)
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
        }
        .frame(maxWidth: 460)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
    }

    private var basicTabContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            avatarHeroSection
            nameAndGroupSection(showCompactRow: true)
            instructionsSection(minHeight: 110)
            presetSection
            if let errorKey {
                AppLocalizedText(errorKey)
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
        }
        .padding(.vertical, 4)
    }

    private var avatarHeroSection: some View {
        VStack(spacing: 10) {
            Button(action: chooseAvatar) {
                ZStack(alignment: .bottomTrailing) {
                    OrbitAvatar(kind: bot.avatar, data: avatarData)
                        .frame(width: 64, height: 64)
                        .padding(4)
                        .background { ControlGlassBackground(isCapsule: true) }
                    Image(systemName: "photo.badge.plus")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.primary)
                        .padding(5)
                        .background { ControlGlassBackground(isCapsule: true) }
                }
            }
            .buttonStyle(.plain)
            .help(AppLocalization.text("选择头像图片"))
            .accessibilityLabel(AppLocalization.text("选择头像图片"))
            .onDrop(of: [.fileURL], isTargeted: nil, perform: handleAvatarDrop)

            HStack(spacing: 8) {
                ForEach(OrbitBot.Avatar.allCases, id: \.self) { kind in
                    Button {
                        bot.avatar = kind
                        avatarData = nil
                    } label: {
                        OrbitAvatar(kind: kind)
                            .frame(width: 24, height: 24)
                            .padding(2)
                            .overlay { if avatarData == nil && bot.avatar == kind { Circle().stroke(Color.accentColor, lineWidth: 1.5) } }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(kind.rawValue)
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func nameAndGroupSection(showCompactRow: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
                AppLocalizedText("名称").font(.caption).foregroundStyle(.secondary)
                TextField(AppLocalization.text("名称"), text: $name)
                    .textFieldStyle(.plain)
                    .focused($nameFieldFocused)
                    .onSubmit { if canSave { save() } }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background { ControlGlassBackground(cornerRadius: 9) }
                if hasDuplicateName {
                    AppLocalizedText("Bot 名称已存在")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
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
                if showCompactRow, let source {
                    Text(verbatim: source)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .textSelection(.enabled)
                }
            }
        }
    }

    private func instructionsSection(minHeight: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            AppLocalizedText("助手指令").font(.caption).foregroundStyle(.secondary)
            ZStack(alignment: .topLeading) {
                TextEditor(text: $bot.instructions)
                    .scrollContentBackground(.hidden)
                    .frame(minHeight: minHeight)
                    .padding(8)
                if bot.instructions.isEmpty {
                    AppLocalizedText("可选：描述角色或要求，也可以创建后直接对话告知")
                        .font(.system(size: 12))
                        .foregroundStyle(.tertiary)
                        .padding(.horizontal, 13)
                        .padding(.vertical, 10)
                        .allowsHitTesting(false)
                }
            }
            .background { ControlGlassBackground(cornerRadius: 10) }
        }
    }

    private var presetSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Button {
                    showPresets.toggle()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: showPresets ? "chevron.down" : "chevron.right")
                            .font(.system(size: 10, weight: .semibold))
                        AppLocalizedText("从预设创建")
                            .font(.caption)
                    }
                    .foregroundStyle(.secondary)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                Spacer()
                if showPresets {
                    Button(action: reload) {
                        Image(systemName: "arrow.clockwise")
                            .frame(width: 14, height: 14)
                    }
                    .buttonStyle(SettingsTintedButtonStyle())
                    .help(AppLocalization.text("刷新"))
                    .accessibilityLabel(AppLocalization.text("刷新"))
                }
            }
            if showPresets {
                ForEach([true, false], id: \.self) { official in
                    let items = presets.filter { $0.official == official }
                    if !items.isEmpty {
                        AppLocalizedText(official ? "官方助手" : "第三方助手")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 102), spacing: 6)], alignment: .leading) {
                            ForEach(items) { preset in
                                Button {
                                    loading = true
                                    errorKey = nil
                                    selection = preset
                                } label: {
                                    HStack(spacing: 5) {
                                        OrbitAvatar(kind: preset.avatar).frame(width: 22, height: 22)
                                        Text(verbatim: preset.name).font(.caption).lineLimit(1)
                                        if !preset.url.isFileURL { Image(systemName: "arrow.up.right").font(.caption2) }
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(5)
                                    .background(.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 9))
                                }
                                .buttonStyle(.plain)
                                .help(preset.name + "\n" + preset.url.absoluteString)
                            }
                        }
                    }
                }
                if loading { ProgressView().controlSize(.small) }
                if let source {
                    Text(verbatim: source)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
            }
        }
    }

    private var memoryTabContent: some View {
        VStack(alignment: .leading, spacing: 10) {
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
                .frame(minHeight: 60)
                .padding(8)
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
        }
        .padding(.vertical, 4)
    }

    private var routineTabContent: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    AppLocalizedText("启用定时任务")
                        .font(.system(size: 13, weight: .semibold))
                    AppLocalizedText("开启后，Bot 会按设定周期自动执行任务提示词。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                Toggle("", isOn: $routineEnabled)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .accessibilityLabel(AppLocalization.text("启用定时任务"))
            }
            .padding(12)
            .background { ControlGlassBackground(cornerRadius: 12, interactive: false) }

            if routineEnabled {
                VStack(alignment: .leading, spacing: 8) {
                    AppLocalizedText("执行周期").font(.caption).foregroundStyle(.secondary)
                    HStack(spacing: 6) {
                        ForEach(RoutineScheduleKind.allCases) { option in
                            Button {
                                routineKind = option
                            } label: {
                                AppLocalizedText(option.labelKey)
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(SettingsTintedButtonStyle(selected: routineKind == option))
                            .accessibilityAddTraits(routineKind == option ? .isSelected : [])
                        }
                    }

                    switch routineKind {
                    case .once:
                        glassDatePicker(selection: $onceDate, range: Date()...Date.distantFuture)
                    case .interval:
                        Stepper(
                            value: $intervalMinutes,
                            in: AgentChatAutomation.minIntervalMinutes...AgentChatAutomation.maxIntervalMinutes,
                            step: 5
                        ) {
                            Text(verbatim: AppLocalization.format("每 %ld 分钟", locale: locale, [intervalMinutes]))
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background { ControlGlassBackground(isCapsule: true) }
                    case .daily:
                        glassDatePicker(selection: $timeOfDay, components: .hourAndMinute)
                    case .weekly:
                        let symbols = Calendar.current.veryShortWeekdaySymbols
                        HStack(spacing: 5) {
                            ForEach(1...7, id: \.self) { day in
                                let selected = weekdays.contains(day)
                                Button {
                                    if selected, weekdays.count > 1 {
                                        weekdays.remove(day)
                                    } else {
                                        weekdays.insert(day)
                                    }
                                } label: {
                                    Text(verbatim: symbols[day - 1])
                                        .frame(width: 22, height: 22)
                                }
                                .buttonStyle(SettingsTintedButtonStyle(selected: selected))
                                .accessibilityAddTraits(selected ? .isSelected : [])
                            }
                            Spacer(minLength: 4)
                            glassDatePicker(selection: $timeOfDay, components: .hourAndMinute)
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 6) {
                    AppLocalizedText("任务提示词").font(.caption).foregroundStyle(.secondary)
                    TextEditor(text: $input)
                        .font(.system(size: 12))
                        .scrollContentBackground(.hidden)
                        .frame(minHeight: 96)
                        .padding(9)
                        .background { ControlGlassBackground(cornerRadius: 12) }
                    if input.count > CommandPaletteSession.maximumPromptLength {
                        AppLocalizedFormatText("提示词最多 %ld 个字符", CommandPaletteSession.maximumPromptLength)
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }
                }

                if let preview = Self.buildRoutine(
                    enabled: true,
                    input: trimmedRoutineInput.isEmpty ? " " : trimmedRoutineInput,
                    kind: routineKind,
                    onceDate: onceDate,
                    intervalMinutes: intervalMinutes,
                    timeOfDay: timeOfDay,
                    weekdays: weekdays
                ) {
                    HStack(spacing: 8) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: preview.scheduleSummary(locale: locale))
                                .font(.caption)
                                .foregroundStyle(.primary)
                            if let nextRun = preview.nextDate(after: Date()) ?? (routineKind == .once ? onceDate : nil) {
                                Text(verbatim: "\(AppLocalization.text("下次执行")): \(nextRun.formatted(date: .abbreviated, time: .shortened))")
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(.secondary)
                            }
                        }
                        Spacer(minLength: 4)
                        Button(AppLocalization.text("立即运行"), action: runRoutineNow)
                            .buttonStyle(SettingsTintedButtonStyle())
                            .disabled(trimmedRoutineInput.isEmpty || trimmedRoutineInput.count > CommandPaletteSession.maximumPromptLength || chat.run != nil || !plugin.options.enabled)
                    }
                    .padding(10)
                    .background { ControlGlassBackground(cornerRadius: 10, interactive: false) }
                }
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "clock")
                        .font(.system(size: 24))
                        .foregroundStyle(.secondary)
                    AppLocalizedText("开启后，Bot 会按设定周期自动执行任务提示词。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 28)
            }
            if let errorKey {
                AppLocalizedText(errorKey)
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
        }
        .padding(.vertical, 4)
    }

    @ViewBuilder
    private func glassDatePicker(
        selection: Binding<Date>,
        range: ClosedRange<Date>? = nil,
        components: DatePickerComponents = [.date, .hourAndMinute]
    ) -> some View {
        Group {
            if let range {
                DatePicker("", selection: selection, in: range, displayedComponents: components)
            } else {
                DatePicker("", selection: selection, displayedComponents: components)
            }
        }
        .labelsHidden()
        .datePickerStyle(.compact)
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background { ControlGlassBackground(isCapsule: true) }
    }

    private func loadRoutine(_ routine: OrbitBot.Routine?) {
        guard let routine else {
            routineEnabled = false
            return
        }
        routineEnabled = true
        input = routine.input
        switch routine.effectiveSchedule() {
        case let .once(date):
            routineKind = .once
            onceDate = date
        case let .intervalMinutes(minutes):
            routineKind = .interval
            intervalMinutes = minutes
        case let .daily(hour, minute):
            routineKind = .daily
            timeOfDay = Calendar.current.date(bySettingHour: hour, minute: minute, second: 0, of: Date()) ?? Date()
        case let .weekly(days, hour, minute):
            routineKind = .weekly
            weekdays = Set(days.filter { (1...7).contains($0) })
            if weekdays.isEmpty { weekdays = [2] }
            timeOfDay = Calendar.current.date(bySettingHour: hour, minute: minute, second: 0, of: Date()) ?? Date()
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

    private func runRoutineNow() {
        let task = trimmedRoutineInput
        guard !isNewBot, plugin.options.enabled, chat.run == nil,
              !task.isEmpty, task.count <= CommandPaletteSession.maximumPromptLength else { return }
        if canSave {
            bot.routine = Self.buildRoutine(
                enabled: routineEnabled,
                input: task,
                kind: routineKind,
                onceDate: onceDate,
                intervalMinutes: intervalMinutes,
                timeOfDay: timeOfDay,
                weekdays: weekdays
            )
            bot.avatarData = avatarData
            guard plugin.configure(chat, name: name, bot: bot) else {
                errorKey = plugin.hasBot(named: name, excluding: chat) ? "Bot 名称已存在" : "无法保存 Bot"
                return
            }
        }
        if plugin.triggerRoutineNow(for: chat, input: task) {
            dismiss()
        }
    }

    private func save() {
        bot.routine = isNewBot ? nil : Self.buildRoutine(
            enabled: routineEnabled,
            input: input,
            kind: routineKind,
            onceDate: onceDate,
            intervalMinutes: intervalMinutes,
            timeOfDay: timeOfDay,
            weekdays: weekdays
        )
        bot.avatarData = avatarData
        if plugin.configure(chat, name: name, bot: bot) {
            dismiss()
        } else {
            errorKey = plugin.hasBot(named: name, excluding: chat) ? "Bot 名称已存在" : "无法保存 Bot"
        }
    }
}
