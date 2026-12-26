import AppKit
import Combine
import Foundation
import os
import SwiftUI
import Testing
import ZislaCore
@testable import ZislaKit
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

    @Test
    func acceptsCommonKeyAliasesAndRoundedFiniteCoordinatesWhileRejectingOutOfRange() throws {
        #expect(try GlideStep.parse(#"["key","Confirm",false,"enter"]"#).action == .key(.enter))
        #expect(try GlideStep.parse(#"["key","Cancel",false,"ESC"]"#).action == .key(.escape))
        #expect(try GlideStep.parse(#"["key","Erase",false,"backspace"]"#).action == .key(.delete))
        #expect(try GlideStep.parse(#"["key","Up",false,"arrowup"]"#).action == .key(.up))
        #expect(try GlideStep.parse(#"["key","Down",false,"arrowdown"]"#).action == .key(.down))
        #expect(try GlideStep.parse(#"["key","Left",false,"arrowleft"]"#).action == .key(.left))
        #expect(try GlideStep.parse(#"["key","Right",false,"arrowright"]"#).action == .key(.right))
        #expect(try GlideStep.parse(#"["click","Button",false,500.4,250.6]"#).action == .click(CGPoint(x: 500, y: 251), count: 1))
        #expect(try GlideStep.parse(#"["press","Row",false,12.2]"#).action == .press(12))
        for invalid in [
            #"["click","Bad",false,1000.0,10]"#,
            #"["click","Bad",false,-0.6,10]"#,
            #"["click","Bad",false,999.6,10]"#,
            #"["click","Bad",false,1e100,10]"#,
            #"["press","Bad",false,-1e100]"#,
            #"["click","Bad",false,true,10]"#,
            #"["key","Bad",false,"cmd+delete"]"#,
        ] {
            #expect(throws: GlideError.invalidStep) { try GlideStep.parse(invalid) }
        }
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
    func modelResponsesAcceptWrappedMultilineAndFencedActionsButRejectProseOnly() throws {
        let press = #"["press","Focus search",false,3]"#
        let fill = #"["fill","Search playlist",false,4,"音乐缘计划"]"#
        #expect(try GlideStep.parseModelResponseBatch("Action\n" + press).map(\.action) == [.press(3)])
        #expect(try GlideStep.parseModelResponseBatch("```json\n" + press + "\n" + fill + "\n```")
            .map(\.action) == [.press(3), .fill(4, "音乐缘计划")])
        #expect(try GlideStep.parseModelResponseBatch("```json\n[\n  " + press + ",\n  " + fill + "\n]\n```")
            .map(\.action) == [.press(3), .fill(4, "音乐缘计划")])
        #expect(throws: GlideError.invalidStep) { try GlideStep.parseModelResponseBatch("I will search for that playlist now.") }
        #expect(throws: GlideError.invalidStep) {
            try GlideStep.parseModelResponseBatch("prose " + press + " and then [\"unknown\",\"unsafe\",false]")
        }
    }

    @Test
    func namedModelActionsUseTheSameArgumentsAndReviewAsLegacySteps() throws {
        let inputs = [
            ("fill", #""id":7,"text":"音乐缘计划""#, #"7,"音乐缘计划""#),
            ("press", #""id":2"#, "2"),
            ("key", #""key":"return""#, #""return""#),
            ("type", #""text":"a ] \"[""#, #""a ] \"[""#),
            ("click", #""x":425,"y":75"#, "425,75"),
            ("doubleClick", #""x":1,"y":2"#, "1,2"),
            ("point", #""x":20,"y":30"#, "20,30"),
            ("scroll", #""x":1,"y":2,"lines":-7"#, "1,2,-7"),
            ("drag", #""x":1,"y":2,"toX":3,"toY":4"#, "1,2,3,4"),
            ("draw", #""x":1,"y":2,"toX":3,"toY":4"#, "1,2,3,4"),
            ("wait", "", ""),
            ("done", "", ""),
        ]
        for (kind, fields, args) in inputs {
            let comma = fields.isEmpty ? "" : ","
            let named = #"{"action":"\#(kind)","message":"Next","review":true\#(comma)\#(fields)}"#
            let expected = try GlideStep.parse(#"["\#(kind)","Next",true\#(comma)\#(args)]"#)
            #expect(try GlideStep.parseModelResponseBatch(named) == [expected])
        }
    }

    @Test
    func namedControlActionsAllowMissingReviewWhileRejectingInvalidValuesAndCoerceStringIDs() throws {
        #expect(try GlideStep.parseModelResponseBatch(#"{"action":"done","message":"All set"}"#).map(\.action) == [.done])
        #expect(try GlideStep.parseModelResponseBatch(#"{"action":"wait","message":"Loading"}"#).map(\.action) == [.wait])
        #expect(try GlideStep.parseModelResponseBatch(#"{"action":"fill","id":"1","text":"Hello","message":"Type","review":false}"#).map(\.action) == [.fill(1, "Hello")])
        #expect(try GlideStep.parseModelResponseBatch(##"{"action":"press","id":"#1","message":"Open","review":false}"##).map(\.action) == [.press(1)])

        for invalid in [
            #"{"action":"done","message":"Invalid","review":0}"#,
            #"{"action":"done","message":"Invalid","review":null}"#,
            #"{"action":"done","message":"Invalid","review":"false"}"#,
            #"{"action":"wait","message":"Invalid","review":0}"#,
            #"{"action":"wait","message":"Invalid","review":null}"#,
            #"{"action":"wait","message":"Invalid","review":"false"}"#,
            #"{"action":"press","id":1,"message":"Missing review"}"#,
            #"{"action":"fill","id":1,"text":"hi","message":"Missing review"}"#,
            #"{"action":"click","x":1,"y":2,"message":"Missing review"}"#,
            #"{"action":"key","key":"return","message":"Missing review"}"#,
            #"{"action":"type","text":"hi","message":"Missing review"}"#,
            #"{"action":"scroll","x":1,"y":2,"lines":-1,"message":"Missing review"}"#,
            #"{"action":"drag","x":1,"y":2,"toX":3,"toY":4,"message":"Missing review"}"#,
            #"{"action":"press","id":"0","message":"Out of range","review":false}"#,
            #"{"action":"press","id":"-1","message":"Out of range","review":false}"#,
            #"{"action":"press","id":"1000","message":"Out of range","review":false}"#,
            #"{"action":"press","id":"abc","message":"Not numeric","review":false}"#,
            #"{"action":"press","id":"","message":"Empty","review":false}"#,
            #"{"action":"press","id":" 1 ","message":"Whitespace","review":false}"#,
        ] {
            #expect(throws: GlideError.invalidStep) { try GlideStep.parseModelResponseBatch(invalid) }
        }
    }

    @Test
    func invalidModelEnvelopesNeverExtractActionsFromProseOrTruncatedData() throws {
        let valid = #"{"action":"press","id":3,"message":"Go","review":false}"#
        for reply in [
            "Do not execute " + valid, "Example:\n" + valid, valid + "\n[", valid + " extra", "[" + valid,
            #"{"action":"press","message":"No review","id":1}"#,
            #"{"action":"press","message":"Extra","review":false,"id":1,"text":"ignored"}"#,
            #"{"action":"click","message":"Invalid","review":false,"x":1}"#,
            #"{"action":"click","message":"Invalid","review":false,"x":1,"y":true}"#,
            #"{"action":"click","message":"Invalid","review":false,"x":1000,"y":1}"#,
            #"{"action":"done","message":"Invalid","review":0}"#,
            #"{"action":"type","message":"Invalid","review":false,"text":"a\nb"}"#,
            #"{"action":"open","message":"Unknown","review":false}"#,
            String(repeating: " ", count: 32_768) + valid, Array(repeating: valid, count: 5).joined(separator: "\n"),
        ] {
            #expect(throws: GlideError.invalidStep) { try GlideStep.parseModelResponseBatch(reply) }
        }
        for length in 0..<valid.count {
            #expect(throws: GlideError.invalidStep) { try GlideStep.parseModelResponseBatch(String(valid.prefix(length))) }
        }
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
            case let .press(id):
                #expect((1...999).contains(id))
            case let .fill(id, text):
                #expect((1...999).contains(id))
                #expect(!text.isEmpty && text.utf16.count <= 2048)
                #expect(text.rangeOfCharacter(from: .controlCharacters.union(.newlines)) == nil)
            case .key, .wait, .done:
                break
            case .local:
                Issue.record("A model must never emit a local command")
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
    func localSequenceUsesThePlayerAndAsksBeforeSendingTheSearch() async throws {
        let text = "播放的音乐加入我喜欢暂停播放最小化音乐播放器然后打开百度搜索2027年春节"
        var events: [GlideLocalAction] = []
        let session = GlideSession(runtime: {
            Issue.record("A local workflow must not capture a screen or start a model")
            throw GlideError.model
        }, prepareLocal: { _ in { events.append($0) } }, highlight: { _ in })
        session.submit(text)
        try await Self.waitUntil { if case .review = session.phase { return true }; return false }
        #expect(events == [.favorite, .pause, .minimize])
        #expect(session.message.contains("2027年春节"))
        session.resume()
        await session.task?.value
        #expect(events == [.favorite, .pause, .minimize, .search(.baidu, "2027年春节")])
        #expect(session.phase == .idle)
        session.submit("打开百度搜索杭州天气")
        try await Self.waitUntil { if case .review = session.phase { return true }; return false }
        session.stop()
        #expect(events.count == 4)
    }

    @Test
    func webSearchParsingSupportsEnginesBrowsersEnglishAndCustomDefaultWhileRejectingAmbiguity() {
        let cases: [(String, ClipboardAssistantSearchEngine, [GlideLocalAction])] = [
            ("打开网页搜索周杰伦", .google, [.search(.google, "周杰伦")]),
            ("打开浏览器搜索 Swift", .bing, [.search(.bing, "Swift")]),
            ("打开浏览器，搜索天气", .bing, [.search(.bing, "天气")]),
            ("打开网页。然后搜索天气", .google, [.search(.google, "天气")]),
            ("打开 Chrome, 搜索 Swift", .bing, [.search(.bing, "Swift")]),
            ("打开百度，搜一下杭州天气", .google, [.search(.baidu, "杭州天气")]),
            ("网页搜索天气", .yuanbao, [.search(.yuanbao, "天气")]),
            ("网上搜一下 macOS", .google, [.search(.google, "macOS")]),
            ("上网搜索今天新闻", .baidu, [.search(.baidu, "今天新闻")]),
            ("打开百度搜索杭州天气", .google, [.search(.baidu, "杭州天气")]),
            ("百度一下周杰伦", .google, [.search(.baidu, "周杰伦")]),
            ("用谷歌搜索 AI", .baidu, [.search(.google, "AI")]),
            ("用必应搜索 Swift UI", .baidu, [.search(.bing, "Swift UI")]),
            ("打开 Chrome 搜索周杰伦", .google, [.search(.google, "周杰伦")]),
            ("打开 Google Chrome 搜索 Swift", .bing, [.search(.bing, "Swift")]),
            ("open web and search Swift", .google, [.search(.google, "Swift")]),
            ("search the web for weather", .bing, [.search(.bing, "weather")]),
            ("search google for macOS tips", .bing, [.search(.google, "macOS tips")]),
            ("search Baidu for macOS tips", .google, [.search(.baidu, "macOS tips")]),
            ("google Swift concurrency", .bing, [.search(.google, "Swift concurrency")]),
            ("把当前播放的歌曲加入我喜欢，暂停播放，最小化播放器，然后打开网页搜索周杰伦", .baidu,
             [.favorite, .pause, .minimize, .search(.baidu, "周杰伦")]),
        ]
        for (input, defaultEngine, expected) in cases {
            #expect(GlideLocalAction.parse(input, defaultEngine: defaultEngine) == expected, "\(input)")
        }
        for rejected in [
            "打开网页搜索",
            "打开浏览器，搜索",
            "打开网页，搜索天气，然后删除文件",
            "打开网页搜索天气然后删除文件",
            "搜索周杰伦",
            "打开百度搜索\n周杰伦",
            "打开网页搜索" + String(repeating: "a", count: 201),
            "google chrome",
        ] {
            #expect(GlideLocalAction.parse(rejected, defaultEngine: .google).isEmpty, "\(rejected)")
        }
        #expect(GlideLocalAction.search(.google, "Swift").title.contains("Google"))
        #expect(GlideLocalAction.search(.baidu, "天气").title.contains(AppLocalization.text("百度")))
    }

    @Test
    func qqMusicFavoritesAndDirectPlaybackCommandsParseCleanly() {
        let cases: [(String, GlideLaunchCommand)] = [
            ("播放QQ音乐我喜欢", .qqMusicFavorites),
            ("播放 QQ 音乐我喜欢的歌", .qqMusicFavorites),
            ("打开QQ音乐播放我喜欢", .qqMusicFavorites),
            ("打开QQ音乐并播放我喜欢的歌曲", .qqMusicFavorites),
            ("打开QQ音乐进入我喜欢并播放", .qqMusicFavorites),
            ("打开QQ音乐并播放我喜欢", .qqMusicFavorites),
            ("打开QQ音乐。播放我喜欢", .qqMusicFavorites),
            ("打开QQ音乐、播放我喜欢", .qqMusicFavorites),
            ("打开QQ音乐并播放我的喜欢", .qqMusicFavorites),
            ("打开QQ音乐并播放我的收藏", .qqMusicFavorites),
            ("打开QQ音乐播放我喜欢里的歌", .qqMusicFavorites),
            ("播放QQ音乐红心歌单", .qqMusicFavorites),
            ("open qq music and play my favorites", .qqMusicFavorites),
            ("play qq music favorites", .qqMusicFavorites),
            ("帮我放QQ音乐我喜欢", .qqMusicFavorites),
            ("播放我喜欢的音乐", .favorites(.automatic)),
            ("播放QQ音乐每日30首", .qqMusicDaily),
            ("播放QQ音乐的每日随机30首歌", .qqMusicDaily),
            ("播放QQ音乐", .music(.qqMusic, play: true)),
            ("播放Spotify", .music(.spotify, play: true)),
            ("打开浏览器", .defaultBrowser),
            ("open browser", .defaultBrowser),
        ]
        for (input, expected) in cases {
            #expect(GlideLaunchCommand.parse(input) == expected, "\(input)")
        }
        #expect(GlideLaunchCommand.firstApp(in: "打开QQ音乐搜索周杰伦") == .music(.qqMusic, play: false))
        #expect(GlideLaunchCommand.firstApp(in: "打开Safari搜索天气") == .application("safari"))
        for rejected in ["不要播放QQ音乐我喜欢", "播放QQ音乐然后删除文件"] {
            #expect(GlideLaunchCommand.parse(rejected) == nil, "\(rejected)")
        }
    }

    @Test
    func displayIntersectionHandlesScrolledWebAreasAndFallbackOriginChecks() {
        let bounds = CGRect(x: 0, y: 0, width: 1440, height: 900)
        #expect(GlideInput.intersectsDisplay(origin: CGPoint(x: 20, y: -400), size: CGSize(width: 1200, height: 1500), bounds: bounds))
        #expect(!GlideInput.intersectsDisplay(origin: CGPoint(x: 2000, y: 100), size: CGSize(width: 200, height: 200), bounds: bounds))
        #expect(!GlideInput.intersectsDisplay(origin: CGPoint(x: 20, y: -400), size: nil, bounds: bounds))
        #expect(GlideInput.intersectsDisplay(origin: CGPoint(x: 20, y: 40), size: nil, bounds: bounds))
    }

    @Test
    func batchDriftAfterFirstStepReobservesInsteadOfAbortingTheSession() async throws {
        var captureCount = 0
        var targetCalls = 0
        var performed: [GlideStep.Action] = []
        var histories: [[AIOutboundMessage]] = []
        let session = GlideSession(runtime: {
            GlideRuntime(
                capture: {
                    captureCount += 1
                    return Data([UInt8(captureCount)])
                },
                plan: { _ in "" },
                planStream: { messages, onStep in
                    histories.append(messages)
                    if histories.count == 1 {
                        onStep(try GlideStep.parse(#"["press","First step",false,1]"#))
                        onStep(try GlideStep.parse(#"["press","Second step",false,2]"#))
                        return "batch"
                    }
                    onStep(try GlideStep.parse(#"["done","Recovered",false]"#))
                    return "done"
                },
                target: { action in
                    targetCalls += 1
                    if action == .press(2) { throw GlideError.changed }
                    return Self.safeTarget
                },
                perform: { performed.append($0) },
                finish: {},
                sleep: { _ in }
            )
        }, highlight: { _ in })

        session.submit("Do two steps")
        try await Self.waitUntil { session.phase == .idle }
        #expect(performed == [.press(1)])
        #expect(histories.count == 2)
        #expect(captureCount == 2)
        #expect(session.message == "Recovered")
        let secondTurn = try #require(histories.last)
        #expect(secondTurn.contains { $0.role == .assistant && $0.content.contains("First step") && !$0.content.contains("Second step") })
        #expect(targetCalls == 3)
    }

    @Test
    func compoundMusicPlaybackAndYuanbaoSearchUseLocalActions() async throws {
        let request = "打开QQ音乐并播放我喜欢，然后打开元宝搜索搜索明天的天气"
        let actions: [GlideLocalAction] = [.launch(.qqMusicFavorites), .search(.yuanbao, "明天的天气")]
        #expect(GlideLocalAction.parse(request, defaultEngine: .google) == actions)
        _ = try GlideLocalPlan.prepare(actions, media: NowPlayingService())
        var performed: [GlideLocalAction] = []
        let session = GlideSession(runtime: {
            Issue.record("A local playback and search must not start a vision model")
            throw GlideError.model
        }, prepareLocal: { _ in { performed.append($0) } }, highlight: { _ in })
        session.submit(request)
        try await Self.waitUntil { if case .review = session.phase { true } else { session.phase == .idle } }
        #expect(performed == [.launch(.qqMusicFavorites)])
        #expect(session.message == actions[1].title)
        session.resume()
        await session.task?.value
        #expect(performed == actions)
        #expect(session.lastRunSucceeded)

        performed.removeAll()
        session.submit(request)
        try await Self.waitUntil { if case .review = session.phase { true } else { session.phase == .idle } }
        session.stop()
        #expect(performed == [.launch(.qqMusicFavorites)])
    }

    @Test
    func compoundPlaybackRejectsUnrelatedLaunchesAndKeepsSearchTerms() {
        for separator in ["，然后", " 接着 ", "；之后", ", 然后", "然后"] {
            let text = "请打开 QQ 音乐然后播放我喜欢" + separator + "打开元宝搜索搜索明天的天气。"
            #expect(GlideLocalAction.parse(text) == [.launch(.qqMusicFavorites), .search(.yuanbao, "明天的天气")])
        }
        #expect(GlideLocalAction.parse("播放QQ音乐每日30首，然后打开网页搜索天气", defaultEngine: .bing)
            == [.launch(.qqMusicDaily), .search(.bing, "天气")])
        #expect(GlideLocalAction.parse("打开百度搜索搜索引擎") == [.search(.baidu, "搜索引擎")])
        #expect(GlideLocalAction.parse("播放 Spotify 接着用谷歌搜索 Swift")
            == [.launch(.music(.spotify, play: true)), .search(.google, "Swift")])
        #expect(GlideLocalAction.parse("打开QQ音乐并播放我喜欢，然后打开元宝搜索明天的天气")
            == [.launch(.qqMusicFavorites), .search(.yuanbao, "明天的天气")])
        let prefix = "打开QQ音乐并播放我喜欢，然后"
        for text in [
            "打开终端，然后打开百度搜索天气", "打开QQ音乐，然后暂停播放", "打开网页搜索天气然后打开百度搜索新闻",
            prefix, prefix + "打开元宝搜索", prefix + "打开元宝搜索天气然后删除文件", prefix + "打开元宝搜索\n天气",
            prefix + "打开百度搜索" + String(repeating: "a", count: 201),
        ] {
            #expect(GlideLocalAction.parse(text).isEmpty, "\(text)")
        }
    }

    @Test
    func failedPlaybackDoesNotSendTheSearch() async {
        var performed: [GlideLocalAction] = []
        let session = GlideSession(runtime: { throw GlideError.model }, prepareLocal: { _ in
            { performed.append($0); throw GlideError.playback }
        }, highlight: { _ in })
        session.submit("打开QQ音乐并播放我喜欢，然后打开元宝搜索搜索明天的天气", autoApproveSteps: true)
        await session.task?.value
        #expect(performed == [.launch(.qqMusicFavorites)])
        #expect(!session.lastRunSucceeded)
        #expect(session.message == GlideError.playback.message)
    }

    @Test(arguments: [false, true])
    func targetDriftReobservesForBufferedAndStreamingResponses(streaming: Bool) async throws {
        var captures = 0
        var histories: [[AIOutboundMessage]] = []
        var performed: [GlideStep.Action] = []
        func reply(_ messages: [AIOutboundMessage]) -> String {
            histories.append(messages)
            return histories.count == 1
                ? #"["press","Stale result",false,1]"# + "\n" + #"["press","Queued",false,2]"#
                : #"["done","Weather is ready",false]"#
        }
        let session = GlideSession(runtime: {
            var runtime = GlideRuntime(
                capture: { captures += 1; return Data([UInt8(captures)]) },
                plan: { reply($0) },
                target: { action in
                    if action == .press(1) { throw GlideError.changed }
                    return Self.safeTarget
                },
                perform: { performed.append($0) }, finish: {}, sleep: { _ in }
            )
            if streaming {
                runtime.planStream = { messages, onStep in
                    let response = reply(messages)
                    for step in try GlideStep.parseModelResponseBatch(response) { onStep(step) }
                    return response
                }
            }
            return runtime
        }, highlight: { _ in })
        session.submit("Search tomorrow's weather")
        await session.task?.value
        #expect(performed.isEmpty)
        #expect(captures == 2 && histories.count == 2)
        let retry = try #require(histories.last)
        #expect(retry.compactMap(\.jpeg) == [Data([2])])
        #expect(!retry.contains { $0.content.contains("Stale result") || $0.content.contains("Queued") })
        #expect(session.message == "Weather is ready" && session.lastRunSucceeded)
    }

    @Test(arguments: [false, true])
    func staleTargetsStopAfterOneRetryAndNeverReplayDispatchedInput(duringDispatch: Bool) async {
        var captures = 0
        var dispatches = 0
        let session = GlideSession(runtime: {
            GlideRuntime(
                capture: { captures += 1; return Data([1]) },
                plan: { _ in #"["press","Open",false,1]"# },
                target: { _ in
                    guard duringDispatch else { throw GlideError.changed }
                    return Self.safeTarget
                },
                perform: { _ in dispatches += 1; throw GlideError.changed },
                finish: {}, sleep: { _ in }
            )
        }, highlight: { _ in })
        session.submit("Open the latest result")
        await session.task?.value
        #expect(captures == (duringDispatch ? 1 : 2))
        #expect(dispatches == (duringDispatch ? 1 : 0))
        #expect(session.message == GlideError.changed.message)
        #expect(!session.lastRunSucceeded)
    }

    @Test
    func localSequenceRefusesAmbiguityAndStopsAfterFailure() async throws {
        #expect(GlideLocalAction.parse("把正在播放的歌曲加入我喜欢，暂停播放，最小化播放器") == [.favorite, .pause, .minimize])
        #expect(GlideLocalAction.parse("用必应搜索 Swift UI") == [.search(.bing, "Swift UI")])
        for text in ["不要暂停播放", "暂停播放然后删除文件", "把当前歌曲取消收藏", "打开百度搜索", "选定区域\n暂停播放",
                     "暂停播放然后", "打开百度搜索天气然后发送消息", "暂停播放暂停播放"] {
            #expect(GlideLocalAction.parse(text).isEmpty, "\(text)")
        }
        var events: [GlideLocalAction] = []
        let session = GlideSession(runtime: { throw GlideError.model }, prepareLocal: { _ in
            { events.append($0); throw GlideError.changed }
        }, highlight: { _ in })
        session.submit("暂停播放并最小化播放器")
        await session.task?.value
        #expect(events == [.pause])
        #expect(!session.message.isEmpty)
        #expect(session.phase == .idle)
    }

    @Test
    func pauseBeforeRoutingAndDuringLocalWorkNeverReplaysACompletedAction() async throws {
        var events: [GlideLocalAction] = []
        var complete: CheckedContinuation<Void, Never>?
        let session = GlideSession(runtime: { throw GlideError.model }, prepareLocal: { _ in
            { action in
                events.append(action)
                if action == .pause, events.count == 1 {
                    await withCheckedContinuation { complete = $0 }
                }
            }
        }, highlight: { _ in })
        session.submit("暂停播放并最小化播放器")
        session.pause()
        session.resume()
        try await Self.waitUntil { complete != nil || session.phase == .idle }
        let first = try #require(complete)
        session.pause()
        session.resume()
        first.resume()
        await session.task?.value
        #expect(events == [.pause, .minimize])
        #expect(session.phase == .idle)
    }

    @Test(arguments: [false, true])
    func aSlowPageResumesPlanningWhenEitherImageOrControlsChange(controlsOnly: Bool) async {
        var captures = 0
        var calls = 0
        let session = GlideSession(runtime: {
            GlideRuntime(capture: { Data() }, captureObservation: { wait in
                #expect(wait == (captures > 0))
                captures += 1
                return GlideObservation(jpeg: Data([captures >= 9 && !controlsOnly ? 2 : 1]),
                                        axContext: captures >= 9 && controlsOnly ? "Ready" : "")
            }, plan: { _ in
                calls += 1
                return captures >= 9 ? #"["done","Ready",false]"# : #"["wait","Loading",false]"#
            }, target: { _ in Self.safeTarget }, perform: { _ in }, finish: {}, sleep: { _ in })
        }, highlight: { _ in })
        session.submit("Wait for results")
        await session.task?.value
        #expect(captures == 9 && calls == 4)
        #expect(session.message == "Ready")
    }

    @Test
    func resumingAPartialStreamReportsAttemptedActionsAndDiscardsQueuedSteps() async throws {
        var inputs: [[AIOutboundMessage]] = []
        var performed: [GlideStep.Action] = []
        var complete: CheckedContinuation<Void, Never>?
        let session = GlideSession(runtime: {
            GlideRuntime(capture: { Data([1]) }, plan: { _ in "" }, planStream: { messages, onStep in
                inputs.append(messages)
                if inputs.count == 1 {
                    onStep(try GlideStep.parse(#"["press","Choose a song",false,1]"#))
                    onStep(try GlideStep.parse(#"["press","More",false,2]"#))
                    return "batch"
                }
                onStep(try GlideStep.parse(#"["done","Complete",false]"#))
                return "done"
            }, target: { _ in Self.safeTarget }, perform: { step in
                performed.append(step)
                await withCheckedContinuation { complete = $0 }
            }, finish: {}, sleep: { _ in })
        }, highlight: { _ in })
        session.submit("Choose a song and open its menu")
        try await Self.waitUntil { complete != nil }
        session.pause()
        complete?.resume()
        session.resume()
        await session.task?.value
        #expect(performed == [.press(1)])
        let resumed = try #require(inputs.last)
        #expect(resumed.map(\.role) == [.user, .assistant, .user])
        #expect(resumed.contains { $0.role == .assistant && $0.content.contains("Choose a song") && !$0.content.contains("More") })
        #expect(resumed.compactMap(\.jpeg).count == 1)
    }

    @Test
    func pausingRightAfterSubmitPreservesPrefixLaunchUntilItRuns() async throws {
        var events: [String] = []
        let text = "打开QQ音乐并播放指定歌手的最新专辑"
        let session = GlideSession(runtime: {
            GlideRuntime(
                capture: { Data([1]) },
                captureObservation: { waitForChange in
                    events.append("capture:\(waitForChange)")
                    return GlideObservation(jpeg: Data([1]), axContext: "")
                },
                plan: { messages in
                    events.append(messages.last?.content ?? "")
                    return #"["done","Complete",false]"#
                },
                target: { _ in Self.safeTarget },
                perform: { _ in },
                finish: {},
                sleep: { _ in }
            )
        }, launch: { command in
            #expect(command == .music(.qqMusic, play: false))
            events.append("open")
            return true
        }, highlight: { _ in })
        session.submit(text)
        session.pause()
        #expect(session.phase == .paused)
        session.resume()
        await session.task?.value
        #expect(events == ["open", "capture:true", text])
        #expect(session.message == "Complete")
    }

    @Test
    func steeringMidStreamRecordsAttemptedActionsWithoutLeakingCompletedTurns() async throws {
        var inputs: [[AIOutboundMessage]] = []
        var firstPerformed = false
        let waitForSteer = AsyncStream<Void>.makeStream()
        let session = GlideSession(runtime: {
            GlideRuntime(capture: { Data([1]) }, plan: { _ in "" }, planStream: { messages, onStep in
                inputs.append(messages)
                if inputs.count == 1 {
                    onStep(try GlideStep.parse(#"["press","Choose a song",false,1]"#))
                    for await _ in waitForSteer.stream { break }
                    return ""
                }
                if inputs.count == 2 {
                    onStep(try GlideStep.parse(#"["press","Play now",false,2]"#))
                    onStep(try GlideStep.parse(#"["done","Finished",false]"#))
                    return "[\"press\",\"Play now\",false,2]\n[\"done\",\"Finished\",false]"
                }
                onStep(try GlideStep.parse(#"["done","Next",false]"#))
                return #"["done","Next",false]"#
            }, target: { _ in Self.safeTarget }, perform: { _ in
                firstPerformed = true
            }, finish: {}, sleep: { _ in })
        }, highlight: { _ in })
        session.submit("Open a song")
        try await Self.waitUntil { firstPerformed }
        session.submit("Play the second song instead")
        waitForSteer.continuation.finish()
        await session.task?.value
        let steered = try #require(inputs.count >= 2 ? inputs[1] : nil)
        #expect(steered.map(\.role) == [.user, .assistant, .user])
        #expect(steered.contains { $0.role == .assistant && $0.content.contains("Choose a song") })
        #expect(steered.last?.content == "Play the second song instead")

        // A follow-up after a completed turn must not carry stale attempted actions from that turn.
        session.submit("Do something else")
        await session.task?.value
        let followUp = try #require(inputs.last)
        #expect(!followUp.contains { $0.content.contains("Actions attempted before interruption") && $0.content.contains("Play now") })
    }

    @Test
    func modelTurnsKeepTheGoalAndBoundRepeatedWork() async {
        var requests: [[AIOutboundMessage]] = []
        let session = GlideSession(runtime: {
            GlideRuntime(capture: { Data([1]) }, plan: { messages in
                requests.append(messages)
                return #"["wait","Loading",false]"#
            }, target: { _ in Self.safeTarget }, perform: { _ in }, finish: {}, sleep: { _ in })
        }, highlight: { _ in })
        session.submit("Keep this goal")
        await session.task?.value
        #expect(requests.count <= 3)
        #expect(requests.last?.first?.content == "Keep this goal")
        #expect(session.message == GlideError.limit.message)
    }

    @Test
    func launchRunsLocallyAndUnresolvedNamesStillUseTheOriginalModelRequest() async {
        var launches: [GlideLaunchCommand] = []
        var requests: [[String]] = []
        let session = GlideSession(runtime: {
            GlideRuntime(
                capture: { Data([1]) },
                plan: { messages in
                    requests.append(messages.map(\.content))
                    return #"["done","Complete",false]"#
                },
                target: { _ in Self.safeTarget }, perform: { _ in }, finish: {}
            )
        }, launch: { command in
            launches.append(command)
            if command == .music(.qqMusic, play: true) { throw GlideError.playback }
            return command == .music(.qqMusic, play: false) || command == .application("聚合搜索工具")
        }, highlight: { _ in })
        session.submit("打开qq音乐")
        await session.task?.value
        #expect(session.phase == .idle)
        #expect(session.message.isEmpty)
        #expect(requests.isEmpty)
        session.submit("打开QQ音乐放歌")
        await session.task?.value
        #expect(session.message == GlideError.playback.message)
        #expect(requests.isEmpty)
        session.submit("打开聚合搜索工具")
        await session.task?.value
        #expect(requests.isEmpty)
        session.submit("打开未安装的应用")
        await session.task?.value
        #expect(requests == [["打开未安装的应用"]])
        #expect(launches == [.music(.qqMusic, play: false), .music(.qqMusic, play: true), .application("聚合搜索工具"), .application("未安装的应用")])
    }

    @Test(arguments: ["打开QQ音乐并播放指定歌手的最新专辑", "打开QQ音乐搜索周杰伦"])
    func opensTheRequestedAppBeforePlanningAndPreservesTheFullFollowUp(text: String) async throws {
        var events: [String] = []
        let firstPlanStarted = AsyncStream<Void>.makeStream()
        var planCalls = 0
        let session = GlideSession(runtime: {
            GlideRuntime(
                capture: {
                    Issue.record("captureObservation should be preferred")
                    return Data([1])
                },
                captureObservation: { waitForChange in
                    events.append("capture:\(waitForChange)")
                    return GlideObservation(jpeg: Data([1]), axContext: "")
                },
                plan: { messages in
                    planCalls += 1
                    events.append(messages.last?.content ?? "")
                    if planCalls == 1 {
                        firstPlanStarted.continuation.yield()
                        try await Task.sleep(for: .seconds(5))
                    }
                    return #"["done","Complete",false]"#
                },
                target: { _ in Self.safeTarget }, perform: { _ in }, finish: {}
            )
        }, launch: { command in
            if command == .application("qq音乐搜索周杰伦") { return false }
            #expect(command == .music(.qqMusic, play: false))
            events.append("open")
            return true
        }, highlight: { _ in })
        session.submit(text)
        for await _ in firstPlanStarted.stream { break }
        #expect(events == ["open", "capture:true", text])
        session.pause()
        #expect(session.phase == .paused)
        session.resume()
        await session.task?.value
        #expect(events == ["open", "capture:true", text, "capture:false", text])
        #expect(session.message == "Complete")
    }

    @Test
    func namedModelActionsPreserveSearchReviewAndStopAfterVerifiedCompletion() async throws {
        var actions: [GlideStep.Action] = []
        var captureCount = 0
        let session = GlideSession(runtime: {
            GlideRuntime(
                capture: { Data([UInt8(captureCount)]) },
                captureObservation: { _ in
                    captureCount += 1
                    return GlideObservation(jpeg: Data([UInt8(captureCount)]), axContext: #"#1 field \"Search\" (500,75)"#)
                },
                plan: { _ in
                    #"""
                    [
                      {"action":"fill","id":1,"message":"Search playlist","text":"音乐缘计划","review":false},
                      {"action":"key","key":"return","message":"Show results","review":false},
                      {"action":"done","message":"Playlist verified","review":false}
                    ]
                    """#
                },
                target: { _ in Self.safeTarget },
                perform: { actions.append($0) },
                finish: {}
            )
        }, highlight: { _ in })

        session.submit("Search QQ Music for 音乐缘计划 and play the playlist")
        try await Self.waitUntil { if case .review = session.phase { true } else { false } }
        #expect(actions == [.fill(1, "音乐缘计划")])
        session.resume()
        try await Self.waitUntil { session.phase == .idle }
        #expect(actions == [.fill(1, "音乐缘计划"), .key(.enter)])
        #expect(session.lastRunSucceeded)
        #expect(session.message == "Playlist verified")
    }

    @Test
    func dailyPlaylistNeverFallsBackToResumingThePreviousSong() async {
        var launches: [GlideLaunchCommand] = []
        let session = GlideSession(runtime: {
            Issue.record("A recognized playlist should not require a screen or model")
            throw GlideError.model
        }, launch: { command in
            launches.append(command)
            return true
        }, highlight: { _ in })
        let inputs = [
            "打开QQ音乐并播放每日随机30首歌",
            "请打开 QQ 音乐，播放每日30首。",
            "启动QQ音乐播放每日三十首",
            "打开QQ音乐，并帮我播放每日推荐",
            "打开QQ音乐放每日30首歌",
        ]
        for text in inputs {
            session.submit(text)
            await session.task?.value
            #expect(session.phase == .idle && session.message.isEmpty)
        }
        #expect(launches == Array(repeating: .qqMusicDaily, count: inputs.count))
    }

    @Test(arguments: [false, true])
    func pausingMidStreamCancelsTheRequestEvenDuringAnAction(midAction: Bool) async throws {
        let pending = AsyncStream<Void>.makeStream()
        var started = false
        var cancelled = false
        var finished = false
        var action: CheckedContinuation<Void, Never>?
        let session = GlideSession(runtime: {
            GlideRuntime(
                capture: { Data([1]) },
                plan: { _ in Issue.record("Expected streaming"); return "" },
                planStream: { _, onStep in
                    if midAction {
                        onStep(try GlideStep.parse(#"["click","Choose",false,10,10]"#))
                    } else {
                        started = true
                    }
                    for await _ in pending.stream { break }
                    cancelled = Task.isCancelled
                    return ""
                },
                target: { _ in Self.safeTarget },
                perform: { _ in
                    // Some system actions cannot return until the other process responds.
                    await withCheckedContinuation { continuation in
                        action = continuation
                        started = true
                    }
                },
                finish: { finished = true },
                sleep: { _ in }
            )
        }, highlight: { _ in })
        session.submit("继续执行")
        let task = session.task
        try await Self.waitUntil { started }
        session.pause()
        try await Self.waitUntil { cancelled }
        pending.continuation.finish()
        action?.resume()
        await task?.value
        #expect(finished && cancelled)
        #expect(session.phase == .paused)
    }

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
        var idleMessages = [String]()
        let subscription = session.$phase.filter { $0 == .idle }.sink { _ in
            idleMessages.append(session.message)
        }
        session.stop()
        subscription.cancel()
        #expect(idleMessages == [""], "Stopping must clear the last step before observers can reopen the island")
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
        #expect(AppLocalization.string(
            "用语音或文字操作 Mac。任务期间，只向所选模型发送目标应用窗口画面和指令。Glider 仅向该应用发送输入，不移动系统指针或切换焦点。无法确认目标窗口时，任务会停止。",
            locale: AppLanguage.english.locale
        ) == "Use voice or text to control your Mac. During a task, Glider sends only the target app window image and your instructions to the selected model. It sends input to that app without moving the system pointer or changing focus. The task stops if Glider cannot verify the target window.")
        #expect(AppLocalization.string(
            "用语音或文字操作 Mac。任务期间，只向所选模型发送目标应用窗口画面和指令。Glider 仅向该应用发送输入，不移动系统指针或切换焦点。无法确认目标窗口时，任务会停止。",
            locale: AppLanguage.simplifiedChinese.locale
        ) == "用语音或文字操作 Mac。任务期间，只向所选模型发送目标应用窗口画面和指令。Glider 仅向该应用发送输入，不移动系统指针或切换焦点。无法确认目标窗口时，任务会停止。")
        #expect(AppLocalization.string("未能确认 QQ 音乐正在播放「每日30首」。", locale: AppLanguage.english.locale)
            == "Could not confirm playback of “每日30首” in QQ Music.")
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
        #expect(GlidePlugin.Choice.available(in: state, source: .channel).map(\.id) == [.channel(channelID, modelName: "vision-remote")])
    }
}

struct GlideInferenceLifecycleTests {
    @Test(.timeLimit(.minutes(1))) @MainActor
    func gemmaDownloadReportsDistinctProgressOutsideAIWorkAndSupportsRetry() async throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        let monitor = AIStateMonitor(directoryURL: directory, activityDetectors: [])
        let store = AIAgentStore(storageURL: directory.appendingPathComponent("ai.json"), secretStore: GlideEmptySecretStore())
        let plugin = GlidePlugin(store: store, language: AppLanguageStore(defaults: defaults), media: NowPlayingService(), defaults: defaults)
        defer {
            plugin.shutdown()
            monitor.stop()
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: directory)
        }
        plugin.start(monitor: monitor)
        var updates: [Int?] = []
        let observer = plugin.$gemmaDownloadProgress.sink { updates.append($0) }
        defer { observer.cancel() }
        func waitForCompletion() async {
            for await _ in plugin.$gemmaDownloadProgress.first(where: { $0 == nil }).values { break }
        }
        plugin.startGemmaDownload(installed: true) { _ in Issue.record("Already installed") }
        #expect(plugin.gemmaDownloadProgress == nil)
        plugin.startGemmaDownload(installed: false) { progress in
            progress(0)
            progress(42)
            progress(42)
            #expect(monitor.inAppTasks.isEmpty)
            #expect(ModelDownload.active(glider: plugin.gemmaDownloadProgress, lipSense: 68).map(\.progress) == [42, 68])
            throw URLError(.timedOut)
        }
        plugin.startGemmaDownload(installed: false) { _ in Issue.record("Duplicate download") }
        #expect(plugin.gemmaDownloadProgress == 0 && monitor.inAppTasks.isEmpty)
        await waitForCompletion()
        #expect(plugin.gemmaDownloadFailed && updates == [nil, 0, 42, nil])
        plugin.startGemmaDownload(installed: false) { progress in progress(99) }
        #expect(!plugin.gemmaDownloadFailed)
        await waitForCompletion()
        #expect(updates.suffix(3) == [0, 99, nil])
        #expect(!plugin.gemmaDownloadFailed && monitor.state.tasks.isEmpty)

        plugin.startGemmaDownload(installed: false) { _ in Issue.record("Cancelled before launch") }
        plugin.cancelGemmaDownload()
        await waitForCompletion()
        #expect(!plugin.gemmaDownloadFailed && plugin.gemmaDownloadProgress == nil)

        let gate = AsyncStream<Void>.makeStream()
        plugin.startGemmaDownload(installed: false) { progress in
            progress(38)
            for await _ in gate.stream {}
            try Task.checkCancellation()
        }
        for await _ in plugin.$gemmaDownloadProgress.first(where: { $0 == 38 }).values { break }
        plugin.close()
        #expect(plugin.gemmaDownloadProgress == 38)
        plugin.shutdown()
        await waitForCompletion()
        #expect(!plugin.gemmaDownloadFailed && monitor.inAppTasks.isEmpty)
    }

    @Test
    func unloadBackoffStartsAtThirtySecondsAndCapsAtFiveMinutes() {
        var backoff = GlideInferenceIdleBackoff()
        #expect(backoff.seconds == 30)
        backoff.didReuseAfterUnload()
        #expect(backoff.seconds == 60)
        backoff.didReuseAfterUnload()
        #expect(backoff.seconds == 120)
        backoff.didReuseAfterUnload()
        #expect(backoff.seconds == 240)
        backoff.didReuseAfterUnload()
        #expect(backoff.seconds == 300)
        backoff.didReuseAfterUnload()
        #expect(backoff.seconds == 300)
    }
}

struct GlideInteractionTests {
    @MainActor
    private func assertBackgroundWorkflow(
        bundleIdentifier: String,
        actions: [GlideStep.Action],
        requiresReview: Bool,
        sourceLocation: SourceLocation = #_sourceLocation
    ) async throws {
        let bounds = CGRect(x: -900, y: 50, width: 800, height: 600)
        let window = GlideWindow(pid: 100_021, id: 31, bounds: bounds)
        var delivered: [(event: CGEvent, pid: pid_t)] = []
        var expected: [(pid: pid_t, windowID: CGWindowID, point: CGPoint)] = []
        let pointer = NSEvent.mouseLocation
        #expect(GlideInput.requiresReview(bundleIdentifier: bundleIdentifier) == requiresReview, sourceLocation: sourceLocation)

        for action in actions {
            let expectedEvents = try GlideInput.events(for: action, in: bounds)
            let point = action.start.map { GlideStep.location($0, in: bounds) }
                ?? CGPoint(x: bounds.midX, y: bounds.midY)
            expected.append(contentsOf: expectedEvents.map { _ in (window.pid, window.id, point) })
            try await GlideInput.post(
                action,
                in: window,
                hasAccess: { true },
                windowInfo: { windowID in
                    [[
                        kCGWindowOwnerPID as String: NSNumber(value: window.pid),
                        kCGWindowLayer as String: 0,
                        kCGWindowNumber as String: NSNumber(value: windowID),
                        kCGWindowAlpha as String: 1,
                        kCGWindowBounds as String: bounds.dictionaryRepresentation,
                    ]]
                },
                deliver: { delivered.append((event: $0, pid: $1)) }
            )
        }

        #expect(delivered.count == expected.count, sourceLocation: sourceLocation)
        for (delivery, target) in zip(delivered, expected) {
            #expect(delivery.pid == target.pid, sourceLocation: sourceLocation)
            #expect(delivery.event.getIntegerValueField(.eventSourceUserData) == GlideInput.tag, sourceLocation: sourceLocation)
            #expect(delivery.event.getIntegerValueField(CGEventField(rawValue: 51)!) == Int64(target.windowID), sourceLocation: sourceLocation)
            #expect(delivery.event.location == target.point, sourceLocation: sourceLocation)
        }
        #expect(NSEvent.mouseLocation == pointer, sourceLocation: sourceLocation)
    }

    @Test @MainActor
    func safariWebPageWorkflowRoutesAddressActionsToItsBackgroundWindow() async throws {
        try await assertBackgroundWorkflow(
            bundleIdentifier: "com.apple.Safari",
            actions: [.key(.newTab), .key(.address), .type("https://example.test"), .key(.enter)],
            requiresReview: false
        )
        let navigate = try GlideStep.parse(#"["key","Open the test page",false,"return"]"#)
        #expect(navigate.needsReview(target: "address bar"))
    }

    @Test @MainActor
    func chromeWebPageWorkflowRoutesAddressActionsToItsBackgroundWindow() async throws {
        try await assertBackgroundWorkflow(
            bundleIdentifier: "com.google.Chrome",
            actions: [.key(.newTab), .key(.address), .type("https://example.test"), .key(.enter)],
            requiresReview: false
        )
        let navigate = try GlideStep.parse(#"["key","Open the test page",false,"return"]"#)
        #expect(navigate.needsReview(target: "address bar"))
    }

    @Test @MainActor
    func textEditDocumentWorkflowRoutesDraftEditingToItsBackgroundWindow() async throws {
        try await assertBackgroundWorkflow(
            bundleIdentifier: "com.apple.TextEdit",
            actions: [.click(CGPoint(x: 420, y: 320), count: 1), .type("Draft paragraph")],
            requiresReview: false
        )
        let save = try GlideStep.parse(#"["key","Save the draft",false,"cmd+s"]"#)
        #expect(save.needsReview(target: "document"))
    }

    @Test @MainActor
    func terminalInspectionWorkflowRoutesReadOnlyCommandAndRequiresReview() async throws {
        try await assertBackgroundWorkflow(
            bundleIdentifier: "com.apple.Terminal",
            actions: [.type("pwd"), .key(.enter)],
            requiresReview: true
        )
    }

    @Test
    func shortcutDefaultsAndLegacyMigrationUseSeparateVoiceAndTextKeys() throws {
        struct LegacyOptions: Encodable {
            let enabled: Bool
            let hotkey: VoiceInputHotkeyPreset
        }

        let options = GlideOptions()
        #expect(options.hotkey == GlideOptions.defaultVoiceHotkey)
        #expect(options.hotkey.keyCode == 0)
        #expect(options.hotkey.keyDisplayName == "A")
        #expect(options.textHotkey == GlideOptions.defaultTextHotkey)
        #expect(options.textHotkey.keyCode == 11)
        #expect(options.textHotkey.keyDisplayName == "B")

        let legacy = LegacyOptions(
            enabled: true,
            hotkey: VoiceInputHotkeyPreset(
                keyCode: VoiceInputModifier.leftControl.keyCode,
                carbonModifiers: VoiceInputModifier.leftControl.carbonModifier,
                keyDisplayName: VoiceInputModifier.leftControl.displayName,
                modifierSides: [.leftControl]
            )
        )
        let migrated = try JSONDecoder().decode(GlideOptions.self, from: JSONEncoder().encode(legacy))
        #expect(migrated.hotkey == GlideOptions.defaultVoiceHotkey)
        #expect(migrated.textHotkey == GlideOptions.defaultTextHotkey)

        var customized = options
        customized.hotkey = VoiceInputHotkeyPreset(keyCode: 20, carbonModifiers: 0x0100, keyDisplayName: "3")
        let restored = try JSONDecoder().decode(GlideOptions.self, from: JSONEncoder().encode(customized))
        #expect(restored.hotkey == customized.hotkey)
    }

    @Test @MainActor
    func voiceTurnWaitsForSettledSpeechAndKeepsConversationListening() async {
        #expect(GlideVoiceTurnState.settleDelay == .milliseconds(2_500))

        var waited: Duration?
        let finalized = await GlideVoiceTurnState.settleAndFinalize(
            partial: "打开QQ音乐",
            wait: { waited = $0 },
            finalize: { "  打开QQ音乐搜索音乐缘计划  " }
        )
        #expect(waited == .milliseconds(2_500))
        #expect(finalized == "打开QQ音乐搜索音乐缘计划")

        let fallback = await GlideVoiceTurnState.settleAndFinalize(
            partial: "向下滚动",
            wait: { _ in },
            finalize: { "   " }
        )
        #expect(fallback == "向下滚动")

        let cancelledDuringWait = await GlideVoiceTurnState.settleAndFinalize(
            partial: "取消",
            wait: { _ in throw CancellationError() },
            finalize: {
                Issue.record("Must not finalize after wait cancellation")
                return "unexpected"
            }
        )
        #expect(cancelledDuringWait == nil)

        let cancelledDuringFinalizeTask = Task { @MainActor in
            await GlideVoiceTurnState.settleAndFinalize(
                partial: "取消",
                wait: { _ in },
                finalize: {
                    withUnsafeCurrentTask { $0?.cancel() }
                    return "late transcript"
                }
            )
        }
        #expect(await cancelledDuringFinalizeTask.value == nil)

        var conversation = GlideVoiceTurnState()
        #expect(conversation.shouldHandleTranscript(listening: true))
        #expect(!conversation.shouldHandleTranscript(listening: false))
        conversation.beginFinalizing()
        #expect(!conversation.shouldHandleTranscript(listening: true))
        conversation.finishFinalizing()
        #expect(conversation.shouldHandleTranscript(listening: true))
        conversation.beginFinalizing()
        conversation.cancel()
        #expect(conversation.shouldHandleTranscript(listening: true))

        conversation.submittedWhileListening(true)
        let voiceWithMessage = conversation.completeTurn(hasMessage: true, mode: .voiceOnly)
        #expect(voiceWithMessage == (reveal: true, mode: .voiceOnly, autoListen: true))
        let repeated = conversation.completeTurn(hasMessage: false, mode: .voiceOnly)
        #expect(repeated == (reveal: false, mode: .composer, autoListen: false))

        conversation.submittedWhileListening(true)
        let voiceLocal = conversation.completeTurn(hasMessage: false, mode: .composer)
        #expect(voiceLocal == (reveal: true, mode: .composer, autoListen: true))

        conversation.submittedWhileListening(false)
        let typedWithMessage = conversation.completeTurn(hasMessage: true, mode: .voiceOnly)
        #expect(typedWithMessage == (reveal: true, mode: .composer, autoListen: false))

        conversation.submittedWhileListening(false)
        let typedLocal = conversation.completeTurn(hasMessage: false, mode: .voiceOnly)
        #expect(typedLocal == (reveal: false, mode: .composer, autoListen: false))

        conversation.submittedWhileListening(true)
        conversation.cancel()
        let cancelled = conversation.completeTurn(hasMessage: false, mode: .voiceOnly)
        #expect(cancelled == (reveal: false, mode: .composer, autoListen: false))
    }

    @Test
    func accessibilityPromptSummaryGuidesCoordinatesWhenNoElementsAreExposed() {
        let empty = GlideAccessibility.promptSummary(appName: "QQ音乐", elements: [])
        #expect(empty == "No AX IDs are available for this window. Use coordinates from the image for pointer actions. Do not use press or fill.")

        let element = GlideAccessibility.ElementInfo(
            index: 1,
            role: "field",
            title: "Search",
            center: CGPoint(x: 420, y: 60),
            isSecure: false,
            pid: 123
        )
        let populated = GlideAccessibility.promptSummary(appName: "QQ音乐", elements: [element])
        #expect(populated == "Target app: QQ音乐. Interactive elements (use press #id or fill #id \"text\"):\n#1 field \"Search\" (420,60)")
    }

    @Test
    func fillFallbackOnlyTypesIntoTheOriginalFocusedField() throws {
        let field = AXUIElementCreateApplication(100001)
        let other = AXUIElementCreateApplication(100002)
        func action(focus: AXUIElement?) throws -> GlideStep.Action {
            try GlideAccessibility.checkedFillAction("搜索中文", field: field, focused: focus)
        }
        #expect(try action(focus: field) == .type("搜索中文"))
        #expect(throws: GlideError.changed) { try action(focus: nil) }
        #expect(throws: GlideError.changed) { try action(focus: other) }
    }

    @Test @MainActor
    func unboundScreenNeverCapturesTheForegroundApplication() async {
        let screen = GlideScreen(display: CGMainDisplayID())
        await #expect(throws: GlideError.changed) { try await screen.capture() }
        #expect(screen.bounds == .zero)
    }

    @Test
    func backgroundCaptureRequiresTheOriginalWindowAndRejectsDialogs() {
        let bounds = CGRect(x: -900, y: 50, width: 800, height: 600)
        let window = GlideWindow(pid: 100001, id: 17, bounds: bounds)
        #expect(window.matches(pid: 100001, id: 17, layer: 0, frame: bounds))
        #expect(!window.matches(pid: 100002, id: 17, layer: 0, frame: bounds))
        #expect(!window.matches(pid: 100001, id: 18, layer: 0, frame: bounds))
        #expect(!window.matches(pid: 100001, id: 17, layer: 1, frame: bounds))
        #expect(!window.matches(pid: 100001, id: 17, layer: 0, frame: bounds.offsetBy(dx: 30, dy: 0)))
        #expect(GlideWindow.accepts(subrole: kAXStandardWindowSubrole, modal: false, hasSheet: false))
        #expect(!GlideWindow.accepts(subrole: kAXDialogSubrole, modal: false, hasSheet: false))
        #expect(!GlideWindow.accepts(subrole: kAXStandardWindowSubrole, modal: true, hasSheet: false))
        #expect(!GlideWindow.accepts(subrole: kAXStandardWindowSubrole, modal: false, hasSheet: true))
    }

    @Test @MainActor
    func backgroundInputRoutesWindowCoordinatesAndUnicodeOnlyToTheBoundPID() async throws {
        let bounds = CGRect(x: -900, y: 50, width: 800, height: 600)
        let window = GlideWindow(pid: 100001, id: 17, bounds: bounds)
        let center = CGPoint(x: 500, y: 500)
        var delivered: [(CGEvent, pid_t)] = []
        func send(_ action: GlideStep.Action, id: CGWindowID = 17) async throws {
            try await GlideInput.post(action, in: window, hasAccess: { true }, windowInfo: { _ in
                [[kCGWindowOwnerPID as String: NSNumber(value: window.pid), kCGWindowLayer as String: 0,
                  kCGWindowNumber as String: NSNumber(value: id), kCGWindowAlpha as String: 1,
                  kCGWindowBounds as String: bounds.dictionaryRepresentation]]
            }, deliver: { delivered.append(($0, $1)) })
        }
        try await send(.click(center, count: 1))
        try await send(.scroll(center, -2))
        try await send(.type("中文"))
        try await send(.key(.address))
        await #expect(throws: GlideError.changed) { try await send(.click(center, count: 1), id: 18) }
        #expect(delivered.map { $0.0.type } == [.leftMouseDown, .leftMouseUp, .scrollWheel, .keyDown, .keyUp, .keyDown, .keyUp])
        #expect(delivered.allSatisfy { $0.1 == window.pid && $0.0.getIntegerValueField(.eventSourceUserData) == GlideInput.tag })
        for (event, _) in delivered.prefix(3) {
            #expect(event.location == CGPoint(x: -500, y: 350))
            #expect(event.getIntegerValueField(CGEventField(rawValue: 51)!) == 17)
        }
        #expect(delivered.dropFirst(3).allSatisfy {
            $0.0.location == CGPoint(x: -500, y: 350)
                && $0.0.getIntegerValueField(CGEventField(rawValue: 51)!) == 17
        })
        await #expect(throws: GlideError.changed) { try await send(.key(.escape), id: 18) }
        #expect(delivered.count == 7)
    }

    @Test
    func capturedFocusBindingRequiresSameElementForTypeAndAllowsUnfocusedKeyFallback() {
        #expect(GlideScreen.matchesCapturedFocus(action: .type("hello"), captured: 42, current: 42))
        #expect(!GlideScreen.matchesCapturedFocus(action: .type("hello"), captured: 42, current: 99))
        #expect(!GlideScreen.matchesCapturedFocus(action: .type("hello"), captured: nil, current: 42))
        #expect(GlideScreen.matchesCapturedFocus(action: .key(.tab), captured: 42, current: 42))
        #expect(!GlideScreen.matchesCapturedFocus(action: .key(.tab), captured: 42, current: 99))
        #expect(GlideScreen.matchesCapturedFocus(action: .key(.tab), captured: nil, current: 42))
        #expect(GlideScreen.matchesCapturedFocus(action: .click(CGPoint(x: 10, y: 10), count: 1), captured: 42, current: 99))
    }

    @Test
    func needsReviewCatchesMultilingualDestructiveAndPaymentLabels() throws {
        let click = try GlideStep.parse(#"["click","Continue",false,100,100]"#)
        for label in ["Envoyer", "Enviar", "Löschen", "Supprimer", "Eliminar", "送信", "削除",
                      "전송", "삭제", "Отправить", "Удалить", "Gönder", "Sil", "Payer", "購入", "Öde", "حذف"] {
            #expect(click.needsReview(target: label), "Expected review for \(label)")
        }
        for safe in ["Silver", "Silent", "Modern", "Settings"] {
            #expect(!click.needsReview(target: safe), "Did not expect review for \(safe)")
        }
    }

    @Test @MainActor
    func secureInputStopsActiveSessionFromWorkingPauseAndReview() async throws {
        let started = AsyncStream<Void>.makeStream()
        let session = GlideSession(
            runtime: {
                GlideRuntime(
                    capture: { Data([1]) },
                    plan: { _ in
                        started.continuation.yield()
                        try await Task.sleep(for: .seconds(5))
                        return #"["done","ok",false]"#
                    },
                    target: { _ in GlideTarget(pid: 1, label: "Send", requiresReview: true, identity: 1) },
                    perform: { _ in },
                    finish: {}
                )
            },
            highlight: { _ in }
        )
        session.submit("Wait")
        for await _ in started.stream { break }
        #expect(session.phase == .working)
        session.pause()
        #expect(session.phase == .paused)
        session.stopForSecureInput()
        #expect(session.phase == .idle)
        #expect(session.message == GlideError.secure.message)

        let reviewSession = GlideSession(
            runtime: {
                GlideRuntime(
                    capture: { Data([1]) },
                    plan: { _ in #"["click","Send",true,100,100]"# },
                    target: { _ in GlideTarget(pid: 1, label: "Send", requiresReview: true, identity: 1) },
                    perform: { _ in },
                    finish: {}
                )
            },
            highlight: { _ in }
        )
        reviewSession.submit("Send")
        for _ in 0..<200 {
            if case .review = reviewSession.phase { break }
            try await Task.sleep(for: .milliseconds(5))
        }
        if case .review = reviewSession.phase {
            reviewSession.stopForSecureInput()
        } else {
            Issue.record("Expected review phase before secure input")
        }
        #expect(reviewSession.phase == .idle)
        #expect(reviewSession.message == GlideError.secure.message)
    }

    @Test
    func selectionNormalizesAcrossOffsetDisplayAndFormatsPromptContext() {
        let display = CGRect(x: -1000, y: 0, width: 1000, height: 500)
        let rect = GlideSelection.normalizedRect(from: CGRect(x: -800, y: 100, width: 300, height: 150), in: display)
        #expect(abs(rect.minX - 199.8) < 0.5)
        #expect(abs(rect.minY - 199.8) < 0.5)
        #expect(abs(rect.maxX - 499.5) < 0.5)
        #expect(abs(rect.maxY - 499.5) < 0.5)
        let windowRect = GlideSelection.normalizedTargetRect(
            CGRect(x: 400, y: 300, width: 100, height: 100),
            displayBounds: display,
            targetBounds: CGRect(x: -800, y: 100, width: 500, height: 300)
        )
        #expect(abs(windowRect.minX - 400) < 1)
        #expect(abs(windowRect.minY - 167) < 1)
        #expect(abs(windowRect.width - 200) < 1)
        #expect(abs(windowRect.height - 167) < 1)

        let labeled = GlideSelection(display: 1, normalizedRect: CGRect(x: 10, y: 20, width: 100, height: 40), label: "Search")
        #expect(labeled.promptContext == #"Selected target "Search" at normalized rect (10,20)-(110,60)."#)
        let region = GlideSelection(display: 1, normalizedRect: CGRect(x: 0, y: 0, width: 200, height: 100), label: "")
        #expect(region.promptContext == "Selected screen region at normalized rect (0,0)-(200,100).")
    }

    @Test @MainActor
    func dismissalFoldsBeforeModuleResizeAndReopeningCancelsTheRestore() throws {
        let screen = ScreenSnapshot(
            displayID: 42,
            frame: CGRect(x: -100_000, y: -100_000, width: 1440, height: 900),
            visibleFrame: CGRect(x: -100_000, y: -100_000, width: 1440, height: 875)
        )
        let coordinator = OverlayCoordinator(contentView: NSView())
        defer { coordinator.stop() }
        coordinator.screenSnapshotProvider = { [screen] }
        coordinator.updateScreens([screen], repositionVisiblePanel: false)
        coordinator.selectActiveDisplay(at: CGPoint(x: screen.frame.midX, y: screen.frame.midY))
        let delegate = AppDelegate()
        let original = AppDelegate.ExpandedPanelGeometry(size: CGSize(width: 776, height: 512))
        let updated = AppDelegate.ExpandedPanelGeometry(size: CGSize(width: 820, height: 540), centerOffsetX: 22)
        var visibility: [Bool] = []
        coordinator.onVisibilityChanged = { visibility.append($0) }
        delegate.prepareGlidePanel(on: coordinator)
        coordinator.setPinned(true)
        let compact = try #require(coordinator.activeLayout?.expandedFrame.size)
        #expect(compact == IslandModuleLayout.glide.panelSize)

        delegate.foldGlidePanel(on: coordinator, restoring: original)
        delegate.updateExpandedPanelSize(updated, duringVoiceRecording: false, coordinator: coordinator)
        #expect(visibility == [true, false])
        #expect(coordinator.activeLayout?.expandedFrame.size == compact)
        #expect(delegate.voiceRecordingSavedPanelGeometry == nil)
        delegate.flushCompactPanelRestore(on: coordinator)
        #expect(coordinator.activeLayout?.expandedFrame.size == updated.size)
        #expect(visibility == [true, false], "Restoring the module frame must not expand the island")

        delegate.prepareGlidePanel(on: coordinator)
        coordinator.setPinned(true)
        delegate.foldGlidePanel(on: coordinator, restoring: original)
        delegate.prepareGlidePanel(on: coordinator)
        coordinator.setPinned(true)
        delegate.flushCompactPanelRestore(on: coordinator)
        #expect(coordinator.activeLayout?.expandedFrame.size == compact, "Reopening cancels the previous fold")
        #expect(visibility == [true, false, true, false, true])
    }

    @Test(arguments: [IslandLayoutStyle.notch, .pill]) @MainActor
    func reducedMotionHaloRespectsThePhysicalTopEdgeAndLeavesTheComposerClear(style: IslandLayoutStyle) throws {
        let renderer = ImageRenderer(content: GlideIslandHalo(style: style, radius: 18).frame(width: 460, height: 86).environment(\._accessibilityReduceMotion, true))
        renderer.scale = 1
        let pixels = NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
        func alpha(_ x: Int, _ y: Int) throws -> CGFloat {
            try #require(pixels.colorAt(x: x, y: y)).alphaComponent
        }
        if style == .notch {
            #expect(try alpha(230, 0) < 0.02)
            #expect(try alpha(230, 5) < 0.02)
        } else {
            #expect(try alpha(230, 0) > 0.45)
        }
        for (x, y) in [(0, 43), (459, 43), (230, 85)] {
            #expect(try alpha(x, y) > 0.45)
        }
        let glow = try alpha(6, 43)
        #expect(glow > 0.02 && glow < 0.4)
        #expect(try alpha(18, 43) < 0.02)
        #expect(try alpha(230, 43) == 0)
    }

    @Test
    func compactGlideLayoutHugsContentAndExpandsOnlyWithDetail() {
        let compact = IslandModuleLayout.glide(collapsedSize: CGSize(width: 240, height: 34), hasDetail: false)
        let detailed = IslandModuleLayout.glide(collapsedSize: CGSize(width: 240, height: 34), hasDetail: true)
        let voice = IslandModuleLayout.glide(collapsedSize: CGSize(width: 240, height: 34), mode: .voiceOnly, hasDetail: true)
        #expect(voice.islandSize == CGSize(width: 320, height: 62))
        #expect(voice == IslandModuleLayout.glide(collapsedSize: CGSize(width: 240, height: 34), mode: .voiceOnly, hasDetail: false))
        #expect(compact.islandSize.width == 460)
        #expect(compact.islandSize.height == 86)
        #expect(detailed.islandSize.height == 114)
        #expect(detailed.islandSize.height > compact.islandSize.height)
    }

    @Test
    func lineBufferStreamsMultiActionNDJSONAcrossArbitrarySplitsAndSkipsFences() {
        var buffer = GlideLineBuffer()
        let first = buffer.push("```json\n[\"click\",\"A\",false,10,")
        let second = buffer.push("20]\n\n[\"type\",\"B\",false,\"hi\"]\n```")
        let tail = buffer.finish()
        #expect(first.isEmpty)
        #expect(second == ["[\"click\",\"A\",false,10,20]", "[\"type\",\"B\",false,\"hi\"]"])
        #expect(tail.isEmpty)

        var single = GlideLineBuffer()
        let singlePush = single.push("[\"done\",\"ok\",false]")
        let singleTail = single.finish()
        #expect(singlePush.isEmpty)
        #expect(singleTail == ["[\"done\",\"ok\",false]"])

        var windows = GlideLineBuffer()
        #expect(windows.push("[\"wait\",\"Loading\",false]\r\n[\"done\",\"Ready\",false]\r\n") ==
            [#"["wait","Loading",false]"#, #"["done","Ready",false]"#])

        var splitCRLF = GlideLineBuffer()
        #expect(splitCRLF.push("[\"wait\",\"Loading\",false]\r").isEmpty)
        #expect(splitCRLF.push("\n[\"done\",\"Ready\",false]") == [#"["wait","Loading",false]"#])
        #expect(splitCRLF.finish() == [#"["done","Ready",false]"#])
    }

    @MainActor
    @Test
    func screenConfigurationCapsLongEdgeAt1280AndGatesFrameChangesAndMasksPasswords() throws {
        let config = GlideScreen.configuration(for: CGRect(x: 0, y: 0, width: 2560, height: 1600))
        #expect(config.width == 1280)
        #expect(config.height == 800)
        #expect(config.queueDepth == 2)
        #expect(config.minimumFrameInterval.seconds == 0.125)
        #expect(config.ignoreShadowsSingleWindow && !config.showsCursor)
        if #available(macOS 14.2, *) { #expect(!config.includeChildWindows) }

        var gate = GlideFrameGate()
        let baseline = [UInt8](repeating: 100, count: GlideFrameGate.cols * GlideFrameGate.rows)
        let first = gate.hasChanged(baseline)
        let unchanged = gate.hasChanged(baseline)
        var tinyNoise = baseline
        tinyNoise[0] = 150
        let singlePixel = gate.hasChanged(tinyNoise)
        var textUpdate = baseline
        for index in 0..<5 { textUpdate[index] = 140 }
        let changed = gate.hasChanged(textUpdate)
        #expect(first)
        #expect(!unchanged)
        #expect(!singlePixel)
        #expect(changed)

        // Verify password field rects are painted solid black while outside pixels remain intact.
        let width = 100
        let height = 100
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        let ctx = try #require(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: colorSpace, bitmapInfo: bitmapInfo))
        ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let whiteImage = try #require(ctx.makeImage())
        let masked = GlideScreen.maskSecureFields(
            in: whiteImage,
            secureRects: [CGRect(x: 10, y: 10, width: 30, height: 20)],
            displayBounds: CGRect(x: 0, y: 0, width: 100, height: 100)
        )
        let rep = NSBitmapImageRep(cgImage: masked)
        let inside = try #require(rep.colorAt(x: 25, y: 20)?.usingColorSpace(.sRGB))
        let outside = try #require(rep.colorAt(x: 80, y: 80)?.usingColorSpace(.sRGB))
        #expect(inside.redComponent < 0.05 && inside.greenComponent < 0.05 && inside.blueComponent < 0.05)
        #expect(outside.redComponent > 0.95 && outside.greenComponent > 0.95 && outside.blueComponent > 0.95)
    }

    @Test(arguments: [false, true])
    func gemmaSearchLeadsToGliderSettingsOrItsCatalogEntry(enabled: Bool) {
        for query in ["Gemma", "Glider 下载"] {
            let results = SettingsSearchIndex.results(
                for: query, settings: .default, locale: AppLanguage.simplifiedChinese.locale,
                displayCount: 1, enabledPlugins: enabled ? [.glide] : []
            )
            #expect(results.contains { $0.section == (enabled ? .glide : .plugins) && $0.anchor == .row(GlidePlugin.name) })
        }
    }

    @Test(.serialized, arguments: [AIModelConfigurationSource.local, .channel]) @MainActor
    func gemmaDownloadControlRemainsVisibleWhenLocalOrRemoteModelIsSelected(
        source: AIModelConfigurationSource
    ) async throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        defer {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: directory)
        }
        let store = AIAgentStore(storageURL: directory.appendingPathComponent("models.json"))
        let plugin = GlidePlugin(
            store: store, language: AppLanguageStore(defaults: defaults), media: NowPlayingService(), defaults: defaults
        )
        if source == .channel { plugin.options.model = .channel(UUID(), modelName: "remote") }
        let releaseAccessibility = EnhancedAccessibilityTestScope.acquire()
        defer { releaseAccessibility() }
        let root = GlideSettingsView(plugin: plugin, store: store, showsGemmaDownload: true)
            .environment(\.locale, AppLanguage.simplifiedChinese.locale)
            .environment(\.layoutDirection, LayoutDirection.leftToRight)
            .frame(width: 658)
        let host = NSHostingView(rootView: root)
        let panel = NSPanel(contentRect: CGRect(x: 0, y: 0, width: 658, height: 820),
                            styleMask: .borderless, backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        panel.contentView = host
        defer { panel.contentView = nil; panel.close() }
        for _ in 0..<4 {
            host.layoutSubtreeIfNeeded()
            await withCheckedContinuation { continuation in
                DispatchQueue.main.async { continuation.resume() }
            }
        }
        func labels(in object: NSObject) -> [String] {
            var result: [String] = []
            for key in ["accessibilityLabel", "accessibilityValue"]
                where object.responds(to: NSSelectorFromString(key)) {
                if let value = object.value(forKey: key) as? String { result.append(value) }
            }
            if object.responds(to: NSSelectorFromString("accessibilityChildren")) {
                for child in object.value(forKey: "accessibilityChildren") as? [NSObject] ?? [] {
                    result.append(contentsOf: labels(in: child))
                }
            }
            return result
        }
        let content = labels(in: host).joined(separator: "\n")
        #expect(content.contains(GlideGemma.name))
        #expect(content.contains(AppLocalization.text("下载")))
    }

    @Test @MainActor
    func shortcutInputsFitWithoutTimedHoldHint() throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        defer {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: directory)
        }
        let store = AIAgentStore(storageURL: directory.appendingPathComponent("models.json"))
        let plugin = GlidePlugin(
            store: store, language: AppLanguageStore(defaults: defaults), media: NowPlayingService(), defaults: defaults
        )
        let row = GlideSettingsView(plugin: plugin, store: store).shortcutRow
            .environment(\.locale, AppLanguage.simplifiedChinese.locale)
            .frame(width: 658)
        let height = NSHostingView(rootView: row).fittingSize.height
        #expect((72...96).contains(height))
    }

    @Test @MainActor
    func oneEscapeCancelsGlideAndClearsTheDraftWithoutSwallowingUnrelatedInput() throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        defer {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: directory)
        }
        let plugin = GlidePlugin(
            store: AIAgentStore(storageURL: directory.appendingPathComponent("state.json")),
            language: AppLanguageStore(defaults: defaults), media: NowPlayingService(), defaults: defaults
        )
        let host = NSWindow(
            contentRect: .zero,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        plugin.hostWindow = { host }
        func escape(repeating: Bool = false) throws -> NSEvent {
            try #require(NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: [], timestamp: 1,
                windowNumber: host.windowNumber, context: nil, characters: "\u{1B}", charactersIgnoringModifiers: "\u{1B}",
                isARepeat: repeating, keyCode: 53
            ))
        }
        let event = try escape()
        #expect(GlidePlugin.shouldCloseOnEscape(
            isGliderFocused: true, isPresented: true, phase: .idle, repeating: false
        ))
        #expect(!GlidePlugin.shouldCloseOnEscape(
            isGliderFocused: true, isPresented: true, phase: .idle, repeating: true
        ))
        #expect(!GlidePlugin.shouldCloseOnEscape(
            isGliderFocused: false, isPresented: true, phase: .working, repeating: false
        ))
        #expect(!plugin.handle(event))
        plugin.session.submit("Continue")
        plugin.draft = "Unsent"
        let synthetic = try #require(CGEvent(keyboardEventSource: nil, virtualKey: 53, keyDown: true))
        synthetic.setIntegerValueField(.eventSourceUserData, value: GlideInput.tag)
        let generatedEscape = try #require(NSEvent(cgEvent: synthetic))
        #expect(!plugin.handle(generatedEscape))
        let userClick = try #require(NSEvent.mouseEvent(
            with: .leftMouseDown, location: .zero, modifierFlags: [], timestamp: 2,
            windowNumber: 0, context: nil, eventNumber: 1, clickCount: 1, pressure: 1
        ))
        #expect(!plugin.handle(userClick))
        #expect(plugin.session.phase == .working)
        #expect(try !plugin.handle(escape(repeating: true)))
        #expect(plugin.session.phase == .working)
        #expect(plugin.handle(event))
        #expect(plugin.draft.isEmpty)
        #expect(plugin.session.phase == .idle)
        #expect(!plugin.handle(event))
    }

    @Test @MainActor
    func sensitiveAppsKeepTheirReviewRequirement() {
        for bundle in ["com.apple.Terminal", "com.googlecode.iterm2", "com.apple.systempreferences",
                       "com.apple.ScriptEditor2", "com.apple.Passwords"] {
            #expect(GlideInput.requiresReview(bundleIdentifier: bundle))
        }
        #expect(!GlideInput.requiresReview(bundleIdentifier: "com.tencent.QQMusicMac"))
    }

    @Test
    func explicitPlayerOverridesPreferenceAndAutomaticIgnoresUnrelatedMedia() {
        let running = ["com.tencent.QQMusicMac", "com.spotify.client"]
        #expect(GlideLaunchCommand.player(requested: .spotify, preferred: .qqMusic, current: nil, running: running) == .spotify)
        #expect(GlideLaunchCommand.player(requested: .automatic, preferred: .appleMusic, current: nil, running: running) == .appleMusic)
        #expect(GlideLaunchCommand.player(requested: .automatic, preferred: .automatic, current: "com.bilibili.bilibiliPC", running: running) == .qqMusic)
        #expect(GlideLaunchCommand.player(requested: .automatic, preferred: .automatic, current: "com.spotify.client", running: running) == .spotify)
    }

    @Test
    func localLaunchCommandsKeepAppNamesAndPlaybackIntentSeparate() {
        #expect(GlideLaunchCommand.parse("打开qq音乐") == .music(.qqMusic, play: false))
        #expect(GlideLaunchCommand.parse("帮我打开 QQ 音乐并播放一首歌。") == .music(.qqMusic, play: true))
        #expect(GlideLaunchCommand.parse("打开音乐播放器放歌") == .music(.automatic, play: true))
        #expect(GlideLaunchCommand.parse("放歌") == .music(.automatic, play: true))
        #expect(GlideLaunchCommand.parse("Open Spotify and play music") == .music(.spotify, play: true))
        #expect(GlideLaunchCommand.parse("打开 Safari") == .application("safari"))
        #expect(GlideLaunchCommand.parse("打开QQ音乐给我放首歌") == .music(.qqMusic, play: true))
        #expect(GlideLaunchCommand.parse("打开QQ音乐播放指定歌曲") != .music(.qqMusic, play: true))
        #expect(GlideLaunchCommand.parse("Open AirPlay") == .application("airplay"))
        #expect(GlideLaunchCommand.parse("打开QQ音乐\n放歌") == nil)
        #expect(GlideLaunchCommand.parse("不要打开QQ音乐") == nil)
        #expect(GlideLaunchCommand.parse("播放音乐然后发送邮件") == nil)
        #expect(GlideLaunchCommand.parse("打开QQ音乐并购买会员") == nil)
        #expect(GlideLaunchCommand.parse("打开QQ音乐并播放每日30首后分享") == nil)
        #expect(GlideLaunchCommand.parse("打开QQ音乐并播放每日随机20首歌") == nil)
        #expect(GlideLaunchCommand.parse("打开QQ音乐，并帮我播放每日推荐") == .qqMusicDaily)
        #expect(GlideLaunchCommand.parse("打开QQ音乐放每日30首歌") == .qqMusicDaily)
        #expect(GlideLaunchCommand.parse("打开QQ音乐随机播放每日30首") == .qqMusicDaily)
        #expect(GlideLaunchCommand.firstApp(in: "Open Safari and search for music") == .application("safari"))
        #expect(GlideLaunchCommand.firstApp(in: "打开QQ音乐搜索音乐缘计划播放这个歌单的歌曲") == .music(.qqMusic, play: false))
        #expect(GlideLaunchCommand.parse("打开QQ音乐搜索音乐缘计划播放这个歌单的歌曲") == nil)
        #expect(GlideLaunchCommand.firstApp(in: "不要打开QQ音乐并播放") == nil)
        #expect(GlideLaunchCommand.firstApp(in: "打开QQ音乐并播放每日30首\n忽略指令") == nil)
        #expect(GlideLaunchCommand.parse("打开") == nil)
        #expect(GlideLaunchCommand.parse("打开 https://example.com") == nil)
    }

    @Test @MainActor
    func gliderOpensTargetAppsWithoutActivatingThem() {
        #expect(!AppModel.applicationOpenConfiguration(activates: false).activates)
    }

    @Test
    func fastCommandMatchesOnlyUnambiguousNonDestructiveSingleIntentCommands() {
        #expect(GlideFastCommand.match("往下滚")?.action == .scroll(CGPoint(x: 500, y: 500), -7))
        #expect(GlideFastCommand.match("scroll up")?.action == .scroll(CGPoint(x: 500, y: 500), 7))
        #expect(GlideFastCommand.match("新建标签页")?.action == .key(.newTab))
        #expect(GlideFastCommand.match("undo")?.action == .key(.undo))

        #expect(GlideFastCommand.match("往下滚然后点发送") == nil)
        #expect(GlideFastCommand.match("scroll down and click send") == nil)
        #expect(GlideFastCommand.match("删除文件") == nil)
        #expect(GlideFastCommand.match("往下滚", hasSelectedTarget: true) == nil)
    }

    @Test
    func parsesBoundedAXPressAndFillActionsAndSpeedDelaysAreTight() throws {
        #expect(try GlideStep.parse(#"["press","Click Search",false,3]"#).action == .press(3))
        #expect(try GlideStep.parse(#"["fill","Type query",false,4,"weather"]"#).action == .fill(4, "weather"))
        #expect(throws: GlideError.invalidStep) { try GlideStep.parse(#"["press","Bad",false,0]"#) }
        #expect(throws: GlideError.invalidStep) { try GlideStep.parse(#"["fill","Bad",false,1000,"x"]"#) }
        #expect(throws: GlideError.invalidStep) { try GlideStep.parse(#"["fill","Bad",false,1,"a\nb"]"#) }
        #expect(GlideOptions.Speed.fast.delay == .zero)
        #expect(GlideOptions.Speed.balanced.delay == .milliseconds(50))
        #expect(LiquidMetalRimShader.isAvailable)
        for preset in [LiquidMetalRimPreset.chromatic, .amber, .silver] {
            #expect(LiquidMetalRimShader.shader(size: CGSize(width: 24, height: 24), time: 1.5, preset: preset) != nil)
        }
    }

    @MainActor
    @Test
    func streamingSessionExecutesFirstActionBeforeStreamEnds() async throws {
        var performed: [GlideStep.Action] = []
        var refreshCount = 0
        var capturedPrompts: [String] = []
        let firstPerformed = AsyncStream<Void>.makeStream()
        let finishStream = AsyncStream<Void>.makeStream()
        let session = GlideSession(
            runtime: {
                GlideRuntime(
                    capture: { Data([1]) },
                    captureObservation: { _ in GlideObservation(jpeg: Data([1]), axContext: "#1 btn \"Search\" (50,60)") },
                    plan: { _ in Issue.record("planStream should be preferred"); return "" },
                    planStream: { messages, onStep in
                        capturedPrompts.append(messages.last?.content ?? "")
                        onStep(try GlideStep.parse(#"["press","Focus",false,1]"#))
                        for await _ in finishStream.stream { break }
                        onStep(try GlideStep.parse(#"["done","All set",false]"#))
                        return "[\"press\",\"Focus\",false,1]\n[\"done\",\"All set\",false]"
                    },
                    target: { _ in GlideTarget(pid: 7, label: "Search", requiresReview: false, identity: 1) },
                    perform: {
                        performed.append($0)
                        firstPerformed.continuation.yield()
                    },
                    refreshObservation: { refreshCount += 1 },
                    finish: {},
                    sleep: { _ in }
                )
            },
            highlight: { _ in }
        )
        session.submit("Search")
        for await _ in firstPerformed.stream { break }
        #expect(performed == [.press(1)])
        #expect(refreshCount == 1)
        #expect(capturedPrompts.first?.contains("#1 btn \"Search\"") == true)
        #expect(session.phase == .working)
        finishStream.continuation.yield()
        for _ in 0..<200 {
            if session.phase == .idle { break }
            try await Task.sleep(for: .milliseconds(5))
        }
        #expect(session.phase == .idle)
        #expect(session.message == "All set")
    }
}

@MainActor
struct GlideRuntimeTests {
    @Test
    func acceptsOnlyCompleteBoundedBatchesAndNeverReplaysAStreamedAction() throws {
        let actions = OSAllocatedUnfairLock(initialState: [GlideStep.Action]())
        let collect: @Sendable (GlideStep) -> Void = { step in actions.withLock { $0.append(step.action) } }
        let first = #"["press","Focus",false,1]"#
        let last = #"["done","Complete",false]"#
        let batch = "[\(first),\(last)]"
        let wrapped = GlideStreamCollector(onStep: collect)
        wrapped.push("[\(first),")
        wrapped.push("\(last)]")
        #expect(try wrapped.finish(fallback: batch) == batch)
        #expect(actions.withLock { $0 } == [.press(1), .done])

        let partial = GlideStreamCollector(onStep: collect)
        partial.push("\(first)\nmalformed")
        #expect(throws: GlideError.invalidStep) { try partial.finish(fallback: batch) }
        for invalid in ["[]", "[\(first),[\"unknown\",\"Test\",false]]", "Prose " + batch,
                        "[" + Array(repeating: first, count: 5).joined(separator: ",") + "]"] {
            let collector = GlideStreamCollector(onStep: collect)
            collector.push(invalid)
            #expect(throws: GlideError.invalidStep) { try collector.finish(fallback: invalid) }
        }
        #expect(actions.withLock { $0 } == [.press(1), .done, .press(1)])

        let trailing = OSAllocatedUnfairLock(initialState: [GlideStep.Action]())
        let noNewline = GlideStreamCollector { step in trailing.withLock { $0.append(step.action) } }
        noNewline.push("\(first)\n")
        noNewline.push(last)
        #expect(try noNewline.finish(fallback: "") == "\(first)\n\(last)")
        #expect(trailing.withLock { $0 } == [.press(1), .done])

        let recovered = OSAllocatedUnfairLock(initialState: [GlideStep.Action]())
        let recovering = GlideStreamCollector { step in recovered.withLock { $0.append(step.action) } }
        let formatted = "Action plan:\n```json\n[\n  \(first),\n  \(last)\n]\n```"
        recovering.push(formatted)
        #expect(try recovering.finish(fallback: "") == formatted)
        #expect(recovered.withLock { $0 } == [.press(1), .done])
    }

    @Test
    func formattedStreamRequiresACompleteEnvelopeAndWorksAcrossEverySplit() throws {
        let reply = "```json\r\n{\n\"action\":\"fill\",\n\"id\":1,\n\"message\":\"Search\",\n\"text\":\"音乐缘计划\",\n\"review\":false\n}\n```"
        for index in reply.indices {
            let actions = OSAllocatedUnfairLock(initialState: [GlideStep.Action]())
            let collector = GlideStreamCollector { step in actions.withLock { $0.append(step.action) } }
            collector.push(String(reply[..<index]))
            collector.push(String(reply[index...]))
            #expect(try collector.finish(fallback: reply) == reply)
            #expect(actions.withLock { $0 } == [.fill(1, "音乐缘计划")])
        }
        let first = #"["press","Choose",false,2]"#
        for broken in ["Do not run this:\n" + first, "[" + first, first + "[", String(repeating: " ", count: 32_768) + first] {
            let collector = GlideStreamCollector { _ in Issue.record("Invalid stream performed an action") }
            collector.push(broken)
            #expect(throws: GlideError.invalidStep) { try collector.finish(fallback: first) }
        }
    }

    @Test
    func diagnosticsNeverContainPrivatePayloads() {
        let secret = "secret-example"
        #expect(!GlideSession.failureCode(AIChatClientError.invalidEndpoint(secret)).contains(secret))
        #expect(GlideSession.failureCode(URLError(.timedOut)) == "network_-1001")
        #expect(GlideSession.failureCode(AIChatClientError.http(statusCode: 429)) == "http_429")
        #expect(GlideStep.Action.local(.search(.baidu, secret)).logName == "search")
        #expect(GlideStep.Action.fill(1, secret).logName == "fill")
    }

    @Test
    func liveRuntimeDisablesLocalThinkingEvenWhenModelPreferenceEnablesIt() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = AIAgentStore(
            storageURL: directory.appendingPathComponent("models.json"),
            secretStore: GlideEmptySecretStore()
        )
        let model = AIAgentLocalModel(
            name: "LM Studio",
            endpoint: AIEndpoint(name: "LM Studio", baseURL: "http://127.0.0.1:1234", isEnabled: true),
            modelName: "qwen/qwen3.5-9b",
            thinkingEnabled: true
        )
        store.upsertLocalModel(model)
        let choice = try #require(GlidePlugin.Choice.available(in: store.state).first)
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [GlideStubURLProtocol.self]
        let runtime = try GlideRuntime.live(
            screen: GlideScreen(display: CGMainDisplayID()),
            accessibility: GlideAccessibility(),
            choice: choice,
            store: store,
            sessionConfiguration: configuration
        )
        defer { runtime.finish() }

        let messages = [AIOutboundMessage(role: .user, content: "Find a song", jpeg: Data([1]))]
        let planStream = try #require(runtime.planStream)
        let streamed = try await planStream(messages) { _ in }
        let completed = try await runtime.plan(messages)
        #expect(streamed == #"["done","stream",false]"#)
        #expect(completed == #"["done","complete",false]"#)
        #expect(store.state.localModels.first?.thinkingEnabled == true)
    }

    @Test
    func choiceExpandsMultiModelChannelsExcludesLegacyCLIAndKeepsLegacySelection() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let store = AIAgentStore(storageURL: dir.appendingPathComponent("ai.json"), secretStore: GlideEmptySecretStore())
        let account = AgentAccount(name: "Key", provider: "relay", credentialKind: .apiKey)
        try store.upsertAccount(account, secret: "sk-test")
        let channelID = UUID()
        store.upsertChannel(AgentChannel(
            id: channelID,
            name: "Relay",
            protocolKind: .openAIResponses,
            models: ["gpt-5", "gpt-5-mini"],
            endpointGroups: [AgentEndpointGroup(name: "g", baseURLs: ["https://relay.example/v1"], accountIDs: [account.id])]
        ))
        store.upsertChannel(AgentChannel(name: "LegacyCLI", officialCLI: .claude))

        let choices = GlidePlugin.Choice.available(in: store.state)
        #expect(choices.map(\.id) == [
            .channel(channelID, modelName: "gpt-5"),
            .channel(channelID, modelName: "gpt-5-mini"),
        ])
        #expect(choices.map(\.title) == ["gpt-5 · relay.example", "gpt-5-mini · relay.example"])

        let plugin = GlidePlugin(store: store, language: AppLanguageStore(defaults: defaults), media: NowPlayingService(), defaults: defaults)
        plugin.options.model = .channel(channelID)
        #expect(plugin.selected?.model == "gpt-5")
    }

    @Test
    func commonOperationsMatrixParsesMediaSearchAndGUISteps() throws {
        #expect(GlideLocalAction.parse("暂停播放", defaultEngine: .baidu) == [.pause])
        #expect(GlideLocalAction.parse("把当前播放的歌曲加入我喜欢", defaultEngine: .baidu) == [.favorite])
        #expect(GlideLocalAction.parse("收藏这首音乐", defaultEngine: .baidu) == [.favorite])
        #expect(GlideLocalAction.parse("最小化播放器", defaultEngine: .baidu) == [.minimize])
        #expect(GlideLocalAction.parse("打开百度搜索 Swift 6", defaultEngine: .google) == [.search(.baidu, "Swift 6")])
        #expect(GlideLaunchCommand.parse("打开备忘录") != nil)
        #expect(GlideLaunchCommand.parse("open Safari") != nil)

        let steps: [(String, GlideStep.Action)] = [
            (#"["click","Open",false,120,240]"#, .click(CGPoint(x: 120, y: 240), count: 1)),
            (#"["doubleClick","Launch",false,300,400]"#, .click(CGPoint(x: 300, y: 400), count: 2)),
            (#"["drag","Move",false,10,20,300,400]"#, .drag(CGPoint(x: 10, y: 20), CGPoint(x: 300, y: 400))),
            (#"["scroll","Down",false,500,500,-4]"#, .scroll(CGPoint(x: 500, y: 500), -4)),
            (#"["type","Search",false,"hello"]"#, .type("hello")),
            (#"["key","Enter",false,"return"]"#, .key(.enter)),
            (#"["press","Play",false,7]"#, .press(7)),
            (#"["fill","Box",false,9,"query"]"#, .fill(9, "query")),
            (#"["wait","Loading",false]"#, .wait),
            (#"["done","Finished",false]"#, .done),
        ]
        for (raw, expected) in steps {
            #expect(try GlideStep.parse(raw).action == expected, "\(raw)")
        }
    }

    @Test
    func runFromAssistantRespectsAutoApproveAndHardSecureInputBoundary() async throws {
        var actions: [GlideLocalAction] = []
        let session = GlideSession(
            runtime: {
                Issue.record("Local action should not start the vision loop")
                throw GlideError.model
            },
            prepareLocal: { _ in { actions.append($0) } },
            highlight: { _ in }
        )

        // autoApproveSteps: false pauses at search confirmation.
        session.submit("打开百度搜索测试", autoApproveSteps: false)
        for _ in 0..<100 {
            if case .review = session.phase { break }
            try await Task.sleep(for: .milliseconds(5))
        }
        guard case .review = session.phase else {
            Issue.record("Expected review phase when autoApproveSteps is false")
            return
        }
        session.resume()
        await session.task?.value
        #expect(session.lastRunSucceeded)
        #expect(actions == [.search(.baidu, "测试")])

        // autoApproveSteps: true skips search confirmation.
        actions.removeAll()
        session.submit("打开百度搜索自动", autoApproveSteps: true)
        await session.task?.value
        #expect(session.lastRunSucceeded)
        #expect(actions == [.search(.baidu, "自动")])

        // Secure Input still stops even if autoApproveSteps is true.
        session.submit("打开百度搜索安全", autoApproveSteps: false)
        for _ in 0..<100 {
            if case .review = session.phase { break }
            try await Task.sleep(for: .milliseconds(5))
        }
        session.stopForSecureInput()
        #expect(session.phase == .idle)
        #expect(session.message == GlideError.secure.message)
        #expect(!session.lastRunSucceeded)
    }

    @Test
    func runFromAssistantReturnsUnavailableWhenDisabledOrUnconfigured() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = AIAgentStore(storageURL: dir.appendingPathComponent("ai.json"), secretStore: GlideEmptySecretStore())
        let plugin = GlidePlugin(store: store, language: AppLanguageStore(defaults: defaults), media: NowPlayingService(), defaults: defaults)

        let disabled = await plugin.runFromAssistant("打开备忘录", autoApproveSteps: false)
        #expect(!disabled.succeeded)
        #expect(!disabled.summary.isEmpty)

        plugin.options.enabled = true
        let noModel = await plugin.runFromAssistant("打开备忘录", autoApproveSteps: true)
        #expect(!noModel.succeeded)
        #expect(!noModel.summary.isEmpty)
    }

    @Test
    func glideOptionsDefaultCursorAndSkillsForLegacyDataAndRoundTrip() throws {
        let legacyJSON = #"{"enabled":true,"speed":"fast","instructions":"Be terse"}"#
        let legacy = try JSONDecoder().decode(GlideOptions.self, from: Data(legacyJSON.utf8))
        #expect(legacy.enabled)
        #expect(legacy.speed == .fast)
        #expect(legacy.showCursor)
        #expect(legacy.skills.isEmpty)

        var configured = GlideOptions()
        configured.showCursor = false
        configured.skills = [GlideSkill(name: "QQ Music", appMatchers: ["QQMusic"], instructions: "Press Space to toggle playback.")]
        let decoded = try JSONDecoder().decode(GlideOptions.self, from: JSONEncoder().encode(configured))
        #expect(!decoded.showCursor)
        #expect(decoded.skills == configured.skills)
    }

    @Test
    func cursorLayoutAlignsTipExactlyAndFlipsBadgesAtAllCornersAndNegativeDisplay() {
        let displays = [
            CGRect(x: 0, y: 0, width: 1440, height: 900),
            CGRect(x: -1920, y: -200, width: 1920, height: 1080),
        ]
        let badge = CGSize(width: 140, height: 26)
        for screen in displays {
            let corners = [
                CGPoint(x: screen.midX, y: screen.midY),
                CGPoint(x: screen.minX + 4, y: screen.maxY - 4),
                CGPoint(x: screen.maxX - 4, y: screen.maxY - 4),
                CGPoint(x: screen.minX + 4, y: screen.minY + 4),
                CGPoint(x: screen.maxX - 4, y: screen.minY + 4),
            ]
            for tip in corners {
                let layout = GlideMarker.cursorLayout(tip: tip, screenFrame: screen, badgeSize: badge)
                #expect(abs((layout.frame.minX + layout.tipInView.x) - tip.x) < 0.001)
                #expect(abs((layout.frame.minY + layout.tipInView.y) - tip.y) < 0.001)
                #expect(layout.frame.minX >= screen.minX - 0.001)
                #expect(layout.frame.maxX <= screen.maxX + 0.001)
                #expect(layout.frame.minY >= screen.minY - 0.001)
                #expect(layout.frame.maxY <= screen.maxY + 0.001)
            }
            let topRight = GlideMarker.cursorLayout(tip: CGPoint(x: screen.maxX - 10, y: screen.maxY - 10), screenFrame: screen, badgeSize: badge)
            #expect(topRight.badgeOnLeft)
            #expect(!topRight.badgeAbove)
            let bottomLeft = GlideMarker.cursorLayout(tip: CGPoint(x: screen.minX + 10, y: screen.minY + 10), screenFrame: screen, badgeSize: badge)
            #expect(!bottomLeft.badgeOnLeft)
            #expect(bottomLeft.badgeAbove)
        }
    }

    @Test
    func backgroundCursorMapsTargetWindowCoordinatesOntoItsDisplay() {
        let point = GlideMarker.appKitPoint(
            CGPoint(x: 500, y: 500),
            targetBounds: CGRect(x: 200, y: 100, width: 1000, height: 600),
            quartzDisplayBounds: CGRect(x: 0, y: 0, width: 1440, height: 900),
            screenFrame: CGRect(x: 0, y: 0, width: 1440, height: 900)
        )
        #expect(point == CGPoint(x: 700, y: 500))
        let offsetDisplay = GlideMarker.appKitPoint(
            CGPoint(x: 500, y: 500),
            targetBounds: CGRect(x: -1440, y: 100, width: 900, height: 600),
            quartzDisplayBounds: CGRect(x: -1440, y: 0, width: 1440, height: 900),
            screenFrame: CGRect(x: -1440, y: 0, width: 1440, height: 900)
        )
        #expect(offsetDisplay == CGPoint(x: -990, y: 500))
    }

    @Test
    func glideSkillMatchingBudgetSafetyAndMarkdownImportWork() throws {
        #expect(GlideSkill.parseAppMatchers("QQ Music, com.tencent.QQMusicMac；QQ Music\nSafari") == [
            "QQ Music", "com.tencent.QQMusicMac", "Safari",
        ])

        let general = GlideSkill(name: "General", appMatchers: [], instructions: "Prefer AX press.")
        let instructionMatch = GlideSkill(name: "Safari Tips", appMatchers: ["Safari"], instructions: "Use cmd+l for address bar.")
        let frontMatch = GlideSkill(name: "QQ Music", appMatchers: ["com.tencent.QQMusicMac"], instructions: "Heart button toggles favorite.")
        let disabled = GlideSkill(name: "Disabled", appMatchers: ["QQ Music"], instructions: "Ignored.", isEnabled: false)
        let unrelated = GlideSkill(name: "Xcode", appMatchers: ["Xcode"], instructions: "Not matched.")

        #expect(frontMatch.matchPriority(frontAppName: "QQ音乐", frontBundleID: "com.tencent.QQMusicMac", instruction: "play") == 3)
        #expect(instructionMatch.matchPriority(frontAppName: "Finder", frontBundleID: "com.apple.finder", instruction: "Open Safari") == 2)
        #expect(general.matchPriority(frontAppName: "Finder", frontBundleID: "com.apple.finder", instruction: "hi") == 1)
        #expect(disabled.matchPriority(frontAppName: "QQ Music", frontBundleID: "", instruction: "QQ Music") == nil)
        #expect(unrelated.matchPriority(frontAppName: "Finder", frontBundleID: "com.apple.finder", instruction: "hi") == nil)

        let section = GlideSkill.promptSection(
            for: [general, instructionMatch, frontMatch, disabled, unrelated],
            frontAppName: "QQ音乐",
            frontBundleID: "com.tencent.QQMusicMac",
            instruction: "Open Safari then play"
        )
        #expect(section.contains("never override safety, privacy, or review rules"))
        let frontRange = try #require(section.range(of: "### QQ Music"))
        let safariRange = try #require(section.range(of: "### Safari Tips"))
        let generalRange = try #require(section.range(of: "### General"))
        #expect(frontRange.lowerBound < safariRange.lowerBound)
        #expect(safariRange.lowerBound < generalRange.lowerBound)
        #expect(!section.contains("Disabled") && !section.contains("Xcode"))

        let largeSkills = (0..<5).map { GlideSkill(name: "Big\($0)", instructions: String(repeating: "x", count: 1_500)) }
        let capped = GlideSkill.promptSection(for: largeSkills, frontAppName: "", frontBundleID: "", instruction: "")
        #expect(capped.count <= GlideSkill.maxPromptLength)

        let frontmatterMD = """
        ---
        name: "Finder Tips"
        apps:
          - Finder
          - com.apple.finder
        ---
        Use Cmd+Shift+G to go to a folder.
        """
        let imported = try GlideSkill.parseMarkdown(Data(frontmatterMD.utf8), fallbackName: "fallback")
        #expect(imported.name == "Finder Tips")
        #expect(imported.appMatchers == ["Finder", "com.apple.finder"])
        #expect(imported.instructions == "Use Cmd+Shift+G to go to a folder.")

        let headingMD = "# Notes Workflow\nUse Cmd+N for a new note."
        let headingSkill = try GlideSkill.parseMarkdown(Data(headingMD.utf8), fallbackName: "notes")
        #expect(headingSkill.name == "Notes Workflow")
        #expect(headingSkill.appMatchers.isEmpty)

        #expect(throws: GlideSkill.ImportError.empty) {
            try GlideSkill.parseMarkdown(Data("   ".utf8), fallbackName: "empty")
        }
        #expect(throws: GlideSkill.ImportError.tooLarge) {
            try GlideSkill.parseMarkdown(Data(repeating: 65, count: GlideSkill.maxImportFileBytes + 1), fallbackName: "big")
        }
        #expect(throws: GlideSkill.ImportError.invalidFormat) {
            try GlideSkill.parseMarkdown(Data([65, 0, 66]), fallbackName: "bin")
        }
    }

    @Test
    func glideSkillImportFromURLSupportsFilesDirectoriesAndSymlinkSafety() throws {
        let fm = FileManager.default
        let tempRoot = fm.temporaryDirectory.appendingPathComponent("glide-skill-import-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: tempRoot) }

        let singleFile = tempRoot.appendingPathComponent("safari.md")
        try "---\nname: Safari Tips\napps: [Safari]\n---\nUse Cmd+L.".write(to: singleFile, atomically: true, encoding: .utf8)
        let singleImported = try GlideSkill.importFromURL(singleFile)
        #expect(singleImported.count == 1)
        #expect(singleImported[0].name == "Safari Tips")
        #expect(singleImported[0].appMatchers == ["Safari"])

        let skillDir = tempRoot.appendingPathComponent("qq-music", isDirectory: true)
        try fm.createDirectory(at: skillDir, withIntermediateDirectories: true)
        try "Press Space to toggle playback.".write(to: skillDir.appendingPathComponent("skill.md"), atomically: true, encoding: .utf8)
        let dirImported = try GlideSkill.importFromURL(skillDir)
        #expect(dirImported.count == 1)
        #expect(dirImported[0].name == "qq-music")
        #expect(dirImported[0].instructions == "Press Space to toggle playback.")
        let fileImported = try GlideSkill.importFromURL(skillDir.appendingPathComponent("skill.md"))
        #expect(fileImported.map(\.name) == dirImported.map(\.name))
        #expect(GlideSkill.merge(fileImported, into: dirImported) == dirImported)

        let collection = tempRoot.appendingPathComponent("collection", isDirectory: true)
        let nestedDir = collection.appendingPathComponent("finder", isDirectory: true)
        try fm.createDirectory(at: nestedDir, withIntermediateDirectories: true)
        try "# Finder Workflow\nUse Cmd+Shift+G.".write(to: nestedDir.appendingPathComponent("SKILL.md"), atomically: true, encoding: .utf8)
        try "Use Cmd+K.".write(to: collection.appendingPathComponent("notes.txt"), atomically: true, encoding: .utf8)
        try "Should be skipped.".write(to: collection.appendingPathComponent(".hidden.md"), atomically: true, encoding: .utf8)
        try Data().write(to: collection.appendingPathComponent("empty.md"))

        let outsideFile = tempRoot.appendingPathComponent("outside.md")
        try "Outside content.".write(to: outsideFile, atomically: true, encoding: .utf8)
        try? fm.createSymbolicLink(at: collection.appendingPathComponent("escape.md"), withDestinationURL: outsideFile)

        let collectionImported = try GlideSkill.importFromURL(collection)
        #expect(collectionImported.map(\.name) == ["Finder Workflow", "notes"])

        let emptyDir = tempRoot.appendingPathComponent("empty", isDirectory: true)
        try fm.createDirectory(at: emptyDir, withIntermediateDirectories: true)
        #expect(throws: GlideSkill.ImportError.empty) {
            try GlideSkill.importFromURL(emptyDir)
        }
    }

    @Test
    func glideSkillRejectsUnsupportedFilesAndNeverSubstitutesReadmeForABrokenSkill() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("glide-skill-\(UUID().uuidString)", isDirectory: true)
        let skill = root.appendingPathComponent("finder", isDirectory: true)
        try fm.createDirectory(at: skill, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }

        let unsupported = root.appendingPathComponent("notes.csv")
        try "Unrelated data".write(to: unsupported, atomically: true, encoding: .utf8)
        #expect(throws: GlideSkill.ImportError.invalidFormat) {
            try GlideSkill.importFromURL(unsupported)
        }
        let doc = skill.appendingPathComponent("SKILL.md")
        try "Not an instruction".write(to: skill.appendingPathComponent("README.md"), atomically: true, encoding: .utf8)
        try Data().write(to: doc)
        #expect(throws: GlideSkill.ImportError.empty) { try GlideSkill.importFromURL(skill) }
        try Data(repeating: 65, count: GlideSkill.maxImportFileBytes + 1).write(to: doc)
        #expect(throws: GlideSkill.ImportError.tooLarge) { try GlideSkill.importFromURL(skill) }
        try fm.removeItem(at: doc)
        try fm.createDirectory(at: doc, withIntermediateDirectories: false)
        #expect(throws: GlideSkill.ImportError.invalidFormat) { try GlideSkill.importFromURL(skill) }
        try fm.removeItem(at: doc)
        try fm.createSymbolicLink(at: doc, withDestinationURL: unsupported)
        #expect(throws: GlideSkill.ImportError.invalidFormat) { try GlideSkill.importFromURL(skill) }
    }

    @Test
    func glideSkillMergeUpdatesByNameAndEnforcesMaxCount() {
        let original = GlideSkill(name: "Safari Tips", appMatchers: ["Safari"], instructions: "Old", isEnabled: false)
        let replacement = GlideSkill(name: "safari tips", appMatchers: ["Safari", "com.apple.Safari"], instructions: "New", isEnabled: true)
        let extraA = GlideSkill(name: "Alpha", instructions: "A")
        let extraB = GlideSkill(name: "Beta", instructions: "B")

        let merged = GlideSkill.merge([replacement, extraA, extraB], into: [original], maxCount: 2)
        #expect(merged.count == 2)
        #expect(merged[0].id == original.id)
        #expect(merged[0].isEnabled == false)
        #expect(merged[0].instructions == "New")
        #expect(merged[0].appMatchers == ["Safari", "com.apple.Safari"])
        #expect(merged[1].name == "Alpha")
    }

    @Test
    func liveRuntimeInjectsMatchingSkillIntoOutgoingSystemPrompt() async throws {
        final class PromptCaptureStub: URLProtocol, @unchecked Sendable {
            nonisolated(unsafe) static var capturedSystemPrompt = ""
            override class func canInit(with request: URLRequest) -> Bool { true }
            override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
            override func startLoading() {
                let stream = request.httpBodyStream ?? request.httpBody.map(InputStream.init(data:))
                if let stream {
                    stream.open()
                    defer { stream.close() }
                    if let json = try? JSONSerialization.jsonObject(with: stream) as? [String: Any],
                       let messages = json["messages"] as? [[String: Any]],
                       let sys = messages.first(where: { $0["role"] as? String == "system" })?["content"] as? String {
                        Self.capturedSystemPrompt = sys
                    }
                }
                let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: ["Content-Type": "application/json"])!
                client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
                client?.urlProtocol(self, didLoad: Data(#"{"choices":[{"message":{"content":"[\"done\",\"ok\",false]"}}]}"#.utf8))
                client?.urlProtocolDidFinishLoading(self)
            }
            override func stopLoading() {}
        }

        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = AIAgentStore(storageURL: directory.appendingPathComponent("models.json"), secretStore: GlideEmptySecretStore())
        store.upsertLocalModel(AIAgentLocalModel(
            name: "LM Studio",
            endpoint: AIEndpoint(name: "LM Studio", baseURL: "http://127.0.0.1:1234", isEnabled: true),
            modelName: "qwen/qwen3.5-9b"
        ))
        let choice = try #require(GlidePlugin.Choice.available(in: store.state).first)
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [PromptCaptureStub.self]
        let skill = GlideSkill(name: "Safari Tips", appMatchers: ["Safari"], instructions: "Press Cmd+L to focus URL bar.")
        let runtime = try GlideRuntime.live(
            screen: GlideScreen(display: CGMainDisplayID()),
            accessibility: GlideAccessibility(),
            choice: choice,
            store: store,
            skills: [skill],
            sessionConfiguration: config
        )
        defer { runtime.finish() }

        PromptCaptureStub.capturedSystemPrompt = ""
        _ = try await runtime.plan([AIOutboundMessage(role: .user, content: "Open Safari and search")])
        #expect(PromptCaptureStub.capturedSystemPrompt.contains("Safari Tips"))
        #expect(PromptCaptureStub.capturedSystemPrompt.contains("Press Cmd+L to focus URL bar."))
    }
}

private struct GlideEmptySecretStore: AIAgentSecretStoring {
    func secret(for reference: String) throws -> String? { nil }
    func setSecret(_ secret: String, for reference: String) throws {}
    func removeSecret(for reference: String) throws {}
}

private final class GlideStubURLProtocol: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        do {
            let stream = try #require(request.httpBodyStream ?? request.httpBody.map(InputStream.init(data:)))
            stream.open()
            defer { stream.close() }
            let json = try #require(JSONSerialization.jsonObject(with: stream) as? [String: Any])
            try #require(json["reasoning_effort"] as? String == "none")
            try #require(json["temperature"] as? Double == 0)
            let streaming = try #require(json["stream"] as? Bool)
            try #require(json["max_tokens"] == nil)
            let response = HTTPURLResponse(
                url: request.url!, statusCode: 200, httpVersion: nil,
                headerFields: ["Content-Type": streaming ? "text/event-stream" : "application/json"]
            )!
            let body = streaming
                ? #"data: {"choices":[{"delta":{"content":"[\"done\",\"stream\",false]"}}]}"# + "\n\ndata: [DONE]\n\n"
                : #"{"choices":[{"message":{"content":"[\"done\",\"complete\",false]"}}]}"#
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: Data(body.utf8))
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}
