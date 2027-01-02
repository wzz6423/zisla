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
        enum AppshotHotkeySetting: Codable, Equatable {
            case automatic
            case custom(VoiceInputHotkeyPreset)
            case disabled
        }

        static let defaultNewChatHotkey = VoiceInputHotkeyPreset(
            keyCode: 45, carbonModifiers: 0x1000 | 0x0200, keyDisplayName: "N"
        )
        static let lumaDefaultAppshotHotkey = VoiceInputHotkeyPreset(
            keyCode: 32, carbonModifiers: 0, keyDisplayName: "U"
        )
        static let orbitDefaultAppshotHotkey = VoiceInputHotkeyPreset(
            keyCode: 15, carbonModifiers: 0, keyDisplayName: "R"
        )

        var enabled = false
        var model: AIModelConfigurationReference?
        var newChatHotkey = Self.defaultNewChatHotkey
        var appshotHotkeySetting: AppshotHotkeySetting = .automatic

        func appshotHotkey(isOrbit: Bool) -> VoiceInputHotkeyPreset? {
            switch appshotHotkeySetting {
            case .automatic:
                isOrbit ? Self.orbitDefaultAppshotHotkey : Self.lumaDefaultAppshotHotkey
            case let .custom(preset):
                preset
            case .disabled:
                nil
            }
        }

        private enum CodingKeys: String, CodingKey {
            case enabled, model, newChatHotkey, appshotHotkeySetting
        }

        init() {}

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            enabled = try container.decodeIfPresent(Bool.self, forKey: .enabled) ?? false
            model = try container.decodeIfPresent(AIModelConfigurationReference.self, forKey: .model)
            newChatHotkey = try container.decodeIfPresent(VoiceInputHotkeyPreset.self, forKey: .newChatHotkey)
                ?? Self.defaultNewChatHotkey
            appshotHotkeySetting = try container.decodeIfPresent(AppshotHotkeySetting.self, forKey: .appshotHotkeySetting)
                ?? .automatic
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
        let botSkills: [OrbitSkill]
        let sharedMemories: [OrbitMemoryEntry]
        let pinnedBotID: UUID?
        let hasExplicitPinnedBot: Bool

        init(
            selected: UUID,
            active: [AgentChatSession.Record],
            archived: [AgentChatSession.Record],
            projects: [URL],
            automations: [AgentChatAutomation] = [],
            botGroups: [String] = [],
            botSkills: [OrbitSkill] = [],
            sharedMemories: [OrbitMemoryEntry] = [],
            pinnedBotID: UUID? = nil,
            hasExplicitPinnedBot: Bool = false
        ) {
            self.selected = selected
            self.active = active
            self.archived = archived
            self.projects = projects
            self.automations = automations
            self.botGroups = botGroups
            self.botSkills = botSkills
            self.sharedMemories = sharedMemories
            self.pinnedBotID = pinnedBotID
            self.hasExplicitPinnedBot = hasExplicitPinnedBot
        }

        private enum CodingKeys: String, CodingKey {
            case selected, active, archived, projects, automations, botGroups, botSkills, sharedMemories, pinnedBotID, hasExplicitPinnedBot
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            selected = try container.decode(UUID.self, forKey: .selected)
            active = try container.decode([AgentChatSession.Record].self, forKey: .active)
            archived = try container.decode([AgentChatSession.Record].self, forKey: .archived)
            projects = try container.decode([URL].self, forKey: .projects)
            automations = try container.decodeIfPresent([AgentChatAutomation].self, forKey: .automations) ?? []
            botGroups = try container.decodeIfPresent([String].self, forKey: .botGroups) ?? []
            botSkills = try container.decodeIfPresent([OrbitSkill].self, forKey: .botSkills) ?? []
            sharedMemories = try container.decodeIfPresent([OrbitMemoryEntry].self, forKey: .sharedMemories) ?? []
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
    @Published var appshotHotkeyIssue: String?

    var appshotHotkey: VoiceInputHotkeyPreset? {
        get { options.appshotHotkey(isOrbit: isOrbit) }
        set { options.appshotHotkeySetting = newValue.map { .custom($0) } ?? .disabled }
    }
    @Published private(set) var archived: [AgentChatSession] = []
    @Published private(set) var projects: [URL] = []
    @Published private(set) var automations: [AgentChatAutomation] = []
    @Published private(set) var botGroups: [String] = []
    @Published private(set) var botSkills: [OrbitSkill] = []
    @Published private(set) var sharedMemories: [OrbitMemoryEntry] = []

    @Published var options: Options {
        didSet {
            defaults.set(try? JSONEncoder().encode(options), forKey: identifier)
            if !options.enabled {
                stopAll()
            } else {
                if !isOrbit, options.model != oldValue.model, selected.turns.isEmpty { selected.model = nil }
                scheduleRoutine()
            }
            if options.enabled != oldValue.enabled
                || options.newChatHotkey != oldValue.newChatHotkey {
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
        orbitDatabase = storageURL.flatMap {
            (isOrbit || $0.pathExtension.lowercased() == "sqlite") ? OrbitDatabase(url: $0, isOrbit: isOrbit) : nil
        }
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
            botSkills = saved?.botSkills ?? []
            sharedMemories = saved?.sharedMemories ?? []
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
        var cancellables = Set<AnyCancellable>()
        let structural = Publishers.MergeMany([
            chat.$name.dropFirst().map { _ in () }.eraseToAnyPublisher(),
            chat.$bot.dropFirst().map { _ in () }.eraseToAnyPublisher(),
            chat.$project.dropFirst().map { _ in () }.eraseToAnyPublisher(),
            chat.$model.dropFirst().map { _ in () }.eraseToAnyPublisher(),
            chat.$effort.dropFirst().map { _ in () }.eraseToAnyPublisher(),
            chat.$thinkingDisabled.dropFirst().map { _ in () }.eraseToAnyPublisher(),
            chat.$contextLimit.dropFirst().map { _ in () }.eraseToAnyPublisher(),
            chat.$permissionMode.dropFirst().map { _ in () }.eraseToAnyPublisher(),
            chat.$attachment.dropFirst().map { _ in () }.eraseToAnyPublisher(),
            chat.$steps.dropFirst().map { _ in () }.eraseToAnyPublisher(),
            chat.$turns.dropFirst().map { _ in () }.eraseToAnyPublisher(),
        ])
        structural.sink { [weak self] in
            self?.scheduleSave(delay: .milliseconds(350))
        }.store(in: &cancellables)
        // Debounce draft typing longer than structural edits to avoid encoding the whole library on every keystroke pause.
        chat.$draft.dropFirst().sink { [weak self] _ in
            self?.scheduleSave(delay: .milliseconds(1500))
        }.store(in: &cancellables)
        observations[chat.id] = AnyCancellable {
            cancellables.removeAll()
        }
    }

    private var library: Library {
        Library(
            selected: selected.id,
            active: sessions.map(\.record),
            archived: archived.map(\.record),
            projects: projects,
            automations: automations,
            botGroups: botGroups,
            botSkills: botSkills,
            sharedMemories: sharedMemories,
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

    private func scheduleSave(delay: Duration = .milliseconds(350)) {
        guard let storageURL else { return }
        revision += 1
        pending?.cancel()
        pending = Task { [weak self, revision] in
            do { try await Task.sleep(for: delay) } catch { return }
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
        guard options.enabled else { return }
        if isOrbit { return }
        guard onNewChatShortcut != nil else { return }
        hotkeyIssue = registerShortcut(
            options.newChatHotkey,
            on: newChatHotkey,
            labelKey: titleKey,
            action: { [weak self] in self?.onNewChatShortcut?() }
        )
    }

    private func registerShortcut(
        _ preset: VoiceInputHotkeyPreset,
        on manager: GlobalHotkeyManager,
        labelKey: String,
        action: @escaping () -> Void
    ) -> String? {
        guard !GlobalHotkeyManager.isSystemShortcut(preset) else {
            return AppLocalization.text("%@快捷键与系统或其他应用冲突，未能启用", AppLocalization.text(labelKey))
        }
        switch manager.register(hotkey: preset, onKeyDown: action, onKeyUp: {}) {
        case .registered:
            return nil
        case .inputMonitoringPermissionRequired:
            return AppLocalization.text("%@快捷键需要输入监控权限", AppLocalization.text(labelKey))
        case .registrationFailed:
            return AppLocalization.text("%@快捷键与系统或其他应用冲突，未能启用", AppLocalization.text(labelKey))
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
        let existingTitles = Set((sessions + archived).map(\.title))
        let copy = chat.forked(through: turnID, existingTitles: existingTitles, locale: locale)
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

    func send(_ chat: AgentChatSession, using model: AppModel, delegationDepth: Int = 0) {
        guard options.enabled, sessions.contains(where: { $0 === chat }) else { return }
        let route = AgentComputerUse.route(
            isOrbit: isOrbit, model: chat.model, state: model.aiAgent.store.state,
            gliderEnabled: model.glide.options.enabled, gliderConfigured: model.glide.selected != nil
        )
        let activeSkills: [OrbitSkill] = isOrbit ? skills(for: chat) : []
        chat.send(
            locale: AppLocalization.currentLanguage.locale,
            allowsMacControl: route != nil,
            usesBuiltInComputerUse: route?.isBuiltIn == true,
            allowsBotManagement: isOrbit,
            activeSkills: activeSkills,
            sharedMemories: isOrbit ? sharedMemories : [],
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
            },
            botToolHandler: { [weak self, weak chat] tool, input in
                guard let self, let chat, self.isOrbit else {
                    return (AppLocalization.string("工具执行失败", locale: AppLocalization.currentLanguage.locale), true)
                }
                return await self.executeBotTool(
                    tool,
                    input: input,
                    caller: chat,
                    using: model,
                    delegationDepth: delegationDepth
                )
            },
            streamComplete: { option, instructions, messages, tools, onReasoning, onContent in
                try await option.completeStreaming(
                    store: model.aiAgent.store,
                    prompt: instructions,
                    messages: messages,
                    tools: tools,
                    effort: chat.effort,
                    thinkingDisabled: chat.thinkingDisabled,
                    onReasoningDelta: onReasoning,
                    onContentDelta: onContent
                )
            },
            onMemoriesRecalled: { [weak self] recalledIDs, recalledAt in
                self?.markSharedMemoriesRecalled(recalledIDs, at: recalledAt)
            }
        )
    }

    func markSharedMemoriesRecalled(_ recalledIDs: Set<UUID>, at recalledAt: Date) {
        guard isOrbit, !recalledIDs.isEmpty else { return }
        var touched = false
        for index in sharedMemories.indices where recalledIDs.contains(sharedMemories[index].id) {
            sharedMemories[index].lastRecalledAt = recalledAt
            touched = true
        }
        if touched { scheduleSave() }
    }

    func skills(for chat: AgentChatSession) -> [OrbitSkill] {
        guard isOrbit, let names = chat.bot?.skillNames, !names.isEmpty else { return [] }
        let wanted = Set(names.map { $0.lowercased() })
        return botSkills.filter { wanted.contains($0.name.lowercased()) }
    }

    @discardableResult
    func duplicateBot(_ chat: AgentChatSession) -> AgentChatSession? {
        guard isOrbit, sessions.contains(where: { $0 === chat }), let originalBot = chat.bot else { return nil }
        let existingNames = sessions.map(\.name)
        let copyName = Self.uniqueBotName(from: chat.name, existing: existingNames)
        let copy = AgentChatSession(model: chat.model)
        copy.name = copyName
        let clonedMemoryEntries = originalBot.memoryEntries.map { entry in
            OrbitMemoryEntry(
                id: UUID(),
                scope: entry.scope,
                category: entry.category,
                content: entry.content,
                tags: entry.tags,
                source: entry.source,
                createdAt: entry.createdAt,
                updatedAt: entry.updatedAt,
                lastRecalledAt: entry.lastRecalledAt,
                dayKey: entry.dayKey
            )
        }
        copy.bot = OrbitBot(
            avatar: originalBot.avatar,
            instructions: originalBot.instructions,
            routine: originalBot.routine,
            memory: originalBot.memory,
            avatarData: originalBot.avatarData,
            group: originalBot.group,
            isHidden: false,
            skillNames: originalBot.skillNames,
            memoryEntries: clonedMemoryEntries,
            autoMemoryEnabled: originalBot.autoMemoryEnabled,
            usesSharedMemory: originalBot.usesSharedMemory,
            isPrivateMode: false
        )
        copy.effort = chat.effort
        copy.thinkingDisabled = chat.thinkingDisabled
        copy.contextLimit = chat.contextLimit
        copy.permissionMode = chat.permissionMode
        observe(copy)
        sessions.insert(copy, at: 0)
        selected = copy
        scheduleSave()
        scheduleRoutine()
        return copy
    }

    func setBotHidden(_ chat: AgentChatSession, hidden: Bool) {
        guard isOrbit, sessions.contains(where: { $0 === chat }), var bot = chat.bot else { return }
        guard bot.isHidden != hidden else { return }
        bot.isHidden = hidden
        chat.bot = bot
        if hidden && pinnedBotID == chat.id {
            pinnedBotID = sessions.first(where: { $0.bot?.isHidden != true })?.id
        }
        objectWillChange.send()
        scheduleSave()
    }

    @discardableResult
    func upsertSkill(name: String, instructions: String) -> OrbitSkill? {
        guard isOrbit else { return nil }
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedBody = instructions.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty, trimmedName.count <= 80,
              !trimmedName.contains(where: \.isNewline),
              !trimmedBody.isEmpty, trimmedBody.utf8.count <= 32_768 else { return nil }
        let skill = OrbitSkill(name: trimmedName, instructions: trimmedBody, updatedAt: Date())
        if let index = botSkills.firstIndex(where: { $0.name.caseInsensitiveCompare(trimmedName) == .orderedSame }) {
            let previousName = botSkills[index].name
            botSkills[index] = OrbitSkill(name: previousName, instructions: trimmedBody, updatedAt: skill.updatedAt)
            objectWillChange.send()
            scheduleSave()
            return botSkills[index]
        }
        botSkills.append(skill)
        botSkills.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        objectWillChange.send()
        scheduleSave()
        return skill
    }

    @discardableResult
    func removeSkill(named name: String) -> Bool {
        guard isOrbit else { return false }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let index = botSkills.firstIndex(where: { $0.name.caseInsensitiveCompare(trimmed) == .orderedSame }) else {
            return false
        }
        let removed = botSkills.remove(at: index)
        for chat in sessions where chat.bot?.skillNames.contains(where: { $0.caseInsensitiveCompare(removed.name) == .orderedSame }) == true {
            chat.bot?.skillNames.removeAll { $0.caseInsensitiveCompare(removed.name) == .orderedSame }
        }
        objectWillChange.send()
        scheduleSave()
        return true
    }

    func executeBotTool(
        _ tool: AIChatTools.Name,
        input: String,
        caller: AgentChatSession,
        using model: AppModel? = nil,
        defaultModelFallback: AgentChatModel? = nil,
        delegationDepth: Int = 0
    ) async -> (output: String, failed: Bool) {
        guard isOrbit else { return ("Orbit only", true) }
        switch tool {
        case .createBot:
            let fallback = defaultModelFallback ?? model.flatMap { defaultModel(in: $0.aiAgent.store.state) } ?? caller.model
            return createBotFromTool(input: input, fallbackModel: fallback)
        case .listBots:
            return (listBotsSummary(groupFilter: input), false)
        case .updateBot:
            return updateBotFromTool(input: input)
        case .manageSkills:
            return manageSkillsFromTool(input: input)
        case .manageMemory:
            return manageMemoryFromTool(input: input, caller: caller)
        case .messageBot:
            return await messageBotFromTool(
                input: input,
                caller: caller,
                using: model,
                delegationDepth: delegationDepth
            )
        default:
            return ("Unsupported tool", true)
        }
    }

    private func parseJSONObject(_ input: String) -> [String: Any]? {
        guard let data = input.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        return object
    }

    func createBotFromTool(input: String, fallbackModel: AgentChatModel?) -> (output: String, failed: Bool) {
        guard isOrbit else { return ("Orbit only", true) }
        let json = parseJSONObject(input)
        let rawName = (json?["name"] as? String) ?? (json == nil ? input : "")
        let name = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, name.count <= 100, !name.contains(where: \.isNewline) else {
            return ("Invalid bot name", true)
        }
        guard !sessions.contains(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) else {
            return ("Bot named '\(name)' already exists", true)
        }
        let avatarRaw = (json?["avatar"] as? String)?.lowercased()
        let avatar = avatarRaw.flatMap(OrbitBot.Avatar.init(rawValue:)) ?? .star
        let instructions = (json?["instructions"] as? String) ?? ""
        let memory = (json?["memory"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        let group = (json?["group"] as? String).flatMap(Self.normalizedGroupName)
        let skillNames = (json?["skills"] as? [String])?.filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty } ?? []
        var routine: OrbitBot.Routine?
        if let routineSpec = json?["routine"] as? [String: Any],
           let prompt = (routineSpec["input"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
           !prompt.isEmpty {
            let daily = (routineSpec["daily"] as? Bool) ?? false
            let next: Date
            if let iso = routineSpec["next"] as? String,
               let parsed = ISO8601DateFormatter().date(from: iso) {
                next = parsed
            } else {
                next = Date().addingTimeInterval(3_600)
            }
            routine = .init(input: prompt, next: next, daily: daily)
        }
        let bot = OrbitBot(
            avatar: avatar,
            instructions: instructions,
            routine: routine,
            memory: memory,
            group: group,
            isHidden: false,
            skillNames: skillNames
        )
        let created = AgentChatSession(model: fallbackModel)
        guard configure(created, name: name, bot: bot) else {
            return ("Failed to create bot '\(name)'", true)
        }
        return ("Created bot '\(created.name)' (avatar: \(bot.avatar.rawValue)\(group.map { ", group: \($0)" } ?? "")).", false)
    }

    func listBotsSummary(groupFilter: String) -> String {
        let filter = groupFilter.trimmingCharacters(in: .whitespacesAndNewlines)
        let matchesAll = filter.isEmpty || filter.caseInsensitiveCompare("all") == .orderedSame || filter == "*"
        let list = sessions.filter { chat in
            if matchesAll { return true }
            return chat.bot?.group?.caseInsensitiveCompare(filter) == .orderedSame
        }
        guard !list.isEmpty else { return "No matching bots." }
        return list.map { chat in
            let group = chat.bot?.group ?? "Ungrouped"
            let hidden = chat.bot?.isHidden == true ? ", hidden" : ""
            let skills = (chat.bot?.skillNames ?? []).isEmpty ? "" : ", skills: \((chat.bot?.skillNames ?? []).joined(separator: ", "))"
            let routine = chat.bot?.routine != nil ? ", routine: active" : ""
            return "- \(chat.name) (group: \(group)\(hidden)\(skills)\(routine))"
        }.joined(separator: "\n")
    }

    func updateBotFromTool(input: String) -> (output: String, failed: Bool) {
        guard isOrbit, let json = parseJSONObject(input),
              let rawTarget = json["name"] as? String else {
            return ("Expected JSON with name", true)
        }
        let targetName = rawTarget.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let target = sessions.first(where: { $0.name.caseInsensitiveCompare(targetName) == .orderedSame }),
              var bot = target.bot else {
            return ("Bot '\(targetName)' not found", true)
        }
        var updatedName = target.name
        if let newName = (json["newName"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
           !newName.isEmpty {
            guard !hasBot(named: newName, excluding: target) else {
                return ("Bot named '\(newName)' already exists", true)
            }
            updatedName = String(newName.prefix(100))
        }
        if let instructions = json["instructions"] as? String {
            guard instructions.utf8.count <= 65_536 else { return ("Instructions too long", true) }
            bot.instructions = instructions
        }
        if let avatarRaw = (json["avatar"] as? String)?.lowercased(),
           let avatar = OrbitBot.Avatar(rawValue: avatarRaw) {
            bot.avatar = avatar
        }
        if json.keys.contains("memory") {
            let mem = (json["memory"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
            guard (mem?.utf8.count ?? 0) <= 65_536 else { return ("Memory too long", true) }
            bot.memory = (mem?.isEmpty == true) ? nil : mem
        }
        if json.keys.contains("group") {
            if let rawGroup = json["group"] as? String, !rawGroup.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                guard let normalized = Self.normalizedGroupName(rawGroup) else { return ("Invalid group name", true) }
                if let existing = botGroups.first(where: { $0.caseInsensitiveCompare(normalized) == .orderedSame }) {
                    bot.group = existing
                } else {
                    botGroups.append(normalized)
                    bot.group = normalized
                }
            } else {
                bot.group = nil
            }
        }
        if let hidden = json["hidden"] as? Bool {
            bot.isHidden = hidden
            if hidden && pinnedBotID == target.id {
                pinnedBotID = sessions.first(where: { $0.id != target.id && $0.bot?.isHidden != true })?.id
            }
        }
        if let skills = json["skills"] as? [String] {
            bot.skillNames = skills.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        }
        if json.keys.contains("routine") {
            if let routineSpec = json["routine"] as? [String: Any],
               let prompt = (routineSpec["input"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
               !prompt.isEmpty {
                let daily = (routineSpec["daily"] as? Bool) ?? false
                let next = (routineSpec["next"] as? String).flatMap { ISO8601DateFormatter().date(from: $0) }
                    ?? Date().addingTimeInterval(3_600)
                bot.routine = .init(input: prompt, next: next, daily: daily)
            } else {
                bot.routine = nil
            }
        }
        target.name = updatedName
        target.bot = bot
        objectWillChange.send()
        scheduleSave()
        scheduleRoutine()
        return ("Updated bot '\(target.name)'.", false)
    }

    func manageSkillsFromTool(input: String) -> (output: String, failed: Bool) {
        guard isOrbit else { return ("Orbit only", true) }
        let json = parseJSONObject(input)
        let action = ((json?["action"] as? String) ?? input).trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        switch action {
        case "list":
            guard !botSkills.isEmpty else { return ("No saved skills.", false) }
            return (botSkills.map { "- \($0.name): \($0.instructions)" }.joined(separator: "\n"), false)
        case "save", "upsert", "create", "update":
            guard let name = json?["name"] as? String,
                  let instructions = json?["instructions"] as? String,
                  let saved = upsertSkill(name: name, instructions: instructions) else {
                return ("Expected JSON with action, name, and instructions", true)
            }
            return ("Saved skill '\(saved.name)'.", false)
        case "delete", "remove":
            guard let name = json?["name"] as? String, removeSkill(named: name) else {
                return ("Skill not found", true)
            }
            return ("Deleted skill '\(name)'.", false)
        default:
            return ("Unknown skill action '\(action)'", true)
        }
    }

    @discardableResult
    func rememberMemory(
        _ content: String,
        scope: OrbitMemoryEntry.Scope,
        category: OrbitMemoryEntry.Category = .fact,
        tags: [String] = [],
        source: OrbitMemoryEntry.Source = .user,
        for chat: AgentChatSession,
        now: Date = Date()
    ) -> OrbitMemoryEntry? {
        guard isOrbit, var bot = chat.bot, !bot.isPrivateMode else { return nil }
        let saved: OrbitMemoryEntry?
        if scope == .shared {
            var copy = sharedMemories
            saved = OrbitMemory.upsert(content, scope: .shared, category: category, tags: tags, source: source, into: &copy, now: now)
            if saved != nil { sharedMemories = copy }
        } else {
            var copy = bot.memoryEntries
            saved = OrbitMemory.upsert(content, scope: scope, category: category, tags: tags, source: source, into: &copy, now: now)
            if saved != nil {
                bot.memoryEntries = copy
                chat.bot = bot
            }
        }
        if saved != nil {
            objectWillChange.send()
            scheduleSave()
        }
        return saved
    }

    @discardableResult
    func forgetMemory(id: UUID, scope: OrbitMemoryEntry.Scope, for chat: AgentChatSession) -> Bool {
        guard isOrbit else { return false }
        let removed: Bool
        if scope == .shared {
            let count = sharedMemories.count
            sharedMemories.removeAll { $0.id == id }
            removed = sharedMemories.count < count
        } else if var bot = chat.bot {
            let count = bot.memoryEntries.count
            bot.memoryEntries.removeAll { $0.id == id }
            removed = bot.memoryEntries.count < count
            if removed { chat.bot = bot }
        } else {
            removed = false
        }
        if removed {
            objectWillChange.send()
            scheduleSave()
        }
        return removed
    }

    func clearMemories(scope: OrbitMemoryEntry.Scope, for chat: AgentChatSession) {
        guard isOrbit else { return }
        var changed = false
        if scope == .shared {
            if !sharedMemories.isEmpty {
                sharedMemories = []
                changed = true
            }
        } else if var bot = chat.bot {
            let count = bot.memoryEntries.count
            bot.memoryEntries.removeAll { $0.scope == scope }
            if bot.memoryEntries.count < count {
                chat.bot = bot
                changed = true
            }
        }
        if changed {
            objectWillChange.send()
            scheduleSave()
        }
    }

    func setPrivateMode(_ enabled: Bool, for chat: AgentChatSession) {
        guard isOrbit, var bot = chat.bot, bot.isPrivateMode != enabled else { return }
        bot.isPrivateMode = enabled
        chat.bot = bot
        objectWillChange.send()
        scheduleSave()
    }

    func manageMemoryFromTool(
        input: String,
        caller: AgentChatSession,
        now: Date = Date()
    ) -> (output: String, failed: Bool) {
        guard isOrbit, var bot = caller.bot else { return ("Orbit only", true) }
        let json = parseJSONObject(input)
        let action = ((json?["action"] as? String) ?? (json == nil ? "remember" : "list"))
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        let scopeRaw = (json?["scope"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let requestedScope = scopeRaw.flatMap(OrbitMemoryEntry.Scope.init(rawValue:))
        let categoryRaw = (json?["category"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let category = categoryRaw.flatMap { raw -> OrbitMemoryEntry.Category? in
            if raw == "tasklog" || raw == "task_log" || raw == "task" || raw == "log" { return .taskLog }
            return OrbitMemoryEntry.Category(rawValue: raw)
        } ?? .fact
        let tags = (json?["tags"] as? [String]) ?? []

        switch action {
        case "list":
            let pool: [OrbitMemoryEntry]
            switch requestedScope {
            case .shared: pool = bot.usesSharedMemory ? sharedMemories : []
            case .bot: pool = bot.memoryEntries.filter { $0.scope == .bot }
            case .daily: pool = bot.memoryEntries.filter { $0.scope == .daily }
            case nil: pool = bot.memoryEntries + (bot.usesSharedMemory ? sharedMemories : [])
            }
            guard !pool.isEmpty else { return ("No saved memories.", false) }
            return (pool.sorted { $0.updatedAt > $1.updatedAt }.map {
                "- [\($0.shortID)] (\($0.scope.rawValue)/\($0.category.rawValue)) \($0.content)"
            }.joined(separator: "\n"), false)

        case "search", "recall":
            let query = (json?["query"] as? String) ?? (json?["content"] as? String) ?? ""
            let hits = OrbitMemory.search(
                query: query,
                botEntries: bot.memoryEntries,
                sharedEntries: bot.usesSharedMemory && !bot.isPrivateMode ? sharedMemories : [],
                legacyNote: bot.memory,
                limit: 10,
                now: now
            )
            guard !hits.isEmpty else { return ("No matching memories.", false) }
            return (hits.map {
                "- [\($0.shortID)] (\($0.scope.rawValue)/\($0.category.rawValue)) \($0.content)"
            }.joined(separator: "\n"), false)

        case "remember", "add", "save":
            guard !bot.isPrivateMode else { return ("Private mode is active", true) }
            let rawContent = (json?["content"] as? String) ?? (json?["text"] as? String) ?? (json == nil ? input : "")
            let scope = requestedScope ?? .bot
            if scope == .shared && !bot.usesSharedMemory {
                return ("Shared memory is disabled for this bot", true)
            }
            guard let saved = rememberMemory(
                rawContent,
                scope: scope,
                category: category,
                tags: tags,
                source: .auto,
                for: caller,
                now: now
            ) else {
                return ("Invalid memory content", true)
            }
            return ("Saved memory [\(saved.shortID)] (\(saved.scope.rawValue)/\(saved.category.rawValue)): \(saved.content)", false)

        case "update", "edit":
            guard !bot.isPrivateMode else { return ("Private mode is active", true) }
            if requestedScope == .shared && !bot.usesSharedMemory {
                return ("Shared memory is disabled for this bot", true)
            }
            let key = (json?["id"] as? String) ?? (json?["query"] as? String) ?? ""
            guard let newContent = (json?["content"] as? String) ?? (json?["text"] as? String) else {
                return ("Expected content to update memory", true)
            }
            let updatedCategory = categoryRaw != nil ? category : nil
            if requestedScope != .shared,
               let updated = OrbitMemory.update(identifierOrQuery: key, newContent: newContent, category: updatedCategory, scope: requestedScope, in: &bot.memoryEntries, now: now) {
                caller.bot = bot
                objectWillChange.send()
                scheduleSave()
                return ("Updated memory [\(updated.shortID)]: \(updated.content)", false)
            }
            if bot.usesSharedMemory && requestedScope != .bot && requestedScope != .daily {
                var sharedCopy = sharedMemories
                if let updated = OrbitMemory.update(identifierOrQuery: key, newContent: newContent, category: updatedCategory, scope: requestedScope, in: &sharedCopy, now: now) {
                    sharedMemories = sharedCopy
                    objectWillChange.send()
                    scheduleSave()
                    return ("Updated shared memory [\(updated.shortID)]: \(updated.content)", false)
                }
            }
            return ("Memory not found", true)

        case "forget", "delete", "remove":
            guard !bot.isPrivateMode else { return ("Private mode is active", true) }
            if requestedScope == .shared && !bot.usesSharedMemory {
                return ("Shared memory is disabled for this bot", true)
            }
            let key = (json?["id"] as? String) ?? (json?["query"] as? String) ?? (json?["content"] as? String) ?? ""
            var removed: [OrbitMemoryEntry] = []
            if requestedScope != .shared {
                removed.append(contentsOf: OrbitMemory.forget(identifierOrQuery: key, scope: requestedScope, from: &bot.memoryEntries))
                if !removed.isEmpty { caller.bot = bot }
            }
            if bot.usesSharedMemory && requestedScope != .bot && requestedScope != .daily {
                var sharedCopy = sharedMemories
                let sharedRemoved = OrbitMemory.forget(identifierOrQuery: key, scope: requestedScope, from: &sharedCopy)
                if !sharedRemoved.isEmpty {
                    sharedMemories = sharedCopy
                    removed.append(contentsOf: sharedRemoved)
                }
            }
            guard !removed.isEmpty else { return ("Memory not found", true) }
            objectWillChange.send()
            scheduleSave()
            return ("Forgot \(removed.count) memor\(removed.count == 1 ? "y" : "ies").", false)

        default:
            return ("Unknown memory action '\(action)'", true)
        }
    }

    func messageBotFromTool(
        input: String,
        caller: AgentChatSession,
        using model: AppModel?,
        delegationDepth: Int
    ) async -> (output: String, failed: Bool) {
        guard delegationDepth < 2 else {
            return ("Delegation depth limit reached", true)
        }
        guard let json = parseJSONObject(input),
              let rawBot = json["bot"] as? String,
              let message = (json["message"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !message.isEmpty else {
            return ("Expected JSON with bot and message", true)
        }
        let targetName = rawBot.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let target = sessions.first(where: { $0.name.caseInsensitiveCompare(targetName) == .orderedSame }) else {
            return ("Bot '\(targetName)' not found", true)
        }
        guard target !== caller else {
            return ("Cannot delegate a message to the same bot", true)
        }
        guard let model else {
            return ("Bot delegation requires app runtime", true)
        }
        if target.model == nil {
            target.model = defaultModel(in: model.aiAgent.store.state) ?? caller.model
        }
        guard target.run == nil else {
            return ("Bot '\(target.name)' is currently busy", true)
        }
        target.draft = message
        send(target, using: model, delegationDepth: delegationDepth + 1)
        await target.run?.value
        if let answer = target.turns.last?.answer, !answer.isEmpty {
            return ("[\(target.name)]: \(answer)", false)
        }
        return ("Bot '\(target.name)' failed to respond", true)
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
            existing.permissionMode = automation.permissionMode
            if let defaultModel { existing.model = defaultModel }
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

    @discardableResult
    func triggerRoutineNow(for chat: AgentChatSession, input: String) -> Bool {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard isOrbit, options.enabled, let onRoutine,
              !trimmed.isEmpty, trimmed.count <= CommandPaletteSession.maximumPromptLength,
              chat.run == nil, chat.draft.isEmpty, chat.attachment == nil else {
            return false
        }
        onRoutine(chat, trimmed)
        return true
    }

    func runDue(at now: Date) {
        guard options.enabled else { return }
        if let onRoutine {
            for chat in sessions {
                guard var job = chat.bot?.routine, job.next <= now, chat.run == nil, chat.draft.isEmpty, chat.attachment == nil else { continue }
                if case .once = job.effectiveSchedule() {
                    chat.bot?.routine = nil
                } else if let next = job.nextDate(after: now) {
                    job.next = next
                    chat.bot?.routine = job
                } else {
                    chat.bot?.routine = nil
                }
                onRoutine(chat, job.input)
            }
        }
        if let onAutomation {
            var changed = false
            for index in automations.indices {
                guard automations[index].isEnabled,
                      let due = automations[index].nextRunAt,
                      due <= now else { continue }
                if case .once = automations[index].schedule,
                   let existingID = automations[index].sessionID,
                   let existing = sessions.first(where: { $0.id == existingID }),
                   existing.run != nil || !existing.draft.isEmpty || existing.attachment != nil {
                    continue
                }
                // Advance the schedule before dispatch so waking from sleep never bursts missed runs.
                if case .once = automations[index].schedule {
                    automations[index].isEnabled = false
                    automations[index].nextRunAt = nil
                } else {
                    automations[index].nextRunAt = automations[index].nextDate(after: now)
                }
                changed = true
                let chat = session(for: automations[index], defaultModel: nil)
                if chat.run == nil, chat.draft.isEmpty, chat.attachment == nil {
                    automations[index].sessionID = chat.id
                    automations[index].lastRunAt = now
                    onAutomation(automations[index], chat)
                }
            }
            if changed { scheduleSave() }
        }
        scheduleRoutine()
    }

    func stopAll() {
        wakeup?.cancel()
        for chat in sessions { chat.stop() }
    }
}
