import Foundation
import SQLite3
import Testing
import zstd

@testable import ZislaCore
@testable import ZislaKit

struct AIUsageLogDetectorTests {
    @Test
    func monitorProviderConfigurationCannotEnableUnconfiguredLogRoots() throws {
        let root = temporaryDirectory(named: "usage-provider-boundary")
        defer { try? FileManager.default.removeItem(at: root) }
        let codex = root.appendingPathComponent("codex")
        let claude = root.appendingPathComponent("claude")
        try writeJSONL([codexTokenLine(timestamp: "2026-11-10T00:00:00Z", input: 100, output: 20)],
                       to: codex.appendingPathComponent("session.jsonl"))
        try writeJSONL([
            #"{"type":"assistant","timestamp":"2026-11-10T00:00:00Z","message":{"id":"disabled","usage":{"input_tokens":40,"output_tokens":10}}}"#,
        ], to: claude.appendingPathComponent("session.jsonl"))
        let detector = AIUsageLogDetector(codexSessionsDirectory: codex, claudeProjectsDirectory: claude,
                                          scanInterval: 0, enabledProviders: [.codex])
        detector.configureEnabledProviders(Set(AIProvider.allCases))
        #expect(try detector.usageSamples().map(\.provider) == [.codex])
        detector.configureEnabledProviders([])
        #expect(try detector.usageSamples().isEmpty)
        detector.configureEnabledProviders(Set(AIProvider.allCases))
        #expect(try detector.usageSamples().map(\.totalTokens) == [120])
    }

    @Test
    func acknowledgedUsageReleasesSamplesAndRetainsIncrementalAndRewriteAccounting() throws {
        let root = temporaryDirectory(named: "usage-acknowledgement")
        defer { try? FileManager.default.removeItem(at: root) }
        let file = root.appendingPathComponent("sessions/rollout-ack.jsonl")
        let firstLine = codexTokenLine(timestamp: "2026-11-10T00:00:00Z", input: 100, output: 20)
        try writeJSONL([firstLine], to: file)
        let repository = AIStateRepository(directoryURL: root.appendingPathComponent("state"))
        let detector = AIUsageLogDetector(codexSessionsDirectory: file.deletingLastPathComponent(), scanInterval: 0, enabledProviders: [.codex])
        let first = try detector.usageSamples()
        #expect(try detector.usageSamples() == first, "A failed persistence attempt must leave samples available for retry")
        _ = try repository.recordDetectedUsage(first)
        detector.usageDidPersist()
        #expect(try detector.usageSamples().isEmpty)
        try appendJSONL(codexTokenLine(timestamp: "2026-11-10T00:01:00Z", input: 150, output: 30), to: file)
        let incremental = try detector.usageSamples()
        #expect(incremental.map(\.totalTokens) == [60], "Acknowledgement must retain the previous cumulative token counters")
        _ = try repository.recordDetectedUsage(incremental)
        detector.usageDidPersist()
        try writeJSONL([firstLine, codexTokenLine(timestamp: "2026-11-10T00:01:00Z", input: 180, output: 40)], to: file)
        _ = try repository.recordDetectedUsage(detector.usageSamples())
        detector.usageDidPersist()
        let restarted = AIUsageLogDetector(codexSessionsDirectory: file.deletingLastPathComponent(), scanInterval: 0, enabledProviders: [.codex])
        #expect(try repository.recordDetectedUsage(restarted.usageSamples()) == 0)
        #expect(try repository.loadUsageHistory().usageSamples.reduce(0) { $0 + $1.totalTokens } == 220)
        detector.configureEnabledProviders([])
        #expect(try detector.usageSamples().isEmpty)
        detector.configureEnabledProviders([.codex])
        #expect(try repository.recordDetectedUsage(detector.usageSamples()) == 0)
    }

    @Test(arguments: [false, true])
    func usageFilteringPreservesEscapedTypesAndIgnoresPayloadLookalikes(compressed: Bool) throws {
        let root = temporaryDirectory(named: "usage-record-filter")
        defer { try? FileManager.default.removeItem(at: root) }
        let sessions = root.appendingPathComponent("sessions")
        let file = sessions.appendingPathComponent("rollout-filter.jsonl" + (compressed ? ".zst" : ""))
        let token = codexTokenLine(timestamp: "2026-11-10T00:00:00Z", input: 100, output: 20)
        let fakeUsage = try String(decoding: JSONSerialization.data(withJSONObject: [
            "type": "response_item", "payload": ["type": "message", "text": token + String(repeating: "x", count: 8192)],
        ]), as: UTF8.self)
        let lines = [
            fakeUsage, #"{"type":"assistant","message":{"usage":{"input_tokens":999999}}}"#,
            #"{"payload":{"model":"gpt-6.1-sol"},"t\u0079pe":"turn_\u0063ontext"}"#,
            #"{"type":"event_msg","payload":BROKEN}"#,
            token.replacingOccurrences(of: "event_msg", with: #"event_\u006dsg"#),
        ]
        if compressed { try writeCompressedJSONL(lines, to: file) }
        else { try writeJSONL(lines, to: file) }
        let detector = AIUsageLogDetector(codexSessionsDirectory: sessions, scanInterval: 0, enabledProviders: [.codex])
        let samples = try detector.usageSamples()
        #expect(samples.count == 1)
        #expect(samples.first?.totalTokens == 120)
        #expect(samples.first?.model == "gpt-6.1-sol")
        #expect(try detector.usageSamples() == samples, "The filter must keep unchanged event identities stable")
    }

    @Test(arguments: [1, 7, 31, 64])
    func usageFilteringRecoversAcrossPartialRecordBoundaries(chunkSize: Int) throws {
        let root = temporaryDirectory(named: "usage-filter-partitions")
        defer { try? FileManager.default.removeItem(at: root) }
        let sessions = root.appendingPathComponent("sessions")
        let file = sessions.appendingPathComponent("rollout-partitions.jsonl")
        try writeJSONL([#"{"type":"response_item","payload":{"text":"ignored"}}"#], to: file)
        let detector = AIUsageLogDetector(codexSessionsDirectory: sessions, scanInterval: 0, enabledProviders: [.codex])
        #expect(try detector.usageSamples().isEmpty)
        let data = Data(codexTokenLine(timestamp: "2026-11-10T00:00:00Z", input: 100, output: 20).utf8)
        let handle = try FileHandle(forWritingTo: file)
        defer { try? handle.close() }
        try handle.seekToEnd()
        for offset in stride(from: 0, to: data.count, by: chunkSize) {
            let end = min(offset + chunkSize, data.count)
            try handle.write(contentsOf: data[offset..<end])
            let samples = try detector.usageSamples()
            #expect(samples.count == (end == data.count ? 1 : 0))
        }
        #expect(try detector.usageSamples().first?.totalTokens == 120)
    }

    @Test
    func codexUsageKeepsRecordedTurnModelsAcrossIncrementalReads() throws {
        let root = temporaryDirectory(named: "usage-codex-model-context")
        defer { try? FileManager.default.removeItem(at: root) }
        let file = root.appendingPathComponent("sessions/rollout-models.jsonl")
        try writeJSONL([
            #"{"type":"turn_context","payload":{"model":"gpt-6.1-sol"}}"#,
            codexTokenLine(timestamp: "2026-11-10T00:00:00Z", input: 100, output: 20),
        ], to: file)
        let detector = codexUsageDetector(codex: root.appendingPathComponent("sessions"),
                                          empty: root.appendingPathComponent("empty"), scanInterval: 0)
        #expect(try detector.usageSamples().map(\.model) == ["gpt-6.1-sol"])
        try appendJSONL(#"{"type":"turn_context","payload":{"model":"gpt-6-astra"}}"#, to: file)
        try appendJSONL(codexTokenLine(timestamp: "2026-11-10T00:01:00Z", input: 150, output: 30), to: file)
        let samples = try detector.usageSamples()
        #expect(samples.map(\.model) == ["gpt-6.1-sol", "gpt-6-astra"])
        #expect(samples.map(\.totalTokens) == [120, 60])
    }

    @Test
    func codexExplicitModelOverridesContextAndMissingContextStaysUnknown() throws {
        let root = temporaryDirectory(named: "usage-codex-explicit-model")
        defer { try? FileManager.default.removeItem(at: root) }
        let file = root.appendingPathComponent("sessions/rollout-models.jsonl")
        try writeJSONL([
            codexTokenLine(timestamp: "2026-11-10T00:00:00Z", input: 100, output: 20),
            #"{"type":"turn_context","payload":{"model":"context-model"}}"#,
            #"{"timestamp":"2026-11-10T00:01:00Z","type":"event_msg","payload":{"type":"token_count","model":"explicit-model","info":{"last_token_usage":{"input_tokens":30,"output_tokens":5}}}}"#,
            #"{"type":"turn_context","payload":{"model":"  "}}"#,
            codexTokenLine(timestamp: "2026-11-10T00:02:00Z", input: 150, output: 30),
        ], to: file)
        let detector = codexUsageDetector(codex: root.appendingPathComponent("sessions"), empty: root.appendingPathComponent("empty"))
        #expect(try detector.usageSamples().map(\.model) == [nil, "explicit-model", nil])
    }

    @Test
    func grokMultipleModelUsageKeysDoNotAssignAllTokensToTheFirstModel() throws {
        let root = temporaryDirectory(named: "usage-grok-multiple-models")
        defer { try? FileManager.default.removeItem(at: root) }
        try writeJSONL([
            #"{"timestamp":1794268800,"method":"_x.ai/session/update","params":{"sessionId":"session","update":{"prompt_id":"one","usage":{"inputTokens":100,"outputTokens":20,"modelUsage":{"grok-4":{},"grok-5":{}}}}}}"#,
        ], to: root.appendingPathComponent("grok/session/updates.jsonl"))
        let detector = AIUsageLogDetector(grokSessionsDirectory: root.appendingPathComponent("grok"),
                                          scanInterval: 0, enabledProviders: [.grok])
        let samples = try detector.usageSamples()
        #expect(samples.map(\.totalTokens) == [120])
        #expect(samples.map(\.model) == [nil])
    }

    /// Corrupt turn context must not invent a model or hide later valid usage in the same log.
    @Test
    func seededDamagedCodexModelContextsNeverInventUsageOrPreventLaterValidEvents() throws {
        let root = temporaryDirectory(named: "usage-codex-model-damage")
        defer { try? FileManager.default.removeItem(at: root) }
        let file = root.appendingPathComponent("sessions/rollout-models.jsonl")
        var seed: UInt64 = 0xC0DE
        var lines = [String]()
        for _ in 0..<64 {
            seed = seed &* 6_364_136_223_846_793_005 &+ 1
            let bad = [#"{"type":"turn_context","payload":{"model":123}}"#,
                       #"{"type":"turn_context","payload":null}"#, "{truncated", #"{"usage":true}"#][Int(seed % 4)]
            lines.append(bad)
        }
        lines.append(#"{"type":"turn_context","payload":{"model":"gpt-6.1-sol"}}"#)
        lines.append(codexTokenLine(timestamp: "2026-11-10T00:00:00Z", input: 10, output: 2))
        try writeJSONL(lines, to: file)
        let detector = codexUsageDetector(codex: root.appendingPathComponent("sessions"), empty: root.appendingPathComponent("empty"))
        #expect(try detector.usageSamples().map(\.totalTokens) == [12])
        #expect(try detector.usageSamples().map(\.model) == ["gpt-6.1-sol"])
    }

    @Test
    func geminiMessagesKeepTheirOwnRecordedModelAndDay() throws {
        let root = temporaryDirectory(named: "usage-gemini-message-models")
        defer { try? FileManager.default.removeItem(at: root) }
        try writeJSON(#"{"timestamp":"2026-11-09T00:00:00Z","messages":[{"model":"gemini-pro","timestamp":"2026-11-09T23:59:00Z","tokens":{"input_tokens":100,"output_tokens":20}},{"model":"gemini-flash","timestamp":"2026-11-10T00:01:00Z","tokens":{"input_tokens":30,"output_tokens":5}}]}"#,
                      to: root.appendingPathComponent("session-models.json"))
        let detector = AIUsageLogDetector(geminiSessionsDirectory: root, enabledProviders: [.gemini])
        let samples = try detector.usageSamples()
        #expect(samples.map(\.model) == ["gemini-pro", "gemini-flash"])
        #expect(samples.map(\.totalTokens) == [120, 35])
        #expect(samples[1].timestamp.timeIntervalSince(samples[0].timestamp) == 120)
    }

    @Test
    func genericSiblingUsageRemainsStableAcrossFieldReorderingAndDetectorRecreation() throws {
        let root = temporaryDirectory(named: "usage-generic-stable-siblings")
        defer { try? FileManager.default.removeItem(at: root) }
        let file = root.appendingPathComponent("logs/session-stable.json")
        try writeJSON(#"{"timestamp":"2026-11-10T00:00:00Z","a":{"model":"model-a","usage":{"input_tokens":100,"output_tokens":20}},"b":{"model":"model-b","usage":{"input_tokens":30,"output_tokens":5}}}"#, to: file)
        func detector() -> AIUsageLogDetector { AIUsageLogDetector(geminiSessionsDirectory: root.appendingPathComponent("logs"), enabledProviders: [.gemini]) }
        let original = try detector().usageSamples()
        let repository = AIStateRepository(directoryURL: root.appendingPathComponent("state"))
        try repository.recordDetectedUsage(original)
        try writeJSON(#"{"b":{"usage":{"output_tokens":5,"input_tokens":30},"model":"model-b"},"a":{"usage":{"output_tokens":20,"input_tokens":100},"model":"model-a"},"timestamp":"2026-11-10T00:00:00Z"}"#, to: file)
        let reordered = try detector().usageSamples()
        #expect(reordered == original)
        #expect(try repository.recordDetectedUsage(reordered) == 0)
        #expect(try repository.loadUsageSamples().first?.totalTokens == 155)
        #expect(try repository.load().modelUsageSamples.map(\.model) == ["model-a", "model-b"])
    }

    @Test
    func documentAppendAddsOnlyTheNewMessageInsteadOfRepeatingOldUsage() throws {
        let root = temporaryDirectory(named: "usage-generic-document-append")
        defer { try? FileManager.default.removeItem(at: root) }
        let file = root.appendingPathComponent("logs/session-append.json")
        let first = #"{"id":"a","model":"model-a","usage":{"input_tokens":100,"output_tokens":20}}"#
        try writeJSON("{\"messages\":[\(first)]}", to: file)
        func samples() throws -> [AIUsageSample] {
            try AIUsageLogDetector(geminiSessionsDirectory: root.appendingPathComponent("logs"), enabledProviders: [.gemini]).usageSamples()
        }
        let repository = AIStateRepository(directoryURL: root.appendingPathComponent("state"))
        try repository.recordDetectedUsage(samples())
        try writeJSON("{\"messages\":[\(first),{\"id\":\"b\",\"model\":\"model-b\",\"usage\":{\"input_tokens\":30,\"output_tokens\":5}}]}", to: file)
        try repository.recordDetectedUsage(samples())
        #expect(try repository.loadUsageSamples().map(\.totalTokens).reduce(0, +) == 155)
        #expect(try repository.load().modelUsageSamples.map(\.totalTokens).sorted() == [35, 120])
    }

    /// Equal token counts and model names cannot identify an event; separate JSONL roots must retain distinct identities.
    @Test(arguments: [true, false])
    func separateGenericJSONLLinesDoNotCollapseEvenWithEqualTokens(sameModel: Bool) throws {
        let root = temporaryDirectory(named: "usage-generic-jsonl-distinct")
        defer { try? FileManager.default.removeItem(at: root) }
        let file = root.appendingPathComponent("logs/session.jsonl")
        let secondModel = sameModel ? "model-a" : "model-b"
        try writeJSONL([
            #"{"timestamp":"2026-11-10T00:00:00Z","model":"model-a","usage":{"input_tokens":10,"output_tokens":2}}"#,
            "{\"timestamp\":\"2026-11-10T00:00:00Z\",\"model\":\"\(secondModel)\",\"usage\":{\"input_tokens\":10,\"output_tokens\":2}}",
            #"{"timestamp":"2026-11-10T00:00:00Z","model":"model-a","usage":{"input_tokens":30,"output_tokens":5}}"#,
        ], to: file)
        let samples = try AIUsageLogDetector(qwenProjectsDirectory: root.appendingPathComponent("logs"), enabledProviders: [.qwen]).usageSamples()
        #expect(samples.count == 3)
        #expect(Set(samples.compactMap(\.sourceID)).count == 3)
        #expect(samples.map(\.totalTokens).reduce(0, +) == 59)
    }

    @Test(arguments: [false, true])
    func usesConfiguredSessionDirectoriesAndKeepsExplicitOverrides(useQwenRuntimeDirectory: Bool) throws {
        let root = temporaryDirectory(named: "usage-configured-roots")
        defer { try? FileManager.default.removeItem(at: root) }
        let codex = root.appendingPathComponent("codex", isDirectory: true)
        let claude = root.appendingPathComponent("claude", isDirectory: true)
        let gemini = root.appendingPathComponent("gemini-home", isDirectory: true)
        let qwenHome = root.appendingPathComponent("qwen-home", isDirectory: true)
        let qwenRuntime = root.appendingPathComponent("qwen-runtime", isDirectory: true)
        try writeJSONL([codexTokenLine(timestamp: "2026-11-10T00:00:00Z", input: 10, output: 2)],
                       to: codex.appendingPathComponent("sessions/2026/11/10/rollout.jsonl"))
        try writeJSONL([
            #"{"type":"assistant","timestamp":"2026-11-10T00:00:00Z","message":{"id":"fixture","model":"claude-model","usage":{"input_tokens":20,"output_tokens":3}}}"#,
        ], to: claude.appendingPathComponent("projects/project/session.jsonl"))
        try writeJSON(#"{"messages":[{"id":"fixture","timestamp":"2026-11-10T00:00:00Z","model":"gemini-model","usageMetadata":{"promptTokenCount":30,"candidatesTokenCount":4}}]}"#,
                      to: gemini.appendingPathComponent(".gemini/tmp/project/chats/session-fixture.json"))
        try writeJSONL([
            #"{"type":"assistant","uuid":"fixture","timestamp":"2026-11-10T00:00:00Z","model":"qwen-model","usageMetadata":{"promptTokenCount":40,"candidatesTokenCount":5}}"#,
        ], to: qwenHome.appendingPathComponent("projects/project/chats/session.jsonl"))
        try writeJSONL([
            #"{"type":"assistant","uuid":"fixture","timestamp":"2026-11-10T00:00:00Z","model":"qwen-model","usageMetadata":{"promptTokenCount":50,"candidatesTokenCount":6}}"#,
        ], to: qwenRuntime.appendingPathComponent("projects/project/chats/session.jsonl"))

        let environment = [
            "CODEX_HOME": codex.path,
            "CLAUDE_CONFIG_DIR": claude.path,
            "GEMINI_CLI_HOME": gemini.path,
            "QWEN_HOME": qwenHome.path,
            "QWEN_RUNTIME_DIR": useQwenRuntimeDirectory ? qwenRuntime.path : "",
        ]
        let providers: Set<AIProvider> = [.codex, .claude, .gemini, .qwen]
        let isolatedHome = root.appendingPathComponent("home", isDirectory: true)
        let fileManager = UsageFixtureFileManager(home: isolatedHome)
        let detector = AIUsageLogDetector(enabledProviders: providers, environment: environment, fileManager: fileManager)
        let samples = try detector.usageSamples()
        #expect(samples.count == providers.count)
        let totals = Dictionary(grouping: samples, by: \.provider).mapValues { $0.reduce(0) { $0 + $1.totalTokens } }
        #expect(totals == [.codex: 12, .claude: 23, .gemini: 34, .qwen: useQwenRuntimeDirectory ? 56 : 45])

        let empty = root.appendingPathComponent("empty", isDirectory: true)
        let explicit = AIUsageLogDetector(codexSessionsDirectory: empty, claudeProjectsDirectory: empty,
                                          geminiSessionsDirectory: empty, qwenProjectsDirectory: empty,
                                          enabledProviders: providers, environment: environment, fileManager: fileManager)
        #expect(try explicit.usageSamples().isEmpty)

        let defaults = AIUsageLogDetector(enabledProviders: providers, environment: [
            "CODEX_HOME": "relative-codex",
            "CLAUDE_CONFIG_DIR": "",
            "GEMINI_CLI_HOME": "relative-gemini",
        ], fileManager: fileManager)
        #expect(defaults.codexSessionsDirectory == isolatedHome.appendingPathComponent(".codex/sessions", isDirectory: true))
        #expect(defaults.claudeProjectsDirectory == isolatedHome.appendingPathComponent(".claude/projects", isDirectory: true))
        #expect(defaults.geminiSessionsDirectory == isolatedHome.appendingPathComponent(".gemini/tmp", isDirectory: true))
        #expect(defaults.qwenProjectsDirectory == isolatedHome.appendingPathComponent(".qwen/projects", isDirectory: true))
    }

    @Test(arguments: [false, true])
    func importsArchivedCodexUsageWithoutReplayingAnActiveRollout(compressed: Bool) throws {
        let root = temporaryDirectory(named: "usage-codex-archive")
        defer { try? FileManager.default.removeItem(at: root) }
        let sessions = root.appendingPathComponent("sessions", isDirectory: true)
        let archives = root.appendingPathComponent("archived_sessions", isDirectory: true)
        let firstName = "rollout-2026-11-10T12-00-00-5bc99e19-fa61-4dd7-8584-0c8e95d26c3e.jsonl"
        let secondName = "rollout-2026-11-12T12-00-00-d9832f27-db1e-4ec2-8e7a-7260be4a960d_a1c5376a-e295-4d78-b4d1-5ba3bfdd1403.jsonl"
        let source = sessions.appendingPathComponent("2026/11/10/\(firstName)")
        let moved = archives.appendingPathComponent(firstName + (compressed ? ".zst" : ""))
        let unseen = archives.appendingPathComponent(secondName + (compressed ? ".zst" : ""))
        let first = codexTokenLine(timestamp: "2026-11-10T12:00:00Z", input: 10, output: 2)
        let second = codexTokenLine(timestamp: "2026-11-12T12:00:00Z", input: 20, output: 4)

        func writeArchive(_ line: String, to url: URL) throws {
            if compressed { try writeCompressedJSONL([line], to: url) }
            else { try writeJSONL([line], to: url) }
        }
        func scan(limit: Int = .max) throws -> [AIUsageSample] {
            try AIUsageLogDetector(codexSessionsDirectory: sessions, maxFilesPerProvider: limit,
                                   enabledProviders: [.codex]).usageSamples()
        }

        try writeJSONL([first], to: source)
        let active = try scan()
        #expect(active.map(\.totalTokens) == [12])
        let repository = AIStateRepository(directoryURL: root.appendingPathComponent("state"))
        #expect(try repository.recordDetectedUsage(active) == 1)

        let stale = codexTokenLine(timestamp: "2026-11-10T12:00:00Z", input: 6, output: 1)
        try writeArchive(stale, to: moved)
        try writeArchive(second, to: unseen)
        try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSince1970: 200)],
                                              ofItemAtPath: source.path)
        try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSince1970: 300)],
                                              ofItemAtPath: unseen.path)
        #expect(try scan().map(\.totalTokens) == [12, 24])
        #expect(try scan(limit: 1).map(\.totalTokens) == [24])

        if compressed {
            try writeArchive(first, to: moved)
            try FileManager.default.removeItem(at: source)
        } else {
            try FileManager.default.removeItem(at: moved)
            try FileManager.default.moveItem(at: source, to: moved)
        }
        let unrelated = codexTokenLine(timestamp: "2026-11-14T12:00:00Z", input: 500, output: 50)
        try writeJSONL([unrelated], to: archives.appendingPathComponent("rollout-2026-11-14T12-00-00-fake.jsonl"))
        try writeJSONL([unrelated], to: archives.appendingPathComponent("other/\(firstName)"))

        let archived = try scan()
        #expect(archived.map(\.totalTokens) == [12, 24])
        #expect(archived.first?.sourceID == active.first?.sourceID)
        #expect(try repository.recordDetectedUsage(archived) == 1)
        let explicit = AIUsageLogDetector(codexSessionsDirectory: root.appendingPathComponent("empty"),
                                          enabledProviders: [.codex], additionalLogFiles: [.codex: [moved, unseen]])
        #expect(try explicit.usageSamples() == archived)
        #expect(try repository.recordDetectedUsage(scan()) == 0)
        #expect(try repository.loadUsageHistory().usageSamples.map(\.totalTokens) == [12, 24])
    }

    @Test
    func geminiCLITokenUsageSurvivesJSONToJSONLConversionWithoutReplay() throws {
        let root = temporaryDirectory(named: "usage-gemini-cli-native")
        defer { try? FileManager.default.removeItem(at: root) }
        let chats = root.appendingPathComponent("project/chats")
        let legacy = chats.appendingPathComponent("session-fixture.json")
        let modern = chats.appendingPathComponent("session-fixture.jsonl")
        let first = #"{"type":"gemini","id":"b542a8e4-341c-41f1-85e9-f59c407ae220","timestamp":"2026-11-10T12:00:00Z","model":"gemini-pro","tokens":{"input":100,"output":11,"cached":80,"tool":7,"thoughts":5,"total":123}}"#
        let second = #"{"type":"gemini","id":"d9832f27-db1e-4ec2-8e7a-7260be4a960d","timestamp":"2026-11-12T12:00:00Z","model":"gemini-flash","tokens":{"input":60,"output":13,"cached":20,"total":73}}"#
        let subagent = #"{"type":"gemini","id":"5bc99e19-fa61-4dd7-8584-0c8e95d26c3e","timestamp":"2026-11-14T12:00:00Z","model":"gemini-flash","tokens":{"input":12,"output":3}}"#
        let user = #"{"type":"user","id":"user-message","tokens":{"input":5000,"output":5000}}"#
        try writeJSON("""
        {"sessionId":"fixture","messages":[\(user),\(first)]}
        """, to: legacy)
        func scan() throws -> [AIUsageSample] {
            try AIUsageLogDetector(geminiSessionsDirectory: root, enabledProviders: [.gemini]).usageSamples()
        }
        let original = try scan()
        #expect(original.map(\.provider) == [.gemini])
        #expect(original.map(\.inputTokens) == [107])
        #expect(original.map(\.outputTokens) == [16])
        #expect(original.map(\.model) == ["gemini-pro"])
        let repository = AIStateRepository(directoryURL: root.appendingPathComponent("state"))
        #expect(try repository.recordDetectedUsage(original) == 1)

        try writeJSONL([first, first, #"{"$set":{"messages":["# + first + "," + second + "]}}", user], to: modern)
        let agentID = "28a262bf-aeb9-4e74-88df-5e9d3e71f225"
        let parent = chats.appendingPathComponent("parent-session")
        try writeJSONL([#"{"kind":"subagent","sessionId":"28a262bf-aeb9-4e74-88df-5e9d3e71f225"}"#, subagent],
                       to: parent.appendingPathComponent("\(agentID).jsonl"))

        let unrelated = #"{"type":"gemini","id":"1242d4eb-2064-4627-8ec8-34170a48e72f","tokens":{"input":5000,"output":5000}}"#
        try writeJSONL([unrelated], to: parent.appendingPathComponent("unrelated.jsonl"))
        try writeJSONL([unrelated], to: root.appendingPathComponent("project/exports/parent-session/\(agentID).jsonl"))
        try writeJSON(unrelated, to: parent.appendingPathComponent("\(agentID).json"))

        let converted = try scan()
        #expect(converted.map(\.totalTokens) == [123, 73, 15])
        #expect(converted.first?.sourceID == original.first?.sourceID)
        #expect(try repository.recordDetectedUsage(converted) == 2)

        try FileManager.default.removeItem(at: legacy)
        #expect(try repository.recordDetectedUsage(scan()) == 0)
        let stored = try repository.loadUsageHistory()
        #expect(stored.usageSamples.map(\.totalTokens) == [123, 73, 15])
        #expect(stored.modelUsageSamples.map(\.model) == ["gemini-pro", "gemini-flash", "gemini-flash"])
    }

    @Test
    func legacyGenericIndexSourcesKeepTotalsWithoutClaimingTheirOldModelAttribution() throws {
        let root = temporaryDirectory(named: "usage-generic-legacy-index")
        defer { try? FileManager.default.removeItem(at: root) }
        try writeJSON(#"{"timestamp":"2026-11-10T00:00:00Z","a":{"model":"model-a","usage":{"input_tokens":100,"output_tokens":20}},"b":{"model":"model-b","usage":{"input_tokens":30,"output_tokens":5}}}"#,
                      to: root.appendingPathComponent("logs/session-legacy.json"))
        let samples = try AIUsageLogDetector(geminiSessionsDirectory: root.appendingPathComponent("logs"), enabledProviders: [.gemini]).usageSamples()
        let repository = AIStateRepository(directoryURL: root.appendingPathComponent("state"))
        let legacy = samples.enumerated().map { index, sample in
            AIUsageSample(sourceID: sample.legacySourceID! + String(1 - index), provider: sample.provider,
                          timestamp: sample.timestamp, inputTokens: sample.inputTokens, outputTokens: sample.outputTokens, model: "unreliable-old-model")
        }
        try repository.recordDetectedUsage(legacy)
        #expect(try repository.recordDetectedUsage(samples) == 0)
        #expect(try repository.recordDetectedUsage(samples) == 0)
        let history = try repository.loadUsageHistory()
        #expect(history.usageSamples.first?.totalTokens == 155)
        #expect(history.modelUsageSamples.map(\.model) == [nil])
        #expect(history.modelUsageSamples.first?.totalTokens == 155)
    }

    /// A changed document digest cannot repeat legacy totals; only later growth may use the now-stable model identity.
    @Test(arguments: [true, false])
    func legacyGenericDocumentsDoNotRepeatUsageWhenTheyChangeBeforeUpgrade(changedOldTokens: Bool) throws {
        let root = temporaryDirectory(named: "usage-generic-legacy-append")
        defer { try? FileManager.default.removeItem(at: root) }
        let file = root.appendingPathComponent("logs/session-upgrade.json")
        try writeJSON(#"{"timestamp":"2026-11-10T00:00:00Z","messages":[{"id":"old","model":"model-a","usage":{"input_tokens":100,"output_tokens":20}}]}"#, to: file)
        func samples() throws -> [AIUsageSample] {
            try AIUsageLogDetector(geminiSessionsDirectory: root.appendingPathComponent("logs"), enabledProviders: [.gemini]).usageSamples()
        }
        let old = try #require(samples().first)
        let repository = AIStateRepository(directoryURL: root.appendingPathComponent("state"))
        try repository.recordDetectedUsage([AIUsageSample(sourceID: old.legacySourceID! + "0", provider: old.provider,
                                                          timestamp: old.timestamp, inputTokens: old.inputTokens, outputTokens: old.outputTokens, model: "unreliable-first-model")])
        let input = changedOldTokens ? 150 : 100
        try writeJSON("{\"timestamp\":\"2026-11-10T00:00:00Z\",\"messages\":[{\"id\":\"old\",\"model\":\"model-a\",\"usage\":{\"input_tokens\":\(input),\"output_tokens\":20}},{\"id\":\"new\",\"model\":\"model-b\",\"usage\":{\"input_tokens\":30,\"output_tokens\":5}}]}", to: file)
        try repository.recordDetectedUsage(samples())
        #expect(try repository.loadUsageSamples().first?.totalTokens == input + 55)
        #expect(try repository.recordDetectedUsage(samples()) == 0)
        let history = try repository.loadUsageHistory()
        #expect(history.modelUsageSamples.map(\.totalTokens).reduce(0, +) == input + 55)
        #expect(history.modelUsageSamples.contains { $0.model == nil })
        try writeJSON("{\"timestamp\":\"2026-11-10T00:00:00Z\",\"messages\":[{\"id\":\"old\",\"model\":\"model-a\",\"usage\":{\"input_tokens\":\(input + 10),\"output_tokens\":20}},{\"id\":\"new\",\"model\":\"model-b\",\"usage\":{\"input_tokens\":30,\"output_tokens\":5}}]}", to: file)
        try repository.recordDetectedUsage(samples())
        #expect(try repository.loadUsageSamples().first?.totalTokens == input + 65)
        #expect(try repository.load().modelUsageSamples.contains { $0.model == "model-a" })
    }

    /// A changed root timestamp cannot make previously counted generic usage appear on a second day.
    @Test
    func legacyGenericFileBaselineSurvivesRootAndMessageDateChangesAcrossMidnight() throws {
        let root = temporaryDirectory(named: "usage-generic-legacy-midnight")
        defer { try? FileManager.default.removeItem(at: root) }
        let file = root.appendingPathComponent("logs/session-midnight.json")
        try writeJSON(#"{"timestamp":"2026-11-08T23:59:00Z","messages":[{"id":"old","usage":{"input_tokens":100,"output_tokens":20}}]}"#, to: file)
        func samples() throws -> [AIUsageSample] {
            try AIUsageLogDetector(geminiSessionsDirectory: root.appendingPathComponent("logs"), enabledProviders: [.gemini]).usageSamples()
        }
        let old = try #require(samples().first)
        let repository = AIStateRepository(directoryURL: root.appendingPathComponent("state"))
        try repository.recordDetectedUsage([AIUsageSample(sourceID: old.legacySourceID! + "0", provider: old.provider,
                                                          timestamp: old.timestamp, inputTokens: 100, outputTokens: 20)])
        try writeJSON(#"{"timestamp":"2026-11-10T00:01:00Z","messages":[{"id":"old","timestamp":"2026-11-10T00:00:00Z","model":"model-a","usage":{"input_tokens":150,"output_tokens":20}},{"id":"new","timestamp":"2026-11-10T00:02:00Z","model":"model-b","usage":{"input_tokens":30,"output_tokens":5}}]}"#, to: file)
        try repository.recordDetectedUsage(samples())
        #expect(try repository.loadUsageSamples().map(\.totalTokens).reduce(0, +) == 205)
        #expect(try repository.recordDetectedUsage(samples()) == 0)
        let history = try repository.loadUsageHistory()
        #expect(history.usageSamples.first?.totalTokens == 120)
        #expect(history.modelUsageSamples.map(\.totalTokens).reduce(0, +) == 205)
        #expect(history.modelUsageSamples.contains { $0.model == nil && $0.totalTokens == 120 })
        #expect(history.modelUsageSamples.contains { $0.model == "model-a" && $0.totalTokens == 50 })
        #expect(history.modelUsageSamples.contains { $0.model == "model-b" && $0.totalTokens == 35 })
    }

    /// An earlier unrelated message must not spend a retimestamped historical message's tokens.
    @Test(arguments: [true, false])
    func legacyGenericContextKeepsNewUsageOnItsOwnDayRegardlessOfInputOrder(newFirst: Bool) throws {
        let root = temporaryDirectory(named: "usage-generic-context-days")
        defer { try? FileManager.default.removeItem(at: root) }
        let file = root.appendingPathComponent("logs/session-context.json")
        try writeJSON(#"{"timestamp":"2026-11-08T00:00:00Z","messages":[{"id":"historical","model":"old-model","usage":{"input_tokens":100,"output_tokens":20}}]}"#, to: file)
        func samples() throws -> [AIUsageSample] {
            try AIUsageLogDetector(geminiSessionsDirectory: root.appendingPathComponent("logs"), enabledProviders: [.gemini]).usageSamples()
        }
        let old = try #require(samples().first)
        let repository = AIStateRepository(directoryURL: root.appendingPathComponent("state"))
        try repository.recordDetectedUsage([AIUsageSample(sourceID: old.legacySourceID! + "0", provider: old.provider,
                                                          timestamp: old.timestamp, inputTokens: old.inputTokens, outputTokens: old.outputTokens)])
        let fresh = #"{"id":"new","timestamp":"2026-11-09T00:00:00Z","model":"new-model","usage":{"input_tokens":30,"output_tokens":5}}"#
        let historical = #"{"id":"historical","timestamp":"2026-11-10T00:00:00Z","model":"old-model","usage":{"input_tokens":150,"output_tokens":20}}"#
        try writeJSON("{\"timestamp\":\"2026-11-08T00:00:00Z\",\"messages\":[\(newFirst ? fresh + "," + historical : historical + "," + fresh)]}", to: file)
        let scanned = try samples()
        try repository.recordDetectedUsage(scanned)
        let restarted = AIStateRepository(directoryURL: root.appendingPathComponent("state"))
        let history = try restarted.loadUsageHistory()
        let rows = AIUsageAnalytics.dailyModelUsage(history: history, endingAt: old.timestamp.addingTimeInterval(4 * 86_400))
        #expect(rows.map(\.totalTokens) == [50, 35, 120])
        let freshDate = try #require(scanned.first { $0.model == "new-model" }?.timestamp)
        let freshRow = try #require(history.modelUsageSamples.first { Calendar.current.isDate($0.timestamp, inSameDayAs: freshDate) })
        #expect(freshRow.totalTokens == 35)
        #expect(freshRow.model == "new-model")
        #expect(history.modelUsageSamples.first { Calendar.current.isDate($0.timestamp, inSameDayAs: old.timestamp) }?.model == nil)
        #expect(try restarted.recordDetectedUsage(Array(scanned.reversed())) == 0)
        #expect(try restarted.loadUsageHistory() == history)
    }

    /// Matching token values cannot distinguish a new message from a changed historical root.
    @Test
    func changedLegacyRootDoesNotSpendHistoricalTokensOnEqualTokenNewMessages() throws {
        let root = temporaryDirectory(named: "usage-generic-context-equal")
        defer { try? FileManager.default.removeItem(at: root) }
        let file = root.appendingPathComponent("logs/session-equal.json")
        try writeJSON(#"{"timestamp":"2026-11-08T00:00:00Z","messages":[{"id":"old","model":"same-model","usage":{"input_tokens":100,"output_tokens":20}}]}"#, to: file)
        func samples() throws -> [AIUsageSample] {
            try AIUsageLogDetector(geminiSessionsDirectory: root.appendingPathComponent("logs"), enabledProviders: [.gemini]).usageSamples()
        }
        let old = try #require(samples().first)
        let repository = AIStateRepository(directoryURL: root.appendingPathComponent("state"))
        try repository.recordDetectedUsage([AIUsageSample(sourceID: old.legacySourceID! + "0", provider: .gemini,
                                                          timestamp: old.timestamp, inputTokens: 100, outputTokens: 20)])
        try writeJSON(#"{"timestamp":"2026-11-08T00:00:00Z","messages":[{"id":"new-a","timestamp":"2026-11-09T00:00:00Z","model":"same-model","usage":{"input_tokens":100,"output_tokens":20}},{"id":"new-b","timestamp":"2026-11-09T00:00:00Z","model":"same-model","usage":{"input_tokens":100,"output_tokens":20}},{"id":"old","timestamp":"2026-11-10T00:00:00Z","model":"same-model","usage":{"input_tokens":150,"output_tokens":20}}]}"#, to: file)
        let current = try samples()
        try repository.recordDetectedUsage(current)
        let history = try repository.loadUsageHistory()
        #expect(history.usageSamples.map(\.totalTokens).sorted() == [50, 120, 240])
        #expect(history.modelUsageSamples.filter { $0.model == "same-model" }.map(\.totalTokens).sorted() == [50, 240])
        #expect(try AIStateRepository(directoryURL: root.appendingPathComponent("state")).recordDetectedUsage(Array(current.reversed())) == 0)
    }

    /// Without recoverable context the first upgraded snapshot stays a baseline, but later growth must remain recordable.
    @Test
    func ambiguousLegacyRootKeepsHistoryAndRecordsLaterGrowthWithoutClaimingInitialNewUsage() throws {
        let root = temporaryDirectory(named: "usage-generic-context-unrecoverable")
        defer { try? FileManager.default.removeItem(at: root) }
        let file = root.appendingPathComponent("logs/session-unknown.json")
        try writeJSON(#"{"id":"session","content":"old-text","timestamp":"2026-11-08T00:00:00Z","messages":[{"id":"old","usage":{"input_tokens":100,"output_tokens":20}}]}"#, to: file)
        func samples() throws -> [AIUsageSample] {
            try AIUsageLogDetector(geminiSessionsDirectory: root.appendingPathComponent("logs"), enabledProviders: [.gemini]).usageSamples()
        }
        let old = try #require(samples().first)
        let repository = AIStateRepository(directoryURL: root.appendingPathComponent("state"))
        try repository.recordDetectedUsage([AIUsageSample(sourceID: old.legacySourceID! + "0", provider: .gemini,
                                                          timestamp: old.timestamp, inputTokens: 100, outputTokens: 20)])
        try writeJSON(#"{"id":"session","content":"changed-text","timestamp":"2026-11-08T00:00:00Z","messages":[{"id":"new","model":"model-b","usage":{"input_tokens":30,"output_tokens":5}},{"id":"old","model":"model-a","usage":{"input_tokens":150,"output_tokens":20}}]}"#, to: file)
        #expect(try repository.recordDetectedUsage(samples()) == 0)
        #expect(try repository.loadUsageSamples().first?.totalTokens == 120)
        #expect(try repository.loadUsageHistory().modelUsageSamples.first?.model == nil)
        try writeJSON(#"{"id":"session","content":"changed-text","timestamp":"2026-11-08T00:00:00Z","messages":[{"id":"new","model":"model-b","usage":{"input_tokens":40,"output_tokens":5}},{"id":"old","model":"model-a","usage":{"input_tokens":150,"output_tokens":20}}]}"#, to: file)
        #expect(try repository.recordDetectedUsage(samples()) == 1)
        #expect(try repository.loadUsageSamples().first?.totalTokens == 130)
        #expect(try repository.loadUsageHistory().modelUsageSamples.contains { $0.model == "model-b" && $0.totalTokens == 10 })
        #expect(try repository.recordDetectedUsage(samples()) == 0)
    }

    /// Appends carry evidence only for new roots; immediate throttled retries retain it until another scan begins.
    @Test
    func genericJSONLAppendKeepsAnUnrecordedLegacyRootAndReusesBoundedEvidence() throws {
        let root = temporaryDirectory(named: "usage-generic-context-retry")
        defer { try? FileManager.default.removeItem(at: root) }
        let file = root.appendingPathComponent("logs/session-retry.jsonl")
        let first = #"{"id":"old","timestamp":"2026-11-08T00:00:00Z","model":"old-model","usage":{"input_tokens":100,"output_tokens":20}}"#
        try writeJSONL([first], to: file)
        let detector = AIUsageLogDetector(qwenProjectsDirectory: root.appendingPathComponent("logs"), scanInterval: 0, enabledProviders: [.qwen])
        let old = try #require(detector.usageSamples().first)
        let repository = AIStateRepository(directoryURL: root.appendingPathComponent("state"))
        try repository.recordDetectedUsage([AIUsageSample(sourceID: old.legacySourceID! + "0", provider: .qwen,
                                                          timestamp: old.timestamp, inputTokens: 100, outputTokens: 20)])
        try appendJSONL(#"{"id":"new","timestamp":"2026-11-09T00:00:00Z","model":"new-model","usage":{"input_tokens":30,"output_tokens":5}}"#, to: file)
        let appended = try detector.usageSamples()
        #expect(appended.first { $0.model == "old-model" }?.genericContext == nil)
        #expect(appended.first { $0.model == "new-model" }?.genericContext != nil)
        try repository.recordDetectedUsage(appended)
        #expect(try repository.loadUsageSamples().map(\.totalTokens) == [120, 35])
        let cached = AIUsageLogDetector(qwenProjectsDirectory: root.appendingPathComponent("logs"), scanInterval: 60, enabledProviders: [.qwen])
        let scanned = try cached.usageSamples()
        #expect(scanned.compactMap(\.genericContext).count == 2)
        #expect(try cached.usageSamples().compactMap(\.genericContext).count == 2)
    }

    /// A replayed older snapshot must not erase growth or move the previously recorded tokens to the latest model.
    @Test(arguments: [false, true])
    func repeatedGenericRootIDKeepsTheGrowingSnapshotDuringWarmJSONLAppend(sameTimestamp: Bool) throws {
        let root = temporaryDirectory(named: "usage-generic-context-snapshots")
        defer { try? FileManager.default.removeItem(at: root) }
        let file = root.appendingPathComponent("logs/session-snapshots.jsonl")
        let first = #"{"id":"message","timestamp":"2026-11-08T00:00:00Z","model":"first","usage":{"input_tokens":100,"output_tokens":20}}"#
        try writeJSONL([first], to: file)
        let detector = AIUsageLogDetector(qwenProjectsDirectory: root.appendingPathComponent("logs"), scanInterval: 0, enabledProviders: [.qwen])
        let repository = AIStateRepository(directoryURL: root.appendingPathComponent("state"))
        let initial = try detector.usageSamples()
        #expect(try repository.recordDetectedUsage(initial) == 1)
        let secondDate = sameTimestamp ? "2026-11-08T00:00:00Z" : "2026-11-10T00:00:00Z"
        try appendJSONL("{\"id\":\"message\",\"timestamp\":\"\(secondDate)\",\"model\":\"second\",\"usage\":{\"input_tokens\":150,\"output_tokens\":30}}", to: file)
        let growing = try detector.usageSamples()
        #expect(growing.count == 1)
        #expect(growing.first?.totalTokens == 180)
        #expect(growing.first?.model == "second")
        #expect(growing.first?.sourceID == initial.first?.sourceID)
        #expect(try repository.recordDetectedUsage(growing) == 1)
        let history = try repository.loadUsageHistory()
        #expect(history.usageSamples.map(\.totalTokens) == (sameTimestamp ? [180] : [120, 60]))
        #expect(history.modelUsageSamples.map(\.totalTokens).sorted() == [60, 120])
        #expect(history.modelUsageSamples.first { $0.model == "second" }?.totalTokens == 60)
        try appendJSONL(first, to: file)
        #expect(try repository.recordDetectedUsage(detector.usageSamples()) == 0)
        #expect(try repository.loadUsageHistory() == history)
        let restarted = AIUsageLogDetector(qwenProjectsDirectory: root.appendingPathComponent("logs"), enabledProviders: [.qwen])
        #expect(try repository.recordDetectedUsage(restarted.usageSamples()) == 0)
        #expect(try repository.loadUsageHistory() == history)
    }

    /// Immediate retries need the same proof after rollback, or establishing a baseline would swallow the recoverable delta.
    @Test
    func cachedGenericContextSurvivesAnImmediateDatabaseTransactionFailure() throws {
        let root = temporaryDirectory(named: "usage-generic-context-transaction")
        defer { try? FileManager.default.removeItem(at: root) }
        let file = root.appendingPathComponent("logs/session-transaction.json")
        try writeJSON(#"{"timestamp":"2026-11-08T00:00:00Z","messages":[{"id":"old","usage":{"input_tokens":100,"output_tokens":20}}]}"#, to: file)
        let oldDetector = AIUsageLogDetector(geminiSessionsDirectory: root.appendingPathComponent("logs"), enabledProviders: [.gemini])
        let old = try #require(oldDetector.usageSamples().first)
        let repository = AIStateRepository(directoryURL: root.appendingPathComponent("state"))
        try repository.recordDetectedUsage([AIUsageSample(sourceID: old.legacySourceID! + "0", provider: .gemini,
                                                          timestamp: old.timestamp, inputTokens: 100, outputTokens: 20)])
        let before = try repository.loadUsageHistory()
        try writeJSON(#"{"timestamp":"2026-11-08T00:00:00Z","messages":[{"id":"old","model":"current","usage":{"input_tokens":150,"output_tokens":20}},{"id":"new","model":"fresh","usage":{"input_tokens":30,"output_tokens":5}}]}"#, to: file)
        let detector = AIUsageLogDetector(geminiSessionsDirectory: root.appendingPathComponent("logs"), scanInterval: 60, enabledProviders: [.gemini])
        let current = try detector.usageSamples()
        try executeUsageFixtureSQL(repository.databaseURL, """
        CREATE TRIGGER fail_generic_baseline BEFORE INSERT ON detected_usage_events
        WHEN NEW.source_id LIKE '%-usage-v2-%'
        BEGIN SELECT RAISE(ABORT, 'fixture baseline write failure'); END
        """)
        #expect(throws: (any Error).self) { try repository.recordDetectedUsage(current) }
        #expect(try repository.loadUsageHistory() == before)
        try executeUsageFixtureSQL(repository.databaseURL, "DROP TRIGGER fail_generic_baseline")
        let retry = try detector.usageSamples()
        #expect(retry.compactMap(\.genericContext).count == 2)
        #expect(try repository.recordDetectedUsage(retry) == 1)
        #expect(try repository.loadUsageSamples().first?.totalTokens == 205)
        #expect(try repository.loadUsageHistory().modelUsageSamples.map(\.totalTokens).sorted() == [35, 50, 120])
        #expect(try repository.recordDetectedUsage(retry) == 0)
    }

    /// Rebuilding discarded evidence would rescan unchanged files and extend the lifetime of private root documents.
    @Test(arguments: ["json", "jsonl"])
    func unchangedGenericLogsReuseNumericCacheWithoutRebuildingDiscardedEvidence(extensionName: String) throws {
        let root = temporaryDirectory(named: "usage-generic-context-unchanged")
        defer { try? FileManager.default.removeItem(at: root) }
        let file = root.appendingPathComponent("logs/session-cache.\(extensionName)")
        let document = #"{"id":"message","timestamp":"2026-11-08T00:00:00Z","model":"current","usage":{"input_tokens":100,"output_tokens":20}}"#
        try writeJSON(document + (extensionName == "jsonl" ? "\n" : ""), to: file)
        let detector = AIUsageLogDetector(qwenProjectsDirectory: root.appendingPathComponent("logs"), scanInterval: 0, enabledProviders: [.qwen])
        let first = try detector.usageSamples()
        #expect(first.compactMap(\.genericContext).count == 1)
        let cached = try detector.usageSamples()
        #expect(cached == first)
        #expect(cached.compactMap(\.genericContext).isEmpty)
        let repository = AIStateRepository(directoryURL: root.appendingPathComponent("state"))
        let old = try #require(first.first)
        try repository.recordDetectedUsage([AIUsageSample(sourceID: old.legacySourceID! + "0", provider: .qwen,
                                                          timestamp: old.timestamp, inputTokens: 100, outputTokens: 20)])
        #expect(try repository.recordDetectedUsage(cached) == 0)
        try writeJSON(document.replacingOccurrences(of: "input_tokens\":100", with: "input_tokens\":150")
            + (extensionName == "jsonl" ? "\n" : ""), to: file)
        let changed = try detector.usageSamples()
        #expect(changed.compactMap(\.genericContext).count == 1)
        #expect(try repository.recordDetectedUsage(changed) == 1)
        #expect(try repository.loadUsageSamples().first?.totalTokens == 170)
        #expect(try repository.recordDetectedUsage(detector.usageSamples()) == 0)
    }

    /// Recovery examines a bounded complete candidate set; exceeding it retains history without partially matching a source.
    @Test(arguments: [32, 33])
    func genericContextCandidateBudgetPreservesFutureGrowth(messageCount: Int) throws {
        let root = temporaryDirectory(named: "usage-generic-context-candidates")
        defer { try? FileManager.default.removeItem(at: root) }
        let file = root.appendingPathComponent("logs/session-budget.json")
        try writeJSON(#"{"timestamp":"2026-11-08T00:00:00Z","messages":[{"id":"old","usage":{"input_tokens":100,"output_tokens":20}}]}"#, to: file)
        func samples() throws -> [AIUsageSample] {
            try AIUsageLogDetector(geminiSessionsDirectory: root.appendingPathComponent("logs"), enabledProviders: [.gemini]).usageSamples()
        }
        let old = try #require(samples().first)
        let repository = AIStateRepository(directoryURL: root.appendingPathComponent("state"))
        try repository.recordDetectedUsage([AIUsageSample(sourceID: old.legacySourceID! + "0", provider: .gemini,
                                                          timestamp: old.timestamp, inputTokens: 100, outputTokens: 20)])
        let fresh = (1..<messageCount).map { "{\"id\":\"new-\($0)\",\"model\":\"fresh\",\"usage\":{\"input_tokens\":1,\"output_tokens\":0}}" }.joined(separator: ",")
        try writeJSON("{\"timestamp\":\"2026-11-08T00:00:00Z\",\"messages\":[{\"id\":\"old\",\"usage\":{\"input_tokens\":150,\"output_tokens\":20}},\(fresh)]}", to: file)
        let current = try samples()
        try repository.recordDetectedUsage(current)
        #expect(try repository.loadUsageSamples().first?.totalTokens == (messageCount == 32 ? 201 : 120))
        var growth = try #require(current.first { $0.model == "fresh" })
        growth.inputTokens += 2
        #expect(try repository.recordDetectedUsage([growth]) == 1)
        #expect(try repository.loadUsageSamples().first?.totalTokens == (messageCount == 32 ? 203 : 122))
        #expect(try repository.recordDetectedUsage([growth]) == 0)
    }

    /// All messages in one root share its proof; a root over the byte limit keeps history and baselines future growth.
    @Test(arguments: [65_536, 65_537])
    func genericContextDocumentByteBudgetDoesNotCopyEvidencePerMessage(byteCount: Int) throws {
        let root = temporaryDirectory(named: "usage-generic-context-bytes")
        defer { try? FileManager.default.removeItem(at: root) }
        let file = root.appendingPathComponent("logs/session-bytes.json")
        let template: [String: Any] = ["timestamp": "2026-11-08T00:00:00Z", "padding": "",
                                       "messages": [["id": "one", "usage": ["input_tokens": 10, "output_tokens": 2]],
                                                    ["id": "two", "usage": ["input_tokens": 30, "output_tokens": 5]]]]
        let empty = try JSONSerialization.data(withJSONObject: template, options: [.sortedKeys])
        var document = template
        document["padding"] = String(repeating: "p", count: byteCount - empty.count)
        let data = try JSONSerialization.data(withJSONObject: document, options: [.sortedKeys])
        #expect(data.count == byteCount)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: file)
        let detector = AIUsageLogDetector(geminiSessionsDirectory: root.appendingPathComponent("logs"), enabledProviders: [.gemini])
        let samples = try detector.usageSamples()
        #expect(samples.count == 2)
        #expect(samples.compactMap(\.genericContext).count == (byteCount == 65_536 ? 2 : 0))
        if byteCount == 65_536 {
            #expect(samples[0].genericContext?.document == samples[1].genericContext?.document)
        }
        #expect(try detector.usageSamples() == samples)
        let repository = AIStateRepository(directoryURL: root.appendingPathComponent("state"))
        let legacyPrefix = try #require(samples.first?.legacySourceID)
        try repository.recordDetectedUsage(samples.enumerated().map { index, sample in
            AIUsageSample(sourceID: legacyPrefix + String(index), provider: sample.provider,
                          timestamp: sample.timestamp, inputTokens: sample.inputTokens, outputTokens: sample.outputTokens)
        })
        document["messages"] = [["id": "one", "usage": ["input_tokens": 20, "output_tokens": 2]],
                                ["id": "two", "usage": ["input_tokens": 30, "output_tokens": 5]]]
        try JSONSerialization.data(withJSONObject: document, options: [.sortedKeys]).write(to: file)
        let current = try AIUsageLogDetector(geminiSessionsDirectory: root.appendingPathComponent("logs"), enabledProviders: [.gemini]).usageSamples()
        #expect(try repository.recordDetectedUsage(current) == 0)
        #expect(try repository.loadUsageSamples().first?.totalTokens == 47)
        var growth = try #require(current.first { $0.inputTokens == 20 })
        growth.inputTokens += 10
        #expect(try repository.recordDetectedUsage([growth]) == 1)
        #expect(try repository.loadUsageSamples().first?.totalTokens == 57)
        #expect(try repository.recordDetectedUsage(current) == 0)
    }

    /// Exhausting shared evidence must not reuse another file's baseline or prevent later providers from recording usage.
    @Test(arguments: [false, true])
    func genericContextEvidenceBudgetIsSharedPerRootAndIsolatesFilesAndProviders(reverse: Bool) throws {
        let root = temporaryDirectory(named: "usage-generic-context-evidence")
        defer { try? FileManager.default.removeItem(at: root) }
        let repository = AIStateRepository(directoryURL: root.appendingPathComponent("state"))
        var old: [AIUsageSample] = []
        var files: [URL] = []
        for index in 0..<5 {
            let file = root.appendingPathComponent("logs/session-\(index).json")
            files.append(file)
            let text = "{\"timestamp\":\"2026-11-08T00:00:00Z\",\"messages\":[{\"id\":\"old-\(index)\",\"usage\":{\"input_tokens\":100,\"output_tokens\":20}}],\"padding\":\"\(String(repeating: "p", count: 58_000))\"}"
            try writeJSON(text, to: file)
            let prior = try AIUsageLogDetector(geminiSessionsDirectory: root.appendingPathComponent("empty"),
                                               enabledProviders: [.gemini], additionalLogFiles: [.gemini: [file]]).usageSamples()
            let sample = try #require(prior.first)
            old.append(AIUsageSample(sourceID: sample.legacySourceID! + "0", provider: .gemini,
                                     timestamp: sample.timestamp, inputTokens: 100, outputTokens: 20))
            try writeJSON(text.replacingOccurrences(of: "input_tokens\":100", with: "input_tokens\":150"), to: file)
        }
        try repository.recordDetectedUsage(old)
        let detector = AIUsageLogDetector(geminiSessionsDirectory: root.appendingPathComponent("empty"),
                                          scanInterval: 0, enabledProviders: [.gemini], additionalLogFiles: [.gemini: reverse ? Array(files.reversed()) : files])
        let current = try detector.usageSamples()
        let documents = Set(current.compactMap { $0.genericContext?.document })
        #expect(documents.reduce(0) { $0 + $1.count } <= AIGenericUsageContext.maximumEvidenceBytes)
        #expect(current.compactMap(\.genericContext).count == 4)
        #expect(try detector.usageSamples().compactMap(\.genericContext).isEmpty)
        let reordered = try AIUsageLogDetector(geminiSessionsDirectory: root.appendingPathComponent("empty"),
                                               enabledProviders: [.gemini], additionalLogFiles: [.gemini: Array(files.reversed())]).usageSamples()
        #expect(Set(reordered.filter { $0.genericContext != nil }.compactMap(\.sourceID))
            == Set(current.filter { $0.genericContext != nil }.compactMap(\.sourceID)))
        try repository.recordDetectedUsage(reverse ? Array(current.reversed()) : current)
        #expect(try repository.loadUsageSamples().first?.totalTokens == 800)
        var growth = try #require(current.first { $0.genericContext == nil })
        growth.inputTokens += 10
        try repository.recordDetectedUsage([growth])
        #expect(try repository.loadUsageSamples().first?.totalTokens == 810)
        let other = AIUsageSample(sourceID: "another-provider", provider: .qwen,
                                  timestamp: growth.timestamp, inputTokens: 30, outputTokens: 5, model: "qwen")
        #expect(try repository.recordDetectedUsage([other]) == 1)
        #expect(try repository.loadUsageSamples().first?.totalTokens == 845)
        #expect(try repository.recordDetectedUsage(current) == 0)
    }

    /// Roots that emit no numeric usage must leave evidence available for a later file's legacy growth.
    @Test(arguments: ["metadata", "zero", "invalid"])
    func nonUsageGenericJSONLRootsDoNotSpendAnotherFilesMigrationEvidence(kind: String) throws {
        let root = temporaryDirectory(named: "usage-generic-empty-evidence")
        defer { try? FileManager.default.removeItem(at: root) }
        let empty = root.appendingPathComponent("empty")
        let noise = root.appendingPathComponent("logs/a-events.jsonl")
        let session = root.appendingPathComponent("logs/z-session.jsonl")
        try writeJSONL([
            #"{"id":"old","timestamp":"2026-11-08T00:00:00Z","model":"model-a","usage":{"input_tokens":100,"output_tokens":20}}"#,
        ], to: session)
        let prior = try #require(AIUsageLogDetector(qwenProjectsDirectory: empty, enabledProviders: [.qwen],
                                                    additionalLogFiles: [.qwen: [session]]).usageSamples().first)
        let repository = AIStateRepository(directoryURL: root.appendingPathComponent("state"))
        let legacyPrefix = try #require(prior.legacySourceID)
        try repository.recordDetectedUsage([AIUsageSample(sourceID: legacyPrefix + "0", provider: .qwen,
                                                          timestamp: prior.timestamp, inputTokens: 100, outputTokens: 20)])
        let lines = try (0..<4).map { index -> String in
            var document: [String: Any] = ["id": "noise-\(index)", "type": ["metadata", "user", "tool"][index % 3],
                                           "padding": ""]
            switch kind {
            case "zero": document["usage"] = ["input_tokens": 0, "output_tokens": 0]
            case "invalid": document["usage"] = ["input_tokens": -10, "output_tokens": "invalid", "prompt_tokens": NSNull()]
            default: break
            }
            let emptyDocument = try JSONSerialization.data(withJSONObject: document, options: [.sortedKeys])
            document["padding"] = String(repeating: "p", count: 65_536 - emptyDocument.count)
            let data = try JSONSerialization.data(withJSONObject: document, options: [.sortedKeys])
            #expect(data.count == 65_536)
            return String(decoding: data, as: UTF8.self)
        }
        try writeJSONL(lines, to: noise)
        try writeJSONL([
            #"{"id":"old","timestamp":"2026-11-10T00:00:00Z","model":"model-a","usage":{"input_tokens":150,"output_tokens":20}}"#,
        ], to: session)
        let detector = AIUsageLogDetector(qwenProjectsDirectory: empty, scanInterval: 0, enabledProviders: [.qwen],
                                          additionalLogFiles: [.qwen: [session, noise]])
        let current = try detector.usageSamples()
        #expect(current.count == 1)
        #expect(current.first?.genericContext != nil)
        #expect(try repository.recordDetectedUsage(current) == 1)
        let history = try repository.loadUsageHistory()
        #expect(history.usageSamples.map(\.totalTokens) == [120, 50])
        #expect(history.modelUsageSamples.map(\.model) == [nil, "model-a"])
        #expect(try repository.recordDetectedUsage(detector.usageSamples()) == 0)
        #expect(try repository.loadUsageHistory() == history)
    }

    /// Cached input alone is real usage even when the ordinary input and output counters are zero.
    @Test(arguments: ["cache_creation_input_tokens", "cache_read_input_tokens"])
    func genericCacheInputOnlyUsageRetainsMigrationEvidence(cacheKey: String) throws {
        let root = temporaryDirectory(named: "usage-generic-cache-only-evidence")
        defer { try? FileManager.default.removeItem(at: root) }
        let file = root.appendingPathComponent("logs/session-cache-only.jsonl")
        try writeJSONL([
            "{\"id\":\"cached\",\"timestamp\":\"2026-11-08T00:00:00Z\",\"model\":\"cache-model\",\"usage\":{\"input_tokens\":0,\"output_tokens\":0,\"\(cacheKey)\":10}}",
        ], to: file)
        let detector = AIUsageLogDetector(qwenProjectsDirectory: root.appendingPathComponent("empty"),
                                          scanInterval: 0, enabledProviders: [.qwen], additionalLogFiles: [.qwen: [file]])
        let samples = try detector.usageSamples()
        #expect(samples.count == 1)
        let sample = try #require(samples.first)
        #expect(sample.inputTokens == 10)
        #expect(sample.outputTokens == 0)
        #expect(sample.model == "cache-model")
        #expect(sample.genericContext != nil)
        let repository = AIStateRepository(directoryURL: root.appendingPathComponent("state"))
        #expect(try repository.recordDetectedUsage(samples) == 1)
        let history = try repository.loadUsageHistory()
        #expect(history.usageSamples.map(\.totalTokens) == [10])
        #expect(history.modelUsageSamples.map(\.model) == ["cache-model"])
        #expect(try repository.recordDetectedUsage(detector.usageSamples()) == 0)
        #expect(try repository.loadUsageHistory() == history)
    }

    @Test
    func incrementalVerificationStaysBoundedForLargeUsageLogs() {
        let largeLogBytes = UInt64(80 * 1_024 * 1_024)
        #expect(AIUsageLogDetector.incrementalVerificationByteCount(
            for: largeLogBytes
        ) == 8 * 1_024)
    }

    @Test
    func defaultScanKeepsEveryUsageSample() {
        let detector = AIUsageLogDetector()

        #expect(detector.maxFilesPerProvider == .max)
        #expect(detector.maxBytesPerFile == .max)
        #expect(detector.maxSamplesPerFile == .max)
    }

    @Test
    func defaultScanReadsStructuredJSONLargerThanFormerLimit() throws {
        let root = temporaryDirectory(named: "usage-log-large-json")
        defer { try? FileManager.default.removeItem(at: root) }
        let gemini = root.appendingPathComponent("gemini", isDirectory: true)
        let empty = root.appendingPathComponent("empty", isDirectory: true)
        let padding = String(repeating: "x", count: 4 * 1_024 * 1_024)
        try writeJSON(
            """
            [{"timestamp":"2026-07-26T00:02:00.000Z","padding":"\(padding)","model":"gemini-2.5-pro","usageMetadata":{"promptTokenCount":90,"candidatesTokenCount":12}}]
            """,
            to: gemini.appendingPathComponent("session-2026-07-26.json")
        )

        let detector = AIUsageLogDetector(
            codexSessionsDirectory: empty,
            claudeProjectsDirectory: empty,
            geminiSessionsDirectory: gemini,
            grokSessionsDirectory: empty,
            qwenProjectsDirectory: empty,
            piSessionsDirectory: empty,
            qoderRoots: [],
            copilotUsageLogRoots: []
        )

        let sample = try #require(detector.usageSamples().first)
        #expect(sample.provider == .gemini)
        #expect(sample.inputTokens == 90)
        #expect(sample.outputTokens == 12)
    }

    @Test
    func preservesLargeTokenValuesWithoutOverflowingOrDroppingUsage() throws {
        let root = temporaryDirectory(named: "usage-log-large-token-values")
        defer { try? FileManager.default.removeItem(at: root) }
        let qwen = root.appendingPathComponent("qwen", isDirectory: true)
        let empty = root.appendingPathComponent("empty", isDirectory: true)
        try writeJSONL([
            """
            {"timestamp":"2026-07-26T00:02:00.000Z","model":"qwen3-coder","usage":{"input_tokens":\(UInt64.max),"output_tokens":1}}
            """,
            """
            {"timestamp":"2026-07-26T00:03:00.000Z","model":"qwen3-coder","usage":{"input_tokens":\(Int.max - 1),"output_tokens":2,"cache_creation_input_tokens":2}}
            """,
        ], to: qwen.appendingPathComponent("project/session.jsonl"))

        let detector = AIUsageLogDetector(
            codexSessionsDirectory: empty,
            claudeProjectsDirectory: empty,
            geminiSessionsDirectory: empty,
            grokSessionsDirectory: empty,
            qwenProjectsDirectory: qwen,
            piSessionsDirectory: empty,
            qoderRoots: [],
            copilotUsageLogRoots: []
        )

        let samples = try detector.usageSamples()
        #expect(samples.map(\.inputTokens) == [Int.max, Int.max])
        #expect(samples.map(\.outputTokens) == [1, 2])
    }

    @Test
    func preservesGrokUsageWhenTheTokenTotalWouldOverflow() throws {
        let root = temporaryDirectory(named: "usage-log-grok-overflow")
        defer { try? FileManager.default.removeItem(at: root) }
        let grok = root.appendingPathComponent("grok", isDirectory: true)
        let empty = root.appendingPathComponent("empty", isDirectory: true)
        try writeJSONL([
            """
            {"timestamp":1785024180,"method":"_x.ai/session/update","params":{"sessionId":"grok-session","update":{"prompt_id":"grok-overflow","usage":{"inputTokens":\(Int.max),"outputTokens":1}}}}
            """,
        ], to: grok.appendingPathComponent("session/updates.jsonl"))

        let detector = AIUsageLogDetector(
            codexSessionsDirectory: empty,
            claudeProjectsDirectory: empty,
            geminiSessionsDirectory: empty,
            grokSessionsDirectory: grok,
            qwenProjectsDirectory: empty,
            piSessionsDirectory: empty,
            qoderRoots: [],
            copilotUsageLogRoots: []
        )

        let sample = try #require(detector.usageSamples().first)
        #expect(sample.inputTokens == Int.max)
        #expect(sample.outputTokens == 1)
        #expect(sample.totalTokens == Int.max)
    }

    @Test
    func defaultScanReadsUsageInsideLongJSONLRecord() throws {
        let root = temporaryDirectory(named: "usage-log-long-jsonl")
        defer { try? FileManager.default.removeItem(at: root) }
        let codex = root.appendingPathComponent("codex", isDirectory: true)
        let empty = root.appendingPathComponent("empty", isDirectory: true)
        let padding = String(repeating: "x", count: 256 * 1_024)
        try writeJSONL([
            """
            {"timestamp":"2026-07-24T00:00:00.000Z","padding":"\(padding)","type":"event_msg","payload":{"type":"token_count","info":{"total_token_usage":{"input_tokens":240,"output_tokens":60},"last_token_usage":{"input_tokens":240,"output_tokens":60}}}}
            """,
        ], to: codex.appendingPathComponent("2026/07/24/rollout.jsonl"))

        let detector = AIUsageLogDetector(
            codexSessionsDirectory: codex,
            claudeProjectsDirectory: empty,
            geminiSessionsDirectory: empty,
            grokSessionsDirectory: empty,
            qwenProjectsDirectory: empty,
            piSessionsDirectory: empty,
            qoderRoots: [],
            copilotUsageLogRoots: []
        )

        let sample = try #require(detector.usageSamples().first)
        #expect(sample.provider == .codex)
        #expect(sample.inputTokens == 240)
        #expect(sample.outputTokens == 60)
    }

    @Test
    func parsesAllStructuredProvidersAfterOversizedLogEntries() throws {
        let root = temporaryDirectory(named: "usage-log-all-providers")
        defer { try? FileManager.default.removeItem(at: root) }
        let codex = root.appendingPathComponent("codex", isDirectory: true)
        let claude = root.appendingPathComponent("claude", isDirectory: true)
        let gemini = root.appendingPathComponent("gemini", isDirectory: true)
        let grok = root.appendingPathComponent("grok", isDirectory: true)
        let qwen = root.appendingPathComponent("qwen", isDirectory: true)
        let empty = root.appendingPathComponent("empty", isDirectory: true)
        let qoder = root.appendingPathComponent("qoder", isDirectory: true)
        let ignoredPayload = String(repeating: "x", count: 6_000)

        try writeJSONL([
            "{\"type\":\"ignored\",\"payload\":\"\(ignoredPayload)\"}",
            """
            {"type":"assistant","timestamp":"2026-07-26T00:01:00.000Z","message":{"id":"claude-one","model":"claude-opus","usage":{"input_tokens":10,"output_tokens":5,"cache_creation_input_tokens":20,"cache_read_input_tokens":30}}}
            """,
        ], to: claude.appendingPathComponent("session.jsonl"))
        try writeJSON(
            """
            [{"timestamp":"2026-07-26T00:02:00.000Z","ignored":"\(ignoredPayload)","model":"gemini-2.5-pro","usageMetadata":{"promptTokenCount":90,"candidatesTokenCount":12}}]
            """,
            to: gemini.appendingPathComponent("session-2026-07-26.json")
        )
        try writeJSONL([
            "{\"type\":\"ignored\",\"payload\":\"\(ignoredPayload)\"}",
            """
            {"timestamp":1785024180,"method":"_x.ai/session/update","params":{"sessionId":"grok-session","update":{"prompt_id":"grok-one","usage":{"inputTokens":100,"outputTokens":20,"modelUsage":{"grok-4.5":{}}}}}}
            """,
            """
            {"timestamp":1785024240,"method":"_x.ai/session/update","params":{"sessionId":"grok-session","update":{"prompt_id":"grok-two","usage":{"inputTokens":160,"outputTokens":50,"modelUsage":{"grok-4.5":{}}}}}}
            """,
        ], to: grok.appendingPathComponent("session/updates.jsonl"))
        try writeJSONL([
            "{\"type\":\"ignored\",\"payload\":\"\(ignoredPayload)\"}",
            """
            {"timestamp":"2026-07-26T00:04:00.000Z","model":"qwen3-coder","usage":{"prompt_tokens":15,"completion_tokens":3}}
            """,
        ], to: qwen.appendingPathComponent("project/session.jsonl"))
        try writeJSONL([
            "{\"type\":\"ignored\",\"payload\":\"\(ignoredPayload)\"}",
            """
            {"timestamp":"2026-07-26T00:05:00.000Z","model":"qoder-max","usage":{"input_tokens":6,"output_tokens":4,"cache_creation_input_tokens":7,"cache_read_input_tokens":8}}
            """,
        ], to: qoder.appendingPathComponent("logs/sessions/session-one/segments/one.jsonl"))
        let detector = AIUsageLogDetector(
            codexSessionsDirectory: codex,
            claudeProjectsDirectory: claude,
            geminiSessionsDirectory: gemini,
            grokSessionsDirectory: grok,
            qwenProjectsDirectory: qwen,
            piSessionsDirectory: empty,
            qoderRoots: [qoder],
            maxBytesPerFile: 4_096
        )

        let samples = try detector.usageSamples()
        #expect(samples.filter { $0.provider == .claude }.map(\.inputTokens) == [60])
        #expect(samples.filter { $0.provider == .gemini }.map(\.inputTokens) == [90])
        #expect(samples.filter { $0.provider == .gemini }.map(\.outputTokens) == [12])
        #expect(samples.filter { $0.provider == .grok }.map(\.inputTokens) == [100, 60])
        #expect(samples.filter { $0.provider == .grok }.map(\.outputTokens) == [20, 30])
        #expect(samples.filter { $0.provider == .qwen }.map(\.inputTokens) == [15])
        #expect(samples.filter { $0.provider == .coder }.map(\.inputTokens) == [21])
        #expect(samples.filter { $0.provider == .coder }.map(\.outputTokens) == [4])
    }

    @Test
    func appendingGrokUsageRetainsCumulativeSessionState() throws {
        let root = temporaryDirectory(named: "usage-log-grok-append")
        defer { try? FileManager.default.removeItem(at: root) }
        let grok = root.appendingPathComponent("grok", isDirectory: true)
        let empty = root.appendingPathComponent("empty", isDirectory: true)
        let log = grok.appendingPathComponent("session/updates.jsonl")

        try writeJSONL([
            """
            {"timestamp":1785024180,"method":"_x.ai/session/update","params":{"sessionId":"grok-session","update":{"prompt_id":"grok-one","usage":{"inputTokens":100,"outputTokens":20}}}}
            """,
        ], to: log)

        let detector = AIUsageLogDetector(
            codexSessionsDirectory: empty,
            claudeProjectsDirectory: empty,
            geminiSessionsDirectory: empty,
            grokSessionsDirectory: grok,
            qwenProjectsDirectory: empty,
            piSessionsDirectory: empty,
            qoderRoots: [],
            scanInterval: 0
        )
        #expect(try detector.usageSamples().map(\.inputTokens) == [100])

        try appendJSONL(
            """
            {"timestamp":1785024240,"method":"_x.ai/session/update","params":{"sessionId":"grok-session","update":{"prompt_id":"grok-two","usage":{"inputTokens":160,"outputTokens":50}}}}
            """,
            to: log
        )

        let samples = try detector.usageSamples()
        #expect(samples.map(\.inputTokens) == [100, 60])
        #expect(samples.map(\.outputTokens) == [20, 30])
    }

    @Test
    func grokBuildCompletedTurnsBackfillIndependentlyAndDoNotReplayAfterRestart() throws {
        let root = temporaryDirectory(named: "usage-grok-build-turns")
        defer { try? FileManager.default.removeItem(at: root) }
        let log = root.appendingPathComponent("sessions/project/session/updates.jsonl")
        let first = #"{"timestamp":1796086800000,"method":"_x.ai/session/update","params":{"sessionId":"session","update":{"sessionUpdate":"turn_completed","prompt_id":"one","usage":{"inputTokens":100,"outputTokens":20,"cachedReadTokens":60,"cacheCreationTokens":15,"reasoningTokens":10,"modelUsage":{"grok-4.7-build":{}}}}}}"#
        let second = #"{"timestamp":1796086860000,"method":"_x.ai/session/update","params":{"sessionId":"session","update":{"sessionUpdate":"turn_completed","prompt_id":"two","usage":{"inputTokens":70,"outputTokens":30,"modelUsage":{"grok-4.7-build":{}}}}}}"#
        try writeJSONL([first], to: log)
        func makeDetector() -> AIUsageLogDetector {
            AIUsageLogDetector(grokSessionsDirectory: root.appendingPathComponent("sessions"),
                               scanInterval: 0, enabledProviders: [.grok])
        }
        let detector = makeDetector()
        let repository = AIStateRepository(directoryURL: root.appendingPathComponent("state"))
        _ = try repository.recordDetectedUsage(detector.usageSamples())

        try appendJSONL(second, to: log)
        try appendJSONL(second, to: log)
        let samples = try detector.usageSamples()
        #expect(samples.map(\.inputTokens) == [100, 70])
        #expect(samples.map(\.outputTokens) == [20, 30])
        #expect(samples.map(\.model) == ["grok-4.7-build", "grok-4.7-build"])
        #expect(samples.map(\.timestamp) == [Date(timeIntervalSince1970: 1_796_086_800),
                                             Date(timeIntervalSince1970: 1_796_086_860)])

        _ = try repository.recordDetectedUsage(samples)
        _ = try repository.recordDetectedUsage(makeDetector().usageSamples())
        let history = try repository.loadUsageHistory()
        #expect(history.usageSamples.map(\.totalTokens) == [220])
        #expect(history.modelUsageSamples.map(\.totalTokens) == [220])
    }

    @Test(arguments: [false, true])
    func grokBuildAndLegacyUsageSharePromptAccounting(completedFirst: Bool) throws {
        let root = temporaryDirectory(named: "usage-grok-build-mixed")
        defer { try? FileManager.default.removeItem(at: root) }
        let log = root.appendingPathComponent("sessions/project/session/updates.jsonl")
        func line(_ kind: String, _ prompt: String, _ input: Int, _ output: Int, _ time: Int) -> String {
            """
            {"timestamp":\(time),"method":"_x.ai/session/update","params":{"sessionId":"session","update":{"sessionUpdate":"\(kind)","prompt_id":"\(prompt)","usage":{"inputTokens":\(input),"outputTokens":\(output)}}}}
            """
        }
        let completed = line("turn_completed", "one", 100, 20, 1_796_086_800_000)
        let legacy = line("grok_usage", "one", 60, 10, 1_796_086_799_000)
        try writeJSONL(completedFirst ? [completed, legacy] : [legacy, completed], to: log)
        let detector = AIUsageLogDetector(grokSessionsDirectory: root.appendingPathComponent("sessions"),
                                          scanInterval: 0, enabledProviders: [.grok])
        let repository = AIStateRepository(directoryURL: root.appendingPathComponent("state"))
        _ = try repository.recordDetectedUsage(detector.usageSamples())
        #expect(try detector.usageSamples().map(\.totalTokens).reduce(0, +) == 120)

        try appendJSONL(line("session_stats", "one", 100, 20, 1_796_086_801_000), to: log)
        try appendJSONL(line("turn_completed", "one", 100, 20, 1_796_086_802_000), to: log)
        try appendJSONL(line("turn_completed", "two", 70, 30, 1_796_086_860_000), to: log)
        try appendJSONL(line("session_stats", "two", 170, 50, 1_796_086_861_000), to: log)
        try appendJSONL(line("grok_usage", "three", 190, 60, 1_796_086_920_000), to: log)
        try appendJSONL(line("turn_completed", "three", 20, 10, 1_796_086_921_000), to: log)
        let samples = try detector.usageSamples()
        #expect(samples.map(\.inputTokens).reduce(0, +) == 190)
        #expect(samples.map(\.outputTokens).reduce(0, +) == 60)
        _ = try repository.recordDetectedUsage(samples)
        let restarted = AIUsageLogDetector(grokSessionsDirectory: root.appendingPathComponent("sessions"),
                                           enabledProviders: [.grok])
        #expect(try repository.recordDetectedUsage(restarted.usageSamples()) == 0)
        #expect(try repository.loadUsageHistory().usageSamples.map(\.totalTokens) == [250])
    }

    @Test
    func grokBuildRetainsModelsAndDatesAndScopesRepeatedPromptsToTheirSession() throws {
        let root = temporaryDirectory(named: "usage-grok-build-metadata")
        defer { try? FileManager.default.removeItem(at: root) }
        let first = #"{"timestamp":1796086800000,"method":"_x.ai/session/update","params":{"sessionId":"first-session","update":{"sessionUpdate":"turn_completed","prompt_id":"shared","usage":{"inputTokens":10,"outputTokens":2,"modelUsage":{"grok-build":{}}}}}}"#
        let duplicate = first.replacingOccurrences(of: "1796086800000", with: "1796086860000")
        let next = #"{"timestamp":1796173200000,"method":"_x.ai/session/update","params":{"sessionId":"first-session","update":{"sessionUpdate":"turn_completed","prompt_id":"next","usage":{"inputTokens":30,"outputTokens":5,"modelUsage":{"grok-mini":{}}}}}}"#
        let other = #"{"timestamp":1796173260000,"method":"_x.ai/session/update","params":{"sessionId":"second-session","update":{"sessionUpdate":"turn_completed","prompt_id":"shared","usage":{"inputTokens":20,"outputTokens":3,"modelUsage":{"grok-build":{},"grok-mini":{}}}}}}"#
        let log = root.appendingPathComponent("sessions/project/updates.jsonl")
        try writeJSONL([first, duplicate, next, other], to: log)
        try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSince1970: 2_000_000_000)],
                                              ofItemAtPath: log.path)
        let samples = try AIUsageLogDetector(grokSessionsDirectory: root.appendingPathComponent("sessions"),
                                             enabledProviders: [.grok]).usageSamples()
        #expect(samples.map(\.totalTokens) == [12, 35, 23])
        #expect(samples.map(\.model) == ["grok-build", "grok-mini", nil])
        #expect(samples.map(\.timestamp) == [Date(timeIntervalSince1970: 1_796_086_800),
                                             Date(timeIntervalSince1970: 1_796_173_200),
                                             Date(timeIntervalSince1970: 1_796_173_260)])
        let repository = AIStateRepository(directoryURL: root.appendingPathComponent("state"))
        _ = try repository.recordDetectedUsage(samples)
        #expect(try repository.loadUsageHistory().usageSamples.map(\.totalTokens) == [12, 58])
        #expect(try repository.loadUsageHistory().modelUsageSamples.filter { $0.model != nil }.map(\.totalTokens).sorted() == [12, 35])
    }

    @Test(arguments: [1, 31, 256])
    func grokBuildRecoversAfterDamagedAndPartiallyWrittenUsage(chunkSize: Int) throws {
        let root = temporaryDirectory(named: "usage-grok-build-recovery")
        defer { try? FileManager.default.removeItem(at: root) }
        let log = root.appendingPathComponent("sessions/project/updates.jsonl")
        let valid = #"{"timestamp":1796086800000,"method":"_x.ai/session/update","params":{"sessionId":"session","update":{"sessionUpdate":"turn_completed","prompt_id":"one","usage":{"inputTokens":10,"outputTokens":2}}}}"#
        try writeJSONL(["{truncated", valid.replacingOccurrences(of: #""usage":{"inputTokens":10,"outputTokens":2}"#, with: #""usage":null"#)], to: log)
        let detector = AIUsageLogDetector(grokSessionsDirectory: root.appendingPathComponent("sessions"),
                                          scanInterval: 0, enabledProviders: [.grok])
        #expect(try detector.usageSamples().isEmpty)
        let data = Data(valid.utf8)
        let handle = try FileHandle(forWritingTo: log)
        defer { try? handle.close() }
        try handle.seekToEnd()
        for offset in stride(from: 0, to: data.count, by: chunkSize) {
            let end = min(offset + chunkSize, data.count)
            try handle.write(contentsOf: data[offset..<end])
            #expect(try detector.usageSamples().count == (end == data.count ? 1 : 0))
        }
        #expect(try detector.usageSamples().map(\.totalTokens) == [12])
        try handle.write(contentsOf: Data(("\n" + valid.replacingOccurrences(of: "1796086800000", with: "1796086860000") + "\n").utf8))
        #expect(try detector.usageSamples().map(\.totalTokens) == [12])
    }

    @Test
    func grokBuildBoundsUsageAndRecoversFromSeededInvalidUpdates() throws {
        let root = temporaryDirectory(named: "usage-grok-build-boundaries")
        defer { try? FileManager.default.removeItem(at: root) }
        let log = root.appendingPathComponent("sessions/project/updates.jsonl")
        let prefix = #"{"timestamp":1796086800000,"method":"_x.ai/session/update","params":{"sessionId":"session","update":{"sessionUpdate":"turn_completed","prompt_id":"one","usage":{"inputTokens":10,"outputTokens":2}}}}"#
        let invalid = ["{truncated", "[]", #"{"usage":{"inputTokens":100}}"#,
                       prefix.replacingOccurrences(of: #""usage":{"inputTokens":10,"outputTokens":2}"#, with: #""usage":true"#),
                       prefix.replacingOccurrences(of: #""prompt_id":"one""#, with: #""prompt_id":null"#),
                       prefix.replacingOccurrences(of: #""sessionId":"session""#, with: #""sessionId":123"#),
                       prefix.replacingOccurrences(of: "_x.ai/session/update", with: "unrelated"),
                       prefix.replacingOccurrences(of: #""inputTokens":10,"outputTokens":2"#, with: #""inputTokens":-1,"outputTokens":"NaN""#)]
        var seed: UInt64 = 0x670B
        var lines = [String]()
        for _ in 0..<64 {
            seed = seed &* 6_364_136_223_846_793_005 &+ 1
            lines.append(invalid[Int(seed % UInt64(invalid.count))])
        }
        let oversized = prefix.replacingOccurrences(of: #""prompt_id":"one""#, with: #""prompt_id":"oversized","padding":""# + String(repeating: "x", count: 5_000) + #"""#)
        lines.append(oversized)
        lines.append(prefix)
        lines.append(prefix.replacingOccurrences(of: #""prompt_id":"one""#, with: #""prompt_id":"two""#)
            .replacingOccurrences(of: "1796086800000", with: "1796086860000")
            .replacingOccurrences(of: #""inputTokens":10,"outputTokens":2"#, with: "\"inputTokens\":\(Int.max),\"outputTokens\":1"))
        lines.append(prefix.replacingOccurrences(of: #""prompt_id":"one""#, with: #""prompt_id":"three""#)
            .replacingOccurrences(of: "1796086800000", with: "1796086920000"))
        try writeJSONL(lines, to: log)
        let detector = AIUsageLogDetector(grokSessionsDirectory: root.appendingPathComponent("sessions"),
                                          maxBytesPerFile: 4_096, maxSamplesPerFile: 2,
                                          enabledProviders: [.grok])
        let samples = try detector.usageSamples()
        #expect(samples.map(\.inputTokens) == [Int.max, 10])
        #expect(samples.map(\.outputTokens) == [1, 2])
        #expect(samples.map(\.totalTokens) == [Int.max, 12])
        #expect(try detector.usageSamples() == samples)
    }

    @Test @MainActor
    func monitorKeepsGrokPromptDeltasAcrossRepeatedScansAndRestart() throws {
        let root = temporaryDirectory(named: "usage-monitor-grok-cumulative")
        defer { try? FileManager.default.removeItem(at: root) }
        let stateDirectory = root.appendingPathComponent("state", isDirectory: true)
        let grok = root.appendingPathComponent("grok", isDirectory: true)
        let empty = root.appendingPathComponent("empty", isDirectory: true)
        let log = grok.appendingPathComponent("session/updates.jsonl")
        try writeJSONL([
            """
            {"timestamp":1785024180,"method":"_x.ai/session/update","params":{"sessionId":"grok-session","update":{"prompt_id":"grok-one","usage":{"inputTokens":100,"outputTokens":0}}}}
            """,
        ], to: log)

        func makeDetector() -> AIUsageLogDetector {
            AIUsageLogDetector(
                codexSessionsDirectory: empty,
                claudeProjectsDirectory: empty,
                geminiSessionsDirectory: empty,
                grokSessionsDirectory: grok,
                qwenProjectsDirectory: empty,
                piSessionsDirectory: empty,
                qoderRoots: [],
                copilotUsageLogRoots: [],
                scanInterval: 0
            )
        }

        let monitor = AIStateMonitor(
            directoryURL: stateDirectory,
            activityDetectors: [],
            usageDetectors: [makeDetector()]
        )
        monitor.reload()
        #expect(try AIStateRepository(directoryURL: stateDirectory).load().usageSamples.first?.totalTokens == 100)

        try appendJSONL(
            """
            {"timestamp":1785024240,"method":"_x.ai/session/update","params":{"sessionId":"grok-session","update":{"prompt_id":"grok-one","usage":{"inputTokens":160,"outputTokens":0}}}}
            """,
            to: log
        )
        monitor.reload()
        #expect(try AIStateRepository(directoryURL: stateDirectory).load().usageSamples.first?.totalTokens == 160)

        monitor.reload()
        #expect(try AIStateRepository(directoryURL: stateDirectory).load().usageSamples.first?.totalTokens == 160)

        let restartedMonitor = AIStateMonitor(
            directoryURL: stateDirectory,
            activityDetectors: [],
            usageDetectors: [makeDetector()]
        )
        restartedMonitor.reload()
        #expect(try AIStateRepository(directoryURL: stateDirectory).load().usageSamples.first?.totalTokens == 160)
    }

    @Test
    func parsesCopilotCLIUsageEventsIncludingCacheTokens() throws {
        let root = temporaryDirectory(named: "usage-log-copilot-cli")
        defer { try? FileManager.default.removeItem(at: root) }
        let copilot = root.appendingPathComponent("copilot", isDirectory: true)
        let empty = root.appendingPathComponent("empty", isDirectory: true)
        try writeJSONL([
            """
            {"id":"usage-one","timestamp":"2026-07-26T00:07:00.000Z","type":"assistant.usage","data":{"model":"gpt-5","inputTokens":100,"outputTokens":20,"cacheReadTokens":30,"cacheWriteTokens":40}}
            """,
        ], to: copilot.appendingPathComponent("events.jsonl"))

        let detector = AIUsageLogDetector(
            codexSessionsDirectory: empty,
            claudeProjectsDirectory: empty,
            geminiSessionsDirectory: empty,
            grokSessionsDirectory: empty,
            qwenProjectsDirectory: empty,
            piSessionsDirectory: empty,
            qoderRoots: [],
            copilotUsageLogRoots: [copilot]
        )

        let samples = try detector.usageSamples()
        #expect(samples.count == 1)
        #expect(samples[0].provider == .copilot)
        #expect(samples[0].inputTokens == 170)
        #expect(samples[0].outputTokens == 20)
        #expect(samples[0].model == "gpt-5")
    }

    @Test
    func parsesCopilotVSCodeDiagnosticUsageAndShutdownSummary() throws {
        let root = temporaryDirectory(named: "usage-log-copilot-vscode")
        defer { try? FileManager.default.removeItem(at: root) }
        let copilot = root.appendingPathComponent("copilot-diagnostics", isDirectory: true)
        let empty = root.appendingPathComponent("empty", isDirectory: true)
        try writeJSONL([
            """
            {"id":"diagnostic-one","timestamp":"2026-07-26T00:08:00.000Z","llm_request":{"attrs":{"model":"gpt-4.1","inputTokens":12,"outputTokens":4,"cacheReadTokens":6,"cacheWriteTokens":8}}}
            """,
        ], to: copilot.appendingPathComponent("vscode.jsonl"))
        try writeJSONL([
            """
            {"id":"shutdown-one","timestamp":"2026-07-26T00:09:00.000Z","type":"session.shutdown","data":{"modelMetrics":{"claude-sonnet":{"usage":{"inputTokens":120,"outputTokens":15,"cacheReadTokens":20,"cacheWriteTokens":30}}}}}
            """,
        ], to: copilot.appendingPathComponent("summary.jsonl"))

        let detector = AIUsageLogDetector(
            codexSessionsDirectory: empty,
            claudeProjectsDirectory: empty,
            geminiSessionsDirectory: empty,
            grokSessionsDirectory: empty,
            qwenProjectsDirectory: empty,
            piSessionsDirectory: empty,
            qoderRoots: [],
            copilotUsageLogRoots: [copilot]
        )

        let samples = try detector.usageSamples()
        #expect(samples.map(\.inputTokens) == [26, 170])
        #expect(samples.map(\.outputTokens) == [4, 15])
        #expect(samples.map(\.model) == ["gpt-4.1", "claude-sonnet"])
    }

    @Test
    func prefersCopilotDetailedUsageOverSessionShutdownSummary() throws {
        let root = temporaryDirectory(named: "usage-log-copilot-deduplication")
        defer { try? FileManager.default.removeItem(at: root) }
        let copilot = root.appendingPathComponent("copilot", isDirectory: true)
        let empty = root.appendingPathComponent("empty", isDirectory: true)
        try writeJSONL([
            """
            {"id":"usage-one","timestamp":"2026-07-26T00:10:00.000Z","type":"assistant.usage","data":{"model":"gpt-5","inputTokens":100,"outputTokens":20}}
            """,
            """
            {"id":"shutdown-one","timestamp":"2026-07-26T00:11:00.000Z","type":"session.shutdown","data":{"modelMetrics":{"gpt-5":{"usage":{"inputTokens":100,"outputTokens":20,"cacheReadTokens":0,"cacheWriteTokens":0}}}}}
            """,
        ], to: copilot.appendingPathComponent("events.jsonl"))

        let detector = AIUsageLogDetector(
            codexSessionsDirectory: empty,
            claudeProjectsDirectory: empty,
            geminiSessionsDirectory: empty,
            grokSessionsDirectory: empty,
            qwenProjectsDirectory: empty,
            piSessionsDirectory: empty,
            qoderRoots: [],
            copilotUsageLogRoots: [copilot]
        )

        let samples = try detector.usageSamples()
        #expect(samples.count == 1)
        #expect(samples[0].inputTokens == 100)
        #expect(samples[0].outputTokens == 20)
    }

    @Test
    func replacingACopilotShutdownSummaryWithLaterDetailedUsageDoesNotDoubleCount() throws {
        let root = temporaryDirectory(named: "usage-log-copilot-incremental")
        defer { try? FileManager.default.removeItem(at: root) }
        let copilot = root.appendingPathComponent("copilot", isDirectory: true)
        let empty = root.appendingPathComponent("empty", isDirectory: true)
        let log = copilot.appendingPathComponent("events.jsonl")
        try writeJSONL([
            """
            {"id":"shutdown-one","timestamp":"2026-07-26T00:12:00.000Z","type":"session.shutdown","data":{"modelMetrics":{"gpt-5":{"usage":{"inputTokens":140,"outputTokens":30,"cacheReadTokens":0,"cacheWriteTokens":0}}}}}
            """,
        ], to: log)

        let detector = AIUsageLogDetector(
            codexSessionsDirectory: empty,
            claudeProjectsDirectory: empty,
            geminiSessionsDirectory: empty,
            grokSessionsDirectory: empty,
            qwenProjectsDirectory: empty,
            piSessionsDirectory: empty,
            qoderRoots: [],
            copilotUsageLogRoots: [copilot],
            scanInterval: 0
        )
        #expect(try detector.usageSamples().map(\.inputTokens) == [140])

        try appendJSONL(
            """
            {"id":"usage-one","timestamp":"2026-07-26T00:13:00.000Z","type":"assistant.usage","data":{"model":"gpt-5","inputTokens":100,"outputTokens":20}}
            """,
            to: log
        )

        let samples = try detector.usageSamples()
        #expect(samples.map(\.inputTokens) == [100])
        #expect(samples.map(\.outputTokens) == [20])
    }

    @Test
    func parsesProviderLogsAndDeduplicatesRepeatedClaudeMessages() throws {
        let root = temporaryDirectory(named: "usage-log-detector")
        defer { try? FileManager.default.removeItem(at: root) }
        let codex = root.appendingPathComponent("codex", isDirectory: true)
        let claude = root.appendingPathComponent("claude", isDirectory: true)
        let grok = root.appendingPathComponent("grok", isDirectory: true)
        let empty = root.appendingPathComponent("empty", isDirectory: true)

        try writeJSONL([
            """
            {"timestamp":"2026-07-23T00:00:00.000Z","type":"event_msg","payload":{"type":"token_count","info":{"total_token_usage":{"input_tokens":1000,"cached_input_tokens":900,"output_tokens":50},"last_token_usage":{"input_tokens":120,"output_tokens":30}}}}
            """,
            """
            {"timestamp":"2026-07-23T00:00:00.000Z","type":"event_msg","payload":{"type":"token_count","info":{"total_token_usage":{"input_tokens":1000,"cached_input_tokens":900,"output_tokens":50},"last_token_usage":{"input_tokens":120,"output_tokens":30}}}}
            """,
            """
            {"timestamp":"2026-07-23T00:02:00.000Z","type":"event_msg","payload":{"type":"token_count","info":{"total_token_usage":{"input_tokens":1200,"cached_input_tokens":1050,"output_tokens":75},"last_token_usage":{"input_tokens":80,"output_tokens":25}}}}
            """,
        ], to: codex.appendingPathComponent("2026/07/23/rollout.jsonl"))
        try writeJSONL([
            """
            {"type":"assistant","timestamp":"2026-07-23T00:01:00.000Z","message":{"id":"msg-one","model":"claude-opus","usage":{"input_tokens":10,"output_tokens":5,"cache_creation_input_tokens":20,"cache_read_input_tokens":30}}}
            """,
            """
            {"type":"assistant","timestamp":"2026-07-23T00:01:01.000Z","message":{"id":"msg-one","model":"claude-opus","usage":{"input_tokens":10,"output_tokens":5,"cache_creation_input_tokens":20,"cache_read_input_tokens":30}}}
            """,
        ], to: claude.appendingPathComponent("session.jsonl"))
        try writeJSONL([
            """
            {"timestamp":1784764920,"method":"_x.ai/session/update","params":{"sessionId":"session-one","update":{"prompt_id":"prompt-one","usage":{"inputTokens":100,"outputTokens":20,"modelUsage":{"grok-4.5":{}}}}}}
            """,
            """
            {"timestamp":1784764980,"method":"_x.ai/session/update","params":{"sessionId":"session-one","update":{"prompt_id":"prompt-two","usage":{"inputTokens":160,"outputTokens":50,"modelUsage":{"grok-4.5":{}}}}}}
            """,
        ], to: grok.appendingPathComponent("session/updates.jsonl"))

        let detector = AIUsageLogDetector(
            codexSessionsDirectory: codex,
            claudeProjectsDirectory: claude,
            geminiSessionsDirectory: empty,
            grokSessionsDirectory: grok,
            qwenProjectsDirectory: empty,
            piSessionsDirectory: empty,
            qoderRoots: [],
            maxFilesPerProvider: 12
        )

        let samples = try detector.usageSamples()
        #expect(samples.count == 5)
        #expect(samples.filter { $0.provider == .codex }.map(\.inputTokens) == [1_000, 200])
        #expect(samples.filter { $0.provider == .codex }.map(\.outputTokens) == [50, 25])
        #expect(samples.first(where: { $0.provider == .claude })?.inputTokens == 60)
        #expect(samples.filter { $0.provider == .grok }.map(\.inputTokens) == [100, 60])
        #expect(samples.filter { $0.provider == .grok }.map(\.outputTokens) == [20, 30])
        #expect(samples.allSatisfy { $0.sourceID != nil })
        #expect(try detector.usageSamples() == samples)
    }

    @Test
    func skipsOversizedNonUsageLinesWithoutSkippingLaterCodexUsage() throws {
        let root = temporaryDirectory(named: "usage-log-tail")
        defer { try? FileManager.default.removeItem(at: root) }
        let codex = root.appendingPathComponent("codex", isDirectory: true)
        let empty = root.appendingPathComponent("empty", isDirectory: true)
        let log = codex.appendingPathComponent("2026/07/24/rollout.jsonl")
        let ignoredPayload = String(repeating: "x", count: 6_000)

        try writeJSONL([
            "{\"type\":\"ignored\",\"payload\":\"\(ignoredPayload)\"}",
            """
            {"timestamp":"2026-07-24T00:00:00.000Z","type":"event_msg","payload":{"type":"token_count","info":{"total_token_usage":{"input_tokens":240,"output_tokens":60},"last_token_usage":{"input_tokens":240,"output_tokens":60}}}}
            """,
        ], to: log)

        let detector = AIUsageLogDetector(
            codexSessionsDirectory: codex,
            claudeProjectsDirectory: empty,
            geminiSessionsDirectory: empty,
            grokSessionsDirectory: empty,
            qwenProjectsDirectory: empty,
            piSessionsDirectory: empty,
            qoderRoots: [],
            maxBytesPerFile: 4_096
        )

        let samples = try detector.usageSamples()
        #expect(samples.count == 1)
        #expect(samples[0].provider == .codex)
        #expect(samples[0].inputTokens == 240)
        #expect(samples[0].outputTokens == 60)
    }

    @Test
    func readsTheFullCodexLogBeforeDifferencingCumulativeUsage() throws {
        let root = temporaryDirectory(named: "usage-log-truncated-cumulative")
        defer { try? FileManager.default.removeItem(at: root) }
        let codex = root.appendingPathComponent("codex", isDirectory: true)
        let empty = root.appendingPathComponent("empty", isDirectory: true)
        let log = codex.appendingPathComponent("2026/07/24/rollout.jsonl")
        let ignoredPayload = String(repeating: "x", count: 6_000)

        try writeJSONL([
            "{\"type\":\"ignored\",\"payload\":\"\(ignoredPayload)\"}",
            """
            {"timestamp":"2026-07-24T00:00:00.000Z","type":"event_msg","payload":{"type":"token_count","info":{"total_token_usage":{"input_tokens":1000000,"output_tokens":200},"last_token_usage":{"input_tokens":120,"output_tokens":20}}}}
            """,
            """
            {"timestamp":"2026-07-24T00:01:00.000Z","type":"event_msg","payload":{"type":"token_count","info":{"total_token_usage":{"input_tokens":1000050,"output_tokens":220},"last_token_usage":{"input_tokens":50,"output_tokens":20}}}}
            """,
        ], to: log)

        let detector = AIUsageLogDetector(
            codexSessionsDirectory: codex,
            claudeProjectsDirectory: empty,
            geminiSessionsDirectory: empty,
            grokSessionsDirectory: empty,
            qwenProjectsDirectory: empty,
            piSessionsDirectory: empty,
            qoderRoots: [],
            maxBytesPerFile: 4_096
        )

        let samples = try detector.usageSamples()
        #expect(samples.map(\.inputTokens) == [1_000_000, 50])
        #expect(samples.map(\.outputTokens) == [200, 20])
    }

    @Test
    func countsTokensInACompressedCodexRolloutAndKeepsThePlainFileIdentity() throws {
        let root = temporaryDirectory(named: "usage-log-codex-zst")
        defer { try? FileManager.default.removeItem(at: root) }
        let codex = root.appendingPathComponent("codex", isDirectory: true)
        let lines = [
            codexTokenLine(timestamp: "2026-07-25T00:00:00.000Z", input: 100, output: 10),
            codexTokenLine(timestamp: "2026-07-25T00:01:00.000Z", input: 180, output: 30),
        ]
        let compressed = codex.appendingPathComponent("2026/07/25/rollout-session.jsonl.zst")
        try writeCompressedJSONL(lines, to: compressed)

        let detector = codexUsageDetector(codex: codex, empty: root.appendingPathComponent("empty"), scanInterval: 0)
        let compressedSamples = try detector.usageSamples()
        #expect(compressedSamples.map(\.inputTokens) == [100, 80])
        #expect(compressedSamples.map(\.outputTokens) == [10, 20])

        try FileManager.default.removeItem(at: compressed)
        try writeJSONL(lines, to: codex.appendingPathComponent("2026/07/25/rollout-session.jsonl"))
        let plainSamples = try detector.usageSamples()
        #expect(plainSamples.map(\.sourceID) == compressedSamples.map(\.sourceID))
        #expect(plainSamples.map(\.inputTokens) == compressedSamples.map(\.inputTokens))
    }

    @Test
    func prefersThePlainCodexRolloutWhenTheCompressedSiblingIsPresent() throws {
        let root = temporaryDirectory(named: "usage-log-codex-zst-sibling")
        defer { try? FileManager.default.removeItem(at: root) }
        let codex = root.appendingPathComponent("codex", isDirectory: true)
        let plain = codex.appendingPathComponent("2026/07/25/rollout-session.jsonl")
        try writeJSONL([
            codexTokenLine(timestamp: "2026-07-25T00:00:00.000Z", input: 100, output: 10),
        ], to: plain)
        try writeCompressedJSONL([
            codexTokenLine(timestamp: "2026-07-25T00:02:00.000Z", input: 999, output: 99),
        ], to: codex.appendingPathComponent("2026/07/25/rollout-session.jsonl.zst"))

        let samples = try codexUsageDetector(codex: codex, empty: root.appendingPathComponent("empty")).usageSamples()
        #expect(samples.map(\.inputTokens) == [100])
        #expect(samples.map(\.outputTokens) == [10])
    }

    @Test
    func corruptCompressedRolloutDoesNotFailTheRestOfTheScan() throws {
        let root = temporaryDirectory(named: "usage-log-codex-zst-corrupt")
        defer { try? FileManager.default.removeItem(at: root) }
        let codex = root.appendingPathComponent("codex", isDirectory: true)
        let broken = codex.appendingPathComponent("2026/07/25/rollout-broken.jsonl.zst")
        try FileManager.default.createDirectory(at: broken.deletingLastPathComponent(), withIntermediateDirectories: true)
        // Several 128 KiB blocks, so a file cut inside its last block still decodes the earlier ones.
        let lines = (0..<3_000).map { index in
            codexTokenLine(
                timestamp: String(format: "2026-07-25T01:%02d:%02d.000Z", index / 60, index % 60),
                input: 100 * (index + 1),
                output: 10 * (index + 1)
            )
        }
        let complete = try ZStd.compress(Data((lines.joined(separator: "\n") + "\n").utf8))
        #expect(throws: (any Error).self) { try ZStd.decompress(complete.dropLast()) }
        try complete.dropLast().write(to: broken)
        try writeJSONL([
            codexTokenLine(timestamp: "2026-07-25T00:03:00.000Z", input: 40, output: 4),
        ], to: codex.appendingPathComponent("2026/07/25/rollout-plain.jsonl"))

        let samples = try codexUsageDetector(codex: codex, empty: root.appendingPathComponent("empty")).usageSamples()
        #expect(samples.map(\.inputTokens) == [40])
        #expect(samples.map(\.outputTokens) == [4])
    }

    @Test
    func compressedLogsOutsideCodexAreNotUsage() throws {
        let root = temporaryDirectory(named: "usage-log-claude-zst")
        defer { try? FileManager.default.removeItem(at: root) }
        let claude = root.appendingPathComponent("claude", isDirectory: true)
        try writeCompressedJSONL([
            #"{"type":"assistant","timestamp":"2026-07-26T00:01:00.000Z","message":{"id":"claude-zst","model":"claude-opus","usage":{"input_tokens":10,"output_tokens":5,"cache_creation_input_tokens":20,"cache_read_input_tokens":30}}}"#,
        ], to: claude.appendingPathComponent("project/session.jsonl.zst"))

        let samples = try AIUsageLogDetector(
            codexSessionsDirectory: root.appendingPathComponent("empty-codex"),
            claudeProjectsDirectory: claude,
            geminiSessionsDirectory: root.appendingPathComponent("empty"),
            grokSessionsDirectory: root.appendingPathComponent("empty"),
            qwenProjectsDirectory: root.appendingPathComponent("empty"),
            piSessionsDirectory: root.appendingPathComponent("empty"),
            qoderRoots: [],
            copilotUsageLogRoots: []
        ).usageSamples()
        #expect(samples.isEmpty)
    }

    @Test
    func oversizedCompressedCodexLinesAreIgnored() throws {
        let root = temporaryDirectory(named: "usage-log-codex-zst-oversize")
        defer { try? FileManager.default.removeItem(at: root) }
        let codex = root.appendingPathComponent("codex", isDirectory: true)
        let padding = String(repeating: "x", count: 5_000)
        let oversized = """
        {"timestamp":"2026-07-25T00:00:00.000Z","type":"event_msg","pad":"\(padding)","payload":{"type":"token_count","info":{"total_token_usage":{"input_tokens":999,"output_tokens":99},"last_token_usage":{"input_tokens":999,"output_tokens":99}}}}
        """
        try writeCompressedJSONL([
            oversized,
            codexTokenLine(timestamp: "2026-07-25T00:04:00.000Z", input: 15, output: 3),
        ], to: codex.appendingPathComponent("2026/07/25/rollout-oversize.jsonl.zst"))

        let samples = try codexUsageDetector(
            codex: codex,
            empty: root.appendingPathComponent("empty"),
            maxBytesPerFile: 4_096
        ).usageSamples()
        #expect(samples.map(\.inputTokens) == [15])
        #expect(samples.map(\.outputTokens) == [3])
    }

    @Test
    func compressedCodexRolloutWithoutATrailingNewlineStillCountsTheLastEvent() throws {
        let root = temporaryDirectory(named: "usage-log-codex-zst-unterminated")
        defer { try? FileManager.default.removeItem(at: root) }
        let codex = root.appendingPathComponent("codex", isDirectory: true)
        let url = codex.appendingPathComponent("2026/07/25/rollout-unterminated.jsonl.zst")
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let plain = Data(codexTokenLine(timestamp: "2026-07-25T00:05:00.000Z", input: 40, output: 4).utf8)
        try ZStd.compress(plain).write(to: url)

        let samples = try codexUsageDetector(codex: codex, empty: root.appendingPathComponent("empty")).usageSamples()
        #expect(samples.map(\.inputTokens) == [40])
        #expect(samples.map(\.outputTokens) == [4])
    }

    @Test
    func compressedCodexRolloutKeepsOnlyTheNewestSamplesWithinTheCap() throws {
        let root = temporaryDirectory(named: "usage-log-codex-zst-cap")
        defer { try? FileManager.default.removeItem(at: root) }
        let codex = root.appendingPathComponent("codex", isDirectory: true)
        try writeCompressedJSONL([
            codexTokenLine(timestamp: "2026-07-25T00:00:00.000Z", input: 100, output: 10),
            codexTokenLine(timestamp: "2026-07-25T00:01:00.000Z", input: 180, output: 30),
        ], to: codex.appendingPathComponent("2026/07/25/rollout-capped.jsonl.zst"))

        let samples = try codexUsageDetector(
            codex: codex,
            empty: root.appendingPathComponent("empty"),
            maxSamplesPerFile: 1
        ).usageSamples()
        #expect(samples.map(\.inputTokens) == [80])
        #expect(samples.map(\.outputTokens) == [20])
    }

    @Test
    func defaultScanCountsEveryCodexSessionInsteadOfOnlyTheFourMostRecent() throws {
        let root = temporaryDirectory(named: "usage-log-all-codex-sessions")
        defer { try? FileManager.default.removeItem(at: root) }
        let codex = root.appendingPathComponent("codex", isDirectory: true)
        let empty = root.appendingPathComponent("empty", isDirectory: true)

        for index in 1...5 {
            try writeJSONL([
                """
                {"timestamp":"2026-07-25T00:0\(index):00.000Z","type":"event_msg","payload":{"type":"token_count","info":{"total_token_usage":{"input_tokens":\(index * 100),"output_tokens":\(index * 10)},"last_token_usage":{"input_tokens":\(index * 100),"output_tokens":\(index * 10)}}}}
                """,
            ], to: codex.appendingPathComponent("2026/07/25/rollout-\(index).jsonl"))
        }

        let detector = AIUsageLogDetector(
            codexSessionsDirectory: codex,
            claudeProjectsDirectory: empty,
            geminiSessionsDirectory: empty,
            grokSessionsDirectory: empty,
            qwenProjectsDirectory: empty,
            piSessionsDirectory: empty,
            qoderRoots: [],
            copilotUsageLogRoots: []
        )

        let samples = try detector.usageSamples()
        #expect(samples.count == 5)
        #expect(samples.map(\.inputTokens).reduce(0, +) == 1_500)
        #expect(samples.map(\.outputTokens).reduce(0, +) == 150)
    }

    @Test
    func appendingCodexUsageReadsOnlyTheNewEventAndKeepsItsPriorTotal() throws {
        let root = temporaryDirectory(named: "usage-log-codex-append")
        defer { try? FileManager.default.removeItem(at: root) }
        let codex = root.appendingPathComponent("codex", isDirectory: true)
        let empty = root.appendingPathComponent("empty", isDirectory: true)
        let log = codex.appendingPathComponent("2026/07/25/rollout.jsonl")
        try writeJSONL([
            """
            {"timestamp":"2026-07-25T00:00:00.000Z","type":"event_msg","payload":{"type":"token_count","info":{"total_token_usage":{"input_tokens":100,"output_tokens":10},"last_token_usage":{"input_tokens":100,"output_tokens":10}}}}
            """,
        ], to: log)

        let detector = AIUsageLogDetector(
            codexSessionsDirectory: codex,
            claudeProjectsDirectory: empty,
            geminiSessionsDirectory: empty,
            grokSessionsDirectory: empty,
            qwenProjectsDirectory: empty,
            piSessionsDirectory: empty,
            qoderRoots: [],
            scanInterval: 0
        )
        #expect(try detector.usageSamples().map(\.inputTokens) == [100])

        try appendJSONL(
            """
            {"timestamp":"2026-07-25T00:01:00.000Z","type":"event_msg","payload":{"type":"token_count","info":{"total_token_usage":{"input_tokens":180,"output_tokens":30},"last_token_usage":{"input_tokens":80,"output_tokens":20}}}}
            """,
            to: log
        )

        let samples = try detector.usageSamples()
        #expect(samples.map(\.inputTokens) == [100, 80])
        #expect(samples.map(\.outputTokens) == [10, 20])
    }

    @Test
    func readsCompleteUnterminatedJSONLUsageAndContinuesAfterTheNextAppend() throws {
        let root = temporaryDirectory(named: "usage-log-unterminated-jsonl")
        defer { try? FileManager.default.removeItem(at: root) }
        let codex = root.appendingPathComponent("codex", isDirectory: true)
        let empty = root.appendingPathComponent("empty", isDirectory: true)
        let log = codex.appendingPathComponent("2026/07/25/rollout.jsonl")
        try writeJSON(
            """
            {"timestamp":"2026-07-25T00:00:00.000Z","type":"event_msg","payload":{"type":"token_count","info":{"total_token_usage":{"input_tokens":100,"output_tokens":10},"last_token_usage":{"input_tokens":100,"output_tokens":10}}}}
            """,
            to: log
        )

        let detector = AIUsageLogDetector(
            codexSessionsDirectory: codex,
            claudeProjectsDirectory: empty,
            geminiSessionsDirectory: empty,
            grokSessionsDirectory: empty,
            qwenProjectsDirectory: empty,
            piSessionsDirectory: empty,
            qoderRoots: [],
            scanInterval: 0
        )
        #expect(try detector.usageSamples().map(\.inputTokens) == [100])

        try appendJSONL(
            """
            {"timestamp":"2026-07-25T00:01:00.000Z","type":"event_msg","payload":{"type":"token_count","info":{"total_token_usage":{"input_tokens":180,"output_tokens":30},"last_token_usage":{"input_tokens":80,"output_tokens":20}}}}
            """,
            to: log
        )

        let samples = try detector.usageSamples()
        #expect(samples.map(\.inputTokens) == [100, 80])
        #expect(samples.map(\.outputTokens) == [10, 20])
    }

    @Test
    func rewritingCodexLogWithLargerSizeReparsesFromStart() throws {
        let root = temporaryDirectory(named: "usage-log-codex-rewrite")
        defer { try? FileManager.default.removeItem(at: root) }
        let codex = root.appendingPathComponent("codex", isDirectory: true)
        let empty = root.appendingPathComponent("empty", isDirectory: true)
        let log = codex.appendingPathComponent("2026/07/25/rollout.jsonl")
        let padding = String(repeating: "x", count: 512)

        try writeJSONL([
            """
            {"timestamp":"2026-07-25T00:00:00.000Z","type":"event_msg","payload":{"type":"token_count","info":{"total_token_usage":{"input_tokens":100,"output_tokens":10},"last_token_usage":{"input_tokens":100,"output_tokens":10}}}}
            """,
        ], to: log)

        let detector = AIUsageLogDetector(
            codexSessionsDirectory: codex,
            claudeProjectsDirectory: empty,
            geminiSessionsDirectory: empty,
            grokSessionsDirectory: empty,
            qwenProjectsDirectory: empty,
            piSessionsDirectory: empty,
            qoderRoots: [],
            scanInterval: 0
        )
        #expect(try detector.usageSamples().map(\.inputTokens) == [100])

        try writeJSONL([
            "{\"type\":\"rewritten\",\"padding\":\"\(padding)\"}",
            """
            {"timestamp":"2026-07-25T00:01:00.000Z","type":"event_msg","payload":{"type":"token_count","info":{"total_token_usage":{"input_tokens":300,"output_tokens":30},"last_token_usage":{"input_tokens":300,"output_tokens":30}}}}
            """,
        ], to: log)

        let samples = try detector.usageSamples()
        #expect(samples.map(\.inputTokens) == [300])
        #expect(samples.map(\.outputTokens) == [30])
    }

    @Test @MainActor
    func monitorReconcilesAtomicallyReplacedCodexUsageAcrossRestart() throws {
        let root = temporaryDirectory(named: "usage-monitor-codex-atomic-replace")
        defer { try? FileManager.default.removeItem(at: root) }
        let stateDirectory = root.appendingPathComponent("state", isDirectory: true)
        let codex = root.appendingPathComponent("codex", isDirectory: true)
        let empty = root.appendingPathComponent("empty", isDirectory: true)
        let log = codex.appendingPathComponent("2026/07/25/rollout.jsonl")
        try writeJSONL([
            """
            {"timestamp":"2026-07-25T00:00:00.000Z","type":"event_msg","payload":{"type":"token_count","info":{"total_token_usage":{"input_tokens":100,"output_tokens":0},"last_token_usage":{"input_tokens":100,"output_tokens":0}}}}
            """,
        ], to: log)

        func makeDetector() -> AIUsageLogDetector {
            AIUsageLogDetector(
                codexSessionsDirectory: codex,
                claudeProjectsDirectory: empty,
                geminiSessionsDirectory: empty,
                grokSessionsDirectory: empty,
                qwenProjectsDirectory: empty,
                piSessionsDirectory: empty,
                qoderRoots: [],
                copilotUsageLogRoots: [],
                scanInterval: 0
            )
        }

        let monitor = AIStateMonitor(
            directoryURL: stateDirectory,
            activityDetectors: [],
            usageDetectors: [makeDetector()]
        )
        monitor.reload()
        #expect(try AIStateRepository(directoryURL: stateDirectory).load().usageSamples.first?.totalTokens == 100)

        try replaceJSONLAtomically([
            """
            {"timestamp":"2026-07-25T00:00:00.000Z","type":"event_msg","payload":{"type":"token_count","info":{"total_token_usage":{"input_tokens":300,"output_tokens":0},"last_token_usage":{"input_tokens":300,"output_tokens":0}}}}
            """,
        ], at: log)
        monitor.reload()
        #expect(try AIStateRepository(directoryURL: stateDirectory).load().usageSamples.first?.totalTokens == 300)

        monitor.reload()
        #expect(try AIStateRepository(directoryURL: stateDirectory).load().usageSamples.first?.totalTokens == 300)

        let restartedMonitor = AIStateMonitor(
            directoryURL: stateDirectory,
            activityDetectors: [],
            usageDetectors: [makeDetector()]
        )
        restartedMonitor.reload()
        #expect(try AIStateRepository(directoryURL: stateDirectory).load().usageSamples.first?.totalTokens == 300)
    }

    @Test
    func contentChangesWithSameSizeAndModificationDateAreRescanned() throws {
        let root = temporaryDirectory(named: "usage-log-codex-same-metadata")
        defer { try? FileManager.default.removeItem(at: root) }
        let codex = root.appendingPathComponent("codex", isDirectory: true)
        let empty = root.appendingPathComponent("empty", isDirectory: true)
        let log = codex.appendingPathComponent("2026/07/25/rollout.jsonl")
        let fixedDate = Date(timeIntervalSince1970: 1_800_000_000)

        try writeJSONL([
            """
            {"timestamp":"2026-07-25T00:00:00.000Z","type":"event_msg","payload":{"type":"token_count","info":{"total_token_usage":{"input_tokens":100,"output_tokens":10},"last_token_usage":{"input_tokens":100,"output_tokens":10}}}}
            """,
        ], to: log)
        try FileManager.default.setAttributes(
            [.modificationDate: fixedDate],
            ofItemAtPath: log.path
        )

        let detector = AIUsageLogDetector(
            codexSessionsDirectory: codex,
            claudeProjectsDirectory: empty,
            geminiSessionsDirectory: empty,
            grokSessionsDirectory: empty,
            qwenProjectsDirectory: empty,
            piSessionsDirectory: empty,
            qoderRoots: [],
            scanInterval: 0
        )
        #expect(try detector.usageSamples().map(\.inputTokens) == [100])

        try writeJSONL([
            """
            {"timestamp":"2026-07-25T00:00:00.000Z","type":"event_msg","payload":{"type":"token_count","info":{"total_token_usage":{"input_tokens":900,"output_tokens":90},"last_token_usage":{"input_tokens":900,"output_tokens":90}}}}
            """,
        ], to: log)
        try FileManager.default.setAttributes(
            [.modificationDate: fixedDate],
            ofItemAtPath: log.path
        )

        let samples = try detector.usageSamples()
        #expect(samples.map(\.inputTokens) == [900])
        #expect(samples.map(\.outputTokens) == [90])
    }

    @Test
    func retainsOnlyTheNewestSamplesFromEachActiveLog() throws {
        let root = temporaryDirectory(named: "usage-log-sample-limit")
        defer { try? FileManager.default.removeItem(at: root) }
        let codex = root.appendingPathComponent("codex", isDirectory: true)
        let empty = root.appendingPathComponent("empty", isDirectory: true)
        try writeJSONL([
            """
            {"timestamp":"2026-07-24T00:00:00.000Z","type":"event_msg","payload":{"type":"token_count","info":{"total_token_usage":{"input_tokens":100,"output_tokens":10},"last_token_usage":{"input_tokens":100,"output_tokens":10}}}}
            """,
            """
            {"timestamp":"2026-07-24T00:01:00.000Z","type":"event_msg","payload":{"type":"token_count","info":{"total_token_usage":{"input_tokens":180,"output_tokens":30},"last_token_usage":{"input_tokens":80,"output_tokens":20}}}}
            """,
        ], to: codex.appendingPathComponent("2026/07/24/rollout.jsonl"))

        let detector = AIUsageLogDetector(
            codexSessionsDirectory: codex,
            claudeProjectsDirectory: empty,
            geminiSessionsDirectory: empty,
            grokSessionsDirectory: empty,
            qwenProjectsDirectory: empty,
            piSessionsDirectory: empty,
            qoderRoots: [],
            maxSamplesPerFile: 1
        )

        let samples = try detector.usageSamples()
        #expect(samples.count == 1)
        #expect(samples[0].inputTokens == 80)
        #expect(samples[0].outputTokens == 20)
    }

    @Test @MainActor
    func monitorRecordsDetectedUsageOnlyOnceAcrossReloads() throws {
        let directory = temporaryDirectory(named: "usage-monitor")
        defer { try? FileManager.default.removeItem(at: directory) }
        let sample = AIUsageSample(
            sourceID: "codex-log-event",
            provider: .codex,
            timestamp: Date(timeIntervalSince1970: 100),
            inputTokens: 80,
            outputTokens: 20
        )
        let monitor = AIStateMonitor(
            directoryURL: directory,
            activityDetectors: [],
            usageDetectors: [StaticUsageDetector(samples: [sample])]
        )

        monitor.reload()
        monitor.reload()

        let summaries = AIUsageAnalytics.dailyAutomaticUsageSamples(samples: [sample])
        #expect(monitor.state.usageSamples == summaries)
        #expect(try AIStateRepository(directoryURL: directory).load().usageSamples == summaries)
    }

    @Test @MainActor
    func monitorAppendsNewDetectedUsageWhenOlderSessionIsNoLongerScanned() throws {
        let directory = temporaryDirectory(named: "usage-monitor-append")
        defer { try? FileManager.default.removeItem(at: directory) }
        let timestamp = Date(timeIntervalSince1970: 100)
        let original = AIUsageSample(
            sourceID: "codex-log-event-a",
            provider: .codex,
            timestamp: timestamp,
            inputTokens: 100,
            outputTokens: 20
        )
        let new = AIUsageSample(
            sourceID: "codex-log-event-b",
            provider: .codex,
            timestamp: timestamp.addingTimeInterval(60),
            inputTokens: 30,
            outputTokens: 5
        )
        let detector = MutableUsageDetector(samples: [original])
        let monitor = AIStateMonitor(
            directoryURL: directory,
            activityDetectors: [],
            usageDetectors: [detector]
        )

        monitor.reload()
        detector.samples = [new]
        monitor.reload()

        #expect(monitor.state.usageSamples == AIUsageAnalytics.dailyUsageSamples(
            samples: [original, new],
            calendar: .current
        ))
    }

    @Test(arguments: [false, true]) @MainActor
    func monitorPersistsHealthyUsageAcrossFailedAndRecoveredScans(legacyDatabase: Bool) throws {
        let directory = temporaryDirectory(named: "usage-incomplete-scan")
        defer { try? FileManager.default.removeItem(at: directory) }
        let repository = AIStateRepository(directoryURL: directory)
        _ = try repository.load()
        let cutoff = Date(timeIntervalSince1970: 2_000_000_000)
        let historical = cutoff.addingTimeInterval(-2 * 86_400)
        if legacyDatabase {
            try seedLegacyUsageFixture(
                repository, cutoff: cutoff,
                alreadyCounted: AIUsageSample(provider: .zcode, timestamp: historical, inputTokens: 100, outputTokens: 20)
            )
        }

        let databaseURL = directory.appendingPathComponent("zcode.sqlite")
        try executeUsageFixtureSQL(databaseURL, "CREATE TABLE sessions (id TEXT PRIMARY KEY)")
        let healthy = AIUsageSample(
            sourceID: "codex-healthy-event",
            provider: .codex,
            timestamp: cutoff.addingTimeInterval(2 * 86_400),
            inputTokens: 80,
            outputTokens: 20,
            model: "codex-model"
        )
        let monitor = AIStateMonitor(
            directoryURL: directory,
            activityDetectors: [],
            usageDetectors: [ZCodeUsageDetector(databaseURL: databaseURL), StaticUsageDetector(samples: [healthy])],
            environment: [:]
        )

        monitor.reload()

        #expect(try repository.loadUsageHistory().usageSamples.map(\.totalTokens) == (legacyDatabase ? [120, 100] : [100]))
        #expect(monitor.state.modelUsageSamples.map(\.model) == ["codex-model"])

        try executeUsageFixtureSQL(databaseURL, """
        CREATE TABLE model_usage (
            id TEXT PRIMARY KEY, model_id TEXT, started_at INTEGER, input_tokens INTEGER, output_tokens INTEGER
        );
        INSERT INTO model_usage VALUES (
            'zcode-historical-request', 'zcode-model', \(Int64(historical.timeIntervalSince1970 * 1_000)), 100, 20
        );
        """)
        monitor.reload()
        let recovered = try repository.loadUsageHistory()
        monitor.reload()

        let calendar = Calendar.current
        #expect(recovered.usageSamples.count == 2)
        #expect(recovered.usageSamples.first { calendar.isDate($0.timestamp, inSameDayAs: healthy.timestamp) }?.totalTokens == 100)
        #expect(recovered.usageSamples.first { calendar.isDate($0.timestamp, inSameDayAs: historical) }?.totalTokens == 120)
        #expect(recovered.modelUsageSamples.map(\.provider) == [.zcode, .codex])
        #expect(recovered.modelUsageSamples.map(\.totalTokens) == [120, 100])
        #expect(try repository.loadUsageHistory() == recovered)
    }

    @Test(arguments: ["NaN", "Infinity"]) @MainActor
    func nonfiniteLogTimestampDoesNotBlockOtherProviders(invalidTimestamp: String) throws {
        let directory = temporaryDirectory(named: "usage-invalid-timestamp")
        defer { try? FileManager.default.removeItem(at: directory) }
        let codex = directory.appendingPathComponent("codex")
        let claude = directory.appendingPathComponent("claude")
        let invalid = claude.appendingPathComponent("session.jsonl")
        let fallback = Date(timeIntervalSince1970: 1_800_000_000)
        try writeJSONL([
            """
            {"type":"assistant","timestamp":"\(invalidTimestamp)","message":{"id":"claude-one","model":"claude-model","usage":{"input_tokens":80,"output_tokens":20}}}
            """,
        ], to: invalid)
        try FileManager.default.setAttributes([.modificationDate: fallback], ofItemAtPath: invalid.path)
        try writeJSONL([
            codexTokenLine(timestamp: "2026-11-10T00:00:00Z", input: 200, output: 50),
        ], to: codex.appendingPathComponent("rollout.jsonl"))

        let detector = AIUsageLogDetector(codexSessionsDirectory: codex, claudeProjectsDirectory: claude,
                                          enabledProviders: [.codex, .claude])
        let monitor = AIStateMonitor(directoryURL: directory.appendingPathComponent("zisla"),
                                     activityDetectors: [], usageDetectors: [detector], environment: [:])
        monitor.reload()

        let stored = try AIStateRepository(directoryURL: directory.appendingPathComponent("zisla")).loadUsageHistory()
        #expect(stored.usageSamples.map(\.totalTokens) == [250, 100])
        let claudeUsage = try #require(stored.modelUsageSamples.first { $0.provider == .claude })
        #expect(claudeUsage.timestamp == Calendar.current.startOfDay(for: fallback))
    }

    /// Background detection must persist attribution without retaining either history outside the AI panel.
    @Test @MainActor
    func monitorPersistsUsageWithoutRetainingHistory() async throws {
        let directory = temporaryDirectory(named: "usage-monitor-on-demand")
        defer { try? FileManager.default.removeItem(at: directory) }
        let sample = AIUsageSample(
            sourceID: "codex-log-event",
            provider: .codex,
            timestamp: Date(timeIntervalSince1970: 100),
            inputTokens: 80,
            outputTokens: 20
        )
        let monitor = AIStateMonitor(
            directoryURL: directory,
            activityDetectors: [],
            usageDetectors: [StaticUsageDetector(samples: [sample])],
            now: { sample.timestamp }
        )

        monitor.reload(includeUsageSamples: false)

        #expect(monitor.state.usageSamples.isEmpty)
        #expect(monitor.state.modelUsageSamples.isEmpty)
        let summaries = AIUsageAnalytics.dailyAutomaticUsageSamples(samples: [sample])
        #expect(try AIStateRepository(directoryURL: directory).load().usageSamples == summaries)

        monitor.loadUsageHistory()
        for _ in 0..<100 where monitor.state.usageSamples != summaries {
            try await Task.sleep(for: .milliseconds(10))
        }

        #expect(monitor.state.usageSamples == summaries)
        #expect(monitor.state.modelUsageSamples == AIUsageAnalytics.dailyModelUsageSamples(samples: [sample]))
        monitor.unloadUsageHistory()
        #expect(monitor.state.usageSamples.isEmpty)
        #expect(monitor.state.modelUsageSamples.isEmpty)
        #expect(try AIStateRepository(directoryURL: directory).load().usageSamples == summaries)
    }

    @Test @MainActor
    func loadedModelHistoryRefreshesWhenUsageScanAddsOnlyAModelName() throws {
        let root = temporaryDirectory(named: "usage-monitor-model-enrichment")
        defer { try? FileManager.default.removeItem(at: root) }
        let sample = AIUsageSample(sourceID: "enrichment", provider: .codex,
                                   timestamp: Date(timeIntervalSince1970: 1_800_000_000), inputTokens: 10, outputTokens: 2)
        let detector = MutableUsageDetector(samples: [sample])
        let monitor = AIStateMonitor(directoryURL: root, activityDetectors: [], usageDetectors: [detector])
        monitor.reload()
        #expect(monitor.state.modelUsageSamples.first?.model == nil)
        var enriched = sample
        enriched.model = "gpt-6.1-sol"
        detector.samples = [enriched]
        monitor.reload()
        #expect(monitor.state.modelUsageSamples.first?.model == "gpt-6.1-sol")
        #expect(monitor.state.usageSamples.first?.totalTokens == 12)
    }

    @Test @MainActor
    func loadingUsageHistoryDoesNotRescanUsageLogs() async throws {
        let directory = temporaryDirectory(named: "usage-history-no-rescan")
        defer { try? FileManager.default.removeItem(at: directory) }
        let detector = CountingUsageDetector()
        let sample = AIUsageSample(
            sourceID: "history-sample",
            provider: .codex,
            timestamp: Date(timeIntervalSince1970: 100),
            inputTokens: 10,
            outputTokens: 2
        )
        let expiredSample = AIUsageSample(
            sourceID: "expired-history-sample",
            provider: .claude,
            timestamp: sample.timestamp.addingTimeInterval(-200 * 24 * 60 * 60),
            inputTokens: 20,
            outputTokens: 4
        )
        try AIStateRepository(directoryURL: directory).recordUsage([expiredSample, sample])
        let monitor = AIStateMonitor(
            directoryURL: directory,
            activityDetectors: [],
            usageDetectors: [detector],
            usageRefreshInterval: 1,
            now: { sample.timestamp }
        )

        monitor.loadUsageHistory()

        for _ in 0..<100 where monitor.state.usageSamples.isEmpty {
            try await Task.sleep(for: .milliseconds(10))
        }

        #expect(monitor.state.usageSamples.count == 1)
        #expect(monitor.state.usageSamples.first?.sourceID != expiredSample.sourceID)
        #expect(detector.callCount == 0)
    }

    @Test @MainActor
    func monitorRunsActivityDetectionOnceWhenRecordingNewUsage() {
        let directory = temporaryDirectory(named: "usage-single-activity-scan")
        defer { try? FileManager.default.removeItem(at: directory) }
        let activityDetector = CountingActivityDetector()
        let sample = AIUsageSample(
            sourceID: "codex-log-event",
            provider: .codex,
            timestamp: Date(timeIntervalSince1970: 100),
            inputTokens: 80,
            outputTokens: 20
        )
        let monitor = AIStateMonitor(
            directoryURL: directory,
            activityDetectors: [activityDetector],
            usageDetectors: [StaticUsageDetector(samples: [sample])]
        )

        monitor.reload()

        #expect(activityDetector.callCount == 1)
    }

    @Test
    func repositoryDoesNotReduceDetectedDailyTotalWhenARescanFindsLessUsage() throws {
        let directory = temporaryDirectory(named: "usage-correction")
        defer { try? FileManager.default.removeItem(at: directory) }
        let repository = AIStateRepository(directoryURL: directory)
        let original = AIUsageSample(
            sourceID: "codex-log-event",
            provider: .codex,
            timestamp: Date(timeIntervalSince1970: 100),
            inputTokens: 1_000,
            outputTokens: 20
        )
        let corrected = AIUsageSample(
            sourceID: "codex-log-event",
            provider: .codex,
            timestamp: Date(timeIntervalSince1970: 100),
            inputTokens: 80,
            outputTokens: 20
        )

        #expect(try repository.recordDetectedUsage([original]) == 1)
        #expect(try repository.recordDetectedUsage([corrected]) == 0)
        #expect(
            try repository.load().usageSamples
                == AIUsageAnalytics.dailyUsageSamples(samples: [original], calendar: .current)
        )
    }

    @Test
    func repositoryReturnsMergedStateWhenRecordingUsage() throws {
        let directory = temporaryDirectory(named: "usage-recorded-state")
        defer { try? FileManager.default.removeItem(at: directory) }
        let repository = AIStateRepository(directoryURL: directory)
        let sample = AIUsageSample(
            sourceID: "codex-log-event",
            provider: .codex,
            timestamp: Date(timeIntervalSince1970: 100),
            inputTokens: 80,
            outputTokens: 20
        )

        let state = try repository.stateRecordingUsage([sample])

        let summaries = AIUsageAnalytics.dailyManualUsageSamples(samples: [sample])
        #expect(state.usageSamples == summaries)
        #expect(try repository.load().usageSamples == summaries)
    }

    @Test
    func genericJSONLRejectsBooleanMetadataAndNonFiniteCostStrings() throws {
        let root = temporaryDirectory(named: "usage-generic-bool-nonfinite")
        defer { try? FileManager.default.removeItem(at: root) }
        let file = root.appendingPathComponent("logs/session.jsonl")
        let fallback = Date(timeIntervalSince1970: 1_700_000_000)
        try writeJSONL([
            #"{"timestamp":false,"model":"model-a","usage":{"input_tokens":true,"output_tokens":5,"cost_usd":true}}"#,
            #"{"timestamp":"2026-11-10T00:00:00Z","model":"model-b","usage":{"input_tokens":2,"output_tokens":3,"cost_usd":"NaN"}}"#,
            #"{"timestamp":"2026-11-10T00:00:00Z","model":"model-c","usage":{"input_tokens":2,"output_tokens":3,"cost_usd":"inf"}}"#,
        ], to: file)
        try FileManager.default.setAttributes([.modificationDate: fallback], ofItemAtPath: file.path)
        let samples = try AIUsageLogDetector(qwenProjectsDirectory: root.appendingPathComponent("logs"), enabledProviders: [.qwen]).usageSamples()
        let first = try #require(samples.first { $0.model == "model-a" })
        #expect(first.timestamp == fallback)
        #expect(first.inputTokens == 0)
        #expect(first.outputTokens == 5)
        #expect(first.costUSD == nil)
        let nanSample = try #require(samples.first { $0.model == "model-b" })
        #expect(nanSample.costUSD == nil)
        let infSample = try #require(samples.first { $0.model == "model-c" })
        #expect(infSample.costUSD == nil)
    }
}

private struct StaticUsageDetector: AIUsageDetecting {
    var samples: [AIUsageSample]

    func usageSamples() throws -> [AIUsageSample] { samples }
}

private final class UsageFixtureFileManager: FileManager, @unchecked Sendable {
    override var homeDirectoryForCurrentUser: URL { home }
    private let home: URL

    init(home: URL) {
        self.home = home
    }
}

private final class MutableUsageDetector: AIUsageDetecting {
    var samples: [AIUsageSample]

    init(samples: [AIUsageSample]) {
        self.samples = samples
    }

    func usageSamples() throws -> [AIUsageSample] { samples }
}

private final class CountingActivityDetector: AIActivityDetecting {
    private let lock = NSLock()
    private var calls = 0

    var callCount: Int {
        lock.withLock { calls }
    }

    func activeTasks() throws -> [AIProgressTask] {
        lock.withLock { calls += 1 }
        return []
    }
}

private func codexTokenLine(timestamp: String, input: Int, output: Int) -> String {
    """
    {"timestamp":"\(timestamp)","type":"event_msg","payload":{"type":"token_count","info":{"total_token_usage":{"input_tokens":\(input),"output_tokens":\(output)},"last_token_usage":{"input_tokens":\(input),"output_tokens":\(output)}}}}
    """
}

private func codexUsageDetector(
    codex: URL,
    empty: URL,
    maxBytesPerFile: Int = .max,
    maxSamplesPerFile: Int = .max,
    scanInterval: TimeInterval = 60
) -> AIUsageLogDetector {
    AIUsageLogDetector(
        codexSessionsDirectory: codex,
        claudeProjectsDirectory: empty,
        geminiSessionsDirectory: empty,
        grokSessionsDirectory: empty,
        qwenProjectsDirectory: empty,
        piSessionsDirectory: empty,
        qoderRoots: [],
        copilotUsageLogRoots: [],
        maxBytesPerFile: maxBytesPerFile,
        maxSamplesPerFile: maxSamplesPerFile,
        scanInterval: scanInterval
    )
}

private func writeCompressedJSONL(_ lines: [String], to url: URL) throws {
    try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    let plain = Data((lines.joined(separator: "\n") + "\n").utf8)
    try ZStd.compress(plain).write(to: url)
}

private func writeJSONL(_ lines: [String], to url: URL) throws {
    try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try Data((lines.joined(separator: "\n") + "\n").utf8).write(to: url)
}

private func replaceJSONLAtomically(_ lines: [String], at url: URL) throws {
    try Data((lines.joined(separator: "\n") + "\n").utf8).write(to: url, options: .atomic)
}

private func writeJSON(_ string: String, to url: URL) throws {
    try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try Data(string.utf8).write(to: url)
}

private func appendJSONL(_ line: String, to url: URL) throws {
    let handle = try FileHandle(forWritingTo: url)
    defer { try? handle.close() }
    try handle.seekToEnd()
    try handle.write(contentsOf: Data((line + "\n").utf8))
}

private func temporaryDirectory(named name: String) -> URL {
    FileManager.default.temporaryDirectory
        .appendingPathComponent("Zisla-\(name)-\(UUID().uuidString)", isDirectory: true)
}

func seedLegacyUsageFixture(_ repository: AIStateRepository, cutoff: Date, alreadyCounted: AIUsageSample) throws {
    _ = try repository.load()
    let day = Calendar.current.startOfDay(for: alreadyCounted.timestamp).timeIntervalSinceReferenceDate
    try executeUsageFixtureSQL(repository.databaseURL, """
    INSERT INTO usage_samples(source_id, provider, timestamp, input_tokens, output_tokens)
    VALUES('zisla-daily-total:\(day)', '\(alreadyCounted.provider.rawValue)', \(day), \(alreadyCounted.inputTokens), \(alreadyCounted.outputTokens));
    INSERT INTO detected_usage_cursor VALUES(1, \(cutoff.timeIntervalSinceReferenceDate));
    PRAGMA user_version = 5;
    """)
}

/// Injects failures only into disposable fixture databases and reports setup errors before recovery assertions run.
private func executeUsageFixtureSQL(_ url: URL, _ query: String) throws {
    var database: OpaquePointer?
    guard sqlite3_open(url.path, &database) == SQLITE_OK else { throw CocoaError(.fileReadCorruptFile) }
    defer { sqlite3_close(database) }
    let result = sqlite3_exec(database, query, nil, nil, nil)
    #expect(result == SQLITE_OK, "\(String(cString: sqlite3_errmsg(database)))")
    if result != SQLITE_OK { throw CocoaError(.fileReadCorruptFile) }
}
