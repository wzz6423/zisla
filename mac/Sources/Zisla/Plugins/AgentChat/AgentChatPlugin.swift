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
        var enabled = false
        var model: AIModelConfigurationReference?
    }

    private let defaults: UserDefaults
    private weak var monitor: AIStateMonitor?
    private struct Library: Codable, Sendable {
        let selected: UUID
        let active: [AgentChatSession.Record]
        let archived: [AgentChatSession.Record]
        let projects: [URL]
    }

    private var storageURL: URL?
    private let writer = DispatchQueue(label: "dev.zisla.luma.storage", qos: .utility)
    private var pending: Task<Void, Never>?
    private var revision = 0
    private var wakeup: Task<Void, Never>?
    var onRoutine: ((AgentChatSession, String) -> Void)? {
        didSet { scheduleRoutine() }
    }
    private var observations: [UUID: AnyCancellable] = [:]
    @Published private(set) var storageFailed = false
    @Published private(set) var archived: [AgentChatSession] = []
    @Published private(set) var projects: [URL] = []

    @Published var options: Options {
        didSet {
            defaults.set(try? JSONEncoder().encode(options), forKey: identifier)
            if !options.enabled {
                stopAll()
            } else {
                if options.model != oldValue.model, selected.turns.isEmpty { selected.model = nil }
                scheduleRoutine()
            }
        }
    }

    @Published private(set) var sessions: [AgentChatSession]
    @Published var selected: AgentChatSession {
        didSet { scheduleSave() }
    }

    init(defaults: UserDefaults = .standard, monitor: AIStateMonitor? = nil, storageURL: URL? = nil, isOrbit: Bool = false) {
        self.isOrbit = isOrbit
        self.defaults = defaults
        self.monitor = monitor
        self.storageURL = storageURL
        options = defaults.data(forKey: isOrbit ? Self.orbitID : Self.id).flatMap { try? JSONDecoder().decode(Options.self, from: $0) } ?? Options()
        var saved: Library?
        if let storageURL, FileManager.default.fileExists(atPath: storageURL.path) {
            saved = try? JSONDecoder().decode(Library.self, from: Data(contentsOf: storageURL))
            if saved == nil {
                self.storageURL = nil
                storageFailed = true
            }
        }
        var active = saved?.active.map(AgentChatSession.init(record:)) ?? []
        if active.isEmpty { active.append(AgentChatSession()) }
        sessions = active
        selected = active.first { $0.id == saved?.selected } ?? active[0]
        archived = saved?.archived.map(AgentChatSession.init(record:)) ?? []
        projects = saved?.projects ?? []
        for chat in sessions + archived { observe(chat) }
    }

    private func observe(_ chat: AgentChatSession) {
        chat.progressChanged = { [weak self] in self?.updateProgress() }
        observations[chat.id] = chat.objectWillChange.sink { [weak self] in self?.scheduleSave() }
    }

    private var library: Library {
        Library(selected: selected.id, active: sessions.map(\.record), archived: archived.map(\.record), projects: projects)
    }

    nonisolated private static func save(_ library: Library, at url: URL) -> Bool {
        do {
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
            writer.async { [weak self] in
                let ok = Self.save(state, at: storageURL)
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
        storageFailed = !writer.sync { Self.save(state, at: storageURL) }
        if !storageFailed { pending = nil }
    }

    private func updateProgress() {
        guard let monitor else { return }
        let active = sessions.filter { $0.run != nil }
        guard !active.isEmpty else {
            monitor.inAppTasks[identifier] = nil
            return
        }
        let waiting = active.contains { $0.proposedNote != nil }
        let now = Date()
        monitor.inAppTasks[identifier] = AIProgressTask(
            id: identifier, provider: .harness, title: AppLocalization.text(titleKey),
            detail: AppLocalization.text(waiting ? "正在等待操作" : "正在工作"), progress: nil,
            status: waiting ? .blocked : .running, updatedAt: now,
            startedAt: monitor.inAppTasks[identifier]?.startedAt ?? now
        )
    }

    func newChat(model: AgentChatModel?, project: URL? = nil) {
        let chat = AgentChatSession(model: model)
        chat.project = project
        observe(chat)
        sessions.insert(chat, at: 0)
        selected = chat
    }

    func rename(_ chat: AgentChatSession, to title: String) {
        chat.name = String(title.trimmingCharacters(in: .whitespacesAndNewlines).prefix(100))
    }

    func move(_ chat: AgentChatSession, to folder: URL?) {
        guard folder?.isFileURL != false else { return }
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
        guard sessions.contains(where: { $0 === chat }) else { return }
        archived.insert(chat, at: 0)
        detach(chat)
    }

    func unarchive(_ chat: AgentChatSession) {
        guard archived.contains(where: { $0 === chat }) else { return }
        archived.removeAll { $0 === chat }
        sessions.insert(chat, at: 0)
        selected = chat
        scheduleRoutine()
    }

    func remove(_ chat: AgentChatSession) {
        archived.removeAll { $0 === chat }
        observations[chat.id] = nil
        detach(chat)
        flushPendingChanges()
    }

    private func detach(_ chat: AgentChatSession) {
        chat.stop()
        sessions.removeAll { $0 === chat }
        if sessions.isEmpty {
            newChat(model: nil)
        } else if selected === chat {
            selected = sessions[0]
        }
        scheduleSave()
        scheduleRoutine()
    }

    func defaultModel(in state: AIAgentState) -> AgentChatModel? {
        let available = AgentChatModel.available(in: state)
        guard let preference = options.model else { return available.first }
        return available.first { $0.reference == preference }
    }

    func selectDefaultModelIfNeeded(in state: AIAgentState) {
        if selected.model == nil && selected.turns.isEmpty {
            selected.model = defaultModel(in: state)
        }
    }

    func send(_ chat: AgentChatSession, using model: AppModel) {
        guard options.enabled, sessions.contains(where: { $0 === chat }) else { return }
        let settings = model.settingsStore.settings
        var cli = AIAgentCLIService()
        cli.setNetworkProxy(url: settings.networkProxyURL, enabled: settings.networkProxyEnabled)
        let relayService = cli
        chat.send(locale: AppLocalization.currentLanguage.locale, complete: { option, instructions, messages, tools in
            try await option.complete(
                store: model.aiAgent.store,
                prompt: instructions,
                messages: messages,
                tools: tools,
                relay: { relayMessages, relayModel, kind in
                    try await relayService.relay(messages: relayMessages, model: relayModel, to: kind)
                }
            )
        }, createNote: { text in
            guard model.settingsStore.settings.quickNotesEnabled else { return false }
            return await model.quickNotes.create(markdown: text)
        })
    }

    func configure(_ chat: AgentChatSession, name: String, bot: OrbitBot) {
        rename(chat, to: name)
        chat.bot = bot
        scheduleRoutine()
    }

    func recipient(for input: String) -> AgentChatSession? {
        guard isOrbit, input.first == "@" else { return nil }
        let matches = sessions.filter { !$0.name.isEmpty && input.hasPrefix("@\($0.name) ") }
        return matches.count == 1 ? matches.first : nil
    }

    private func scheduleRoutine() {
        wakeup?.cancel()
        guard options.enabled, onRoutine != nil,
              let next = sessions.compactMap({ $0.bot?.routine?.next }).min() else { return }
        // One timer per workspace. A busy assistant keeps its due task without stealing the draft.
        let delay = next.timeIntervalSinceNow
        wakeup = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(delay > 0 ? delay : 30)) } catch { return }
            self?.runDue(at: Date())
        }
    }

    func runDue(at now: Date) {
        guard options.enabled, let onRoutine else { return }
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
        scheduleRoutine()
    }

    func stopAll() {
        wakeup?.cancel()
        for chat in sessions { chat.stop() }
    }
}
