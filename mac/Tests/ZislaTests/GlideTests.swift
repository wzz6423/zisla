import AppKit
import Foundation
import Testing
import ZislaCore
import ZislaKit
@testable import Zisla

struct GlideStepTests {
    @Test
    func mapsToQuartzPointsOnOffsetRetinaDisplays() throws {
        let screen = CGRect(x: -1440, y: -200, width: 1440, height: 900)
        let step = try GlideStep.parse(#"["click","Open",false,500,250]"#)
        #expect(step.action == .click(CGPoint(x: 500, y: 250), count: 1))
        #expect(GlideStep.location(CGPoint(x: 500, y: 250), in: screen) == CGPoint(x: -720, y: 25))
        #expect(GlideStep.location(.zero, in: screen) == screen.origin)
        #expect(screen.contains(GlideStep.location(.init(x: 999, y: 999), in: screen)))
    }

    @Test(arguments: [
        "", "[]", "null", "{}", #"["shell","Run",false,"ls"]"#, #"["key","Delete",false,"cmd+delete"]"#,
        #"["click","",false,0,0]"#, #"["click","Click",false,-1,10]"#, #"["click","Click",false,1,1000]"#,
        #"["click","Click",false,true,10]"#, #"["click","click",0,2,3]"#, #"["click","Click",false,4,5,6]"#,
        #"["type","Input",false,""]"#, #"["type","Input",false,"first\nsecond"]"#,
        #"["scroll","Scroll",false,1,2,0]"#, #"["scroll","Scroll",false,1,2,5000]"#,
        #"["done","ok",false,["click"]]"#, #"["wait","...",false] junk"#,
        #"["type","Paste",false,""# + "\"" + String(repeating: "a", count: 2049) + "\"]",
        String(repeating: " ", count: 8192) + #"["done","ok",false]"#,
    ])
    func rejectsMalformedAndOutOfScopeCommands(reply: String) {
        #expect(throws: GlideError.invalidStep) { try GlideStep.parse(reply) }
    }

    @Test
    func everyTruncatedPointerCommandFailsClosed() {
        let valid = #"["drag","Move",false,50,90,100,200]"#
        for length in 0..<valid.count {
            #expect(throws: GlideError.invalidStep) { try GlideStep.parse(String(valid.prefix(length))) }
        }
    }

    @Test
    func requiresReviewEvenWhenModelMissesSensitiveActions() throws {
        let click = try GlideStep.parse(#"["click","Open",false,30,75]"#)
        #expect(!click.needsReview(target: "Search"))
        #expect(click.needsReview(target: "Send message"))
        #expect(click.needsReview(target: "永久删除"))
        #expect(try GlideStep.parse(#"["key","OK",false,"return"]"#).needsReview(target: ""))
        #expect(try GlideStep.parse(#"["click","Buy",true,1,2]"#).needsReview(target: ""))
        #expect(try GlideStep.parse(#"["type","Input",true,"hello"]"#).needsReview(target: ""))
    }

    @Test
    func doubleEscapeHasOneSecondWindowAndIgnoresKeyRepeats() {
        var stop = GlideEscape()
        let results = [10, 10.2, 11.1, 12.1, 12.2].map { stop.press(at: $0, repeating: $0 == 10.2) }
        #expect(results == [false, false, false, true, false])
    }

    @Test
    func seededFuzzInputsOnlyProduceValidBoundedSteps() {
        struct SeededRNG {
            var state: UInt64 = 0x5A15_1A01_C0DE_2026
            mutating func next() -> UInt64 {
                state = state &* 6364136223846793005 &+ 1442695040888963407
                return state
            }
            mutating func int(in range: ClosedRange<Int>) -> Int {
                let span = UInt64(range.upperBound - range.lowerBound + 1)
                return range.lowerBound + Int(next() % span)
            }
        }
        var rng = SeededRNG()
        let alphabet = Array(#"[]"abc0123456789,-.\ntruefalse{} "#)
        for _ in 0..<256 {
            let length = rng.int(in: 0...80)
            let sample = String((0..<length).map { _ in alphabet[rng.int(in: 0...(alphabet.count - 1))] })
            guard let step = try? GlideStep.parse(sample) else { continue }
            #expect(!step.message.isEmpty && step.message.count <= 300)
            switch step.action {
            case let .click(p, count):
                #expect((0..<1000).contains(Int(p.x)) && (0..<1000).contains(Int(p.y)) && (1...2).contains(count))
            case let .drag(a, b), let .draw(a, b):
                #expect((0..<1000).contains(Int(a.x)) && (0..<1000).contains(Int(a.y)))
                #expect((0..<1000).contains(Int(b.x)) && (0..<1000).contains(Int(b.y)))
            case let .point(p):
                #expect((0..<1000).contains(Int(p.x)) && (0..<1000).contains(Int(p.y)))
            case let .scroll(p, lines):
                #expect((0..<1000).contains(Int(p.x)) && (0..<1000).contains(Int(p.y)))
                #expect((-12...12).contains(lines) && lines != 0)
            case let .type(text):
                #expect(!text.isEmpty && text.utf16.count <= 2048)
                #expect(text.rangeOfCharacter(from: .controlCharacters.union(.newlines)) == nil)
            case .key, .wait, .done:
                break
            }
        }
    }
}

@MainActor
struct GlideSessionTests {
    private static func waitUntil(
        timeoutIterations: Int = 200,
        _ condition: () -> Bool
    ) async throws {
        for _ in 0..<timeoutIterations {
            if condition() { return }
            try await Task.sleep(for: .milliseconds(5))
        }
        Issue.record("Timed out waiting for GlideSession state transition")
    }

    private static let safeTarget = GlideTarget(pid: 42, label: "Search", requiresReview: false, identity: 7)

    @Test
    func attachesOnlyCurrentFrameAndAlternatesHistoryAcrossSteering() async throws {
        var capturedRequests: [[AIOutboundMessage]] = []
        var performed: [GlideStep.Action] = []
        var finishes = 0
        let pauseReady = AsyncStream<Void>.makeStream()
        var replies = [
            #"["click","Step 1",false,100,100]"#,
            #"["click","Step 2",false,110,110]"#,
            #"["click","Step 3",false,120,120]"#,
            #"["click","Step 4",false,130,130]"#,
            #"["click","Step 5",false,140,140]"#,
        ]
        let session = GlideSession(
            runtime: {
                GlideRuntime(
                    capture: { Data([UInt8(capturedRequests.count + 1)]) },
                    plan: { messages in
                        capturedRequests.append(messages)
                        if replies.isEmpty {
                            pauseReady.continuation.yield()
                            try await Task.sleep(for: .seconds(5))
                            return #"["done","Unreachable",false]"#
                        }
                        return replies.removeFirst()
                    },
                    target: { _ in Self.safeTarget },
                    perform: { performed.append($0) },
                    finish: { finishes += 1 },
                    sleep: { _ in }
                )
            },
            highlight: { _ in }
        )

        session.submit("Initial request")
        for await _ in pauseReady.stream { break }
        // History now holds 11 alternating messages ([U, A, ... , U]) when pausing mid-task.
        session.pause()
        #expect(session.phase == .paused)
        #expect(performed.count == 5)
        for request in capturedRequests {
            let jpegTurns = request.indices.filter { request[$0].jpeg != nil }
            #expect(jpegTurns == [request.count - 1])
            #expect(request.first?.role == .user)
            for idx in 1..<request.count {
                #expect(request[idx].role != request[idx - 1].role)
            }
        }

        // Steering mid-task must drop any leading assistant turn and avoid consecutive user turns.
        capturedRequests.removeAll()
        replies = [#"["done","Steered",false]"#]
        session.submit("Steer now")
        try await Self.waitUntil { session.phase == .idle }
        let steered = try #require(capturedRequests.first)
        #expect(steered.first?.role == .user)
        #expect(steered.last?.content == "Steer now")
        for idx in 1..<steered.count {
            #expect(steered[idx].role != steered[idx - 1].role)
        }
        #expect(finishes >= 1)
    }

    @Test
    func pausesResumesAndReviewsSensitiveActionsSafely() async throws {
        var performed: [GlideStep.Action] = []
        var highlights: [GlideStep.Action?] = []
        var finishCount = 0
        var replies = [
            #"["click","Send message",false,50,60]"#,
            #"["done","Sent",false]"#,
        ]
        let session = GlideSession(
            runtime: {
                GlideRuntime(
                    capture: { Data([1]) },
                    plan: { _ in replies.removeFirst() },
                    target: { _ in GlideTarget(pid: 9, label: "Send", requiresReview: true, identity: 1) },
                    perform: { performed.append($0) },
                    finish: { finishCount += 1 },
                    sleep: { _ in }
                )
            },
            highlight: { highlights.append($0) }
        )

        session.submit("Send it")
        try await Self.waitUntil {
            if case .review = session.phase { return true }
            return false
        }
        #expect(performed.isEmpty)
        session.resume()
        try await Self.waitUntil { session.phase == .idle }
        #expect(performed == [.click(CGPoint(x: 50, y: 60), count: 1)])
        #expect(finishCount == 1)

        // Stopping while waiting for review must never perform the action.
        performed.removeAll()
        replies = [#"["click","Delete file",true,20,30]"#]
        session.submit("Delete it")
        try await Self.waitUntil {
            if case .review = session.phase { return true }
            return false
        }
        session.stop()
        #expect(session.phase == .idle)
        #expect(performed.isEmpty)
        #expect(highlights.last == .some(nil))
    }

    @Test
    func failsClosedOnTargetDriftGuidancePreservationStepLimitAndHttpError() async throws {
        var check = 0
        var performed = 0
        let drifted = GlideSession(
            runtime: {
                GlideRuntime(
                    capture: { Data([1]) },
                    plan: { _ in #"["click","Open",false,10,10]"# },
                    target: { _ in
                        check += 1
                        return GlideTarget(pid: 1, label: "Open", requiresReview: false, identity: CFHashCode(check))
                    },
                    perform: { _ in performed += 1 },
                    finish: {},
                    sleep: { _ in }
                )
            },
            highlight: { _ in }
        )
        drifted.submit("Open")
        try await Self.waitUntil { drifted.phase == .idle }
        #expect(performed == 0)
        #expect(drifted.message == GlideError.changed.message)

        var lastHighlight: GlideStep.Action?
        let guidance = GlideSession(
            runtime: {
                GlideRuntime(
                    capture: { Data([1]) },
                    plan: { _ in #"["point","Dark mode is here",false,200,300]"# },
                    target: { _ in Self.safeTarget },
                    perform: { _ in Issue.record("Guidance must not perform input") },
                    finish: {},
                    sleep: { _ in }
                )
            },
            highlight: { lastHighlight = $0 }
        )
        guidance.submit("Where is dark mode?")
        try await Self.waitUntil { guidance.phase == .idle }
        #expect(lastHighlight == .point(CGPoint(x: 200, y: 300)))
        #expect(guidance.message == "Dark mode is here")

        let limited = GlideSession(
            runtime: {
                GlideRuntime(
                    capture: { Data([1]) },
                    plan: { _ in #"["wait","Waiting",false]"# },
                    target: { _ in Self.safeTarget },
                    perform: { _ in },
                    finish: {},
                    sleep: { _ in }
                )
            },
            highlight: { _ in }
        )
        limited.submit("Keep waiting")
        try await Self.waitUntil { limited.phase == .idle }
        #expect(limited.message == GlideError.limit.message)

        let httpFailed = GlideSession(
            runtime: {
                GlideRuntime(
                    capture: { Data([1]) },
                    plan: { _ in throw AIChatClientError.http(statusCode: 401) },
                    target: { _ in Self.safeTarget },
                    perform: { _ in },
                    finish: {},
                    sleep: { _ in }
                )
            },
            highlight: { _ in }
        )
        httpFailed.submit("Test auth")
        try await Self.waitUntil { httpFailed.phase == .idle }
        #expect(httpFailed.message == AppLocalization.text("模型请求失败（HTTP %ld）", 401))
    }

    @Test
    func pauseInterruptsWorkingAndResumeContinuesWithValidHistory() async throws {
        var calls = 0
        let firstStarted = AsyncStream<Void>.makeStream()
        let session = GlideSession(
            runtime: {
                GlideRuntime(
                    capture: { Data([1]) },
                    plan: { _ in
                        calls += 1
                        if calls == 1 {
                            firstStarted.continuation.yield()
                            try await Task.sleep(for: .seconds(5))
                        }
                        return #"["done","Resumed",false]"#
                    },
                    target: { _ in Self.safeTarget },
                    perform: { _ in },
                    finish: {},
                    sleep: { _ in }
                )
            },
            highlight: { _ in }
        )
        session.submit("Do work")
        for await _ in firstStarted.stream { break }
        session.pause()
        #expect(session.phase == .paused)
        #expect(session.message == AppLocalization.text("已暂停"))
        session.resume()
        try await Self.waitUntil { session.phase == .idle }
        #expect(session.message == "Resumed")
        #expect(calls == 2)
    }
}

struct GlideLocalizationTests {
    @Test
    func everyLanguageTranslatesAllGlideKeysWithMatchingPlaceholders() throws {
        let packageRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let glideDirectory = packageRoot.appendingPathComponent("Sources/Zisla/Plugins/Glide", isDirectory: true)
        let files = try FileManager.default.contentsOfDirectory(at: glideDirectory, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" }
        let patterns = [
            try NSRegularExpression(pattern: #"AppLocalization\.text\(\s*"([^"]+)""#),
            try NSRegularExpression(pattern: #"AppLocalization\.string\(\s*"([^"]+)""#),
            try NSRegularExpression(pattern: #"AppLocalizedText\(\s*"([^"]+)""#),
            try NSRegularExpression(pattern: #"icon\(\s*"[^"]+"\s*,\s*"([^"]+)""#),
        ]
        var keys = Set(["慢速", "均衡", "快速"])
        for file in files {
            let source = try String(contentsOf: file, encoding: .utf8)
            let fullRange = NSRange(source.startIndex..., in: source)
            for pattern in patterns {
                for match in pattern.matches(in: source, range: fullRange) {
                    guard let range = Range(match.range(at: 1), in: source) else { continue }
                    keys.insert(String(source[range]))
                }
            }
        }
        #expect(AppLanguage.allCases.count == 17)
        let placeholderRegex = try NSRegularExpression(pattern: #"%(?:ld|@|\d*\.?\d*[fd])"#)
        func placeholders(in text: String) -> [String] {
            placeholderRegex.matches(in: text, range: NSRange(text.startIndex..., in: text))
                .compactMap { Range($0.range, in: text).map { String(text[$0]) } }
                .sorted()
        }
        let localizationRoot = packageRoot.appendingPathComponent("Resources/Localization", isDirectory: true)
        for language in AppLanguage.allCases {
            let url = localizationRoot
                .appendingPathComponent("\(language.rawValue).lproj/Localizable.strings")
            let table = try #require(NSDictionary(contentsOf: url) as? [String: String], "Unreadable table for \(language.rawValue)")
            for key in keys {
                let translated = try #require(table[key], "Missing Glide key '\(key)' for \(language.rawValue)")
                #expect(!translated.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                #expect(placeholders(in: translated) == placeholders(in: key), "Placeholder mismatch for '\(key)' in \(language.rawValue)")
            }
        }
        #expect(AppLocalization.string("慢速", locale: AppLanguage.english.locale) == "Deliberate")
        #expect(AppLocalization.string("慢速", locale: AppLanguage.simplifiedChinese.locale) == "慢速")
        #expect(AppLocalization.string("自定义指令", locale: AppLanguage.traditionalChinese.locale) == "自訂指令")
        #expect(AppLocalization.string("停止", locale: AppLanguage.arabic.locale) == "إيقاف")
    }
}

struct GlideChoiceTests {
    @Test
    func filtersConfiguredModelsBySelectedSourceWithoutMixing() {
        let localID = UUID()
        let channelID = UUID()
        let accountID = UUID()
        let local = AIAgentLocalModel(
            id: localID,
            name: "Local",
            endpoint: AIEndpoint(name: "LM Studio", baseURL: "http://127.0.0.1:1234", isEnabled: true),
            modelName: "vision-local",
            isEnabled: true
        )
        let account = AgentAccount(
            id: accountID,
            name: "Key",
            provider: "openai",
            credentialKind: .apiKey
        )
        let channel = AgentChannel(
            id: channelID,
            name: "Remote",
            protocolKind: .openAICompatible,
            defaultModel: "vision-remote",
            endpointGroups: [
                AgentEndpointGroup(
                    name: "Default",
                    baseURLs: ["https://api.example.com"],
                    accountIDs: [accountID],
                    isEnabled: true
                ),
            ],
            isEnabled: true
        )
        let state = AIAgentState(accounts: [account], channels: [channel], localModels: [local])
        #expect(GlidePlugin.Choice.available(in: state).count == 2)
        #expect(GlidePlugin.Choice.available(in: state, source: .local).map(\.id) == [.local(localID)])
        #expect(GlidePlugin.Choice.available(in: state, source: .channel).map(\.id) == [.channel(channelID)])
    }
}

struct GlideInteractionTests {
    @Test
    func pauseDetectorIgnoresSmallJitterAndIslandEventsButPausesOnDeliberateInput() {
        var detector = GlidePauseDetector()
        detector.reset(at: CGPoint(x: 200, y: 200))

        let smallMove1 = detector.shouldPause(for: .mouseMoved, location: CGPoint(x: 210, y: 212), isInsideIsland: false)
        let smallMove2 = detector.shouldPause(for: .mouseMoved, location: CGPoint(x: 230, y: 225), isInsideIsland: false)
        let islandClick = detector.shouldPause(for: .leftMouseDown, location: CGPoint(x: 200, y: 200), isInsideIsland: true)
        let islandKey = detector.shouldPause(for: .keyDown, location: CGPoint(x: 200, y: 200), isInsideIsland: true)
        let islandMove = detector.shouldPause(for: .mouseMoved, location: CGPoint(x: 500, y: 500), isInsideIsland: true)
        #expect(!smallMove1)
        #expect(!smallMove2)
        #expect(!islandClick)
        #expect(!islandKey)
        #expect(!islandMove)

        let bigMove = detector.shouldPause(for: .mouseMoved, location: CGPoint(x: 260, y: 200), isInsideIsland: false)
        let outsideClick = detector.shouldPause(for: .leftMouseDown, location: CGPoint(x: 200, y: 200), isInsideIsland: false)
        let outsideScroll = detector.shouldPause(for: .scrollWheel, location: CGPoint(x: 200, y: 200), isInsideIsland: false)
        let outsideKey = detector.shouldPause(for: .keyDown, location: CGPoint(x: 200, y: 200), isInsideIsland: false)
        #expect(bigMove)
        #expect(outsideClick)
        #expect(outsideScroll)
        #expect(outsideKey)
    }

    @Test
    func selectionNormalizesAcrossOffsetDisplayAndFormatsPromptContext() {
        let display = CGRect(x: -1000, y: 0, width: 1000, height: 500)
        let rect = GlideSelection.normalizedRect(from: CGRect(x: -800, y: 100, width: 300, height: 150), in: display)
        #expect(abs(rect.minX - 199.8) < 0.5)
        #expect(abs(rect.minY - 199.8) < 0.5)
        #expect(abs(rect.maxX - 499.5) < 0.5)
        #expect(abs(rect.maxY - 499.5) < 0.5)

        let labeled = GlideSelection(display: 1, normalizedRect: CGRect(x: 10, y: 20, width: 100, height: 40), label: "Search")
        #expect(labeled.promptContext == #"Selected target "Search" at normalized rect (10,20)-(110,60)."#)
        let region = GlideSelection(display: 1, normalizedRect: CGRect(x: 0, y: 0, width: 200, height: 100), label: "")
        #expect(region.promptContext == "Selected screen region at normalized rect (0,0)-(200,100).")
    }

    @Test
    func compactGlideLayoutHugsContentAndExpandsOnlyWithDetail() {
        let compact = IslandModuleLayout.glide(collapsedSize: CGSize(width: 240, height: 34), hasDetail: false)
        let detailed = IslandModuleLayout.glide(collapsedSize: CGSize(width: 240, height: 34), hasDetail: true)
        #expect(compact.islandSize.width == 460)
        #expect(compact.islandSize.height == 86)
        #expect(detailed.islandSize.height == 114)
        #expect(detailed.islandSize.height > compact.islandSize.height)
    }
}
