import AppKit
import Carbon.HIToolbox
import Testing
import ZislaCore
@testable import ZislaKit

@testable import Zisla

@MainActor
struct CommandPaletteTests {
    private let english = AppLanguage.english.locale

    @Test
    func fuzzySearchPrefersExactTitlesAndSupportsSpacingCaseAndAccents() {
        var settings = FeatureSettings.default
        settings.pdfToolsEnabled = true
        let commands = CommandPaletteCatalog.commands(settings: settings, locale: english)
        let index = CommandPaletteSearchIndex(commands, locale: english)
        #expect(index.results(matching: "  SÉTTINGS  ").first?.action == .settings)
        #expect(index.results(matching: "mrg pd").first?.action == .section(.pdfTools, .pdfOperation(.merge)))
        #expect(index.results(matching: "\n  ") == commands)
        #expect(index.results(matching: "missing-∅").isEmpty)
    }

    @Test
    func keepDisplayAwakeIsDiscoverableByChineseTextPinyinAndTranslatedAliases() {
        var settings = FeatureSettings.default
        settings.toolboxEnabled = true
        settings.volumeMixerEnabled = true
        let session = CommandPaletteSession(locale: AppLanguage.simplifiedChinese.locale)
        session.updateCommands(CommandPaletteCatalog.commands(settings: settings, locale: session.locale))

        let queries = ["亮", "baochiliangping", "bao chi liang ping", "baochi liangping", "bǎo chí liàng píng",
                       "bclp", "Keep Display Awake", "Écran allumé"]
        for query in queries {
            session.query = query
            #expect(session.selectedCommand?.action == .keepDisplayAwake, "Query: \(query)")
            #expect(session.selectedCommand?.title == "保持亮屏")
            #expect(session.results.filter { $0.action == .keepDisplayAwake }.count == 1)
        }

        settings.toolboxEnabled = false
        session.updateCommands(CommandPaletteCatalog.commands(settings: settings, locale: session.locale))
        #expect(!session.results.contains { $0.action == .keepDisplayAwake })
        #expect(session.selectedCommand?.action != .keepDisplayAwake)
        for query in ["亮度", "Bildschirmhelligkeit"] {
            session.query = query
            #expect(session.selectedCommand?.action == .module(.volumeMixer))
        }
    }

    @Test
    func translatedTitlesAndChinesePinyinFindTheExistingSettingsDestination() {
        var settings = FeatureSettings.default
        settings.pdfToolsEnabled = true
        let session = CommandPaletteSession(locale: AppLanguage.simplifiedChinese.locale)
        session.updateCommands(CommandPaletteCatalog.commands(settings: settings, locale: session.locale))

        let queries = AppLanguage.allCases.map { AppLocalization.string("合并 PDF", language: $0) } + ["hebingpdf"]
        for query in queries {
            session.query = query
            #expect(session.selectedCommand?.action == .section(.pdfTools, .pdfOperation(.merge)), "Query: \(query)")
            #expect(session.selectedCommand?.title == "合并 PDF")
        }
    }

    @Test(arguments: ["音量", "亮度", "应用音量", "麦克风", "volume", "brightness", "app volume", "microphone"])
    func volumeAliasesOnlyFindTheExistingEnabledModule(alias: String) {
        var settings = FeatureSettings.default
        settings.volumeMixerEnabled = true
        let enabled = CommandPaletteCatalog.commands(settings: settings, locale: english)
        #expect(CommandPaletteSearchIndex(enabled, locale: english).results(matching: alias)
            .contains { $0.action == .module(.volumeMixer) })

        settings.volumeMixerEnabled = false
        let disabled = CommandPaletteCatalog.commands(settings: settings, locale: english)
        #expect(!CommandPaletteSearchIndex(disabled, locale: english).results(matching: alias)
            .contains { $0.action == .module(.volumeMixer) })
    }

    @Test
    func disabledToolsStayOutOfResultsAndSwitchesExposeTheirCurrentValue() {
        var settings = FeatureSettings.default
        settings.screenshotEnabled = false
        settings.toolboxEnabled = false
        settings.pdfToolsEnabled = false
        settings.clipboardHistoryEnabled = false
        let commands = CommandPaletteCatalog.commands(settings: settings, locale: english)
        for action: CommandPaletteCommand.Action in [
            .screenshot, .section(.screenshot, nil), .teleprompter, .mirror, .keepDisplayAwake,
            .module(.toolbox), .section(.pdfTools, .pdfOperation(.merge)), .module(.clipboard),
        ] {
            #expect(!commands.contains { $0.action == action })
        }
        let alias = "Historique du presse-papiers"
        let index = CommandPaletteSearchIndex(commands, locale: english)
        #expect(index.results(matching: alias).first { $0.action == .toggle(\.clipboardHistoryEnabled) }?.detail == "Off")
        settings.clipboardHistoryEnabled = true
        let enabled = CommandPaletteCatalog.commands(settings: settings, locale: english)
        let enabledIndex = CommandPaletteSearchIndex(enabled, locale: english)
        #expect(enabledIndex.results(matching: alias).first { $0.action == .toggle(\.clipboardHistoryEnabled) }?.detail == "On")
    }

    @Test
    func appleIntegrationCanBeSwitchedWithoutChangingTheExistingSettingsRoute() throws {
        let shortcut = AppleShortcut(id: UUID(), name: "Work Calendar")
        var settings = FeatureSettings.default
        settings.commandPaletteEnabled = true
        let input = SettingsInput()
        for enabled in [false, true, false] {
            settings.commandPaletteAppleShortcutsEnabled = enabled
            let commands = CommandPaletteCatalog.commands(settings: settings, locale: english, shortcuts: [shortcut])
            #expect(commands.contains { $0.action == .shortcut(shortcut) } == enabled)
            #expect(Set(commands.map(\.action)).count == commands.count)
            let index = CommandPaletteSearchIndex(commands, locale: english)
            let results = index.results(matching: "command palette shortcut")
            let result = try #require(results.first {
                $0.action == .section(.features, .row("命令面板快捷键"))
            })
            guard case let .section(section, anchor) = result.action else {
                Issue.record("Expected a typed Settings destination")
                return
            }
            input.select(section, searchTarget: anchor)
            #expect(input.selection == .features)
            #expect(input.searchTarget == .row("命令面板快捷键"))
        }
        settings.commandPaletteEnabled = false
        #expect(!CommandPaletteCatalog.commands(settings: settings, locale: english).contains {
            $0.action == .section(.features, .row("命令面板快捷键"))
        })
    }

    @Test
    func hotkeyAllowsCommandKAndRejectsUnmodifiedKeysOrInstalledFeatureConflicts() {
        let commandK = VoiceInputHotkeyPreset(keyCode: 40, carbonModifiers: UInt32(cmdKey), keyDisplayName: "K")
        var settings = FeatureSettings.default
        #expect(CommandPaletteHotkey(settings: settings) == .disabled)
        settings.commandPaletteEnabled = true
        settings.screenshotEnabled = true
        settings.voiceInputEnabled = true
        settings.clipboardAssistantEnabled = true
        #expect(CommandPaletteHotkey(settings: settings) == .available(FeatureSettings.default.commandPaletteHotkey))
        #expect(CommandPaletteHotkey(settings: settings, candidate: commandK) == .available(commandK))
        #expect(CommandPaletteHotkey(
            settings: settings, candidate: .init(keyCode: 40, carbonModifiers: UInt32(shiftKey), keyDisplayName: "K")
        ) == .invalid)
        let option = VoiceInputModifier.leftOption
        let modifierOnly = VoiceInputHotkeyPreset(keyCode: option.keyCode, carbonModifiers: option.carbonModifier,
                                                  keyDisplayName: option.displayName, modifierSides: [option])
        #expect(CommandPaletteHotkey(settings: settings, candidate: modifierOnly) == .invalid)
        #expect(CommandPaletteHotkey(settings: settings, candidate: settings.screenshotHotkey) == .conflict("截图"))
        let editorShortcut = VoiceInputHotkeyPreset(keyCode: 15, carbonModifiers: UInt32(optionKey), keyDisplayName: "R")
        settings.screenshotStashHotkey = editorShortcut
        #expect(CommandPaletteHotkey(settings: settings, candidate: editorShortcut) == .conflict("暂存"))
        #expect(CommandPaletteHotkey(settings: settings, candidate: settings.voiceInputHotkeyPreset) == .conflict("语音输入"))
        #expect(CommandPaletteHotkey(
            settings: settings, candidate: ClipboardAssistantController.numberedActionHotkeys[0]
        ) == .conflict("快捷操作"))
    }

    @Test
    func savedShortcutsStayReservedWhileTheExistingFeaturesAreOff() {
        var settings = FeatureSettings.default
        settings.commandPaletteEnabled = true
        settings.screenshotEnabled = false
        settings.screenRecordingEnabled = false
        settings.voiceInputEnabled = false
        settings.clipboardAssistantEnabled = false
        settings.contextNotesEnabled = false
        #expect(CommandPaletteHotkey(settings: settings, candidate: settings.screenshotHotkey) == .conflict("截图"))
        #expect(CommandPaletteHotkey(
            settings: settings, candidate: settings.screenRecordingHotkey(for: .display)
        ) == .conflict("全屏录制"))
        #expect(CommandPaletteHotkey(settings: settings, candidate: settings.voiceInputHotkeyPreset) == .conflict("语音输入"))
        #expect(CommandPaletteHotkey(
            settings: settings, candidate: ClipboardAssistantController.numberedActionHotkeys[0]
        ) == .conflict("快捷操作"))
        let contextShortcut = VoiceInputHotkeyPreset(keyCode: 40, carbonModifiers: UInt32(optionKey), keyDisplayName: "K")
        settings.contextNoteHoldHotkey = contextShortcut
        #expect(CommandPaletteHotkey(settings: settings, candidate: contextShortcut) == .conflict("位置便签"))
    }

    @Test
    func listUpdatesPreserveSelectionAndSearchAndDisablingClearStaleSelection() {
        let commands = CommandPaletteCatalog.commands(settings: .default, locale: english)
        let session = CommandPaletteSession(locale: english)
        #expect(session.selectedCommand == nil)
        session.moveSelection(by: -1)
        session.updateCommands(commands)
        #expect(session.selectedCommand == commands.first)

        session.moveSelection(by: -1)
        #expect(session.selectedCommand == commands.first)
        session.moveSelection(by: commands.count)
        #expect(session.selectedCommand == commands.last)
        session.moveSelection(by: 1)
        #expect(session.selectedCommand == commands.last)
        session.updateCommands(Array(commands.reversed()))
        #expect(session.selectedCommand == commands.last)

        session.query = "settings"
        #expect(session.selectedCommand?.action == .settings)
        session.updateCommands([])
        #expect(session.selectedCommand == nil)
        session.moveSelection(by: 1)
        #expect(session.selectedCommand == nil)
    }

    @Test
    func clearingSearchRestoresInitialResultsAndSelection() {
        let commands = CommandPaletteCatalog.commands(settings: .default, locale: english)
        let session = CommandPaletteSession(locale: english)
        session.updateCommands(commands)
        let initialResults = session.results

        for query in ["settings", "missing-∅", " "] {
            session.query = query
            session.moveSelection(by: 1)
            session.query = ""
            #expect(session.results == initialResults)
            #expect(session.selectedCommand == initialResults.first)
        }
    }

    @Test
    func promptNeedsTextAndAcceptsTheFullLimitAfterTrimming() {
        let session = CommandPaletteSession(locale: english)
        session.prompt = " \n "
        #expect(session.submittedPrompt == nil)
        let boundary = String(repeating: "ა", count: CommandPaletteSession.maximumPromptLength)
        session.prompt = " \(boundary)\n"
        #expect(session.submittedPrompt == boundary)
        #expect(!session.isPromptTooLong)
        session.prompt = boundary + "x"
        #expect(session.submittedPrompt == nil)
        #expect(session.isPromptTooLong)
    }

    @Test
    func onlyEnabledInstalledAndImportedReadOnlyCLIProfilesAreListed() {
        let goodProfile = AgentCLIProfile(cliKind: .codex)
        let ready = AgentAccount(name: "Work profile", provider: "Codex", credentialKind: .cliProfile, cliProfile: goodProfile)
        let notImported = AgentAccount(name: "Unconfigured", provider: "Codex", credentialKind: .cliProfile, cliProfile: goodProfile)
        let disabled = AgentAccount(name: "Disabled", provider: "Codex", credentialKind: .cliProfile, cliProfile: goodProfile,
                                    isEnabled: false)
        let missingCLI = AgentAccount(name: "Not installed", provider: "Claude", credentialKind: .cliProfile,
                                      cliProfile: AgentCLIProfile(cliKind: .claude))
        let unrestricted = AgentAccount(name: "Unrestricted", provider: "OpenCode", credentialKind: .cliProfile,
                                        cliProfile: AgentCLIProfile(cliKind: .opencode))
        let api = AgentAccount(name: "API key", provider: "Codex")
        let state = AIAgentState(
            accounts: [ready, notImported, disabled, missingCLI, unrestricted, api],
            cliStatuses: [.init(kind: .codex, executablePath: "/test/codex"), .init(kind: .opencode, executablePath: "/test/opencode")]
        )
        var settings = FeatureSettings.default
        settings.aiProgressEnabled = true
        let available = CommandPaletteCatalog.availableCLIProfiles(settings: settings, state: state) { $0.id != notImported.id }
        #expect(available.map(\.id) == [ready.id])
        let commands = CommandPaletteCatalog.commands(settings: settings, locale: english, cliProfiles: available)
        let index = CommandPaletteSearchIndex(commands, locale: english)
        #expect(index.results(matching: "work codex").first?.action == .cliProfile(ready.id))
        settings.aiProgressEnabled = false
        #expect(CommandPaletteCatalog.availableCLIProfiles(settings: settings, state: state) { _ in true }.isEmpty)
        #expect(!CommandPaletteCatalog.commands(settings: settings, locale: english, cliProfiles: available)
            .contains { $0.action == .cliProfile(ready.id) })
    }

    @Test
    func escapeAndReturnReachThePaletteButRepeatsAndModifiedReturnDoNot() throws {
        _ = NSApplication.shared
        let window = CommandPaletteWindow(contentRect: CGRect(x: 0, y: 0, width: 320, height: 200),
                                          styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        let editor = NSTextView(frame: window.contentLayoutRect)
        window.contentView = editor
        #expect(window.canBecomeKey)
        #expect(!window.canBecomeMain)
        #expect(window.makeFirstResponder(editor))
        var keys: [CommandPaletteWindow.Key] = []
        window.onKey = { keys.append($0); return true }
        for (key, characters, modifiers, repeated): (Int, String, NSEvent.ModifierFlags, Bool) in [
            (kVK_DownArrow, "\u{F701}", [], false),
            (kVK_UpArrow, "\u{F700}", [], true),
            (kVK_Return, "\r", [.shift], false),
            (kVK_Return, "\r", [], false),
            (kVK_Return, "\r", [], true),
            (kVK_Escape, "\u{1B}", [], false),
        ] {
            let event = try #require(NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: modifiers, timestamp: 0,
                windowNumber: window.windowNumber, context: nil, characters: characters,
                charactersIgnoringModifiers: characters, isARepeat: repeated, keyCode: UInt16(key)
            ))
            window.sendEvent(event)
        }
        #expect(keys == [.down, .up, .submit, .escape])
    }

    @Test
    func rejectedRecordingStillDisplaysTheSavedShortcut() throws {
        _ = NSApplication.shared
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 320, height: 200),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        let recorder = HotkeyRecorderButton(hotkey: FeatureSettings.default.commandPaletteHotkey, locale: english)
        window.contentView = recorder
        let savedTitle = recorder.title
        recorder.onRecord = { _ in }
        let click = try #require(NSEvent.mouseEvent(
            with: .leftMouseDown, location: .zero, modifierFlags: [], timestamp: 0,
            windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1
        ))
        let key = try #require(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
            windowNumber: window.windowNumber, context: nil, characters: "k", charactersIgnoringModifiers: "k",
            isARepeat: false, keyCode: UInt16(kVK_ANSI_K)
        ))

        recorder.mouseDown(with: click)
        defer { recorder.stopRecording() }
        #expect(recorder.isRecording)
        recorder.keyDown(with: key)
        #expect(recorder.hotkey == FeatureSettings.default.commandPaletteHotkey)
        #expect(recorder.title == savedTitle)
        #expect(!recorder.isRecording)
    }
}
