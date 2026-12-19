import AppKit
import Combine
import SwiftUI
import ZislaCore
import ZislaKit

struct GlideOptions: Codable, Equatable {
    enum Speed: String, Codable, CaseIterable {
        case deliberate, balanced, fast

        var title: String {
            switch self {
            case .deliberate: "慢速"
            case .balanced: "均衡"
            case .fast: "快速"
            }
        }

        var delay: Duration {
            switch self {
            case .deliberate: .milliseconds(900)
            case .balanced: .milliseconds(400)
            case .fast: .milliseconds(120)
            }
        }
    }

    var enabled = false
    var hotkey = VoiceInputHotkeyPreset.controlSpace
    var model: AIModelConfigurationReference?
    var speed = Speed.balanced
    var instructions = ""
}

@MainActor
final class GlidePlugin: ObservableObject {
    nonisolated static let id = "dev.wzz.zisla.desktop-assistant"
    nonisolated static let name = "Glide"
    let store: AIAgentStore
    private let language: AppLanguageStore
    private let defaults: UserDefaults

    private let hotkey = GlobalHotkeyManager()
    private lazy var marker = GlideMarker()
    private var observers = Set<AnyCancellable>()
    private var globalMonitor: Any?
    private var localMonitor: Any?
    private var escape = GlideEscape()
    private var display: CGDirectDisplayID?
    private var locked = false
    private var utterance: Task<Void, Never>?
    let voice = VoiceInputController(transcriptOnly: true)
    var presentationPoint: CGPoint?
    var hostWindow: () -> NSWindow? = { nil }
    var onReleaseFocus: () -> Void = {}
    @Published private(set) var isPresented = false
    @Published private(set) var hotkeyIssue: String?
    @Published private(set) var listening = false
    @Published var draft = ""

    lazy var session = GlideSession(
        runtime: { [weak self] in
            guard let self, options.enabled, !locked, let display, let choice = selected else { throw GlideError.model }
            return try GlideRuntime.live(display: display, choice: choice, store: store, instructions: options.instructions)
        },
        highlight: { [weak self] action in
            guard let self else { return }
            let screen = hostWindow()?.screen
                ?? NSScreen.screens.first { ScreenshotCaptureService.displayID(for: $0) == self.display }
            marker.show(action, on: screen)
        }
    )

    @Published var options: GlideOptions {
        didSet {
            defaults.set(try? JSONEncoder().encode(options), forKey: Self.id)
            if options.enabled != oldValue.enabled || options.hotkey != oldValue.hotkey { registerShortcut() }
            if !options.enabled || options.model != oldValue.model { close() }
            session.speed = options.speed
        }
    }

    init(store: AIAgentStore, language: AppLanguageStore, defaults: UserDefaults = .standard) {
        self.store = store
        self.language = language
        self.defaults = defaults
        options = defaults.data(forKey: Self.id).flatMap { try? JSONDecoder().decode(GlideOptions.self, from: $0) } ?? GlideOptions()
    }

    struct Choice: Identifiable, Equatable {
        let id: AIModelConfigurationReference
        let model: String
        let baseURL: String

        var title: String {
            let host = URL(string: baseURL)?.host ?? ""
            return model + " · " + host
        }

        static func available(in state: AIAgentState, source: AIModelConfigurationSource? = nil) -> [Choice] {
            let local = source == .channel ? [] : state.localModels.compactMap { config -> Choice? in
                guard config.isEnabled, config.endpoint.isEnabled, !config.modelName.isEmpty else { return nil }
                return Choice(id: .local(config.id), model: config.modelName, baseURL: config.endpoint.baseURL)
            }
            let channels = source == .local ? [] : state.channels.compactMap { channel -> Choice? in
                guard channel.isEnabled, !channel.defaultModel.isEmpty,
                      let group = channel.endpointGroups.first, group.isEnabled,
                      let url = group.baseURLs.first, let accountID = group.accountIDs.first,
                      let account = state.accounts.first(where: { $0.id == accountID }),
                      account.credentialKind == .apiKey, account.isEligible() else { return nil }
                return Choice(id: .channel(channel.id), model: channel.defaultModel, baseURL: url)
            }
            return local + channels
        }
    }

    var selected: Choice? {
        Choice.available(in: store.state).first { $0.id == options.model }
    }

    func start() {
        session.speed = options.speed
        registerShortcut()
        store.$state.map { Choice.available(in: $0) }.removeDuplicates().sink { [weak self] choices in
            guard let self, let selected, !choices.contains(selected) else { return }
            close()
        }.store(in: &observers)
        voice.$transcript.removeDuplicates().sink { [weak self] text in
            self?.heard(text)
        }.store(in: &observers)
        voice.$errorDescription.compactMap { $0 }.sink { [weak self] _ in
            self?.mute()
        }.store(in: &observers)
        NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.willSleepNotification)
            .merge(with: NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification))
            .sink { [weak self] _ in self?.close() }
            .store(in: &observers)
    }

    func shutdown() {
        close()
        hotkey.unregister()
        observers.removeAll()
    }

    func setScreenLocked(_ value: Bool) {
        locked = value
        if value { close() }
    }

    private func registerShortcut() {
        hotkey.unregister()
        hotkeyIssue = nil
        guard options.enabled else { return }
        let key = options.hotkey
        guard !GlobalHotkeyManager.isSystemShortcut(key) else {
            hotkeyIssue = AppLocalization.text("%@快捷键与系统或其他应用冲突，未能启用", Self.name)
            return
        }
        switch hotkey.register(hotkey: key, onKeyDown: { [weak self] in
            self?.toggle()
        }, onKeyUp: {}) {
        case .registered:
            break
        case .inputMonitoringPermissionRequired:
            hotkeyIssue = AppLocalization.text("%@快捷键需要输入监控权限", Self.name)
        case .registrationFailed:
            hotkeyIssue = AppLocalization.text("%@快捷键与系统或其他应用冲突，未能启用", Self.name)
        }
    }

    func reveal() {
        guard options.enabled, !locked else { return }
        if display == nil {
            guard let screen = WindowPlacement.screenUnderMouse(),
                  let id = ScreenshotCaptureService.displayID(for: screen) else { return }
            display = id
            presentationPoint = NSEvent.mouseLocation
            monitorInput()
        }
        isPresented = true
    }

    func toggle() {
        guard options.enabled, !locked else { return }
        if isPresented {
            minimize()
            return
        }
        reveal()
    }

    func minimize() {
        if session.phase == .idle {
            close()
        } else {
            isPresented = false
        }
    }

    func close() {
        stop()
        if let globalMonitor { NSEvent.removeMonitor(globalMonitor) }
        if let localMonitor { NSEvent.removeMonitor(localMonitor) }
        globalMonitor = nil
        localMonitor = nil
        escape = GlideEscape()
        isPresented = false
        presentationPoint = nil
        display = nil
    }

    func stop() {
        mute()
        draft = ""
        session.stop()
    }

    func send() {
        guard selected != nil, !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        let text = draft
        draft = ""
        onReleaseFocus()
        session.submit(text)
    }

    func toggleVoice() {
        if listening {
            mute()
        } else if selected != nil {
            listening = true
            voice.start()
        }
    }

    private func mute() {
        utterance?.cancel()
        utterance = nil
        listening = false
        voice.cancel()
    }

    private func heard(_ text: String) {
        guard listening, !text.isEmpty else { return }
        session.pause()
        utterance?.cancel()
        utterance = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(650)) } catch { return }
            guard let self, listening else { return }
            voice.cancel()
            draft = text
            send()
            voice.start()
        }
    }

    private func monitorInput() {
        let mask: NSEvent.EventTypeMask = [.keyDown, .mouseMoved, .leftMouseDown, .rightMouseDown, .scrollWheel]
        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: mask) { [weak self] event in
            self?.handle(event)
        }
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: mask) { [weak self] event in
            self?.handle(event)
            return event
        }
    }

    private func handle(_ event: NSEvent) {
        guard event.cgEvent?.getIntegerValueField(.eventSourceUserData) != GlideInput.tag else { return }
        let isInsideIsland = event.window != nil && event.window === hostWindow()
        if event.type == .keyDown, event.keyCode == 53 {
            if escape.press(at: event.timestamp, repeating: event.isARepeat) { stop() }
        } else if !isInsideIsland || event.type == .keyDown {
            session.pause()
        }
        if session.phase == .paused, !isPresented { isPresented = true }
    }
}

extension GlideRuntime {
    static func live(display: CGDirectDisplayID, choice: GlidePlugin.Choice, store: AIAgentStore,
                     instructions: String) throws -> Self {
        guard case let .http(endpoint, kind, model, key, effort, local, thinking) = try AppModel.voicePostProcessingTarget(
            for: choice.id, store: store, allowedProtocols: AgentChannelProtocol.allCases
        ) else { throw GlideError.model }
        let screen = GlideScreen(display: display)
        let network = URLSession(configuration: .ephemeral)
        let client = AIChatClient(session: network)
        let prompt = GlideStep.prompt + "\nUser preferences:\n" + instructions.prefix(2000)
        return Self(
            capture: screen.capture,
            plan: { messages in
                try await client.complete(endpoint: endpoint, protocolKind: kind, model: model, systemPrompt: prompt,
                                          messages: messages, apiKey: key, effort: effort, localInference: local,
                                          localThinkingEnabled: thinking).content
            },
            target: screen.target,
            perform: { try await GlideInput.perform($0, in: screen.bounds) },
            finish: {
                screen.stop()
                network.invalidateAndCancel()
            }
        )
    }
}
