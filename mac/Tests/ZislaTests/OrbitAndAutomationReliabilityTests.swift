import Foundation
import SQLite3
import Testing
import ZislaCore
import ZislaKit
import ZislaLipReading

@testable import Zisla

@MainActor
struct OrbitAndAutomationReliabilityTests {
    private static let modelA = AgentChatModel(
        reference: .channel(UUID(uuidString: "11111111-1111-1111-1111-111111111111")!, modelName: "model-a"),
        name: "model-a",
        endpoint: "https://example.test/v1",
        accountID: UUID(uuidString: "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa"),
        protocolKind: .openAICompatible
    )

    private static let modelB = AgentChatModel(
        reference: .channel(UUID(uuidString: "22222222-2222-2222-2222-222222222222")!, modelName: "model-b"),
        name: "model-b",
        endpoint: "https://example.test/v1",
        accountID: UUID(uuidString: "bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb"),
        protocolKind: .openAICompatible
    )

    @Test
    func orbitDatabasePreservesSurvivingTurnChildrenWhenFrontTurnsArePruned() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("orbit-db-shift-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let dbURL = dir.appendingPathComponent("bots.sqlite")

        let base = Date(timeIntervalSince1970: 1_800_000_000)
        let botID = UUID()
        let t0 = AgentChatSession.Turn(
            id: UUID(),
            question: "Turn 0",
            startedAt: base,
            finishedAt: base.addingTimeInterval(1),
            activities: [
                .init(id: "s0", kind: .tool, text: "zero", toolName: .currentTime, toolInput: "UTC", startedAt: base),
            ],
            answer: "A0",
            recalledMemories: [.init(id: UUID(), scope: .bot, content: "mem 0")]
        )
        let t1 = AgentChatSession.Turn(
            id: UUID(),
            question: "Turn 1",
            startedAt: base.addingTimeInterval(10),
            finishedAt: base.addingTimeInterval(11),
            activities: [
                .init(id: "s1", kind: .reasoning, text: "one", startedAt: base.addingTimeInterval(10)),
            ],
            answer: "A1",
            recalledMemories: [.init(id: UUID(), scope: .shared, content: "mem 1")]
        )
        let t2 = AgentChatSession.Turn(
            id: UUID(),
            question: "Turn 2",
            startedAt: base.addingTimeInterval(20),
            finishedAt: base.addingTimeInterval(21),
            activities: [
                .init(id: "s2", kind: .tool, text: "two", toolName: .manageMemory, toolInput: "{}", startedAt: base.addingTimeInterval(20)),
            ],
            answer: "A2",
            recalledMemories: [.init(id: UUID(), scope: .daily, content: "mem 2")]
        )

        func makeLibrary(turns: [AgentChatSession.Turn]) -> AgentChatPlugin.Library {
            let record = AgentChatSession.Record(
                id: botID,
                model: Self.modelA,
                name: "Atlas",
                bot: OrbitBot(avatar: .star, instructions: "Be helpful"),
                project: nil,
                draft: "",
                attachment: nil,
                steps: [],
                turns: turns,
                effort: nil,
                thinkingDisabled: false,
                contextLimit: nil,
                permissionMode: .askEveryTime
            )
            return AgentChatPlugin.Library(selected: botID, active: [record], archived: [], projects: [])
        }

        let db = OrbitDatabase(url: dbURL, isOrbit: true)
        try db.save(makeLibrary(turns: [t0, t1, t2]))
        // Prune from the front so T1 shifts to position 0 and T2 shifts to position 1.
        try db.save(makeLibrary(turns: [t1, t2]))

        let reloaded = try #require(try OrbitDatabase(url: dbURL, isOrbit: true).load())
        let reloadedTurns = try #require(reloaded.active.first?.turns)
        #expect(reloadedTurns.map(\.id) == [t1.id, t2.id])
        #expect(reloadedTurns[0].activities == t1.activities)
        #expect(reloadedTurns[0].recalledMemories == t1.recalledMemories)
        #expect(reloadedTurns[1].activities == t2.activities)
        #expect(reloadedTurns[1].recalledMemories == t2.recalledMemories)

        var rawDB: OpaquePointer?
        try #require(sqlite3_open_v2(dbURL.path, &rawDB, SQLITE_OPEN_READONLY, nil) == SQLITE_OK)
        defer { sqlite3_close(rawDB) }
        func countRows(_ sql: String) throws -> Int {
            var stmt: OpaquePointer?
            try #require(sqlite3_prepare_v2(rawDB, sql, -1, &stmt, nil) == SQLITE_OK)
            defer { sqlite3_finalize(stmt) }
            try #require(sqlite3_step(stmt) == SQLITE_ROW)
            return Int(sqlite3_column_int64(stmt, 0))
        }
        #expect(try countRows("SELECT COUNT(*) FROM turn_activities WHERE turn_id='\(t0.id.uuidString)'") == 0)
        #expect(try countRows("SELECT COUNT(*) FROM turn_recalled_memories WHERE turn_id='\(t0.id.uuidString)'") == 0)

        // Modifying a surviving turn after a shift updates only that turn's child rows.
        var t1Updated = t1
        t1Updated.activities = [
            .init(id: "s1-updated", kind: .tool, text: "updated", toolName: .currentTime, startedAt: base.addingTimeInterval(12)),
        ]
        try db.save(makeLibrary(turns: [t2, t1Updated]))
        let afterSwap = try #require(try OrbitDatabase(url: dbURL, isOrbit: true).load()?.active.first?.turns)
        #expect(afterSwap.map(\.id) == [t2.id, t1.id])
        #expect(afterSwap[0].activities == t2.activities)
        #expect(afterSwap[0].recalledMemories == t2.recalledMemories)
        #expect(afterSwap[1].activities == t1Updated.activities)
        #expect(afterSwap[1].recalledMemories == t1.recalledMemories)
    }

    @Test
    func manageMemoryRespectsScopeOnUpdateForgetAndEnforcesUsesSharedMemory() throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let orbit = AgentChatPlugin(defaults: defaults, isOrbit: true)
        let botSession = orbit.selected
        #expect(orbit.configure(botSession, name: "Scoped", bot: OrbitBot(avatar: .star, instructions: "Test", usesSharedMemory: true)))

        let botEntry = try #require(orbit.rememberMemory("alpha-scope bot note", scope: .bot, for: botSession))
        let dailyEntry = try #require(orbit.rememberMemory("alpha-scope daily log", scope: .daily, category: .taskLog, for: botSession))
        let sharedEntry = try #require(orbit.rememberMemory("alpha-scope shared fact", scope: .shared, for: botSession))

        // Updating with a mismatched scope must fail without mutating the other scope.
        let wrongDailyUpdate = orbit.manageMemoryFromTool(
            input: #"{"action":"update","scope":"daily","id":"\#(botEntry.shortID)","content":"should fail"}"#,
            caller: botSession
        )
        #expect(wrongDailyUpdate.failed)
        #expect(botSession.bot?.memoryEntries.first { $0.id == botEntry.id }?.content == "alpha-scope bot note")

        let wrongBotUpdate = orbit.manageMemoryFromTool(
            input: #"{"action":"update","scope":"bot","id":"\#(dailyEntry.shortID)","content":"should fail"}"#,
            caller: botSession
        )
        #expect(wrongBotUpdate.failed)
        #expect(botSession.bot?.memoryEntries.first { $0.id == dailyEntry.id }?.content == "alpha-scope daily log")

        let rightDailyUpdate = orbit.manageMemoryFromTool(
            input: #"{"action":"update","scope":"daily","id":"\#(dailyEntry.shortID)","content":"alpha-scope daily updated"}"#,
            caller: botSession
        )
        #expect(!rightDailyUpdate.failed)
        #expect(botSession.bot?.memoryEntries.first { $0.id == dailyEntry.id }?.content == "alpha-scope daily updated")
        #expect(botSession.bot?.memoryEntries.first { $0.id == botEntry.id }?.content == "alpha-scope bot note")

        // Forgetting with a scope removes only matching entries inside that scope.
        let wrongBotForget = orbit.manageMemoryFromTool(
            input: #"{"action":"forget","scope":"bot","id":"\#(sharedEntry.shortID)"}"#,
            caller: botSession
        )
        #expect(wrongBotForget.failed)
        #expect(orbit.sharedMemories.count == 1)

        let dailyForget = orbit.manageMemoryFromTool(
            input: #"{"action":"forget","scope":"daily","query":"alpha-scope"}"#,
            caller: botSession
        )
        #expect(!dailyForget.failed)
        #expect(botSession.bot?.memoryEntries.contains { $0.id == dailyEntry.id } == false)
        #expect(botSession.bot?.memoryEntries.contains { $0.id == botEntry.id } == true)
        #expect(orbit.sharedMemories.contains { $0.id == sharedEntry.id } == true)

        // Disabling shared memory blocks list/remember/update/forget on shared entries.
        var bot = try #require(botSession.bot)
        bot.usesSharedMemory = false
        botSession.bot = bot

        let listShared = orbit.manageMemoryFromTool(input: #"{"action":"list","scope":"shared"}"#, caller: botSession)
        #expect(!listShared.failed && listShared.output == "No saved memories.")

        let rememberShared = orbit.manageMemoryFromTool(
            input: #"{"action":"remember","scope":"shared","content":"blocked shared write"}"#,
            caller: botSession
        )
        #expect(rememberShared.failed && rememberShared.output == "Shared memory is disabled for this bot")
        #expect(orbit.sharedMemories.count == 1)

        let updateSharedExplicit = orbit.manageMemoryFromTool(
            input: #"{"action":"update","scope":"shared","id":"\#(sharedEntry.shortID)","content":"blocked"}"#,
            caller: botSession
        )
        #expect(updateSharedExplicit.failed && updateSharedExplicit.output == "Shared memory is disabled for this bot")
        #expect(orbit.sharedMemories.first?.content == "alpha-scope shared fact")

        let updateSharedImplicit = orbit.manageMemoryFromTool(
            input: #"{"action":"update","id":"\#(sharedEntry.shortID)","content":"blocked"}"#,
            caller: botSession
        )
        #expect(updateSharedImplicit.failed)
        #expect(orbit.sharedMemories.first?.content == "alpha-scope shared fact")

        let forgetSharedExplicit = orbit.manageMemoryFromTool(
            input: #"{"action":"forget","scope":"shared","id":"\#(sharedEntry.shortID)"}"#,
            caller: botSession
        )
        #expect(forgetSharedExplicit.failed && forgetSharedExplicit.output == "Shared memory is disabled for this bot")
        #expect(orbit.sharedMemories.count == 1)

        let forgetSharedImplicit = orbit.manageMemoryFromTool(
            input: #"{"action":"forget","id":"\#(sharedEntry.shortID)"}"#,
            caller: botSession
        )
        #expect(forgetSharedImplicit.failed)
        #expect(orbit.sharedMemories.count == 1)
    }

    @Test
    func orbitVoiceCancelsConversationSettleDuringStopAndFinishInputWithoutSubmitting() async throws {
        let fixture = try makeLipReadingFixture()
        defer { fixture.cleanup() }

        // Subtest A: stop() cancels settle while awaiting stopAndWaitForFinalTranscript().
        do {
            let gate = VoiceGate()
            let controller = VoiceInputController(
                transcriptOnly: true,
                makeLipReadingCapture: { StubVoiceCapture(crops: [1, 2, 3]) },
                recognizeLipReading: { _, _, _ in await gate.wait() },
                warmUpLipReading: { _, _ in }
            )
            controller.lipReading = fixture.plugin
            controller.cameraAuthorizationStatus = { .authorized }

            let chat = AgentChatSession(model: Self.modelA)
            chat.draft = "prefix"
            let voice = OrbitVoice(input: controller, settleDelay: .milliseconds(20))
            var submitCount = 0

            voice.begin(.conversation, chat: chat)
            let recording = await waitUntil(timeout: .seconds(5)) { controller.isRecording }
            #expect(recording)

            voice.heard("partial", chat: chat, submit: { submitCount += 1 })
            let waiting = await waitUntil(timeout: .seconds(5)) { gate.started }
            #expect(waiting)

            voice.stop()
            gate.resume(with: "final spoken")
            try await Task.sleep(for: .milliseconds(40))

            #expect(submitCount == 0)
            #expect(voice.mode == nil)
            #expect(chat.draft == "prefix\npartial")
        }

        // Subtest B: finishInput() cancels settle while awaiting final transcript and preserves draft prefix.
        do {
            let gate = VoiceGate()
            let controller = VoiceInputController(
                transcriptOnly: true,
                makeLipReadingCapture: { StubVoiceCapture(crops: [4, 5, 6]) },
                recognizeLipReading: { _, _, _ in await gate.wait() },
                warmUpLipReading: { _, _ in }
            )
            controller.lipReading = fixture.plugin
            controller.cameraAuthorizationStatus = { .authorized }

            let chat = AgentChatSession(model: Self.modelA)
            chat.draft = "draft prefix"
            let voice = OrbitVoice(input: controller, settleDelay: .milliseconds(20))
            var submitCount = 0

            voice.begin(.conversation, chat: chat)
            let recording = await waitUntil(timeout: .seconds(5)) { controller.isRecording }
            #expect(recording)

            voice.heard("partial", chat: chat, submit: { submitCount += 1 })
            let waiting = await waitUntil(timeout: .seconds(5)) { gate.started }
            #expect(waiting)

            let finishTask = Task { @MainActor in
                await voice.finishInput()
            }
            await Task.yield()
            gate.resume(with: "final spoken")
            await finishTask.value
            try await Task.sleep(for: .milliseconds(40))

            #expect(submitCount == 0)
            #expect(voice.mode == nil)
            #expect(chat.draft == "draft prefix\nfinal spoken")
        }
    }

    @Test
    func requiresOrbitModelSwitchConfirmationTracksStructuredAndSharedMemories() {
        let shared = [OrbitMemoryEntry(scope: .shared, category: .fact, content: "Shared fact")]
        let structured = [OrbitMemoryEntry(scope: .bot, category: .preference, content: "Bot pref")]

        let empty = AgentChatSession(model: Self.modelA)
        empty.bot = OrbitBot(avatar: .star, instructions: "Clean", usesSharedMemory: true, isPrivateMode: false)
        #expect(!empty.requiresOrbitModelSwitchConfirmation(sharedMemories: []))
        #expect(empty.requiresOrbitModelSwitchConfirmation(sharedMemories: shared))

        empty.bot?.usesSharedMemory = false
        #expect(!empty.requiresOrbitModelSwitchConfirmation(sharedMemories: shared))

        empty.bot?.usesSharedMemory = true
        empty.bot?.isPrivateMode = true
        #expect(!empty.requiresOrbitModelSwitchConfirmation(sharedMemories: shared))

        empty.bot?.isPrivateMode = false
        empty.bot?.memoryEntries = structured
        #expect(empty.requiresOrbitModelSwitchConfirmation(sharedMemories: []))

        let withLegacy = AgentChatSession(model: Self.modelA)
        withLegacy.bot = OrbitBot(avatar: .star, instructions: "Legacy", memory: "Legacy note")
        #expect(withLegacy.requiresOrbitModelSwitchConfirmation(sharedMemories: []))

        let withTurns = AgentChatSession(record: AgentChatSession.Record(
            id: UUID(),
            model: Self.modelA,
            name: "Turns",
            bot: OrbitBot(avatar: .star, instructions: "Turns"),
            project: nil,
            draft: "",
            attachment: nil,
            steps: [],
            turns: [AgentChatSession.Turn(question: "Hi", answer: "Hello")],
            effort: nil,
            thinkingDisabled: false,
            contextLimit: nil,
            permissionMode: .askEveryTime
        ))
        #expect(withTurns.requiresOrbitModelSwitchConfirmation(sharedMemories: []))
    }

    @Test
    func sharedMemoryRecallUpdatesLastRecalledAtAndPersistsAcrossReload() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("orbit-shared-recall-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let dbURL = dir.appendingPathComponent("bots.sqlite")
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let orbit = AgentChatPlugin(defaults: defaults, storageURL: dbURL, isOrbit: true)
        let chat = orbit.selected
        chat.model = Self.modelA
        #expect(orbit.configure(chat, name: "RecallBot", bot: OrbitBot(avatar: .star, instructions: "Use memory", usesSharedMemory: true)))
        let shared = try #require(orbit.rememberMemory("User prefers Tokyo timezone", scope: .shared, for: chat))
        #expect(orbit.sharedMemories.first { $0.id == shared.id }?.lastRecalledAt == nil)

        chat.draft = "What is my Tokyo timezone?"
        chat.send(
            locale: AppLanguage.english.locale,
            allowsBotManagement: true,
            sharedMemories: orbit.sharedMemories,
            complete: { _, _, _, _ in AIChatResponse(content: "Asia/Tokyo") },
            createNote: { _ in false },
            onMemoriesRecalled: { ids, recalledAt in
                orbit.markSharedMemoriesRecalled(ids, at: recalledAt)
            }
        )
        await chat.run?.value
        let updatedAt = try #require(orbit.sharedMemories.first { $0.id == shared.id }?.lastRecalledAt)

        orbit.flushPendingChanges()
        let reloaded = AgentChatPlugin(defaults: defaults, storageURL: dbURL, isOrbit: true)
        let reloadedStamp = try #require(reloaded.sharedMemories.first { $0.id == shared.id }?.lastRecalledAt)
        #expect(abs(reloadedStamp.timeIntervalSince(updatedAt)) < 0.001)
    }

    @Test
    func lumaOnceAutomationKeepsScheduleWhenLinkedSessionBusyAndUpdatesReusedSession() throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let plugin = AgentChatPlugin(defaults: defaults)
        plugin.options.enabled = true
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let due = now.addingTimeInterval(60)

        let linked = plugin.selected
        linked.model = Self.modelA
        linked.permissionMode = .askEveryTime
        linked.draft = "User is typing"

        let automation = AgentChatAutomation(
            name: "OneShot",
            prompt: "Run digest",
            schedule: .once(due),
            model: Self.modelB.reference,
            permissionMode: .fullAccess,
            sessionID: linked.id
        )
        plugin.upsertAutomation(automation, now: now)

        // Without onAutomation installed, due automations must stay armed.
        plugin.runDue(at: due.addingTimeInterval(10))
        let stillArmed = try #require(plugin.automations.first { $0.id == automation.id })
        #expect(stillArmed.isEnabled && stillArmed.nextRunAt == due)

        var dispatched: [(AgentChatAutomation, AgentChatSession)] = []
        plugin.onAutomation = { entry, chat in dispatched.append((entry, chat)) }

        // While the linked session is busy with a draft, .once stays enabled for retry.
        plugin.runDue(at: due.addingTimeInterval(10))
        let deferred = try #require(plugin.automations.first { $0.id == automation.id })
        #expect(dispatched.isEmpty)
        #expect(deferred.isEnabled && deferred.nextRunAt == due)
        #expect(linked.draft == "User is typing")

        // Clearing the draft lets the retry dispatch once, disabling .once and updating reused session settings.
        linked.draft = ""
        plugin.runDue(at: due.addingTimeInterval(40))
        let finished = try #require(plugin.automations.first { $0.id == automation.id })
        #expect(dispatched.count == 1)
        #expect(dispatched[0].1.id == linked.id)
        #expect(dispatched[0].1.permissionMode == .fullAccess)
        #expect(!finished.isEnabled && finished.nextRunAt == nil && finished.lastRunAt == due.addingTimeInterval(40))

        // Reusing a linked session via session(for:defaultModel:) applies updated model and permissionMode.
        var edited = finished
        edited.permissionMode = .autoApprove
        let reused = plugin.session(for: edited, defaultModel: Self.modelB)
        #expect(reused === linked)
        #expect(reused.permissionMode == .autoApprove)
        #expect(reused.model == Self.modelB)
    }

    private func makeLipReadingFixture() throws -> ReliabilityLipReadingFixture {
        let suiteName = "zisla-reliability-voice-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(suiteName, isDirectory: true)
        let modelDirectory = root.appendingPathComponent("models", isDirectory: true)
        try FileManager.default.createDirectory(at: modelDirectory, withIntermediateDirectories: true)
        try Data("fake-onnx-model".utf8)
            .write(to: modelDirectory.appendingPathComponent(LipReadingModelManifest.modelFileName))
        try Data("[\"<blank>\",\"<eos>\"]".utf8)
            .write(to: modelDirectory.appendingPathComponent(LipReadingModelManifest.tokensFileName))
        try Data("fake-onnxruntime-binary".utf8)
            .write(to: modelDirectory.appendingPathComponent(LipReadingModelManifest.runtimeLibraryFileName))

        let store = FeatureSettingsStore(defaults: defaults)
        store.settings.voiceInputLanguage = .english
        store.settings.voiceLipReadingEnabled = true
        store.settings.voiceLipReadingDefaultMode = .lipOnly
        let plugin = LipReadingPlugin(settingsStore: store, modelDirectory: modelDirectory)
        return ReliabilityLipReadingFixture(suiteName: suiteName, defaults: defaults, root: root, plugin: plugin)
    }

    private func waitUntil(timeout: Duration, condition: @MainActor () -> Bool) async -> Bool {
        let deadline = ContinuousClock.now.advanced(by: timeout)
        while ContinuousClock.now < deadline {
            if condition() { return true }
            try? await Task.sleep(for: .milliseconds(5))
        }
        return condition()
    }
}

@MainActor
private final class ReliabilityLipReadingFixture {
    let suiteName: String
    let defaults: UserDefaults
    let root: URL
    let plugin: LipReadingPlugin

    init(suiteName: String, defaults: UserDefaults, root: URL, plugin: LipReadingPlugin) {
        self.suiteName = suiteName
        self.defaults = defaults
        self.root = root
        self.plugin = plugin
    }

    func cleanup() {
        plugin.shutdown()
        defaults.removePersistentDomain(forName: suiteName)
        try? FileManager.default.removeItem(at: root)
    }
}

private final class StubVoiceCapture: VoiceInputLipReadingCapturing, @unchecked Sendable {
    private let crops: [UInt8]?

    init(crops: [UInt8]?) {
        self.crops = crops
    }

    func start() {}

    func stopAndExtractCrops() async -> [UInt8]? {
        crops
    }

    func cancel() {}
}

private final class VoiceGate: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<String, Never>?
    private var pendingValue: String?
    private var _started = false

    var started: Bool {
        lock.withLock { _started }
    }

    func wait() async -> String {
        await withCheckedContinuation { continuation in
            let early: String? = lock.withLock {
                _started = true
                if let pendingValue {
                    self.pendingValue = nil
                    return pendingValue
                }
                self.continuation = continuation
                return nil
            }
            if let early {
                continuation.resume(returning: early)
            }
        }
    }

    func resume(with value: String) {
        let toResume: CheckedContinuation<String, Never>? = lock.withLock {
            if let continuation {
                self.continuation = nil
                return continuation
            }
            pendingValue = value
            return nil
        }
        toResume?.resume(returning: value)
    }
}
