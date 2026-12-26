import SwiftUI
import ZislaCore
import ZislaKit

struct AgentChatAutomationsView: View {
    @ObservedObject var plugin: AgentChatPlugin
    @ObservedObject var store: AIAgentStore
    let onSelectChat: ((AgentChatSession) -> Void)?
    let onBack: (() -> Void)?

    @Environment(\.locale) private var locale
    @State private var isCreating = false
    @State private var editing: AgentChatAutomation?

    var body: some View {
        Group {
            if isCreating || editing != nil {
                AgentChatAutomationEditor(
                    automation: editing,
                    models: AgentChatModel.available(in: store.state),
                    locale: locale
                ) { saved in
                    plugin.upsertAutomation(saved)
                    editing = nil
                    isCreating = false
                } onCancel: {
                    editing = nil
                    isCreating = false
                }
                .id(editing?.id)
                .transition(.opacity.combined(with: .move(edge: .trailing)))
            } else {
                automationList
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(.snappy(duration: 0.2), value: isCreating)
        .animation(.snappy(duration: 0.2), value: editing?.id)
    }

    private var automationList: some View {
        VStack(alignment: .leading, spacing: 10) {
            if onBack != nil {
                HStack(spacing: 8) {
                    if let onBack {
                        Button(action: onBack) {
                            Label(AppLocalization.text("返回"), systemImage: "chevron.backward")
                        }
                        .buttonStyle(SettingsTintedButtonStyle())
                    }
                    AppLocalizedText("定时任务")
                        .font(.system(size: 13, weight: .semibold))
                    Spacer()
                    Button(AppLocalization.text("新建定时任务")) {
                        isCreating = true
                    }
                    .buttonStyle(SettingsTintedButtonStyle())
                    .disabled(plugin.automations.count >= AgentChatAutomation.maxCount)
                }
                .padding(.horizontal, 12)
                .frame(height: 32)
                Hairline()
            } else {
                HStack {
                    Spacer()
                    Button(AppLocalization.text("新建定时任务")) {
                        isCreating = true
                    }
                    .buttonStyle(SettingsTintedButtonStyle())
                    .disabled(plugin.automations.count >= AgentChatAutomation.maxCount)
                }
                .padding(.horizontal, 12)
                .padding(.top, 8)
            }

            if plugin.automations.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "clock.arrow.circlepath")
                        .font(.system(size: 24))
                        .foregroundStyle(.secondary)
                    AppLocalizedText("创建定时任务后，Luma 会在设定时间自动运行并将结果保存在独立对话中。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity, maxHeight: onBack == nil ? nil : .infinity)
                .padding(20)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 8) {
                        ForEach(plugin.automations) { automation in
                            automationRow(automation)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                }
                .thinScrollChrome(scrollerStyle: .overlay)
            }
        }
    }

    private func automationRow(_ automation: AgentChatAutomation) -> some View {
        let linkedChat = automation.sessionID.flatMap { id in plugin.sessions.first { $0.id == id } }
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Toggle("", isOn: Binding(
                    get: { automation.isEnabled },
                    set: { plugin.setAutomationEnabled(automation.id, enabled: $0) }
                ))
                .labelsHidden()
                .toggleStyle(GlassCheckboxStyle())
                .accessibilityLabel(automation.name)

                Text(verbatim: automation.name)
                    .font(.system(size: 12.5, weight: .semibold))
                    .lineLimit(1)

                Text(verbatim: automation.scheduleSummary(locale: locale))
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background { ControlGlassBackground(isCapsule: true) }

                Spacer(minLength: 4)
            }

            Text(verbatim: automation.prompt)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.tail)

            HStack(spacing: 8) {
                if let next = automation.nextRunAt, automation.isEnabled {
                    Text(verbatim: "\(AppLocalization.text("下次执行")): \(next.formatted(date: .abbreviated, time: .shortened))")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                }
                if let last = automation.lastRunAt {
                    Text(verbatim: "\(AppLocalization.text("上次执行")): \(last.formatted(date: .abbreviated, time: .shortened))")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 4)
                Button(AppLocalization.text("立即运行")) {
                    let chosen = plugin.resolveAutomationModel(automation.model, in: store.state)
                    if let chat = plugin.triggerAutomationNow(id: automation.id, defaultModel: chosen) {
                        onSelectChat?(chat)
                    }
                }
                .buttonStyle(SettingsTintedButtonStyle())
                .font(.caption)
                if let onSelectChat, let linkedChat {
                    Button(AppLocalization.text("查看对话")) {
                        onSelectChat(linkedChat)
                    }
                    .buttonStyle(SettingsTintedButtonStyle())
                    .font(.caption)
                }
                Button(AppLocalization.text("编辑")) {
                    editing = automation
                }
                .buttonStyle(SettingsTintedButtonStyle())
                .font(.caption)
                Button(role: .destructive) {
                    plugin.removeAutomation(id: automation.id)
                } label: {
                    Image(systemName: "trash")
                }
                .buttonStyle(SettingsTintedButtonStyle())
                .accessibilityLabel(AppLocalization.text("删除"))
            }
        }
        .padding(10)
        .background { ControlGlassBackground(cornerRadius: 12) }
    }
}

struct AgentChatAutomationEditor: View {
    private enum ScheduleKind: String, CaseIterable, Identifiable {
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

    let existing: AgentChatAutomation?
    let models: [AgentChatModel]
    let locale: Locale
    let onSave: (AgentChatAutomation) -> Void
    let onCancel: () -> Void

    @State private var name = ""
    @State private var prompt = ""
    @State private var kind: ScheduleKind = .daily
    @State private var onceDate = Date().addingTimeInterval(3_600)
    @State private var intervalMinutes = 60
    @State private var timeOfDay = Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: Date()) ?? Date()
    @State private var weekdays: Set<Int> = [2]
    @State private var selectedModel: AIModelConfigurationReference?
    @State private var permissionMode: AgentPermissionMode = .askEveryTime
    @State private var didLoad = false

    init(
        automation: AgentChatAutomation?,
        models: [AgentChatModel],
        locale: Locale,
        onSave: @escaping (AgentChatAutomation) -> Void,
        onCancel: @escaping () -> Void
    ) {
        existing = automation
        self.models = models
        self.locale = locale
        self.onSave = onSave
        self.onCancel = onCancel
    }

    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && prompt.count <= CommandPaletteSession.maximumPromptLength
            && (kind != .weekly || !weekdays.isEmpty)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Button(action: onCancel) {
                    Image(systemName: "chevron.left")
                        .frame(width: 28, height: 28)
                }
                .buttonStyle(SettingsTintedButtonStyle())
                .accessibilityLabel(AppLocalization.text("返回"))

                AppLocalizedText(existing == nil ? "新建定时任务" : "编辑定时任务")
                    .font(.system(size: 14, weight: .semibold))
                Spacer()
                Button {
                    onSave(buildAutomation())
                } label: {
                    Label(AppLocalization.text("保存"), systemImage: "checkmark")
                }
                .buttonStyle(SettingsTintedButtonStyle(selected: canSave))
                .disabled(!canSave)
            }
            .controlSize(.small)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)

            Hairline()

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 6) {
                        AppLocalizedText("名称").font(.caption).foregroundStyle(.secondary)
                        TextField(AppLocalization.text("例如 每日 AI 摘要"), text: $name)
                            .textFieldStyle(SettingsGlassTextFieldStyle())
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        AppLocalizedText("任务提示词").font(.caption).foregroundStyle(.secondary)
                        TextEditor(text: $prompt)
                            .font(.system(size: 12))
                            .scrollContentBackground(.hidden)
                            .frame(minHeight: 88)
                            .padding(9)
                            .background { ControlGlassBackground(cornerRadius: 12) }
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        AppLocalizedText("执行周期").font(.caption).foregroundStyle(.secondary)
                        HStack(spacing: 6) {
                            ForEach(ScheduleKind.allCases) { option in
                                Button {
                                    kind = option
                                } label: {
                                    AppLocalizedText(option.labelKey)
                                        .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(SettingsTintedButtonStyle(selected: kind == option))
                                .accessibilityAddTraits(kind == option ? .isSelected : [])
                            }
                        }

                        switch kind {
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

                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 4) {
                            AppLocalizedText("AI 模型").font(.caption).foregroundStyle(.secondary)
                            Picker(AppLocalization.text("AI 模型"), selection: $selectedModel) {
                                Text(AppLocalization.text("自动")).tag(Optional<AIModelConfigurationReference>.none)
                                ForEach(models, id: \.reference) { option in
                                    Text(verbatim: option.title(locale: locale)).tag(Optional(option.reference))
                                }
                            }
                            .labelsHidden()
                            .settingsGlassMenuPicker()
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            AppLocalizedText("权限").font(.caption).foregroundStyle(.secondary)
                            Picker(AppLocalization.text("权限"), selection: $permissionMode) {
                                ForEach(AgentPermissionMode.allCases, id: \.self) { mode in
                                    AppLocalizedText(mode.displayName).tag(mode)
                                }
                            }
                            .labelsHidden()
                            .settingsGlassMenuPicker()
                        }
                    }
                }
                .padding(12)
            }
            .thinScrollChrome(scrollerStyle: .overlay)
        }
        .frame(maxWidth: 620, maxHeight: .infinity)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear(perform: load)
    }

    @ViewBuilder private func glassDatePicker(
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

    private func load() {
        guard !didLoad else { return }
        didLoad = true
        guard let existing else { return }
        name = existing.name
        prompt = existing.prompt
        selectedModel = existing.model
        permissionMode = existing.permissionMode
        switch existing.schedule {
        case .once(let date):
            kind = .once
            onceDate = date
        case .intervalMinutes(let minutes):
            kind = .interval
            intervalMinutes = minutes
        case .daily(let hour, let minute):
            kind = .daily
            timeOfDay = Calendar.current.date(bySettingHour: hour, minute: minute, second: 0, of: Date()) ?? Date()
        case .weekly(let days, let hour, let minute):
            kind = .weekly
            weekdays = Set(days.filter { (1...7).contains($0) })
            if weekdays.isEmpty { weekdays = [2] }
            timeOfDay = Calendar.current.date(bySettingHour: hour, minute: minute, second: 0, of: Date()) ?? Date()
        }
    }

    private func buildAutomation() -> AgentChatAutomation {
        let components = Calendar.current.dateComponents([.hour, .minute], from: timeOfDay)
        let hour = components.hour ?? 9
        let minute = components.minute ?? 0
        let schedule: AgentChatAutomation.Schedule = switch kind {
        case .once: .once(onceDate)
        case .interval: .intervalMinutes(intervalMinutes)
        case .daily: .daily(hour: hour, minute: minute)
        case .weekly: .weekly(weekdays: Array(weekdays).sorted(), hour: hour, minute: minute)
        }
        return AgentChatAutomation(
            id: existing?.id ?? UUID(),
            name: name,
            prompt: prompt,
            schedule: schedule,
            isEnabled: existing?.isEnabled ?? true,
            model: selectedModel,
            permissionMode: permissionMode,
            sessionID: existing?.sessionID,
            nextRunAt: nil,
            lastRunAt: existing?.lastRunAt
        )
    }
}
