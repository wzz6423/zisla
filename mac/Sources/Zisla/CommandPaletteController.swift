import AppKit
import Combine
import SwiftUI
import ZislaCore
import ZislaKit

@MainActor
final class CommandPaletteController: NSObject, NSWindowDelegate {
    private let settingsStore: FeatureSettingsStore
    private let languageStore: AppLanguageStore
    private let agent: AIAgentWorkspace
    private let shortcutService = AppleShortcutService()
    private let hotkey = GlobalHotkeyManager()
    private let enabledPlugins: () -> Set<SettingsSection>
    private let canPresent: () -> Bool
    private let perform: (CommandPaletteCommand.Action) -> Void
    private let feedback: (String) -> Void
    private let registrationResult: (GlobalHotkeyRegistrationResult) -> Void

    private var hotkeyConfiguration: CommandPaletteHotkey = .disabled
    private var settingsObservation: AnyCancellable?
    private var window: CommandPaletteWindow?
    private var session: CommandPaletteSession?
    private var shortcuts: [AppleShortcut]?
    private var loadTask: Task<Void, Never>?
    private var runTask: Task<Void, Never>?

    init(
        settingsStore: FeatureSettingsStore,
        languageStore: AppLanguageStore,
        agent: AIAgentWorkspace,
        enabledPlugins: @escaping () -> Set<SettingsSection>,
        canPresent: @escaping () -> Bool,
        perform: @escaping (CommandPaletteCommand.Action) -> Void,
        feedback: @escaping (String) -> Void,
        registrationResult: @escaping (GlobalHotkeyRegistrationResult) -> Void
    ) {
        self.settingsStore = settingsStore
        self.languageStore = languageStore
        self.agent = agent
        self.enabledPlugins = enabledPlugins
        self.canPresent = canPresent
        self.perform = perform
        self.feedback = feedback
        self.registrationResult = registrationResult
        super.init()

        settingsObservation = settingsStore.$settings.sink { [weak self] settings in
            self?.settingsChanged(settings)
        }
    }

    func stop() {
        settingsObservation?.cancel()
        hotkeyConfiguration = .disabled
        hotkey.unregister()
        dismiss(animated: false)
    }

    func dismiss(animated: Bool = true) {
        loadTask?.cancel()
        loadTask = nil
        runTask?.cancel()
        runTask = nil
        shortcuts = nil
        session = nil
        guard let closingWindow = window else { return }
        window = nil
        closingWindow.delegate = nil
        closingWindow.onKey = nil
        guard animated, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else {
            closingWindow.close()
            return
        }
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.14
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            closingWindow.animator().alphaValue = 0
        }, completionHandler: {
            MainActor.assumeIsolated {
                closingWindow.close()
            }
        })
    }

    func windowDidResignKey(_ notification: Notification) {
        // A selected shortcut can display its own prompts while its process is running.
        guard session?.isRunning != true else { return }
        dismiss()
    }

    private func settingsChanged(_ settings: FeatureSettings) {
        let configuration = CommandPaletteHotkey(settings: settings)
        if hotkeyConfiguration != configuration {
            hotkeyConfiguration = configuration
            hotkey.unregister()
            if case .available(let preset) = configuration {
                if GlobalHotkeyManager.isRecordingHotkeys {
                    // Register after the recorder restores the other shortcuts to detect real conflicts.
                    DispatchQueue.main.async { [weak self] in
                        guard let self, self.hotkeyConfiguration == configuration else { return }
                        self.register(preset)
                    }
                } else {
                    register(preset)
                }
            } else {
                dismiss()
            }
        }
        if let session {
            if !settings.aiProgressEnabled, session.page != .search {
                dismiss()
                return
            }
            refreshShortcuts(in: session, enabled: settings.commandPaletteAppleShortcutsEnabled)
            refreshCommands(session, settings: settings)
        }
    }

    private func register(_ preset: VoiceInputHotkeyPreset) {
        registrationResult(hotkey.register(hotkey: preset, onKeyDown: { [weak self] in
            self?.toggle()
        }, onKeyUp: {}))
    }

    private func toggle() {
        if window != nil {
            dismiss()
            return
        }
        let settings = settingsStore.settings
        guard settings.commandPaletteEnabled, canPresent(),
              let screen = WindowPlacement.screenUnderMouse() else { return }
        let frame = NSRect(x: 0, y: 0, width: min(540, screen.visibleFrame.width), height: min(380, screen.visibleFrame.height))
        let window = CommandPaletteWindow(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel],
                                          backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = true
        window.hidesOnDeactivate = false
        window.level = WindowPlacement.modalWindowLevel
        window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .ignoresCycle]
        window.delegate = self
        window.title = AppLocalization.text("命令面板")
        window.setAccessibilityLabel(window.title)

        let session = CommandPaletteSession(locale: languageStore.language.locale)
        let view = CommandPaletteView(session: session, settingsStore: settingsStore,
                                      choose: { [weak self] in self?.choose($0) },
                                      submit: { [weak self] in self?.submitPrompt() },
                                      back: { [weak self] in self?.returnToSearch() })
        let hosting = NSHostingView(rootView: AppLanguageEnvironment(languageStore: languageStore, content: view))
        hosting.sizingOptions = []
        window.contentView = hosting
        window.onKey = { [weak self] in self?.handle($0) ?? false }
        self.window = window
        self.session = session
        refreshCommands(session, settings: settings)
        WindowPlacement.center(window, on: screen)
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            window.alphaValue = 1
            window.makeKeyAndOrderFront(nil)
        } else {
            let targetFrame = window.frame
            var startFrame = targetFrame.insetBy(dx: 10, dy: 8)
            startFrame.origin.y += 6
            window.alphaValue = 0
            window.setFrame(startFrame, display: false)
            window.makeKeyAndOrderFront(nil)
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.18
                context.timingFunction = CAMediaTimingFunction(name: .easeOut)
                window.animator().alphaValue = 1
                window.animator().setFrame(targetFrame, display: true)
            }
        }
        refreshShortcuts(in: session, enabled: settings.commandPaletteAppleShortcutsEnabled)
    }

    private func availableProfiles(settings: FeatureSettings) -> [AgentAccount] {
        CommandPaletteCatalog.availableCLIProfiles(settings: settings, state: agent.store.state,
                                                   hasProfile: agent.store.hasCLIProfile(for:))
    }

    private func refreshCommands(_ session: CommandPaletteSession, settings: FeatureSettings) {
        let displayIDs = NSScreen.screens.compactMap { ScreenSnapshot(screen: $0)?.persistentID }
        session.updateCommands(CommandPaletteCatalog.commands(
            settings: settings, locale: session.locale, shortcuts: shortcuts ?? [],
            cliProfiles: availableProfiles(settings: settings), displayIDs: displayIDs,
            enabledPlugins: enabledPlugins()
        ))
    }

    private func refreshShortcuts(in session: CommandPaletteSession, enabled: Bool) {
        if enabled {
            guard shortcuts == nil, loadTask == nil else { return }
            loadShortcuts(session)
        } else if shortcuts != nil || loadTask != nil {
            loadTask?.cancel()
            loadTask = nil
            shortcuts = nil
            session.isLoadingShortcuts = false
            if session.page == .search {
                runTask?.cancel()
                runTask = nil
                session.isRunning = false
                session.error = nil
            }
        }
    }

    private func loadShortcuts(_ session: CommandPaletteSession) {
        session.isLoadingShortcuts = true
        loadTask = Task { [weak self, shortcutService] in
            do {
                let shortcuts = try await shortcutService.list()
                guard let self, self.session === session, !Task.isCancelled else { return }
                self.shortcuts = shortcuts
                self.refreshCommands(session, settings: self.settingsStore.settings)
            } catch {
                guard let self, self.session === session, !Task.isCancelled else { return }
                self.shortcuts = []
                if session.page == .search, session.error == nil {
                    session.error = error.localizedDescription
                }
            }
            self?.loadTask = nil
            session.isLoadingShortcuts = false
        }
    }

    private func choose(_ command: CommandPaletteCommand) {
        guard let session, session.page == .search, !session.isRunning, canPresent(),
              settingsStore.settings.commandPaletteEnabled, session.results.contains(command) else { return }
        session.error = nil
        switch command.action {
        case .shortcut(let shortcut):
            guard settingsStore.settings.commandPaletteAppleShortcutsEnabled else { return }
            run(in: session) { [shortcutService] in
                try await shortcutService.run(shortcut)
                return nil
            }
        case .cliProfile:
            session.prompt = ""
            session.page = .prompt(command)
        case .screenshot:
            perform(command.action)
        default:
            dismiss()
            perform(command.action)
        }
    }

    private func submitPrompt() {
        guard let session, case .prompt(let command) = session.page,
              case .cliProfile(let id) = command.action, let prompt = session.submittedPrompt,
              !session.isRunning, canPresent() else { return }
        let settings = settingsStore.settings
        guard settings.commandPaletteEnabled, availableProfiles(settings: settings).contains(where: { $0.id == id }) else {
            session.error = AppLocalization.text("此 AI CLI 登录档案已不可用")
            return
        }
        run(in: session) { [agent] in
            let response = try await agent.completeWithCLIProfile(
                accountID: id,
                systemPrompt: "Answer this question in text. Do not make changes or execute actions on the user's behalf.",
                messages: [AIOutboundMessage(role: .user, content: prompt)],
                model: ""
            )
            return .reply(title: command.title, text: response)
        }
    }

    private func run(
        in session: CommandPaletteSession,
        operation: @escaping @MainActor () async throws -> CommandPaletteSession.Page?
    ) {
        session.isRunning = true
        session.error = nil
        runTask = Task { [weak self] in
            do {
                let nextPage = try await operation()
                guard let self, self.session === session, !Task.isCancelled else { return }
                if let nextPage {
                    session.isRunning = false
                    session.prompt = ""
                    session.page = nextPage
                } else {
                    self.runTask = nil
                    self.dismiss()
                    self.feedback(AppLocalization.text("快捷指令已完成"))
                }
            } catch {
                guard self?.session === session, !Task.isCancelled else { return }
                session.isRunning = false
                session.error = error.localizedDescription
            }
        }
    }

    private func returnToSearch() {
        guard let session, !session.isRunning else { return }
        session.error = nil
        session.prompt = ""
        session.page = .search
    }

    private func handle(_ key: CommandPaletteWindow.Key) -> Bool {
        guard let session else { return false }
        if key == .escape {
            dismiss()
            return true
        }
        switch (session.page, key) {
        case (.search, .up):
            if !session.isRunning { session.moveSelection(by: -1) }
        case (.search, .down):
            if !session.isRunning { session.moveSelection(by: 1) }
        case (.search, .submit):
            if let command = session.selectedCommand { choose(command) }
        case (.prompt, .submit):
            submitPrompt()
        default:
            return false
        }
        return true
    }
}
