import Combine
import Foundation
import ZislaCore
import ZislaKit

@MainActor
final class AgentChatPlugin: ObservableObject {
    nonisolated static let id = "dev.zisla.agent-chat"
    nonisolated static let titleKey = IslandModuleOrder.agentChat.title
    nonisolated static let symbol = "bubble.left.and.text.bubble.right"

    nonisolated static let orbitID = "dev.zisla.orbit"
    let isOrbit: Bool
    var identifier: String { isOrbit ? Self.orbitID : Self.id }
    var titleKey: String { isOrbit ? IslandModuleOrder.orbit.title : Self.titleKey }

    struct Options: Codable, Equatable {
        static let defaultNewChatHotkey = VoiceInputHotkeyPreset(
            keyCode: 45, carbonModifiers: 0x1000 | 0x0200, keyDisplayName: "N"
        )

        var enabled = false
        var model: AIModelConfigurationReference?
        var newChatHotkey = Self.defaultNewChatHotkey

        private enum CodingKeys: String, CodingKey {
            case enabled, model, newChatHotkey
        }

        init() {}

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            enabled = try container.decodeIfPresent(Bool.self, forKey: .enabled) ?? false
            model = try container.decodeIfPresent(AIModelConfigurationReference.self, forKey: .model)
            newChatHotkey = try container.decodeIfPresent(VoiceInputHotkeyPreset.self, forKey: .newChatHotkey)
                ?? Self.defaultNewChatHotkey
        }
    }

    private let defaults: UserDefaults
    private weak var monitor: AIStateMonitor?
    private let newChatHotkey = GlobalHotkeyManager()
    var onNewChatShortcut: (() -> Void)? {
        didSet { registerNewChatShortcut() }
    }
    struct Library: Codable, Sendable {
        let selected: UUID
        let active: [AgentChatSession.Record]
        let archived: [AgentChatSession.Record]
        let projects: [URL]
        let automations: [AgentChatAutomation]
        let botGroups: [String]
        let pinnedBotID: UUID?
        let hasExplicitPinnedBot: Bool

        init(
            selected: UUID,
            active: [AgentChatSession.Record],
            archived: [AgentChatSession.Record],
            projects: [URL],
            automations: [AgentChatAutomation] = [],
            botGroups: [String] = [],
            pinnedBotID: UUID? = nil,
            hasExplicitPinnedBot: Bool = false
        ) {
            self.selected = selected
            self.active = active
            self.archived = archived
            self.projects = projects
            self.automations = automations
            self.botGroups = botGroups
            self.pinnedBotID = pinnedBotID
            self.hasExplicitPinnedBot = hasExplicitPinnedBot
        }

        private enum CodingKeys: String, CodingKey {
            case selected, active, archived, projects, automations, botGroups, pinnedBotID, hasExplicitPinnedBot
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            selected = try container.decode(UUID.self, forKey: .selected)
            active = try container.decode([AgentChatSession.Record].self, forKey: .active)
            archived = try container.decode([AgentChatSession.Record].self, forKey: .archived)
            projects = try container.decode([URL].self, forKey: .projects)
            automations = try container.decodeIfPresent([AgentChatAutomation].self, forKey: .automations) ?? []
            botGroups = try container.decodeIfPresent([String].self, forKey: .botGroups) ?? []
            pinnedBotID = try container.decodeIfPresent(UUID.self, forKey: .pinnedBotID)
            hasExplicitPinnedBot = try container.decodeIfPresent(Bool.self, forKey: .hasExplicitPinnedBot) ?? false
        }
    }

    private var storageURL: URL?
    private let orbitDatabase: OrbitDatabase?
    private let writer = DispatchQueue(label: "dev.zisla.luma.storage", qos: .utility)
    private var pending: Task<Void, Never>?
    private var revision = 0
    private var wakeup: Task<Void, Never>?
    var onRoutine: ((AgentChatSession, String) -> Void)? {
        didSet { scheduleRoutine() }
    }
    var onAutomation: ((AgentChatAutomation, AgentChatSession) -> Void)? {
        didSet { scheduleRoutine() }
    }
    private var observations: [UUID: AnyCancellable] = [:]
    @Published private(set) var storageFailed = false
    @Published private(set) var hotkeyIssue: String?
    @Published private(set) var archived: [AgentChatSession] = []
    @Published private(set) var projects: [URL] = []
    @Published private(set) var automations: [AgentChatAutomation] = []
    @Published private(set) var botGroups: [String] = []

    @Published var options: Options {
        didSet {
            defaults.set(try? JSONEncoder().encode(options), forKey: identifier)
            if !options.enabled {
                stopAll()
            } else {
                if !isOrbit, options.model != oldValue.model, selected.turns.isEmpty { selected.model = nil }
                scheduleRoutine()
            }
            if options.enabled != oldValue.enabled || options.newChatHotkey != oldValue.newChatHotkey {
                registerNewChatShortcut()
            }
        }
    }

    @Published private(set) var sessions: [AgentChatSession]
    @Published private(set) var pendingBotID: UUID?
    @Published private(set) var pinnedBotID: UUID?
    private var hasExplicitPinnedBot = false
    @Published var selected: AgentChatSession {
        didSet {
            if isOrbit, let pending = pendingBotID, selected.id != pending {
                pendingBotID = nil
            }
            scheduleSave()
        }
    }

    var pinnedBot: AgentChatSession? {
        guard isOrbit, let pinnedBotID else { return nil }
        return sessions.first { $0.id == pinnedBotID }
    }

    init(defaults: UserDefaults = .standard, monitor: AIStateMonitor? = nil, storageURL: URL? = nil, isOrbit: Bool = false) {
        self.isOrbit = isOrbit
        self.defaults = defaults
        self.monitor = monitor
        self.storageURL = storageURL
        orbitDatabase = isOrbit ? storageURL.map(OrbitDatabase.init(url:)) : nil
        options = defaults.data(forKey: isOrbit ? Self.orbitID : Self.id).flatMap { try? JSONDecoder().decode(Options.self, from: $0) } ?? Options()
        var saved: Library?
        var loadFailed = false
        do {
            if let orbitDatabase {
                saved = try orbitDatabase.load()
            } else if let storageURL, FileManager.default.fileExists(atPath: storageURL.path) {
                saved = try JSONDecoder().decode(Library.self, from: Data(contentsOf: storageURL))
            }
        } catch {
            self.storageURL = nil
            loadFailed = true
            storageFailed = true
        }
        var active = saved?.active.map(AgentChatSession.init(record:)) ?? []
        if active.isEmpty {
            if isOrbit {
                if saved == nil, !loadFailed {
                    active.append(Self.defaultOrbitBot())
                }
            } else {
                active.append(AgentChatSession())
            }
        }
        sessions = active
        selected = active.first { $0.id == saved?.selected } ?? active.first ?? AgentChatSession()
        archived = isOrbit ? [] : (saved?.archived.map(AgentChatSession.init(record:)) ?? [])
        projects = saved?.projects ?? []
        automations = saved?.automations ?? []
        if isOrbit {
            var seenNames: [String] = []
            for chat in active {
                let unique = Self.uniqueBotName(from: chat.name, existing: seenNames)
                if chat.name != unique { chat.name = unique }
                seenNames.append(unique)
            }
            var groups: [String] = []
            func appendGroup(_ raw: String?) {
                guard let raw, let normalized = Self.normalizedGroupName(raw),
                      !groups.contains(where: { $0.caseInsensitiveCompare(normalized) == .orderedSame }) else { return }
                groups.append(normalized)
            }
            for name in saved?.botGroups ?? [] { appendGroup(name) }
            for chat in active {
                if let raw = chat.bot?.group {
                    appendGroup(raw)
                    if let normalized = Self.normalizedGroupName(raw),
                       let canonical = groups.first(where: { $0.caseInsensitiveCompare(normalized) == .orderedSame }) {
                        chat.bot?.group = canonical
                    } else {
                        chat.bot?.group = nil
                    }
                }
            }
            botGroups = groups
            if let saved {
                hasExplicitPinnedBot = saved.hasExplicitPinnedBot
                if saved.hasExplicitPinnedBot {
                    if let id = saved.pinnedBotID {
                        pinnedBotID = active.contains(where: { $0.id == id }) ? id : active.first?.id
                    } else {
                        pinnedBotID = nil
                    }
                } else {
                    pinnedBotID = active.first?.id
                }
            } else {
                pinnedBotID = active.first?.id
            }
        }
        for chat in sessions + archived { observe(chat) }
    }

    private static func uniqueBotName(from raw: String, existing: [String]) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "\r", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
        let base = trimmed.isEmpty ? IslandModuleOrder.orbit.title : String(trimmed.prefix(100))
        if !existing.contains(where: { $0.caseInsensitiveCompare(base) == .orderedSame }) {
            return base
        }
        var suffix = 2
        while true {
            let tail = " \(suffix)"
            let prefix = String(base.prefix(max(0, 100 - tail.count)))
            let candidate = prefix + tail
            if !existing.contains(where: { $0.caseInsensitiveCompare(candidate) == .orderedSame }) {
                return candidate
            }
            suffix += 1
        }
    }

    private static func defaultOrbitBot() -> AgentChatSession {
        let chat = AgentChatSession()
        chat.name = IslandModuleOrder.orbit.title
        chat.bot = OrbitBot()
        return chat
    }

    private func observe(_ chat: AgentChatSession) {
        chat.progressChanged = { [weak self] in self?.updateProgress() }
        observations[chat.id] = chat.objectWillChange.sink { [weak self] in self?.scheduleSave() }
    }

    private var library: Library {
        Library(
            selected: selected.id,
            active: sessions.map(\.record),
            archived: archived.map(\.record),
            projects: projects,
            automations: automations,
            botGroups: botGroups,
            pinnedBotID: pinnedBotID,
            hasExplicitPinnedBot: hasExplicitPinnedBot
        )
    }

    nonisolated private static func save(_ library: Library, at url: URL, database: OrbitDatabase?) -> Bool {
        do {
            if let database {
                try database.save(library)
                return true
            }
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true,
                                                    attributes: [.posixPermissions: 0o700])
            try JSONEncoder().encode(library).write(to: url, options: .atomic)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
            return true
        } catch { return false }
    }

    private func scheduleSave() {
        guard let storageURL else { return }
        revision += 1
        pending?.cancel()
        pending = Task { [weak self, revision] in
            do { try await Task.sleep(for: .milliseconds(350)) } catch { return }
            guard let self else { return }
            let state = library
            writer.async { [weak self, orbitDatabase] in
                let ok = Self.save(state, at: storageURL, database: orbitDatabase)
                Task { @MainActor [weak self] in
                    guard let self, self.revision == revision else { return }
                    if self.storageFailed == ok { self.storageFailed = !ok }
                    if ok { self.pending = nil }
                }
            }
        }
    }

    func flushPendingChanges() {
        guard let storageURL, pending != nil else { return }
        revision += 1
        pending?.cancel()
        let state = library
        storageFailed = !writer.sync { Self.save(state, at: storageURL, database: orbitDatabase) }
        if !storageFailed { pending = nil }
    }

    private func updateProgress() {
        guard let monitor else { return }
        let active = sessions.filter { $0.run != nil }
        guard !active.isEmpty else {
            monitor.inAppTasks[identifier] = nil
            return
        }
        let waiting = active.contains { $0.proposedNote != nil || $0.proposedMacAction != nil }
        let now = Date()
        monitor.inAppTasks[identifier] = AIProgressTask(
            id: identifier, provider: .harness, title: AppLocalization.text(titleKey),
            detail: AppLocalization.text(waiting ? "正在等待操作" : "正在工作"), progress: nil,
            status: waiting ? .blocked : .running, updatedAt: now,
            startedAt: monitor.inAppTasks[identifier]?.startedAt ?? now
        )
    }

    private func registerNewChatShortcut() {
        newChatHotkey.unregister()
        hotkeyIssue = nil
        guard !isOrbit, options.enabled, onNewChatShortcut != nil else { return }
        let preset = options.newChatHotkey
        guard !GlobalHotkeyManager.isSystemShortcut(preset) else {
            hotkeyIssue = AppLocalization.text("%@快捷键与系统或其他应用冲突，未能启用", AppLocalization.text(titleKey))
            return
        }
        switch newChatHotkey.register(hotkey: preset, onKeyDown: { [weak self] in
            self?.onNewChatShortcut?()
        }, onKeyUp: {}) {
        case .registered:
            break
        case .inputMonitoringPermissionRequired:
            hotkeyIssue = AppLocalization.text("%@快捷键需要输入监控权限", AppLocalization.text(titleKey))
        case .registrationFailed:
            hotkeyIssue = AppLocalization.text("%@快捷键与系统或其他应用冲突，未能启用", AppLocalization.text(titleKey))
        }
    }

    func newChat(model: AgentChatModel?, project: URL? = nil) {
        guard !isOrbit else { return }
        let chat = AgentChatSession(model: model)
        chat.project = project
        observe(chat)
        sessions.insert(chat, at: 0)
        selected = chat
    }

    func newBot(model: AgentChatModel?, group: String? = nil) {
        guard isOrbit else { return }
        let chat = AgentChatSession(model: model)
        if let group, let canonical = canonicalGroupName(for: group) {
            chat.bot = OrbitBot(group: canonical)
        }
        pendingBotID = chat.id
        selected = chat
    }

    func cancelNewBot(_ chat: AgentChatSession) {
        guard isOrbit, pendingBotID == chat.id else { return }
        pendingBotID = nil
        selected = sessions.first ?? AgentChatSession()
    }

    func selectSession(at index: Int) {
        guard sessions.indices.contains(index) else { return }
        selected = sessions[index]
    }

    func selectAdjacentSession(by offset: Int) {
        guard !sessions.isEmpty,
              let currentIndex = sessions.firstIndex(where: { $0 === selected }) else { return }
        let nextIndex = (currentIndex + offset % sessions.count + sessions.count) % sessions.count
        selected = sessions[nextIndex]
    }

    func fork(_ chat: AgentChatSession, through turnID: UUID, locale: Locale = AppLocalization.currentLanguage.locale) {
        guard !isOrbit else { return }
        let copy = chat.forked(through: turnID, locale: locale)
        observe(copy)
        sessions.insert(copy, at: 0)
        selected = copy
    }

    func rename(_ chat: AgentChatSession, to title: String) {
        guard !isOrbit else { return }
        chat.name = String(title.trimmingCharacters(in: .whitespacesAndNewlines).prefix(100))
    }

    func move(_ chat: AgentChatSession, to folder: URL?) {
        guard !isOrbit, folder?.isFileURL != false else { return }
        let project = folder?.standardizedFileURL
        if let project, !projects.contains(project) { projects.append(project) }
        chat.project = project
        objectWillChange.send()
    }

    func removeProject(_ project: URL) {
        projects.removeAll { $0 == project }
        for chat in sessions + archived where chat.project == project { chat.project = nil }
        scheduleSave()
    }

    func archive(_ chat: AgentChatSession) {
        guard !isOrbit, sessions.contains(where: { $0 === chat }) else { return }
        archived.insert(chat, at: 0)
        detach(chat)
    }

    func unarchive(_ chat: AgentChatSession) {
        guard !isOrbit, archived.contains(where: { $0 === chat }) else { return }
        archived.removeAll { $0 === chat }
        sessions.insert(chat, at: 0)
        selected = chat
        scheduleRoutine()
    }

    static func normalizedGroupName(_ name: String) -> String? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= 60, !trimmed.contains(where: \.isNewline) else { return nil }
        return trimmed
    }

    func hasGroup(named name: String, excluding current: String? = nil) -> Bool {
        guard let normalized = Self.normalizedGroupName(name) else { return false }
        return botGroups.contains { group in
            group != current && group.caseInsensitiveCompare(normalized) == .orderedSame
        }
    }

    private func canonicalGroupName(for name: String) -> String? {
        guard let normalized = Self.normalizedGroupName(name) else { return nil }
        return botGroups.first { $0.caseInsensitiveCompare(normalized) == .orderedSame }
    }

    @discardableResult
    func createGroup(_ name: String) -> String? {
        guard isOrbit, let normalized = Self.normalizedGroupName(name), !hasGroup(named: normalized) else { return nil }
        botGroups.append(normalized)
        objectWillChange.send()
        scheduleSave()
        return normalized
    }

    @discardableResult
    func renameGroup(_ oldName: String, to newName: String) -> Bool {
        guard isOrbit, let index = botGroups.firstIndex(of: oldName),
              let normalized = Self.normalizedGroupName(newName),
              !hasGroup(named: normalized, excluding: oldName) else { return false }
        botGroups[index] = normalized
        for chat in sessions where chat.bot?.group == oldName {
            chat.bot?.group = normalized
        }
        objectWillChange.send()
        scheduleSave()
        return true
    }

    func removeGroup(_ name: String) {
        guard isOrbit, botGroups.contains(name) else { return }
        botGroups.removeAll { $0 == name }
        for chat in sessions where chat.bot?.group == name {
            chat.bot?.group = nil
        }
        objectWillChange.send()
        scheduleSave()
    }

    func moveBot(_ chat: AgentChatSession, toGroup name: String?) {
        guard isOrbit, sessions.contains(where: { $0 === chat }) else { return }
        if let name {
            guard let normalized = Self.normalizedGroupName(name) else { return }
            let canonical: String
            if let existing = botGroups.first(where: { $0.caseInsensitiveCompare(normalized) == .orderedSame }) {
                canonical = existing
            } else {
                botGroups.append(normalized)
                canonical = normalized
            }
            var updatedBot = chat.bot ?? OrbitBot()
            updatedBot.group = canonical
            chat.bot = updatedBot
        } else {
            chat.bot?.group = nil
        }
        objectWillChange.send()
        scheduleSave()
    }

    func remove(_ chat: AgentChatSession) {
        archived.removeAll { $0 === chat }
        observations[chat.id] = nil
        detach(chat)
        flushPendingChanges()
    }

    func removeMany(_ targets: [AgentChatSession]) {
        guard !targets.isEmpty else { return }
        let ids = Set(targets.map(\.id))
        let matched = (sessions + archived).filter { ids.contains($0.id) }
        for chat in matched {
            chat.stop()
            observations[chat.id] = nil
        }
        archived.removeAll { ids.contains($0.id) }
        sessions.removeAll { ids.contains($0.id) }
        if isOrbit, let pinnedBotID, ids.contains(pinnedBotID) {
            self.pinnedBotID = sessions.first?.id
        }
        if sessions.isEmpty, !isOrbit {
            newChat(model: nil)
        } else if ids.contains(selected.id) {
            selected = sessions.first ?? AgentChatSession()
        }
        scheduleSave()
        scheduleRoutine()
        flushPendingChanges()
    }

    func pinBot(_ chat: AgentChatSession) {
        guard isOrbit, sessions.contains(where: { $0 === chat }) else { return }
        pinnedBotID = chat.id
        hasExplicitPinnedBot = true
        scheduleSave()
    }

    func unpinBot() {
        guard isOrbit else { return }
        pinnedBotID = nil
        hasExplicitPinnedBot = true
        scheduleSave()
    }

    private func detach(_ chat: AgentChatSession) {
        chat.stop()
        sessions.removeAll { $0 === chat }
        if isOrbit && pinnedBotID == chat.id {
            pinnedBotID = sessions.first?.id
        }
        if sessions.isEmpty, !isOrbit {
            newChat(model: nil)
        } else if selected === chat {
            selected = sessions.first ?? AgentChatSession()
        }
        scheduleSave()
        scheduleRoutine()
    }

    func defaultModel(in state: AIAgentState) -> AgentChatModel? {
        let available = AgentChatModel.available(in: state)
        guard let preference = options.model else { return available.first }
        if let exact = available.first(where: { $0.reference == preference }) {
            return exact
        }
        guard preference.source == .channel, preference.modelName == nil else { return nil }
        return available.first { $0.reference.source == .channel && $0.reference.id == preference.id }
    }

    func selectDefaultModelIfNeeded(in state: AIAgentState) {
        if selected.model == nil && selected.turns.isEmpty {
            selected.model = defaultModel(in: state)
        }
    }

    func send(_ chat: AgentChatSession, using model: AppModel) {
        guard options.enabled, sessions.contains(where: { $0 === chat }) else { return }
        let route = AgentComputerUse.route(
            isOrbit: isOrbit, model: chat.model, state: model.aiAgent.store.state,
            gliderEnabled: model.glide.options.enabled, gliderConfigured: model.glide.selected != nil
        )
        chat.send(
            locale: AppLocalization.currentLanguage.locale,
            allowsMacControl: route != nil,
            usesBuiltInComputerUse: route?.isBuiltIn == true,
            complete: { option, instructions, messages, tools in
                try await option.complete(
                    store: model.aiAgent.store,
                    prompt: instructions,
                    messages: messages,
                    tools: tools,
                    effort: chat.effort,
                    thinkingDisabled: chat.thinkingDisabled
                )
            },
            createNote: { text in
                guard model.settingsStore.settings.quickNotesEnabled else { return false }
                return await model.quickNotes.create(markdown: text)
            },
            operateMac: { instruction, autoApprove in
                switch route {
                case .glider:
                    return await model.glide.runFromAssistant(instruction, autoApproveSteps: autoApprove)
                case .builtIn(let pinned):
                    return await model.glide.runComputerUse(instruction, model: pinned, chat: chat, autoApproveSteps: autoApprove)
                case nil:
                    return (false, GlideError.unresolved.message)
                }
            }
        )
    }

    func hasBot(named name: String, excluding chat: AgentChatSession) -> Bool {
        let title = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return (sessions + archived).contains { $0 !== chat && $0.name.caseInsensitiveCompare(title) == .orderedSame }
    }

    @discardableResult
    func configure(_ chat: AgentChatSession, name: String, bot: OrbitBot) -> Bool {
        let title = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard isOrbit, chat.run == nil, !title.isEmpty, title.count <= 100,
              bot.instructions.utf8.count <= 65_536, (bot.memory?.utf8.count ?? 0) <= 65_536,
              (bot.avatarData?.count ?? 0) <= 8 * 1024 * 1024,
              !title.contains(where: \.isNewline), !hasBot(named: title, excluding: chat),
              !archived.contains(where: { $0 === chat }) else { return false }
        var updatedBot = bot
        if let rawGroup = bot.group {
            guard let normalized = Self.normalizedGroupName(rawGroup) else { return false }
            if let existing = botGroups.first(where: { $0.caseInsensitiveCompare(normalized) == .orderedSame }) {
                updatedBot.group = existing
            } else {
                botGroups.append(normalized)
                updatedBot.group = normalized
            }
        }
        chat.name = title
        chat.bot = updatedBot
        if !sessions.contains(where: { $0 === chat }) {
            observe(chat)
            sessions.insert(chat, at: 0)
            if !hasExplicitPinnedBot && pinnedBotID == nil {
                pinnedBotID = chat.id
            }
            selected = chat
        }
        if pendingBotID == chat.id { pendingBotID = nil }
        scheduleSave()
        scheduleRoutine()
        return true
    }

    func recipient(for input: String) -> AgentChatSession? {
        guard isOrbit, input.first == "@" else { return nil }
        let matches = sessions.filter { !$0.name.isEmpty && input.hasPrefix("@\($0.name) ") }
        return matches.count == 1 ? matches.first : nil
    }

    func upsertAutomation(_ automation: AgentChatAutomation, now: Date = Date()) {
        guard !isOrbit else { return }
        var entry = AgentChatAutomation(
            id: automation.id,
            name: automation.name,
            prompt: automation.prompt,
            schedule: automation.schedule,
            isEnabled: automation.isEnabled,
            model: automation.model,
            permissionMode: automation.permissionMode,
            sessionID: automation.sessionID,
            nextRunAt: automation.nextRunAt,
            lastRunAt: automation.lastRunAt
        )
        guard !entry.name.isEmpty, !entry.prompt.isEmpty else { return }
        if entry.isEnabled {
            if case .once(let target) = entry.schedule, target > now {
                entry.nextRunAt = target
            } else {
                entry.nextRunAt = entry.nextDate(after: now)
                if entry.nextRunAt == nil { entry.isEnabled = false }
            }
        } else {
            entry.nextRunAt = nil
        }
        if let index = automations.firstIndex(where: { $0.id == entry.id }) {
            automations[index] = entry
        } else if automations.count < AgentChatAutomation.maxCount {
            automations.append(entry)
        } else {
            return
        }
        scheduleSave()
        scheduleRoutine()
    }

    func setAutomationEnabled(_ id: UUID, enabled: Bool, now: Date = Date()) {
        guard let index = automations.firstIndex(where: { $0.id == id }) else { return }
        automations[index].isEnabled = enabled
        if enabled {
            if case .once(let target) = automations[index].schedule, target > now {
                automations[index].nextRunAt = target
            } else {
                automations[index].nextRunAt = automations[index].nextDate(after: now)
                if automations[index].nextRunAt == nil {
                    automations[index].isEnabled = false
                }
            }
        } else {
            automations[index].nextRunAt = nil
        }
        scheduleSave()
        scheduleRoutine()
    }

    func removeAutomation(id: UUID) {
        automations.removeAll { $0.id == id }
        scheduleSave()
        scheduleRoutine()
    }

    func resolveAutomationModel(_ reference: AIModelConfigurationReference?, in state: AIAgentState) -> AgentChatModel? {
        let available = AgentChatModel.available(in: state)
        guard let reference else { return defaultModel(in: state) }
        if let exact = available.first(where: { $0.reference == reference }) {
            return exact
        }
        guard reference.source == .channel, reference.modelName == nil else { return defaultModel(in: state) }
        return available.first { $0.reference.source == .channel && $0.reference.id == reference.id }
            ?? defaultModel(in: state)
    }

    func session(for automation: AgentChatAutomation, defaultModel: AgentChatModel?) -> AgentChatSession {
        if let existingID = automation.sessionID,
           let existing = sessions.first(where: { $0.id == existingID }) {
            return existing
        }
        let chat = AgentChatSession(model: defaultModel)
        chat.name = automation.name
        chat.permissionMode = automation.permissionMode
        observe(chat)
        sessions.insert(chat, at: 0)
        return chat
    }

    @discardableResult
    func triggerAutomationNow(id: UUID, now: Date = Date(), defaultModel: AgentChatModel? = nil) -> AgentChatSession? {
        guard let index = automations.firstIndex(where: { $0.id == id }) else { return nil }
        let chat = session(for: automations[index], defaultModel: defaultModel)
        guard chat.run == nil, chat.draft.isEmpty, chat.attachment == nil else { return nil }
        automations[index].sessionID = chat.id
        automations[index].lastRunAt = now
        scheduleSave()
        onAutomation?(automations[index], chat)
        return chat
    }

    private func scheduleRoutine() {
        wakeup?.cancel()
        guard options.enabled else { return }
        var upcoming: [Date] = []
        if onRoutine != nil {
            upcoming.append(contentsOf: sessions.compactMap { $0.bot?.routine?.next })
        }
        if onAutomation != nil {
            upcoming.append(contentsOf: automations.compactMap { $0.isEnabled ? $0.nextRunAt : nil })
        }
        guard let next = upcoming.min() else { return }
        // One timer per workspace. A busy assistant keeps its due task without stealing the draft.
        let delay = next.timeIntervalSinceNow
        wakeup = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(delay > 0 ? delay : 30)) } catch { return }
            self?.runDue(at: Date())
        }
    }

    func runDue(at now: Date) {
        guard options.enabled else { return }
        if let onRoutine {
            for chat in sessions {
                guard var job = chat.bot?.routine, job.next <= now, chat.run == nil, chat.draft.isEmpty, chat.attachment == nil else { continue }
                if job.daily, let next = Calendar.current.nextDate(after: now, matching: Calendar.current.dateComponents(
                    [.hour, .minute, .second], from: job.next
                ), matchingPolicy: .nextTime) {
                    job.next = next
                    chat.bot?.routine = job
                } else {
                    chat.bot?.routine = nil
                }
                onRoutine(chat, job.input)
            }
        }
        var changed = false
        for index in automations.indices {
            guard automations[index].isEnabled,
                  let due = automations[index].nextRunAt,
                  due <= now else { continue }
            // Advance the schedule before dispatch so waking from sleep never bursts missed runs.
            if case .once = automations[index].schedule {
                automations[index].isEnabled = false
                automations[index].nextRunAt = nil
            } else {
                automations[index].nextRunAt = automations[index].nextDate(after: now)
            }
            changed = true
            if let onAutomation {
                let chat = session(for: automations[index], defaultModel: nil)
                if chat.run == nil, chat.draft.isEmpty, chat.attachment == nil {
                    automations[index].sessionID = chat.id
                    automations[index].lastRunAt = now
                    onAutomation(automations[index], chat)
                }
            }
        }
        if changed { scheduleSave() }
        scheduleRoutine()
    }

    func stopAll() {
        wakeup?.cancel()
        for chat in sessions { chat.stop() }
    }
}
