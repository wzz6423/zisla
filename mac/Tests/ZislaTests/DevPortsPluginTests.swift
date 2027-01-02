import AppKit
import Foundation
import os
import SwiftUI
import Testing
import ZislaCore
import ZislaKit

@testable import Zisla

struct DevPortsPluginTests {
    @Test
    func directorySearchAndGatingRespectDefaultOffState() throws {
        let item = try #require(BuiltInOfficialPlugin.all.first { $0.id == DevPortsPlugin.id })
        let official = PluginDirectoryResults(
            catalog: nil,
            installed: [],
            builtInOfficial: BuiltInOfficialPlugin.all,
            filter: .official,
            query: "plugin:\(DevPortsPlugin.id)",
            locale: AppLanguage.english.locale
        )
        #expect(official.builtInOfficial == [item])

        let thirdParty = PluginDirectoryResults(
            catalog: nil,
            installed: [],
            builtInOfficial: BuiltInOfficialPlugin.all,
            filter: .thirdParty,
            query: "Dev Ports",
            locale: AppLanguage.english.locale
        )
        #expect(thirdParty.builtInOfficial.isEmpty)

        var settings = FeatureSettings.default
        #expect(!settings.devPortsEnabled)
        #expect(!SettingsSection.devPorts.isVisible(settings: settings, enabledPlugins: []))
        #expect(SettingsSection.devPorts.isVisible(settings: settings, enabledPlugins: [.devPorts]))
        #expect(!IslandModule.enabledOrder(settings, enabledPlugins: []).contains(.devPorts))
        #expect(IslandModule.enabledOrder(settings, enabledPlugins: [.devPorts]).last == .devPorts)
        #expect(IslandModule.devPorts.allowsIslandKeyboardFocus)
        #expect(IslandModule.devPorts.layout == .system)

        settings.moduleOrder = [.dashboard, .devPorts, .shelf, .devPorts]
        let saved = IslandModuleOrder.includingPlugins(settings.moduleOrder, enabledPlugins: [.devPorts])
        #expect(saved.prefix(3) == [.dashboard, .devPorts, .shelf])

        let disabledSearch = SettingsSearchIndex.results(
            for: "Dev Ports",
            settings: .default,
            locale: AppLanguage.english.locale,
            displayCount: 1,
            enabledPlugins: []
        )
        #expect(disabledSearch.contains { $0.section == .plugins && $0.title == DevPortsPlugin.titleKey })

        let enabledSearch = SettingsSearchIndex.results(
            for: "Port Range",
            settings: .default,
            locale: AppLanguage.english.locale,
            displayCount: 1,
            enabledPlugins: [.devPorts]
        )
        #expect(enabledSearch.contains { $0.section == .devPorts && $0.title == "端口范围" })

        let removedZhSearch = SettingsSearchIndex.results(
            for: "刷新间隔",
            settings: .default,
            locale: Locale(identifier: "zh-Hans"),
            displayCount: 1,
            enabledPlugins: [.devPorts]
        )
        #expect(!removedZhSearch.contains { $0.section == .devPorts })

        let removedEnSearch = SettingsSearchIndex.results(
            for: "Refresh Interval",
            settings: .default,
            locale: AppLanguage.english.locale,
            displayCount: 1,
            enabledPlugins: [.devPorts]
        )
        #expect(!removedEnSearch.contains { $0.section == .devPorts })

        let disabledCommands = CommandPaletteCatalog.commands(
            settings: .default,
            locale: AppLanguage.english.locale,
            enabledPlugins: []
        )
        #expect(!disabledCommands.contains { $0.action == .module(.devPorts) })

        let enabledCommands = CommandPaletteCatalog.commands(
            settings: .default,
            locale: AppLanguage.english.locale,
            enabledPlugins: [.devPorts]
        )
        #expect(enabledCommands.contains { $0.action == .module(.devPorts) })
    }

    @Test
    @MainActor
    func pluginScansOnlyWhenEnabledAndClearsBadgeOnDisable() async throws {
        let suiteName = "dev.zisla.tests.dev-ports.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = FeatureSettingsStore(defaults: defaults)
        let notices = SideNoticeQueue()
        defer { notices.removeAll() }

        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("zisla-dev-ports-plugin-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }

        let scanCount = OSAllocatedUnfairLock(initialState: 0)
        let activeSockets = OSAllocatedUnfairLock(initialState: [
            RawListeningSocket(pid: 4242, uid: 501, commandName: "node", port: 3000, endpoints: ["127.0.0.1"]),
            RawListeningSocket(pid: 4243, uid: 501, commandName: "python3", port: 8000, endpoints: ["*"]),
        ])
        let scanner = DevPortsScanner(
            currentUID: 501,
            listSockets: {
                scanCount.withLock { $0 += 1 }
                return activeSockets.withLock { $0 }
            },
            resolveWorkingDirectory: { pid in pid == 4242 ? folder.path : nil },
            resolveCommandLine: { pid in pid == 4242 ? "node /.bin/vite" : nil }
        )

        var opened: [URL] = []
        var copied: [String] = []
        var revealed: [URL] = []
        let terminated = OSAllocatedUnfairLock(initialState: [pid_t]())
        let listeningChecks = OSAllocatedUnfairLock(initialState: 0)
        let pollSleeps = OSAllocatedUnfairLock(initialState: 0)
        let guardService = DevPortTerminationGuard(
            currentUID: 501,
            ownPID: 9999,
            listeningPIDs: { _ in
                let attempt = listeningChecks.withLock { value -> Int in
                    value += 1
                    return value
                }
                // Keep PID 4242 listening for the initial guard check and first two post-SIGTERM polls.
                return attempt <= 3 ? [4242] : []
            },
            processIdentity: { pid in
                DevPortProcessIdentity(
                    pid: pid,
                    realUID: 501,
                    effectiveUID: 501,
                    savedUID: 501,
                    startedAtSeconds: 1_800_000_000,
                    startedAtMicroseconds: 1,
                    executablePath: "/opt/homebrew/bin/node"
                )
            },
            sendTermination: { pid in
                terminated.withLock { $0.append(pid) }
                activeSockets.withLock { $0.removeAll { $0.pid == pid } }
                return true
            }
        )

        let plugin = DevPortsPlugin(
            settingsStore: store,
            notices: notices,
            scanner: scanner,
            terminationGuard: guardService,
            openURL: { opened.append($0) },
            copyString: { copied.append($0) },
            revealURL: { revealed.append($0) },
            sleeper: { duration in
                if duration == .milliseconds(100) {
                    pollSleeps.withLock { $0 += 1 }
                    return
                }
                try await Task.sleep(for: .seconds(60))
            }
        )

        plugin.refresh()
        #expect(scanCount.withLock { $0 } == 0)
        #expect(notices.left.isEmpty)

        store.settings.devPortsSettings.showCollapsedBadge = true
        plugin.isEnabled = true
        await waitUntil { !plugin.isScanning && plugin.entries.count == 2 }
        #expect(scanCount.withLock { $0 } >= 1)
        #expect(notices.left.first?.id == "\(DevPortsScanner.noticeIDPrefix)left")
        #expect(notices.left.first?.detail == "2")

        let viteEntry = try #require(plugin.filteredEntries.first { $0.port == 3000 })
        #expect(viteEntry.hasValidWorkingDirectory)
        plugin.openInBrowser(viteEntry)
        plugin.copyURL(viteEntry)
        plugin.revealProjectFolder(viteEntry)
        #expect(opened == [URL(string: "http://127.0.0.1:3000")!])
        #expect(copied == ["http://127.0.0.1:3000"])
        #expect(revealed == [folder.standardizedFileURL])

        let scansBeforeStop = scanCount.withLock { $0 }
        let stopResult = await plugin.stopProcess(viteEntry)
        #expect(stopResult == .terminated)
        #expect(terminated.withLock { $0 } == [4242])
        #expect(pollSleeps.withLock { $0 } == 2)
        await waitUntil { scanCount.withLock { $0 } > scansBeforeStop }

        plugin.ignorePort(8000)
        #expect(plugin.filteredEntries.isEmpty)
        plugin.unignorePort(8000)
        plugin.updatePortRange(minPort: 7000, maxPort: 9000)
        #expect(plugin.filteredEntries.map(\.port) == [8000])

        plugin.isEnabled = false
        #expect(plugin.entries.isEmpty)
        #expect(plugin.lastScanError == nil)
        #expect(notices.left.isEmpty)
        #expect(notices.right.isEmpty)
    }

    @Test
    @MainActor
    func copyURLAndStopProcessRouteFeedbackThroughTransientNotice() async throws {
        let suiteName = "dev.zisla.tests.dev-ports-transient-notice.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = FeatureSettingsStore(defaults: defaults)
        store.settings.devPortsEnabled = true
        let notices = SideNoticeQueue()
        defer { notices.removeAll() }

        var transientMessages: [String] = []
        var copied: [String] = []
        let listening = OSAllocatedUnfairLock(initialState: true)
        let guardService = DevPortTerminationGuard(
            currentUID: 501,
            ownPID: 9999,
            listeningPIDs: { port in (port == 3000 && listening.withLock { $0 }) ? [100] : [] },
            processIdentity: { pid in
                DevPortProcessIdentity(
                    pid: pid,
                    realUID: 501,
                    effectiveUID: 501,
                    savedUID: 501,
                    startedAtSeconds: 1_800_000_000,
                    startedAtMicroseconds: 1,
                    executablePath: "/opt/homebrew/bin/node"
                )
            },
            sendTermination: { _ in
                listening.withLock { $0 = false }
                return true
            }
        )

        let plugin = DevPortsPlugin(
            settingsStore: store,
            notices: notices,
            scanner: DevPortsScanner(currentUID: 501, listSockets: { [] }),
            terminationGuard: guardService,
            copyString: { copied.append($0) },
            onTransientMessage: { transientMessages.append($0) },
            sleeper: { _ in try await Task.sleep(for: .seconds(60)) }
        )

        let first = DevPortEntry(
            pid: 100, uid: 501, commandName: "node", port: 3000,
            bindAddress: "127.0.0.1", endpoints: ["127.0.0.1"], runtimeHint: .node, isSystemPort: false
        )
        let second = DevPortEntry(
            pid: 101, uid: 501, commandName: "node", port: 5173,
            bindAddress: "::1", endpoints: ["[::1]"], runtimeHint: .vite, isSystemPort: false
        )

        plugin.copyURL(first)
        plugin.copyURL(second)
        #expect(copied == ["http://127.0.0.1:3000", "http://[::1]:5173"])
        #expect(transientMessages.count == 2)
        #expect(transientMessages[0].contains("http://127.0.0.1:3000"))
        #expect(transientMessages[1].contains("http://[::1]:5173"))

        let terminated = await plugin.stopProcess(first)
        #expect(terminated == .terminated)
        #expect(transientMessages.count == 3)
        #expect(transientMessages[2].contains("node"))
        #expect(transientMessages[2].contains("100"))

        let rejected = await plugin.stopProcess(second)
        #expect(rejected == .rejected(.portChanged))
        #expect(transientMessages.count == 4)
        #expect(transientMessages[3] == AppLocalization.string(
            DevPortsPlugin.rejectionMessageKey(for: .portChanged),
            locale: AppLocalization.currentLanguage.locale
        ))

        plugin.isEnabled = false
        plugin.copyURL(first)
        #expect(copied.count == 2)
        #expect(transientMessages.count == 4)
    }

    @Test
    @MainActor
    func stopProcessAbortsPollingWhenPluginIsDisabled() async throws {
        let suiteName = "dev.zisla.tests.dev-ports-stop-cancel.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = FeatureSettingsStore(defaults: defaults)
        store.settings.devPortsEnabled = true
        let notices = SideNoticeQueue()
        defer { notices.removeAll() }

        let scanCount = OSAllocatedUnfairLock(initialState: 0)
        let pollStarted = OSAllocatedUnfairLock(initialState: [CheckedContinuation<Void, Never>]())
        let guardService = DevPortTerminationGuard(
            currentUID: 501,
            ownPID: 9999,
            listeningPIDs: { _ in [4242] },
            processIdentity: { pid in
                DevPortProcessIdentity(
                    pid: pid, realUID: 501, effectiveUID: 501, savedUID: 501,
                    startedAtSeconds: 1_800_000_000, startedAtMicroseconds: 1,
                    executablePath: "/opt/homebrew/bin/node"
                )
            },
            sendTermination: { _ in true }
        )

        let plugin = DevPortsPlugin(
            settingsStore: store,
            notices: notices,
            scanner: DevPortsScanner(
                currentUID: 501,
                listSockets: {
                    scanCount.withLock { $0 += 1 }
                    return []
                }
            ),
            terminationGuard: guardService,
            sleeper: { duration in
                if duration == .milliseconds(100) {
                    await withCheckedContinuation { continuation in
                        pollStarted.withLock { $0.append(continuation) }
                    }
                    return
                }
                try await Task.sleep(for: .seconds(60))
            }
        )

        let entry = DevPortEntry(
            pid: 4242, uid: 501, commandName: "node", port: 3000,
            bindAddress: "127.0.0.1", endpoints: ["127.0.0.1"], runtimeHint: .node, isSystemPort: false
        )
        let stopTask = Task { await plugin.stopProcess(entry) }
        await waitUntil { pollStarted.withLock { $0.count } == 1 }
        plugin.isEnabled = false
        pollStarted.withLock { $0.removeFirst() }.resume()
        let result = await stopTask.value
        #expect(result == .terminated)
        #expect(scanCount.withLock { $0 } == 0)
    }

    @Test
    @MainActor
    func stopProcessRejectsWithoutSendingSignalWhenPluginIsDisabled() async throws {
        let suiteName = "dev.zisla.tests.dev-ports-stop-disabled.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = FeatureSettingsStore(defaults: defaults)
        store.settings.devPortsEnabled = false
        let notices = SideNoticeQueue()
        defer { notices.removeAll() }

        let signalCalls = OSAllocatedUnfairLock(initialState: 0)
        let guardService = DevPortTerminationGuard(
            currentUID: 501,
            ownPID: 9999,
            listeningPIDs: { _ in [4242] },
            processIdentity: { pid in
                DevPortProcessIdentity(
                    pid: pid, realUID: 501, effectiveUID: 501, savedUID: 501,
                    startedAtSeconds: 1_800_000_000, startedAtMicroseconds: 1,
                    executablePath: "/opt/homebrew/bin/node"
                )
            },
            sendTermination: { _ in
                signalCalls.withLock { $0 += 1 }
                return true
            }
        )

        let plugin = DevPortsPlugin(
            settingsStore: store,
            notices: notices,
            scanner: DevPortsScanner(currentUID: 501, listSockets: { [] }),
            terminationGuard: guardService
        )
        let entry = DevPortEntry(
            pid: 4242, uid: 501, commandName: "node", port: 3000,
            bindAddress: "127.0.0.1", endpoints: ["127.0.0.1"], runtimeHint: .node, isSystemPort: false
        )

        let result = await plugin.stopProcess(entry)
        #expect(result == .rejected(.signalFailed))
        #expect(signalCalls.withLock { $0 } == 0)
    }

    @Test
    @MainActor
    func localPluginManifestCannotOverrideOfficialDevPortsID() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("zisla-local-dev-ports-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let manifest = #"{"schemaVersion":1,"id":"\#(DevPortsPlugin.id)","version":"1.0.0","title":"Fake","message":"Nope"}"#
        try Data(manifest.utf8).write(to: root.appendingPathComponent("plugin.json"))

        let library = PluginLibrary(directory: root)
        await #expect(throws: LocalPluginError.duplicate) {
            try await library.install(from: root)
        }
    }

    @Test
    @MainActor
    func fixedRefreshIntervalPollsEveryFifteenSeconds() async throws {
        let suiteName = "dev.zisla.tests.dev-ports-refresh.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = FeatureSettingsStore(defaults: defaults)
        let notices = SideNoticeQueue()
        defer { notices.removeAll() }

        let scanCount = OSAllocatedUnfairLock(initialState: 0)
        let sleepDurations = OSAllocatedUnfairLock(initialState: [Duration]())
        let sleepGates = OSAllocatedUnfairLock(initialState: [CheckedContinuation<Void, Never>]())
        let plugin = DevPortsPlugin(
            settingsStore: store,
            notices: notices,
            scanner: DevPortsScanner(
                currentUID: 501,
                listSockets: {
                    scanCount.withLock { $0 += 1 }
                    return []
                }
            ),
            sleeper: { duration in
                sleepDurations.withLock { $0.append(duration) }
                await withCheckedContinuation { continuation in
                    sleepGates.withLock { $0.append(continuation) }
                }
            }
        )

        plugin.isEnabled = true
        plugin.moduleDidAppear()
        await waitUntil { sleepGates.withLock { $0.count } == 1 && !plugin.isScanning }
        #expect(sleepDurations.withLock { $0 } == [.seconds(15)])
        let scansBeforeTick = scanCount.withLock { $0 }

        sleepGates.withLock { $0.removeFirst() }.resume()
        await waitUntil { scanCount.withLock { $0 } > scansBeforeTick && sleepGates.withLock { $0.count } == 1 }
        #expect(sleepDurations.withLock { $0 } == [.seconds(15), .seconds(15)])

        plugin.moduleDidDisappear()
        plugin.isEnabled = false
        for gate in sleepGates.withLock({ let copy = $0; $0.removeAll(); return copy }) {
            gate.resume()
        }
    }

    @Test
    @MainActor
    func devPortsModuleViewPreventsHorizontalScrollingWithLongEntries() async throws {
        _ = NSApplication.shared
        let suiteName = "dev.zisla.tests.dev-ports-layout.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("zisla-dev-ports-long-\(UUID().uuidString)")
        let deepComponent = String(repeating: "a", count: 180)
        let longDir = folder.appendingPathComponent(deepComponent)
        try FileManager.default.createDirectory(at: longDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }

        let store = FeatureSettingsStore(defaults: defaults)
        store.settings.devPortsEnabled = true
        let notices = SideNoticeQueue()
        defer { notices.removeAll() }

        let longCommand = String(repeating: "very-long-dev-server-command-", count: 7).prefix(180)
        let sockets = (0..<30).map { index in
            RawListeningSocket(
                pid: pid_t(45600 + index),
                uid: 501,
                commandName: index == 0 ? String(longCommand) : "node",
                port: 14000 + index,
                endpoints: ["127.0.0.1"]
            )
        }
        let plugin = DevPortsPlugin(
            settingsStore: store,
            notices: notices,
            scanner: DevPortsScanner(
                currentUID: 501,
                listSockets: { sockets },
                resolveWorkingDirectory: { _ in longDir.path },
                resolveCommandLine: { _ in "node \(longCommand)" }
            ),
            sleeper: { _ in try await Task.sleep(for: .seconds(60)) }
        )
        plugin.refresh()
        await waitUntil { !plugin.isScanning && plugin.entries.count == 30 }

        let host = NSHostingView(rootView: DevPortsModuleView(plugin: plugin)
            .frame(width: 460, height: 300))
        host.sizingOptions = []
        let window = NSWindow(
            contentRect: CGRect(x: -100_000, y: -100_000, width: 460, height: 300),
            styleMask: .borderless,
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.contentView = host
        defer {
            plugin.shutdown()
            window.contentView = nil
            window.close()
        }

        var foundScrollView: NSScrollView?
        for _ in 0..<20 {
            host.layoutSubtreeIfNeeded()
            foundScrollView = Self.descendants(in: host).compactMap { $0 as? NSScrollView }.first
            if let foundScrollView {
                foundScrollView.tile()
                if foundScrollView.documentView != nil, foundScrollView.contentView.bounds.width > 0 {
                    break
                }
            }
            await withCheckedContinuation { continuation in
                DispatchQueue.main.async { continuation.resume() }
            }
        }

        let scrollView = try #require(foundScrollView)
        let documentView = try #require(scrollView.documentView)
        #expect(!scrollView.hasHorizontalScroller, "Harbor port list must never show a horizontal scrollbar")
        #expect(
            scrollView.horizontalScrollElasticity == .none,
            "Harbor port list must disable horizontal scroll elasticity (actual: \(scrollView.horizontalScrollElasticity.rawValue))"
        )
        #expect(
            documentView.frame.width <= scrollView.contentView.bounds.width + 1,
            "Document width (\(documentView.frame.width)) exceeded viewport width (\(scrollView.contentView.bounds.width))"
        )
        #expect(documentView.frame.height > scrollView.contentView.bounds.height, "30 entries must overflow vertically")
        #expect(!window.isVisible)
    }

    @Test
    @MainActor
    func devPortsSettingsViewWrapsIgnoredPortsWithoutHorizontalScrollView() async throws {
        _ = NSApplication.shared
        let suiteName = "dev.zisla.tests.dev-ports-settings-layout.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = FeatureSettingsStore(defaults: defaults)
        store.settings.devPortsEnabled = true
        store.settings.devPortsSettings.ignoredPorts = Array(14001...14020)
        let notices = SideNoticeQueue()
        defer { notices.removeAll() }

        let plugin = DevPortsPlugin(
            settingsStore: store,
            notices: notices,
            scanner: DevPortsScanner(currentUID: 501, listSockets: { [] }),
            sleeper: { _ in try await Task.sleep(for: .seconds(60)) }
        )
        let host = NSHostingView(rootView: DevPortsSettingsView(plugin: plugin, settingsStore: store)
            .frame(width: 420))
        host.sizingOptions = []
        let window = NSWindow(
            contentRect: CGRect(x: -100_000, y: -100_000, width: 420, height: 420),
            styleMask: .borderless,
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.contentView = host
        defer {
            plugin.shutdown()
            window.contentView = nil
            window.close()
        }

        for _ in 0..<12 {
            host.layoutSubtreeIfNeeded()
            await withCheckedContinuation { continuation in
                DispatchQueue.main.async { continuation.resume() }
            }
        }

        let scrollViews = Self.descendants(in: host).compactMap { $0 as? NSScrollView }
        #expect(scrollViews.isEmpty, "Ignored ports must wrap using Flow Layout instead of a horizontal ScrollView")
        #expect(!window.isVisible)
    }

    @Test
    func everyLanguageTranslatesDevPortsKeysWithMatchingPlaceholders() throws {
        let keys = try Self.devPortsLocalizationKeys()
        #expect(keys.count == 39, "Expected 39 Harbor localization keys, got \(keys.count)")
        #expect(AppLanguage.allCases.count == 17)

        for language in AppLanguage.allCases {
            let table = try #require(
                Self.stringsTable(for: language),
                "Unable to parse Localizable.strings for \(language.rawValue)"
            )
            for removedKey in ["刷新间隔", "仅手动刷新", "每 %ld 秒"] {
                #expect(table[removedKey] == nil, "\(language.rawValue) still contains removed key '\(removedKey)'")
            }
            for key in keys {
                let value = try #require(table[key], "\(language.rawValue) missing '\(key)'")
                #expect(!value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                #expect(
                    Self.placeholders(in: value) == Self.placeholders(in: key),
                    "\(language.rawValue) placeholder mismatch for '\(key)': \(value)"
                )
            }
        }

        #expect(DevPortsPlugin.titleKey == "Harbor")
        #expect(IslandModuleOrder.devPorts.title == "Harbor")
        #expect(AppLocalization.string("Harbor", locale: Locale(identifier: "en")) == "Harbor")
        #expect(AppLocalization.string("Harbor", locale: Locale(identifier: "ar")) == "Harbor")
        #expect(AppLocalization.string("Harbor", locale: Locale(identifier: "ja")) == "Harbor")
        #expect(AppLocalization.string("Harbor", locale: Locale(identifier: "zh-Hans")) == "Harbor")
        #expect(AppLocalization.string("Harbor", locale: Locale(identifier: "zh-Hant")) == "Harbor")
        #expect(AppLocalization.format("Harbor %ld", locale: Locale(identifier: "en"), [3]) == "Harbor 3")
        #expect(AppLocalization.format("Harbor %ld", locale: Locale(identifier: "zh-Hans"), [3]) == "Harbor 3")
    }

    @Test
    func portAndPIDFormattingOmitsGroupingSeparatorsAcrossLocales() {
        for identifier in ["zh-Hans", "en", "de"] {
            let locale = Locale(identifier: identifier)
            let confirm = AppLocalization.format(
                "确定要向端口 %@ 上的 %@ (PID %@) 发送停止信号吗？",
                locale: locale,
                [String(14013), "node", String(45693)]
            )
            #expect(confirm.contains("14013"), "\(identifier): \(confirm)")
            #expect(confirm.contains("45693"), "\(identifier): \(confirm)")
            #expect(!confirm.contains("14,013") && !confirm.contains("14.013"), "\(identifier): \(confirm)")
            #expect(!confirm.contains("45,693") && !confirm.contains("45.693"), "\(identifier): \(confirm)")

            let stopped = AppLocalization.format(
                "已发送停止信号给 %@ (PID %@)",
                locale: locale,
                ["node", String(45693)]
            )
            #expect(stopped.contains("45693"), "\(identifier): \(stopped)")
            #expect(!stopped.contains("45,693") && !stopped.contains("45.693"), "\(identifier): \(stopped)")

            let remove = AppLocalization.format("移除端口 %@", locale: locale, [String(14013)])
            #expect(remove.contains("14013"), "\(identifier): \(remove)")
            #expect(!remove.contains("14,013") && !remove.contains("14.013"), "\(identifier): \(remove)")
        }
    }

    @Test
    func searchKeywordsAndCommandPaletteAliasesFindHarbor() throws {
        let entry = try #require(BuiltInOfficialPlugin.all.first { $0.id == DevPortsPlugin.id })
        for query in ["Harbor", "Dev Ports", "本地端口", "端口", "localhost", "server"] {
            let results = PluginDirectoryResults(
                catalog: nil,
                installed: [],
                builtInOfficial: BuiltInOfficialPlugin.all,
                filter: .official,
                query: query,
                locale: AppLanguage.english.locale
            )
            #expect(results.builtInOfficial == [entry], "PluginDirectory missed '\(query)'")
        }

        let commands = CommandPaletteCatalog.commands(
            settings: .default,
            locale: AppLanguage.english.locale,
            enabledPlugins: [.devPorts]
        )
        let command = try #require(commands.first { $0.action == .module(.devPorts) })
        #expect(command.title == "Harbor")
        for alias in ["harbor", "dev ports", "localhost", "server", "端口", "本地端口"] {
            #expect(command.aliases.contains(alias), "CommandPalette missing alias '\(alias)'")
        }
    }

    private static let indirectKeys = [
        "Harbor",
        "查看本机开发服务器监听端口，快速打开浏览器、定位项目目录或安全停止进程。",
        "无法扫描监听端口",
        "未检测到监听端口",
        "没有匹配的端口",
        "请输入 1 到 65535 之间的有效端口范围",
        "请输入 1 到 65535 之间的端口号",
        "已阻止停止受保护的系统进程",
        "不能停止 zisla 自身进程",
        "仅允许停止当前用户拥有的进程",
        "进程或端口状态已变化，请刷新后重试",
        "未找到目标进程",
        "无效的端口号",
        "停止进程失败",
        "Harbor %ld",
    ]

    private static let sourceFiles = [
        "Zisla/Plugins/DevPorts/DevPortsPlugin.swift",
        "Zisla/Plugins/DevPorts/DevPortsModuleView.swift",
        "Zisla/Plugins/DevPorts/DevPortsSettingsView.swift",
    ]

    private static func devPortsLocalizationKeys() throws -> [String] {
        let call = try NSRegularExpression(
            pattern: #"(?:AppLocalization\.(?:text|string|format)|AppLocalizedText)\("((?:[^"\\]|\\.)*)""#
        )
        var keys = Set(indirectKeys)
        for relative in sourceFiles {
            let source = try String(
                contentsOf: packageRootURL.appendingPathComponent("Sources/\(relative)"),
                encoding: .utf8
            )
            for match in call.matches(in: source, range: NSRange(source.startIndex..., in: source)) {
                guard let range = Range(match.range(at: 1), in: source) else { continue }
                keys.insert(String(source[range]))
            }
        }
        return keys.sorted()
    }

    private static func stringsTable(for language: AppLanguage) -> [String: String]? {
        let url = packageRootURL
            .appendingPathComponent("Resources/Localization/\(language.rawValue).lproj/Localizable.strings")
        return NSDictionary(contentsOf: url) as? [String: String]
    }

    private static func placeholders(in text: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: #"%(?:ld|@|\d*\.?\d*[fd])"#) else { return [] }
        return regex
            .matches(in: text, range: NSRange(text.startIndex..., in: text))
            .compactMap { Range($0.range, in: text).map { String(text[$0]) } }
            .sorted()
    }

    private static var packageRootURL: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    @MainActor
    private static func descendants(in view: NSView) -> [NSView] {
        view.subviews + view.subviews.flatMap(descendants(in:))
    }

    @MainActor
    private func waitUntil(_ condition: @escaping @MainActor () -> Bool) async {
        for _ in 0..<100 {
            if condition() { return }
            try? await Task.sleep(for: .milliseconds(10))
        }
    }
}
