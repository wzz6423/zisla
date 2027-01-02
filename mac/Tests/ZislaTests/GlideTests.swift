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
        #expect(!click.needsReview(target: "播放"))
        #expect(!click.needsReview(target: "下一首"))
        #expect(!click.needsReview(target: "切换到我喜欢的音乐"))
        #expect(!click.needsReview(target: "打开歌单"))
        #expect(!click.needsReview(target: "Settings"))
        #expect(click.needsReview(target: "Send message"))
        #expect(click.needsReview(target: "永久删除"))
        #expect(click.needsReview(target: "支付"))
        #expect(click.needsReview(target: "Purchase"))
        #expect(click.needsReview(target: "更改设置"))
        #expect(click.needsReview(target: "Modify settings"))
        #expect(try !GlideStep.parse(#"["key","Submit search",false,"return"]"#).needsReview(target: "search"))
        #expect(try !GlideStep.parse(#"["drag","Adjust volume",false,10,10,80,10]"#).needsReview(target: "volume"))
        #expect(try GlideStep.parse(#"["key","Delete item",false,"delete"]"#).needsReview(target: ""))
        #expect(try GlideStep.parse(#"["key","Save file",false,"cmd+s"]"#).needsReview(target: ""))
        #expect(try GlideStep.parse(#"["key","Close window",false,"cmd+w"]"#).needsReview(target: ""))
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

    @Test(arguments: ["连续点击下一页 48 次", "点击「下一页」四十八次", "click 下一页 48 times"])
    func explicitClicksUseOneVerifiedControlBeyondTheModelBudget(instruction: String) async {
        var captures = 0
        var actions: [GlideStep.Action] = []
        var modelCalls = 0
        var checks = 0
        let session = GlideSession(runtime: {
            GlideRuntime(capture: { Data() }, captureObservation: { _ in
                captures += 1
                var frame = GlideObservation(jpeg: Data(), axContext: "")
                frame.elements = [.init(id: 7, role: "AXButton", label: "下一页", x: 300, y: 450)]
                return frame
            }, plan: { _ in
                modelCalls += 1
                return #"["done","Unexpected",false]"#
            }, target: { _ in
                checks += 1
                return GlideTarget(pid: 42, label: "下一页", requiresReview: false, identity: 7)
            }, perform: { actions.append($0) }, finish: {}, sleep: { _ in })
        }, highlight: { _ in })
        session.submit(instruction)
        await session.task?.value
        #expect(actions == Array(repeating: .press(7), count: 48))
        #expect(checks >= 48 && captures == 1 && modelCalls == 0)
        #expect(session.lastRunSucceeded && session.phase == .idle)
    }

    @Test
    func newInstructionStopsHeldClickBeforeTheNextPress() async throws {
        var actions: [GlideStep.Action] = []
        var waiting: CheckedContinuation<Void, Never>?
        var plans: [String] = []
        let session = GlideSession(runtime: {
            GlideRuntime(capture: { Data() }, captureObservation: { _ in
                var frame = GlideObservation(jpeg: Data(), axContext: "")
                frame.elements = [.init(id: 1, role: "AXButton", label: "Search", x: 100, y: 200)]
                return frame
            }, plan: { messages in
                plans.append(messages.last?.content ?? "")
                return #"["press","Other",false,2]"# + "\n" + #"["done","Ready",false]"#
            }, target: { _ in Self.safeTarget }, perform: { action in
                actions.append(action)
                if actions.count == 5 { await withCheckedContinuation { waiting = $0 } }
            }, finish: {}, sleep: { _ in })
        }, highlight: { _ in })
        session.submit("一直点击 Search")
        try await Self.waitUntil { waiting != nil || session.phase == .idle }
        let dispatched = try #require(waiting)
        session.submit("改点 Other")
        await Task.yield()
        #expect(actions.count == 5)
        dispatched.resume()
        await session.task?.value
        #expect(actions == Array(repeating: .press(1), count: 5) + [.press(2)])
        #expect(plans == ["改点 Other"])
        #expect(session.lastRunSucceeded && session.message == "Ready")
    }

    @Test
    func clickControlsInterruptWithoutAScreenRequestOrAReplay() async throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        defer {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: directory)
        }
        let plugin = GlidePlugin(
            store: AIAgentStore(storageURL: directory.appendingPathComponent("state.json")),
            language: AppLanguageStore(defaults: defaults), defaults: defaults
        )
        var clicks = 0
        var captures = 0
        let session = GlideSession(runtime: {
            GlideRuntime(capture: { Data() }, captureObservation: { _ in
                captures += 1
                var frame = GlideObservation(jpeg: Data(), axContext: "")
                frame.elements = [.init(id: captures, role: "AXButton", label: "Search", x: 100, y: 200)]
                return frame
            }, plan: { _ in throw GlideError.model }, target: { _ in Self.safeTarget }, perform: { _ in
                clicks += 1
            }, finish: {}, sleep: { _ in try await Task.sleep(for: .seconds(10)) })
        }, highlight: { _ in })
        plugin.session = session
        session.speed = .fast
        session.submit("连续点击 Search 2 次")
        defer { plugin.stop() }
        try await Self.waitUntil { clicks == 1 }
        plugin.draft = "暂停"
        plugin.send()
        try #require(session.phase == .paused)
        #expect(clicks == 1 && plugin.draft.isEmpty)
        plugin.draft = "继续"
        plugin.send()
        try await Self.waitUntil { session.phase == .idle }
        #expect(clicks == 2 && captures == 2 && session.lastRunSucceeded)

        session.submit("keep clicking Search")
        try await Self.waitUntil { clicks == 3 }
        let running = session.task
        plugin.draft = "停！"
        plugin.send()
        try #require(session.phase == .idle)
        await running?.value
        #expect(clicks == 3 && captures == 3 && !session.isClicking)
    }

    @Test(arguments: [false, true])
    func repeatedClicksStopOnIdentityOrLabelChange(inPlace: Bool) async {
        var clicks = 0
        let session = GlideSession(runtime: {
            GlideRuntime(capture: { Data() }, captureObservation: { _ in
                var frame = GlideObservation(jpeg: Data(), axContext: "")
                frame.elements = [.init(id: 1, role: "AXButton", label: "Search", x: 100, y: 200)]
                return frame
            }, plan: { _ in throw GlideError.model }, target: { _ in
                if clicks < 3 { return Self.safeTarget }
                return GlideTarget(pid: 42, label: inPlace ? "Other" : "Search", requiresReview: false, identity: inPlace ? 7 : 8)
            }, perform: { _ in clicks += 1 }, finish: {}, sleep: { _ in })
        }, highlight: { _ in })
        session.submit("连点 Search 12 下")
        await session.task?.value
        #expect(clicks == 3 && !session.lastRunSucceeded)
        #expect(session.message == GlideError.changed.message)
    }

    @Test
    func pickedClicksStayInTheOriginalWindowAndReviewEachSensitivePress() async throws {
        let window = GlideWindow(pid: 42, id: 24, bounds: CGRect(x: -1000, y: 200, width: 800, height: 500))
        let selection = GlideSelection(display: 1, normalizedRect: .zero, label: "Send", targetWindow: window,
                                       clickLocation: CGPoint(x: -800, y: 500))
        let plan = try #require(GlideClickPlan("一直点这里", selection: selection))
        let step = try GlideStep(clicks: plan, elements: [])
        #expect(step.action == .click(CGPoint(x: 250, y: 600), count: 1))
        var actions: [GlideStep.Action] = []
        let session = GlideSession(runtime: {
            GlideRuntime(capture: { Data() }, captureObservation: { _ in
                GlideObservation(jpeg: Data(), axContext: "")
            }, plan: { _ in throw GlideError.model }, target: { _ in Self.safeTarget },
            perform: { actions.append($0) }, finish: {}, sleep: { _ in })
        }, highlight: { _ in })
        session.submit("一直点这里", selection: selection)
        defer { session.stop() }
        try await Self.waitUntil { session.phase == .review(step) }
        #expect(actions.isEmpty)
        session.resume()
        try await Self.waitUntil { actions.count == 1 && session.phase == .review(step) }
        session.stopForSecureInput()
        #expect(actions == [step.action] && !session.isClicking)
        #expect(session.message == GlideError.secure.message)
    }

    @Test
    func pausingAsTheLastClickLandsDoesNotReplayOrFailOnResume() async throws {
        var finish: CheckedContinuation<Void, Never>?
        var clicks = 0
        let session = GlideSession(runtime: {
            GlideRuntime(capture: { Data() }, captureObservation: { _ in
                var frame = GlideObservation(jpeg: Data(), axContext: "")
                frame.elements = [.init(id: 1, role: "AXButton", label: "Search", x: 100, y: 200)]
                return frame
            }, plan: { _ in throw GlideError.model }, target: { _ in Self.safeTarget }, perform: { _ in
                clicks += 1
                if clicks == 2 { await withCheckedContinuation { finish = $0 } }
            }, finish: {}, sleep: { _ in })
        }, highlight: { _ in })
        session.submit("点击 Search 两次")
        try await Self.waitUntil { finish != nil || session.phase == .idle }
        let last = try #require(finish)
        session.pause()
        session.resume()
        last.resume()
        await session.task?.value
        #expect(session.lastRunSucceeded && session.message.isEmpty)
        #expect(clicks == 2)
    }

    @Test(arguments: [false, true])
    func clickAnimationGetsOneReadRetryButDispatchedClicksAreNeverRetried(duringDispatch: Bool) async {
        var clicks = 0
        var interrupted = false
        let session = GlideSession(runtime: {
            GlideRuntime(capture: { Data() }, captureObservation: { _ in
                var frame = GlideObservation(jpeg: Data(), axContext: "")
                frame.elements = [.init(id: 1, role: "AXButton", label: "Search", x: 100, y: 200)]
                return frame
            }, plan: { _ in throw GlideError.model }, target: { _ in
                if !duringDispatch, clicks == 1, !interrupted {
                    interrupted = true
                    throw GlideError.changed
                }
                return Self.safeTarget
            }, perform: { _ in
                clicks += 1
                if duringDispatch { throw GlideError.changed }
            }, finish: {}, sleep: { _ in })
        }, highlight: { _ in })
        session.submit("连点 Search 五次")
        await session.task?.value
        #expect(clicks == (duringDispatch ? 1 : 5))
        #expect(session.lastRunSucceeded == !duringDispatch)
    }

    @Test
    func visualRepeatUsesOneUnambiguousLabelAndKeepsTheOriginalImage() async throws {
        let fragment = ScreenshotRecognizedFragment(text: "Next", boundingBox: CGRect(x: 0.1, y: 0.7, width: 0.2, height: 0.1))
        let frame = GlideObservation(jpeg: Data([1]), axContext: "")
        let plan = try #require(GlideClickPlan("连续点击 Next 120 次"))
        for labels in [[], [fragment, fragment]] {
            await #expect(throws: GlideError.unresolved) {
                try await frame.clickStep(for: plan) { _ in labels }
            }
        }
        var fieldFrame = frame
        fieldFrame.elements = [.init(id: 3, role: "AXTextField", label: "Search", x: 200, y: 250,
                                     inputFrame: CGRect(x: 10, y: 200, width: 500, height: 100))]
        await #expect(throws: GlideError.unresolved) {
            try await fieldFrame.clickStep(for: plan) { _ in [fragment] }
        }
        let step = try await frame.clickStep(for: plan) { _ in [fragment] }
        #expect(step.action == .click(CGPoint(x: 200, y: 250), count: 1))
        for role in ["AXStaticText", "AXGroup"] {
            var labeled = frame
            labeled.elements = [.init(id: 5, role: role, label: "Next", x: 200, y: 250)]
            let direct = try await labeled.clickStep(for: plan) { _ in
                Issue.record("An AX press target should not require OCR")
                return []
            }
            #expect(direct.action == .press(5))
        }
    }

    @Test
    func onlyUnambiguousDirectClicksCanRepeat() throws {
        for input in ["点击下一页", "不要一直点击下一页", "连点下一页然后点击完成", "点击 A\n一直点击 B", "一直点击A，再点击B"] {
            #expect(GlideClickPlan(input) == nil)
        }
        let button = GlideInferenceRequest.Element(id: 5, role: "AXButton", label: "下一页", x: 10, y: 20)
        let toggle = GlideInferenceRequest.Element(id: 6, role: "AXSwitch", label: "下一页", x: 11, y: 22)
        let plan = try #require(GlideClickPlan("一直点击下一页"))
        #expect(try GlideStep(clicks: plan, elements: [button]).action == .press(5))
        for elements in [[], [button, button], [toggle]] {
            #expect(throws: GlideError.unresolved) { try GlideStep(clicks: plan, elements: elements) }
        }
        for input in ["连续点击下一页0次", "连续点击下一页9999999999999999999999999999次", "连点这里"] {
            let invalid = try #require(GlideClickPlan(input))
            #expect(throws: GlideError.unresolved) { try GlideStep(clicks: invalid, elements: [button]) }
        }
    }

    @Test
    func applicationLaunchNeverCompletesARequestedControlAction() async {
        let cases: [(String, String, String)] = [
            ("打开QQ音乐并播放我喜欢的歌曲", "qq音乐", "播放我喜欢的歌曲"),
            ("打开资料库并导出归档的文件", "资料库", "导出归档的文件"),
            ("Open Canvas and pin the sidebar", "canvas", "pin the sidebar"),
        ]
        for (request, app, goal) in cases {
            weak var current: GlideSession?
            var stages: [String] = []
            let session = GlideSession(runtime: {
                GlideRuntime(capture: {
                    stages.append("read")
                    return Data([1])
                }, plan: { messages in
                    #expect(current?.inference.task == goal)
                    #expect(messages.last?.jpeg == Data([1]))
                    return messages.count == 1 ? #"["press","First",false,3]"# : #"["done","Ready",false]"#
                }, target: { _ in Self.safeTarget }, perform: { action in
                    #expect(action == .press(3))
                    stages.append("press")
                }, finish: {}, sleep: { _ in })
            }, launch: { command in
                #expect(command == .application(app))
                stages.append("open")
                return true
            }, highlight: { _ in })
            current = session
            session.submit(request)
            await session.task?.value
            #expect(stages == ["open", "read", "press", "read"])
            #expect(session.lastRunSucceeded)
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

    @Test(arguments: [GlideError.changed, .secure, .control])
    func onlyTransientWindowReadsRecoverBetweenActions(failure: GlideError) async {
        var reads = 0
        var frames: [Data] = []
        var performed: [GlideStep.Action] = []
        let session = GlideSession(runtime: {
            GlideRuntime(capture: { Data() }, captureObservation: { _ in
                reads += 1
                if reads == 2 { throw failure }
                return GlideObservation(jpeg: Data([UInt8(reads)]), axContext: "")
            }, plan: { messages in
                frames += messages.compactMap(\.jpeg)
                switch frames.count {
                case 1: return #"["press","Open",false,1]"#
                case 2: return #"["press","Select",false,2]"#
                default: return #"["done","Ready",false]"#
                }
            }, target: { _ in Self.safeTarget }, perform: { performed.append($0) }, finish: {}, sleep: { _ in })
        }, highlight: { _ in })
        session.submit("Open and select")
        await session.task?.value
        if failure == .changed {
            #expect(performed == [.press(1), .press(2)])
            #expect(frames == [Data([1]), Data([3]), Data([4])])
            #expect(session.lastRunSucceeded)
        } else {
            #expect(performed == [.press(1)])
            #expect(frames == [Data([1])])
            #expect(!session.lastRunSucceeded && session.message == failure.message)
        }
    }

    @Test(arguments: [false, true])
    func missingResultsAfterInputGetOneFreshFrameWithoutRepeatingTheInput(loaded: Bool) async {
        var captures = 0
        var actions: [GlideStep.Action] = []
        let session = GlideSession(runtime: {
            GlideRuntime(capture: {
                captures += 1
                return Data([UInt8(captures)])
            }, plan: { messages in
                switch messages.last?.jpeg {
                case Data([1]): return #"["press","Search",false,1]"#
                case Data([3]) where loaded: return #"["press","Result",false,2]"#
                case Data([4]): return #"["done","Ready",false]"#
                default: throw GlideError.unresolved
                }
            }, target: { _ in Self.safeTarget }, perform: { actions.append($0) }, finish: {}, sleep: { _ in })
        }, highlight: { _ in })
        session.submit("Find the result")
        await session.task?.value
        #expect(actions == (loaded ? [.press(1), .press(2)] : [.press(1)]))
        #expect(captures == (loaded ? 4 : 3))
        #expect(session.lastRunSucceeded == loaded)
        #expect(session.message == (loaded ? "Ready" : GlideError.unresolved.message))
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
            #expect(command == .application("qq音乐"))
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
            return command == .application("qq音乐") || command == .application("聚合搜索工具")
        }, applications: { [.init(names: ["聚合搜索工具"], bundleID: "test.app", pid: nil)] }, highlight: { _ in })
        session.submit("打开qq音乐")
        await session.task?.value
        #expect(session.phase == .idle)
        #expect(session.message.isEmpty)
        #expect(requests.isEmpty)
        session.submit("打开聚合搜索工具")
        await session.task?.value
        #expect(requests.isEmpty)
        session.submit("打开未安装的应用")
        await session.task?.value
        #expect(requests == [["打开未安装的应用"]])
        #expect(launches == [.application("qq音乐"), .application("聚合搜索工具"), .application("未安装的应用")])
    }

    @Test
    func separateUserNamedWindowsReceiveOnlyTheirOwnGoalAndActions() async {
        let examples: [(String, [GlideLaunchCommand], [String])] = [
            ("打开QQ音乐并播放我喜欢的歌曲，然后打开QQ找到最全api的群里并打开",
             [.application("qq音乐"), .application("qq")], ["播放我喜欢的歌曲", "找到最全api的群里并打开"]),
            ("打开图库，点击风景，接着打开笔记并搜索 MiX Café，然后打开日历点击今天",
             [.application("图库"), .application("笔记"), .application("日历")], ["点击风景", "搜索 MiX Café", "点击今天"]),
            ("Open Photos and click Albums, then open Maps and search for City Hall",
             [.application("photos"), .application("maps")], ["click Albums", "search for City Hall"]),
        ]
        for (request, apps, goals) in examples {
            var launches: [GlideLaunchCommand] = []
            var inputs: [String] = []
            var presses: [Int] = []
            var finishes = 0
            weak var active: GlideSession?
            let session = GlideSession(runtime: {
                let index = launches.count
                let context = active?.inference
                #expect(context?.done == [])
                inputs.append(context?.task ?? "")
                return GlideRuntime(capture: { Data([1]) }, plan: { messages in
                    #expect(messages.first?.content == context?.task)
                    if messages.count == 1 { return #"["press","Select",false,1]"# }
                    return #"["done","Ready",false]"#
                }, target: { _ in Self.safeTarget }, perform: { _ in
                    presses.append(index)
                    context?.done.append("click Select")
                }, finish: { finishes += 1 }, sleep: { _ in })
            }, launch: { command in
                #expect(launches.count == finishes)
                launches.append(command)
                return true
            }, highlight: { _ in })
            active = session
            session.submit(request)
            await session.task?.value
            #expect(launches == apps, "\(request)")
            #expect(inputs == goals)
            #expect(presses == Array(1...apps.count))
            #expect(finishes == apps.count)
            #expect(session.lastRunSucceeded && session.phase == .idle)
        }
    }

    @Test(arguments: [false, true])
    func failedWindowStageNeverPlansTheNextGoalInThePreviousWindow(failsToOpen: Bool) async {
        var launched: [GlideLaunchCommand] = []
        var screens = 0
        let session = GlideSession(runtime: {
            screens += 1
            return GlideRuntime(capture: { Data([1]) }, plan: { _ in
                if !failsToOpen { throw GlideError.unresolved }
                return #"["done","Ready",false]"#
            }, target: { _ in Self.safeTarget }, perform: { _ in Issue.record("Unexpected input") }, finish: {})
        }, launch: { command in
            launched.append(command)
            return launched.count < 2
        }, highlight: { _ in })
        session.submit("打开图库并点击风景，然后打开笔记并点击收藏")
        await session.task?.value
        #expect(launched == (failsToOpen ? [.application("图库"), .application("笔记")] : [.application("图库")]))
        #expect(screens == 1)
        #expect(!session.lastRunSucceeded && session.phase == .idle)
        #expect(session.message == (failsToOpen ? GlideError.launch : .unresolved).message)
    }

    @Test
    func launchPartsAndWindowTasksHandleLaunchOnlyStagesAndAppNamedSearch() {
        #expect(GlideLaunchCommand.launchParts(in: "打开查找并点击设备")?.app == "打开查找")
        #expect(GlideLaunchCommand.launchParts(in: "打开查找并点击设备")?.followUp == "点击设备")
        #expect(GlideLaunchCommand.launchParts(in: "打开查找搜索iPhone")?.app == "打开查找")
        #expect(GlideLaunchCommand.launchParts(in: "打开查找搜索iPhone")?.followUp == "搜索iPhone")
        #expect(GlideLaunchCommand.firstApp(in: "打开查找并点击设备") == .application("查找"))
        #expect(GlideLaunchCommand.launchParts(in: "打开QQ找到最全api的群里并打开")?.app == "打开QQ")
        #expect(GlideLaunchCommand.launchParts(in: "打开QQ找到最全api的群里并打开")?.followUp == "找到最全api的群里并打开")
        #expect(GlideLaunchCommand.launchParts(in: "打开QQ音乐") == nil)

        let trailingLaunch = GlideLaunchCommand.windowTasks(in: "打开QQ音乐并播放我喜欢的歌曲，然后打开QQ")
        #expect(trailingLaunch.map(\.0) == [.application("qq音乐"), .application("qq")])
        #expect(trailingLaunch.map(\.1) == ["播放我喜欢的歌曲", ""])

        let leadingLaunch = GlideLaunchCommand.windowTasks(in: "打开笔记，然后打开日历点击今天")
        #expect(leadingLaunch.map(\.0) == [.application("笔记"), .application("日历")])
        #expect(leadingLaunch.map(\.1) == ["", "点击今天"])

        #expect(GlideLaunchCommand.windowTasks(in: "打开笔记点击「A然后打开B」").isEmpty)
        #expect(GlideLaunchCommand.windowTasks(in: "打开笔记点击「A，然后打开日历点击B").isEmpty)
        #expect(GlideLaunchCommand.windowTasks(in: "打开笔记点击A\n然后打开日历点击B").isEmpty)
    }

    @Test
    func windowTasksRunLaunchOnlyStageAndSupportPauseResumeAndSharedStepLimit() async throws {
        var launches: [GlideLaunchCommand] = []
        var runtimeCalls = 0
        var performed = 0
        let firstStepEntered = AsyncStream<Void>.makeStream()
        var releaseFirstStep: CheckedContinuation<Void, Never>?
        let session = GlideSession(runtime: {
            runtimeCalls += 1
            return GlideRuntime(capture: { Data([1]) }, plan: { messages in
                if messages.count == 1 { return #"["press","Open item",false,1]"# }
                return #"["done","Stage complete",false]"#
            }, target: { _ in Self.safeTarget }, perform: { _ in
                performed += 1
                if performed == 1 {
                    firstStepEntered.continuation.yield()
                    await withCheckedContinuation { releaseFirstStep = $0 }
                }
            }, finish: {}, sleep: { _ in })
        }, launch: { command in
            launches.append(command)
            return true
        }, highlight: { _ in })

        session.submit("打开图库并点击风景，然后打开笔记")
        for await _ in firstStepEntered.stream { break }
        session.pause()
        releaseFirstStep?.resume()
        #expect(session.phase == .paused)
        session.resume()
        await session.task?.value
        #expect(launches == [.application("图库"), .application("笔记")])
        #expect(runtimeCalls == 2)
        #expect(session.lastRunSucceeded && session.message.isEmpty)

        // Verify cancellation during stage-2 launch does not enter stage-2 window.
        var cancelLaunches: [GlideLaunchCommand] = []
        var cancelScreens = 0
        weak var cancelling: GlideSession?
        let cancelSession = GlideSession(runtime: {
            cancelScreens += 1
            return GlideRuntime(capture: { Data([1]) }, plan: { _ in #"["done","Done",false]"# },
                                target: { _ in Self.safeTarget }, perform: { _ in }, finish: {})
        }, launch: { command in
            cancelLaunches.append(command)
            if cancelLaunches.count == 2 { cancelling?.stop() }
            return true
        }, highlight: { _ in })
        cancelling = cancelSession
        cancelSession.submit("打开图库点击风景，然后打开笔记点击收藏")
        await cancelSession.task?.value
        #expect(cancelLaunches == [.application("图库"), .application("笔记")])
        #expect(cancelScreens == 1 && cancelSession.phase == .idle && !cancelSession.lastRunSucceeded)

        // Verify step budget is shared across windows instead of resetting per window.
        var waitCalls = 0
        let budgetSession = GlideSession(runtime: {
            GlideRuntime(capture: { Data([1]) }, plan: { _ in
                waitCalls += 1
                if waitCalls == 1 { return #"["press","First",false,1]"# }
                if waitCalls == 2 { return #"["done","Done",false]"# }
                return #"["wait","Still loading",false]"#
            }, target: { _ in Self.safeTarget }, perform: { _ in }, finish: {}, sleep: { _ in })
        }, launch: { _ in true }, highlight: { _ in })
        budgetSession.submit("打开图库点击风景，然后打开笔记点击收藏")
        await budgetSession.task?.value
        #expect(waitCalls <= 32 && budgetSession.message == GlideError.limit.message)
    }

    @Test
    func gemmaPlansOnlyTheUnfinishedInstructionAfterAConfirmedLaunch() async {
        let examples = [
            ("打开QQ音乐搜索MiX Café", "搜索MiX Café"),
            ("打开QQ音乐，并且播放音乐缘计划", "播放音乐缘计划"),
            ("打开 QQ 音乐，然后点击我喜欢", "点击我喜欢"),
            ("Open Safari and then click Bookmarks", "click Bookmarks"),
        ]
        for (instruction, followUp) in examples {
            for opened in [false, true] {
                weak var active: GlideSession?
                var localTask = ""
                let session = GlideSession(runtime: {
                    localTask = active?.inference.task ?? ""
                    return GlideRuntime(
                        capture: { Data([1]) }, plan: { _ in #"["done","Ready",false]"# },
                        target: { _ in Self.safeTarget }, perform: { _ in }, finish: {}
                    )
                }, launch: { command in
                    opened && command == GlideLaunchCommand.firstApp(in: instruction)
                }, highlight: { _ in })
                active = session
                session.submit(instruction)
                await session.task?.value
                if opened {
                    #expect(localTask == followUp)
                    #expect(session.lastRunSucceeded)
                } else {
                    #expect(localTask.isEmpty)
                    #expect(!session.lastRunSucceeded)
                    #expect(session.message == GlideError.launch.message)
                }
                #expect(session.inference.task.isEmpty)
            }
        }
    }

    @Test
    func cancellationDuringWindowStartupNeverReopensOrCaptures() async {
        weak var active: GlideSession?
        var launches = 0
        var reads = 0
        let session = GlideSession(runtime: {
            reads += 1
            // Cancel on the first read so a busy main actor can't run a retry before the test resumes.
            if reads == 1 { active?.stop() }
            throw GlideError.changed
        }, launch: { _ in
            launches += 1
            return true
        }, highlight: { _ in })
        active = session
        session.submit("打开QQ音乐并搜索测试")
        await session.task?.value
        #expect(launches == 1 && reads == 1)
        #expect(session.phase == .idle && session.message.isEmpty)
        #expect(session.inference.task.isEmpty)
    }

    @Test
    func launchedAppCanPublishItsWindowAfterStartupWithoutRelaunching() async {
        var launches: [GlideLaunchCommand] = []
        var missingWindows = 2
        var goals: [String] = []
        let session = GlideSession(runtime: {
            if missingWindows > 0 {
                missingWindows -= 1
                throw GlideError.changed
            }
            return GlideRuntime(
                capture: { Data([1]) },
                plan: { messages in
                    goals.append(messages[0].content)
                    return #"["done","Ready",false]"#
                },
                target: { _ in Self.safeTarget }, perform: { _ in Issue.record("Unexpected input") }, finish: {}
            )
        }, launch: { command in
            launches.append(command)
            return true
        }, highlight: { _ in })

        let goal = "打开QQ音乐并搜索音乐缘计划"
        session.submit(goal)
        await session.task?.value
        #expect(launches == [.application("qq音乐")])
        #expect(goals == [goal])
        #expect(session.lastRunSucceeded && session.message == "Ready")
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
            #expect(command == .application("qq音乐"))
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
                      {"action":"key","key":"return","message":"Show results","review":true},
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
                        return GlideTarget(pid: 1, label: "Open \(check)", requiresReview: false, identity: CFHashCode(check))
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
    @Test @MainActor
    func searchWaitsForResultsBeforeReplacingOnlyItsOwnInput() throws {
        let context = GlideInferenceContext()
        let field = GlideTarget(pid: 42, label: "Search", requiresReview: false, identity: 7)
        let point = CGPoint(x: 200, y: 50)
        context.pendingHistory = "click 搜索项目"
        context.didPerform(.click(point, count: 1), target: field)
        #expect(context.searchOrigin == point)
        context.pendingHistory = #"type "蓝山v2""#
        context.didPerform(.type("蓝山v2"), target: field)
        let fallback = GlideInferenceReply(step: #"["type","蓝山",false,"蓝山"]"#, history: #"type "蓝山""#,
                                           replacingQuery: "蓝山v2")
        for response in [GlideInferenceReply(step: nil, history: ""), fallback] {
            let reply = try context.nextStep(response)
            #expect(try GlideStep.parseModelResponseBatch(reply).map(\.action) == [.wait])
            #expect(context.pendingHistory.isEmpty && context.replacement == nil)
        }
        #expect(try context.nextStep(fallback) == fallback.step)
        let previous = try #require(context.replacement)
        #expect(previous.matches(field, value: "蓝山v2"))
        #expect(!previous.matches(field, value: "edited"))
        #expect(!previous.matches(field, value: nil))
        #expect(!previous.matches(.init(pid: 43, label: "Search", requiresReview: false, identity: 7), value: "蓝山v2"))
        #expect(!previous.matches(.init(pid: 42, label: "Search", requiresReview: false, identity: 8), value: "蓝山v2"))
        context.didPerform(.type("蓝山"), target: field)
        let result = GlideInferenceReply(step: #"["press","蓝山",false,9]"#, history: "click 蓝山")
        #expect(try context.nextStep(result) == result.step)
        #expect(context.replacement == nil)
        context.didPerform(.press(9), target: field)
        #expect(throws: GlideError.unresolved) { try context.nextStep(.init(step: nil, history: "")) }
        #expect(throws: GlideError.changed) { try context.nextStep(fallback) }
    }

    @Test
    func searchExcludesTheFieldButKeepsADuplicateResultAtAnotherPosition() throws {
        var request = GlideInferenceRequest(
            task: "找到蓝山并打开", app: "Projects", bundleID: "test.projects",
            elements: [.init(id: 1, role: "AXTextField", label: "搜索", x: 350, y: 80,
                             inputFrame: CGRect(x: 30, y: 50, width: 640, height: 60))],
            image: URL(fileURLWithPath: "/window.jpg"), done: [#"type "蓝山""#]
        )
        let decoded = try JSONDecoder().decode(GlideInferenceRequest.self, from: JSONEncoder().encode(request))
        #expect(decoded.isSearchInput(x: 60, y: 82))
        #expect(!decoded.isSearchInput(x: 60, y: 170))
        #expect(!decoded.isSearchInput(x: 800, y: 82))
        request = .init(task: request.task, app: request.app, bundleID: request.bundleID, elements: [],
                        image: request.image, done: request.done, searchOrigin: .init(x: 80, y: 80))
        #expect(request.isSearchInput(x: 95, y: 85))
        #expect(!request.isSearchInput(x: 95, y: 170))
        let choices = [
            GlideInferenceRequest.Element(id: 1, role: "AXRow", label: "蓝山 旧版", x: 80, y: 150),
            GlideInferenceRequest.Element(id: 2, role: "AXRow", label: "蓝山", x: 80, y: 250),
        ]
        #expect(GlideInferenceRequest.bestRankedFindMatch(query: "蓝山", in: choices)?.id == 2)
    }

    @Test
    func localPlannerSeparatesLiteralSearchTextFromActions() throws {
        func request(_ task: String) -> GlideInferenceRequest {
            GlideInferenceRequest(task: task, app: "Music", bundleID: "test.music", elements: [],
                                  image: URL(fileURLWithPath: "/window.jpg"), done: [])
        }
        for task in ["搜索 MiX Café，然后点击播放", "search for MiX Café then click 播放"] {
            let plan = try #require(request(task).plan)
            #expect(plan.query == "MiX Café")
            #expect(plan.goal == #"search for "MiX Café" then click 播放"#)
        }
        #expect(request("播放我喜欢的歌曲").plan?.goal == "播放我喜欢的歌曲")
        #expect(request("点击我喜欢然后点击播放").plan?.goal == "click 我喜欢 then click 播放")
        #expect(request("点击我喜欢然后点击播放").plan?.orderedClicks == ["click 我喜欢", "click 播放"])
        #expect(request("点击下一页然后点击下一页再点击完成").plan?.orderedClicks == ["click 下一页", "click 下一页", "click 完成"])
        #expect(request("click A then click B then click A").plan?.orderedClicks == ["click A", "click B", "click A"])
        #expect(request("click A then type something then click A").plan?.orderedClicks == nil)
        let plan = try #require(request("搜索项目然后点击设置然后点击显示然后点击设置").plan)
        let typed = ["click 搜索", #"type "项目""#]
        #expect(plan.remainingClicks(after: ["click 搜索"]) == nil)
        #expect(plan.remainingClicks(after: typed + ["press Return"])?.first == "click 设置")
        #expect(plan.remainingClicks(after: typed + ["click 设置"])?.first == "click 显示")
        #expect(plan.remainingClicks(after: typed + ["click 设置", "click 显示"])?.first == "click 设置")
        #expect(plan.remainingClicks(after: typed + ["click 设置", "click 显示", "click 设置"])?.isEmpty == true)
        #expect(plan.remainingClicks(after: typed + ["click 未请求"]) == nil)
        #expect(request("搜索然后点击播放").plan == nil)
        #expect(request("搜索青松").plan?.query == "青松")
        #expect(request("搜索「打开的门」").plan?.query == "打开的门")
        #expect(request("搜索播放列表").plan?.query == "播放列表")
        #expect(request("搜索「然后，接着」").plan?.query == "然后，接着")
        #expect(request("搜索青松，接着打开").plan?.goal == "搜索青松，接着打开")
        #expect(request("搜索蓝山然后打开").plan?.goal == "搜索蓝山然后打开")
        #expect(request("搜索项目青松并打开").plan?.query == nil)
        #expect(request("搜索「未闭合").plan == nil)
        #expect(request("搜索天气然后删除文件").plan == nil)
        #expect(request("搜索天气\n点击发送").plan?.query == nil)
        #expect(request("search for MiX").plan?.query == nil)
        #expect(request("search for MiX then close the window").plan?.query == nil)
        #expect(request("显示下一页").plan?.goal == "显示下一页")
    }

    @Test
    func windowControlMatchingUsesTheVisibleButtonAndRejectsAmbiguity() {
        typealias Request = GlideInferenceRequest
        let minimize = Request.Element(id: 1, role: "AXMinimizeButton", label: "最小化", x: 22, y: 18)
        let close = Request.Element(id: 2, role: "AXCloseButton", label: "Close", x: 12, y: 18)
        let other = Request.Element(id: 3, role: "AXButton", label: "Close", x: 180, y: 220)
        let elements = [minimize, close, other]
        #expect(Request.uniqueDirectElement(for: "最小化当前窗口", in: elements)?.id == 1)
        #expect(Request.uniqueDirectElement(for: "Close window", in: elements)?.id == 2)
        #expect(Request.uniqueDirectElement(for: "Close the sidebar", in: elements) == nil)
        #expect(Request.uniqueDirectElement(for: "Close window", in: [other]) == nil)
        #expect(Request.uniqueDirectElement(for: "Close window", in: [close, close]) == nil)
        #expect(Request.Element.uniqueClickIndex(named: "最小化", in: elements) == 0)
        #expect(Request.isWindowCloseControl(role: close.role, label: close.label, x: close.x, y: close.y, task: "close the sidebar"))
        #expect(!Request.isWindowCloseControl(role: close.role, label: close.label, x: close.x, y: close.y, task: "Close window"))
    }

    @Test
    func generalPlannerGuardsShortlistAndFuzzParse() throws {
        // Destructive/undo controls must be rejected unless the user asked for them.
        #expect(GlideInferenceRequest.isUnaskedUndoControl(label: "从我喜欢删除", role: "AXButton", task: "播放我喜欢的歌曲"))
        #expect(GlideInferenceRequest.isUnaskedUndoControl(label: "删除收藏", role: "AXButton", task: "播放我的收藏"))
        #expect(GlideInferenceRequest.isUnaskedUndoControl(label: "移除归档", role: "AXButton", task: "导出归档的文件"))
        #expect(GlideInferenceRequest.isUnaskedUndoControl(label: "清空", role: "AXButton", task: "找到星河的频道并打开"))
        #expect(GlideInferenceRequest.isUnaskedUndoControl(label: "Delete item", role: "AXButton", task: "Open report"))
        #expect(GlideInferenceRequest.isUnaskedUndoControl(label: "Clear all", role: "AXButton", task: "Find notes"))
        #expect(GlideInferenceRequest.isUnaskedUndoControl(label: "取消喜欢", role: "AXButton", task: "打开我喜欢的列表"))
        #expect(GlideInferenceRequest.isUnaskedUndoControl(label: "Unlike", role: "AXButton", task: "Open favorites"))
        #expect(!GlideInferenceRequest.isUnaskedUndoControl(label: "删除所有文档", role: "AXButton", task: "删除所有文档"))
        #expect(!GlideInferenceRequest.isUnaskedUndoControl(label: "Delete draft", role: "AXButton", task: "delete the draft"))
        #expect(!GlideInferenceRequest.isUnaskedUndoControl(label: "清空搜索", role: "AXTextField", task: "找到星河"))

        // Window close controls and top-left traffic light coordinates are blocked unless requested.
        #expect(GlideInferenceRequest.isWindowCloseControl(role: "AXCloseButton", label: "", x: 20, y: 20, task: "打开设置"))
        #expect(!GlideInferenceRequest.isWindowCloseControl(role: "AXMinimizeButton", label: "最小化", x: 22, y: 25, task: "最小化窗口"))
        #expect(GlideInferenceRequest.isWindowCloseControl(role: "AXButton", label: "", x: 14, y: 22, task: "打开设置"))
        #expect(GlideInferenceRequest.isWindowCloseControl(role: "AXButton", label: "关闭窗口", x: 500, y: 500, task: "打开设置"))
        #expect(!GlideInferenceRequest.isWindowCloseControl(role: "AXCloseButton", label: "关闭", x: 14, y: 22, task: "关闭当前窗口"))
        #expect(!GlideInferenceRequest.isWindowCloseControl(role: "AXButton", label: "收起", x: 76, y: 22, task: "打开设置"))

        // Navigation recovery entries never advance completed step counts.
        #expect(GlideInferenceRequest.isNavigationRecoveryControl(role: "AXButton", label: "收起"))
        #expect(GlideInferenceRequest.isNavigationRecoveryControl(role: "AXButton", label: "Back"))
        #expect(!GlideInferenceRequest.isNavigationRecoveryControl(role: "AXCloseButton", label: "关闭"))
        #expect(GlideInferenceRequest.completedStepCount(in: ["nav: click 收起", "press Escape", "scroll down", "click 搜索"]) == 0)
        #expect(GlideInferenceRequest.completedStepCount(in: ["nav: click 收起", "click 归档"]) == 1)
        #expect(GlideInferenceRequest.navigationRecoveryCount(in: ["nav: click 收起", "press Escape", "nav: vision-back"]) == 3)
        #expect(GlideInferenceRequest.parseDecomposedSteps("click 暂停 | key cmd+m", task: "暂停任务并最小化").isEmpty)
        #expect(GlideInferenceRequest.parseDecomposedSteps("key cmd+w", task: "close the sidebar").isEmpty)
        #expect(GlideInferenceRequest.parseDecomposedSteps("key cmd+s", task: "press Cmd+S") == [.key("cmd+s")])
        #expect(GlideInferenceRequest.parseDecomposedSteps("key cmd+q", task: "退出").isEmpty)

        // Completion is premature when only search entry or submission has happened for a selection goal.
        #expect(GlideInferenceRequest.isPrematureCompletion(task: "找到星河并打开", done: []))
        #expect(GlideInferenceRequest.isPrematureCompletion(task: "找到星河并打开", done: ["type \"星河\""]))
        #expect(GlideInferenceRequest.isPrematureCompletion(task: "找到星河并打开", done: ["type \"星河\"", "press Return"]))
        #expect(GlideInferenceRequest.isPrematureCompletion(task: "找到星河并打开", done: ["click 搜索"]))
        #expect(!GlideInferenceRequest.isPrematureCompletion(task: "找到星河并打开", done: ["type \"星河\"", "click 星河频道"]))
        #expect(!GlideInferenceRequest.isPrematureCompletion(task: "搜索天气", done: ["type \"天气\"", "press Return"]))

        // Search trigger clicks must not advance completed steps or hide search fields sharing the same label.
        #expect(GlideInferenceRequest.isSearchTriggerClick("click 搜索"))
        #expect(GlideInferenceRequest.isSearchTriggerClick("click 搜索栏"))
        #expect(GlideInferenceRequest.isSearchTriggerClick("click search bar"))
        #expect(GlideInferenceRequest.isSearchTriggerClick("click Search (1)"))
        #expect(GlideInferenceRequest.isSearchTriggerClick("click 搜索项目"))
        #expect(GlideInferenceRequest.isSearchTriggerClick("click Search projects"))
        #expect(GlideInferenceRequest.nonSearchClickCount(in: ["click 查找文档", "type \"进度\"", "click 进度报告"]) == 1)
        #expect(!GlideInferenceRequest.isSearchTriggerClick("click 星河频道"))
        #expect(GlideInferenceRequest.isSearchButton(role: "AXButton", label: "搜索框"))
        #expect(GlideInferenceRequest.isSearchButton(role: "AXButton", label: "Search bar"))
        #expect(GlideInferenceRequest.nonSearchClickCount(in: ["click 搜索", "click search bar", "type \"星河\"", "click 星河频道"]) == 1)

        // Multi-candidate ranking prefers full coverage over leading prefix match over secondary partial or long snippet.
        let findCandidates = [
            GlideInferenceRequest.Element(id: 1, role: "AXGroup", label: String(repeating: "聊", count: 80) + " api", x: 10, y: 10),
            GlideInferenceRequest.Element(id: 2, role: "AXGroup", label: "GX API (80人)", x: 10, y: 20),
            GlideInferenceRequest.Element(id: 3, role: "AXGroup", label: "最全GPT中转{禁广} (50人)", x: 10, y: 30),
        ]
        #expect(GlideInferenceRequest.bestRankedFindMatch(query: "最全api", in: findCandidates)?.id == 3)
        let withExact = findCandidates + [GlideInferenceRequest.Element(id: 4, role: "AXGroup", label: "最全API 交流群", x: 10, y: 40)]
        #expect(GlideInferenceRequest.bestRankedFindMatch(query: "最全api", in: withExact)?.id == 4)
        #expect(GlideInferenceRequest.bestRankedFindMatch(query: "最全", in: [
            .init(id: 1, role: "AXGroup", label: "交流最全群", x: 10, y: 10),
            .init(id: 2, role: "AXGroup", label: "最全交流群", x: 10, y: 20),
        ])?.id == 2)

        // Visual OCR matching handles click, list action, find, and search triggers while rejecting destructive/opposite/clicked/oob items.
        let ocrMusic = [
            GlideInferenceRequest.TextRegion(text: "从我喜欢删除", x: 100, y: 100),
            GlideInferenceRequest.TextRegion(text: "我喜欢", x: 120, y: 200),
            GlideInferenceRequest.TextRegion(text: "越界", x: 1200, y: 200),
        ]
        #expect(GlideInferenceRequest.bestVisualTextMatch(for: "我喜欢", mode: .click, done: [], task: "播放我喜欢的歌曲", in: ocrMusic)?.text == "我喜欢")
        #expect(GlideInferenceRequest.bestVisualTextMatch(for: "我喜欢", mode: .click, done: [], task: "播放我喜欢的歌曲", in: [ocrMusic[0]]) == nil)
        #expect(GlideInferenceRequest.bestVisualTextMatch(for: "我喜欢", mode: .click, done: [], task: "播放我喜欢的歌曲", in: [
            .init(text: "我喜欢", x: 1200, y: 200),
        ]) == nil)
        #expect(GlideInferenceRequest.bestVisualTextMatch(for: "我喜欢", mode: .click, done: ["click 我喜欢"], task: "播放我喜欢的歌曲", in: ocrMusic) == nil)
        let ocrSearch = [
            GlideInferenceRequest.TextRegion(text: "收藏", x: 100, y: 100),
            GlideInferenceRequest.TextRegion(text: "搜索栏", x: 200, y: 100),
        ]
        #expect(GlideInferenceRequest.bestVisualTextMatch(for: "搜索", mode: .searchTrigger, done: [], task: "找到星河", in: ocrSearch)?.text == "搜索栏")
        #expect(GlideInferenceRequest.bestVisualTextMatch(for: "最全api", mode: .find, done: [], task: "找到最全api", in: [
            .init(text: "GX API (80人)", x: 100, y: 100),
            .init(text: "最全GPT中转{禁广} (50人)", x: 100, y: 200),
        ])?.text == "最全GPT中转{禁广} (50人)")

        // Compound-query shortening extracts verbatim substrings for retry and rejects pure single CJK queries.
        #expect(GlideInferenceRequest.shortenedSearchQuery(from: "最全api") == "最全")
        #expect(GlideInferenceRequest.shortenedSearchQuery(from: "蓝山v2") == "蓝山")
        #expect(GlideInferenceRequest.shortenedSearchQuery(from: "Project Firefly") == "Firefly")
        #expect(GlideInferenceRequest.shortenedSearchQuery(from: "City Hall Map") == "City")
        #expect(GlideInferenceRequest.shortenedSearchQuery(from: "不存在的星球") == nil)
        #expect(GlideInferenceRequest.shortenedSearchQuery(from: "蓝山") == nil)

        // Shortlisting pins search controls, preserves search fields after clicking search button, drops clicked/undo controls, and ranks CJK/ASCII matches.
        var large: [GlideInferenceRequest.Element] = (1...76).map {
            .init(id: $0, role: "AXRow", label: "噪声条目 \($0)", x: 10, y: $0)
        }
        large.append(.init(id: 77, role: "AXRow", label: "旧项", x: 10, y: 10))
        large.append(.init(id: 78, role: "AXRow", label: "星河频道", x: 10, y: 10))
        large.append(.init(id: 79, role: "AXButton", label: "删除频道", x: 10, y: 10))
        large.append(.init(id: 80, role: "AXTextField", label: "搜索", x: 10, y: 10))
        let candidates = GlideInferenceRequest.shortlistedCandidates(
            task: "找到星河的频道并打开", query: "找到星河的频道并打开", done: ["click 搜索", "click 旧项"], elements: large, limit: 10
        )
        #expect(candidates.count == 10)
        #expect(candidates.contains { $0.id == 80 })
        #expect(candidates.contains { $0.id == 78 })
        #expect(!candidates.contains { $0.id == 77 })
        #expect(!candidates.contains { $0.id == 79 })

        // Match and list-action helpers stay domain-agnostic.
        #expect(GlideInferenceRequest.hasFindMatch(label: "最全API 交流群 (10人)", query: "最全api"))
        #expect(GlideInferenceRequest.hasFindMatch(label: "星河交流群", query: "星河频道"))
        #expect(GlideInferenceRequest.hasFindMatch(label: "Project Firefly", query: "Firefly"))
        #expect(!GlideInferenceRequest.hasFindMatch(label: "新建群聊", query: "星河"))
        #expect(!GlideInferenceRequest.hasFindMatch(label: "未找到“星河”的结果", query: "星河"))
        #expect(!GlideInferenceRequest.hasFindMatch(label: "No results for Firefly", query: "Firefly"))
        #expect(!GlideInferenceRequest.hasFindMatch(label: "Capital", query: "API"))
        #expect(GlideInferenceRequest.hasFindMatch(label: "星", query: "星"))

        // Decomposition parser strictly verifies format, length, control chars, and verbatim user substrings.
        #expect(GlideInferenceRequest.parseDecomposedSteps("click 喜欢 | click 播放", task: "播放我喜欢的歌曲") == [.click("喜欢"), .click("播放")])
        #expect(GlideInferenceRequest.parseDecomposedSteps("click 我喜欢的 | click 播放", task: "播放我喜欢的歌曲") == [.click("我喜欢"), .click("播放")])
        #expect(GlideInferenceRequest.parseDecomposedSteps("find 我喜欢的", task: "播放我喜欢的音乐") == [.find("我喜欢")])
        #expect(GlideInferenceRequest.parseDecomposedSteps("click 我喜欢的", task: "打开我喜欢的") == [.click("我喜欢的")])
        #expect(GlideInferenceRequest.parseDecomposedSteps("click 好的", task: "点击好的按钮") == [.click("好的")])
        #expect(GlideInferenceRequest.parseDecomposedSteps("click 打开", task: "打开设置") == [.click("设置")])
        #expect(GlideInferenceRequest.parseDecomposedSteps("click open", task: "open settings") == [.click("settings")])
        #expect(GlideInferenceRequest.parseDecomposedSteps("click 打开", task: "打开设置然后点击隐私").isEmpty)
        #expect(GlideInferenceRequest.parseDecomposedSteps("click 打开", task: "打开") == [.click("打开")])
        #expect(GlideInferenceRequest.parseDecomposedSteps("Steps: find firefly", task: "find the channel Firefly and open it") == [.find("Firefly")])
        #expect(GlideInferenceRequest.parseDecomposedSteps("```\nfind 「蓝山」\n```", task: "找到蓝山这个项目并打开") == [.find("蓝山")])
        #expect(GlideInferenceRequest.parseDecomposedSteps("find 秘密", task: "找到星河的频道并打开").isEmpty)
        #expect(GlideInferenceRequest.parseDecomposedSteps("click a | click b | click c | click d", task: "a b c d").isEmpty)
        #expect(GlideInferenceRequest.parseDecomposedSteps("open 星河", task: "找到星河").isEmpty)
        #expect(GlideInferenceRequest.parseDecomposedSteps(String(repeating: "a", count: 513), task: "aaa").isEmpty)
        #expect(GlideInferenceRequest.parseDecomposedSteps("find 星河\u{0}", task: "找到星河").isEmpty)

        // Seeded fuzz over malformed decomposer outputs: every accepted phrase must appear verbatim in task.
        let task = "打开项目 Blue Sky 并查看"
        let tokens = ["click", "find", "Steps:", "|", "Blue", "Sky", "秘密", "open", "```", "\n", "\u{0}", "   ", "\""]
        var state: UInt64 = 0x5EED_CAFE_1234_5678
        func nextIndex(_ count: Int) -> Int {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return Int((state >> 33) % UInt64(count))
        }
        for _ in 0..<400 {
            let count = 1 + nextIndex(6)
            let raw = (0..<count).map { _ in tokens[nextIndex(tokens.count)] }.joined(separator: " ")
            let steps = GlideInferenceRequest.parseDecomposedSteps(raw, task: task)
            #expect(steps.count <= 3)
            for step in steps {
                switch step {
                case .click(let phrase), .find(let phrase):
                    #expect(!phrase.isEmpty && task.contains(phrase))
                case .key(let combo):
                    #expect(GlideInferenceRequest.allowedDecomposedKeys.contains(combo))
                }
            }
        }
    }

    @Test(.timeLimit(.minutes(1))) @MainActor
    func gemmaDownloadReportsDistinctProgressOutsideAIWorkAndSupportsRetry() async throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        let monitor = AIStateMonitor(directoryURL: directory, activityDetectors: [])
        let store = AIAgentStore(storageURL: directory.appendingPathComponent("ai.json"), secretStore: GlideEmptySecretStore())
        let plugin = GlidePlugin(store: store, language: AppLanguageStore(defaults: defaults), defaults: defaults)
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

    @Test @MainActor
    func gemmaReceiptAndModelUpdateSupportSameURLReplacementAndReload() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("zisla-gemma-receipt-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let modelFile = root.appendingPathComponent(GlideGemma.filename)
        let payload = Data(repeating: 0x42, count: 128)
        try payload.write(to: modelFile)
        #expect(!GlideGemma.isInstalled(in: root))
        let receipt = GlideGemma.Receipt(bytes: Int64(payload.count), sha256: String(repeating: "a", count: 64))
        try JSONEncoder().encode(receipt).write(to: GlideGemma.receiptURL(in: root))
        #expect(GlideGemma.isInstalled(in: root))
        #expect(GlideGemma.expectedArtifact(in: root).bytes == 128)
        #expect(GlideGemma.expectedArtifact(in: root).sha256 == receipt.sha256)

        let defaultsName = "glide-update-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: defaultsName))
        defer { defaults.removePersistentDomain(forName: defaultsName) }
        let plugin = GlidePlugin(
            store: AIAgentStore(storageURL: root.appendingPathComponent("models.json")),
            language: AppLanguageStore(defaults: defaults),
            defaults: defaults
        )
        defer { plugin.shutdown() }
        var reloaded = 0
        plugin.startGemmaUpdate(installed: true, update: { progress in
            progress(25)
            progress(100)
        }, onUpdated: {
            reloaded += 1
        })
        for await _ in plugin.$gemmaDownloadProgress.first(where: { $0 == nil }).values { break }
        #expect(reloaded == 1 && !plugin.gemmaUpdateFailed)

        plugin.startGemmaUpdate(installed: true, update: { _ in
            throw URLError(.cannotConnectToHost)
        }, onUpdated: { reloaded += 1 })
        for await _ in plugin.$gemmaDownloadProgress.first(where: { $0 == nil }).values { break }
        #expect(reloaded == 1 && plugin.gemmaUpdateFailed)

        plugin.startGemmaUpdate(installed: true, update: { _ in
            throw CancellationError()
        }, onUpdated: { reloaded += 1 })
        for await _ in plugin.$gemmaDownloadProgress.first(where: { $0 == nil }).values { break }
        #expect(reloaded == 1 && !plugin.gemmaUpdateFailed)
    }

    #if DEBUG
        @Test @MainActor
        func gemmaDebugUpdatePreviewCompletesAndCancelsWithoutNetwork() async throws {
            let root = FileManager.default.temporaryDirectory.appendingPathComponent("zisla-gemma-debug-update-\(UUID().uuidString)")
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: root) }
            let defaultsName = "glide-debug-update-\(UUID().uuidString)"
            let defaults = try #require(UserDefaults(suiteName: defaultsName))
            defer { defaults.removePersistentDomain(forName: defaultsName) }
            let plugin = GlidePlugin(
                store: AIAgentStore(storageURL: root.appendingPathComponent("models.json")),
                language: AppLanguageStore(defaults: defaults),
                defaults: defaults
            )
            defer { plugin.shutdown() }
            var reloaded = 0
            plugin.startGemmaUpdate(
                installed: true,
                update: { progress in
                    try await GlidePlugin.defaultGemmaUpdate(
                        environment: ["ZISLA_DEBUG_MODEL_UPDATE": "1"],
                        pause: { _ in },
                        progress: progress
                    )
                },
                onUpdated: { reloaded += 1 }
            )
            for await _ in plugin.$gemmaDownloadProgress.first(where: { $0 == nil }).values { break }
            #expect(reloaded == 1 && !plugin.gemmaUpdateFailed)

            var steps = 0
            plugin.startGemmaUpdate(
                installed: true,
                update: { progress in
                    try await GlidePlugin.defaultGemmaUpdate(
                        environment: ["ZISLA_DEBUG_MODEL_UPDATE": "1"],
                        pause: { _ in
                            steps += 1
                            if steps == 5 { throw CancellationError() }
                        },
                        progress: progress
                    )
                },
                onUpdated: { reloaded += 1 }
            )
            for await _ in plugin.$gemmaDownloadProgress.first(where: { $0 == nil }).values { break }
            #expect(reloaded == 1 && !plugin.gemmaUpdateFailed)
        }
    #endif

    @Test
    func gemmaDownloadURLsUseMainBranchAndSupportLegacyMigrationAndPackValidation() throws {
        let cnURLs = GlideGemma.downloadURLs(isMainlandChina: true)
        let globalURLs = GlideGemma.downloadURLs(isMainlandChina: false)
        #expect(cnURLs.count == 2 && globalURLs.count == 2)
        #expect(cnURLs[0] == "https://modelscope.cn/models/wzz6423/zisla-glider/resolve/master/\(GlideGemma.filename)?view=false")
        #expect(cnURLs[1] == "https://huggingface.co/wzz6423/zisla-glider/resolve/main/\(GlideGemma.filename)")
        #expect(globalURLs[0] == cnURLs[1] && globalURLs[1] == cnURLs[0])
        #expect(!cnURLs[1].contains("8852a832151a7ce362f47158166c4313e94f5d89"))

        let root = FileManager.default.temporaryDirectory.appendingPathComponent("zisla-gemma-legacy-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        #expect(GlideGemma.installedArtifact(in: root) == nil)
        let legacyFile = root.appendingPathComponent(GlideGemma.legacyFilename)
        try Data(repeating: 0x11, count: 64).write(to: legacyFile)
        let legacyReceipt = GlideGemma.Receipt(bytes: 64, sha256: String(repeating: "b", count: 64))
        try JSONEncoder().encode(legacyReceipt).write(to: GlideGemma.receiptURL(in: root, for: GlideGemma.legacyFilename))
        let legacyArtifact = try #require(GlideGemma.installedArtifact(in: root))
        #expect(legacyArtifact.isLegacy && legacyArtifact.filename == GlideGemma.legacyFilename && GlideGemma.isInstalled(in: root))

        let currentFile = root.appendingPathComponent(GlideGemma.filename)
        try Data(repeating: 0x22, count: 96).write(to: currentFile)
        let currentReceipt = GlideGemma.Receipt(bytes: 96, sha256: String(repeating: "c", count: 64))
        try JSONEncoder().encode(currentReceipt).write(to: GlideGemma.receiptURL(in: root))
        let currentArtifact = try #require(GlideGemma.installedArtifact(in: root))
        #expect(!currentArtifact.isLegacy && currentArtifact.filename == GlideGemma.filename)

        #expect(GlideModelPackValidation.hasZipMagic(Data([0x50, 0x4B, 0x03, 0x04, 0x00])))
        #expect(!GlideModelPackValidation.hasZipMagic(Data("<html>".utf8)))
        #expect(GlideModelPackValidation.validateFlatEntryName("model.gguf") == "model.gguf")
        for unsafe in ["", ".", "..", "../model.gguf", "/etc/passwd", "sub/model.gguf", "a\\b.gguf", "C:model.gguf", "bad\nname.gguf"] {
            #expect(GlideModelPackValidation.validateFlatEntryName(unsafe) == nil)
        }
        let validManifest = Data(#"{"format":"glider-llama-gguf-v1","model":"model.gguf","mmproj":"mmproj.gguf"}"#.utf8)
        let sizes: [String: Int64] = ["manifest.json": 70, "model.gguf": 4096, "mmproj.gguf": 2048]
        #expect(GlideModelPackValidation.validateManifest(validManifest, fileSizes: sizes)?.model == "model.gguf")
        #expect(GlideModelPackValidation.validateManifest(Data(#"{"format":"other","model":"model.gguf","mmproj":"mmproj.gguf"}"#.utf8), fileSizes: sizes) == nil)
        #expect(GlideModelPackValidation.validateManifest(Data(#"{"format":"glider-llama-gguf-v1","model":"../model.gguf","mmproj":"mmproj.gguf"}"#.utf8), fileSizes: sizes) == nil)
        #expect(GlideModelPackValidation.validateManifest(validManifest, fileSizes: ["model.gguf": 16, "mmproj.gguf": 2048]) == nil)
        #expect(GlideModelPackValidation.validateManifest(Data(#"{"format":"glider-llama-gguf-v1","model":"model.gguf","mmproj":"model.gguf"}"#.utf8), fileSizes: sizes) == nil)
        #expect(GlideModelPackValidation.validateManifest(Data(#"{"format":"glider-llama-gguf-v1","model":"model.bin","mmproj":"mmproj.gguf"}"#.utf8), fileSizes: ["model.bin": 4096, "mmproj.gguf": 2048]) == nil)

        let gemmaPrompt = "<|turn>system\nSys<turn|>\n<|turn>user\nHello<turn|>\n<|turn>model\n"
        let normalized = GlideChatPrompt.normalizeToChatML(gemmaPrompt)
        #expect(normalized == "<|im_start|>system\nSys<|im_end|>\n<|im_start|>user\nHello<|im_end|>\n<|im_start|>assistant\n")
        #expect(!normalized.contains("<|turn>") && !normalized.contains("<turn|>"))
        #expect(GlideChatPrompt.normalizeToChatML(normalized) == normalized)
        #expect(GlideChatPrompt.normalizeToChatML("<|turn>system\nRoute prompt\n<turn|>\n") == "<|im_start|>user\nRoute prompt\n<|im_end|>\n<|im_start|>assistant\n")
        #expect(GlideChatPrompt.normalizeToChatML("plain") == "<|im_start|>user\nplain<|im_end|>\n<|im_start|>assistant\n")
    }

    @Test(.timeLimit(.minutes(1)))
    func stepExchangeReusesWarmWorkerInsteadOfKillingInFlightPrediction() async throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("zisla-glide-worker-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let stubURL = dir.appendingPathComponent("stub.sh")
        let script = #"""
        #!/bin/sh
        while IFS= read -r line; do
          case "$line" in
            *'"mode":"predict"'*)
              sleep 0.15
              printf '{"step":null,"history":"","complete":false,"prediction":"pid=%s"}\n' "$$"
              ;;
            *'delay-step'*)
              sleep 0.15
              printf '%s\n' "{\"step\":\"[\\\"done\\\",\\\"pid=$$\\\",false]\",\"history\":\"\",\"complete\":false}"
              ;;
            *)
              printf '%s\n' "{\"step\":\"[\\\"done\\\",\\\"pid=$$\\\",false]\",\"history\":\"\",\"complete\":false}"
              ;;
          esac
        done
        """#
        try Data(script.utf8).write(to: stubURL)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: stubURL.path)

        let inference = GlideInference()
        defer {
            Task { await inference.stop() }
            try? FileManager.default.removeItem(at: dir)
        }
        let predictRequest = GlideInferenceRequest(
            task: "",
            app: "Music",
            bundleID: "test.music",
            elements: [],
            image: nil,
            done: [],
            mode: .predict
        )
        let stepRequest = GlideInferenceRequest(
            task: "play",
            app: "Music",
            bundleID: "test.music",
            elements: [],
            image: URL(fileURLWithPath: "/window.jpg"),
            done: [],
            mode: .step
        )
        let slowStepRequest = GlideInferenceRequest(
            task: "delay-step",
            app: "Music",
            bundleID: "test.music",
            elements: [],
            image: URL(fileURLWithPath: "/window.jpg"),
            done: [],
            mode: .step
        )

        let predictTask = Task {
            try await inference.exchange(predictRequest, executable: stubURL, root: dir, timeout: .seconds(5))
        }
        try await Task.sleep(for: .milliseconds(30))
        let stepReply = try await inference.exchange(stepRequest, executable: stubURL, root: dir, timeout: .seconds(5))
        let predictReply = try await predictTask.value
        let predictPID = try #require(predictReply.prediction)
        #expect(predictPID.hasPrefix("pid="))
        #expect(stepReply.step?.contains(predictPID) == true)

        let slowStepTask = Task {
            try await inference.exchange(slowStepRequest, executable: stubURL, root: dir, timeout: .seconds(5))
        }
        try await Task.sleep(for: .milliseconds(30))
        await #expect(throws: GlideError.inference) {
            _ = try await inference.exchange(predictRequest, executable: stubURL, root: dir, timeout: .seconds(5))
        }
        let slowStepReply = try await slowStepTask.value
        #expect(slowStepReply.step?.contains(predictPID) == true)
    }

    @Test(.timeLimit(.minutes(1)))
    func cancellingWaitingStepPreservesInFlightPredictionWorker() async throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("zisla-glide-cancel-wait-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let stubURL = dir.appendingPathComponent("stub.sh")
        let script = #"""
        #!/bin/sh
        while IFS= read -r line; do
          case "$line" in
            *'"mode":"predict"'*)
              sleep 0.2
              printf '{"step":null,"history":"","complete":false,"prediction":"pid=%s"}\n' "$$"
              ;;
            *)
              printf '%s\n' "{\"step\":\"[\\\"done\\\",\\\"pid=$$\\\",false]\",\"history\":\"\",\"complete\":false}"
              ;;
          esac
        done
        """#
        try Data(script.utf8).write(to: stubURL)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: stubURL.path)

        let inference = GlideInference()
        defer {
            Task { await inference.stop() }
            try? FileManager.default.removeItem(at: dir)
        }
        let predictRequest = GlideInferenceRequest(
            task: "", app: "Music", bundleID: "test.music", elements: [], image: nil, done: [], mode: .predict
        )
        let stepRequest = GlideInferenceRequest(
            task: "play", app: "Music", bundleID: "test.music", elements: [],
            image: URL(fileURLWithPath: "/window.jpg"), done: [], mode: .step
        )

        let predictTask = Task {
            try await inference.exchange(predictRequest, executable: stubURL, root: dir, timeout: .seconds(5))
        }
        try await Task.sleep(for: .milliseconds(30))
        let waitingStepTask = Task {
            try await inference.exchange(stepRequest, executable: stubURL, root: dir, timeout: .seconds(5))
        }
        try await Task.sleep(for: .milliseconds(30))
        let cancelStart = ContinuousClock.now
        waitingStepTask.cancel()
        await #expect(throws: CancellationError.self) {
            _ = try await waitingStepTask.value
        }
        #expect(ContinuousClock.now - cancelStart < .seconds(1))

        let predictReply = try await predictTask.value
        let predictPID = try #require(predictReply.prediction)
        #expect(predictPID.hasPrefix("pid="))
        let followUpReply = try await inference.exchange(stepRequest, executable: stubURL, root: dir, timeout: .seconds(5))
        #expect(followUpReply.step?.contains(predictPID) == true)
    }

    @Test
    func pointerMarkerAnnotatesTargetAndCycleDetectionIdentifiesRepeats() throws {
        let rep = try #require(NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: 400, pixelsHigh: 300,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ))
        let ctx = try #require(NSGraphicsContext(bitmapImageRep: rep))
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = ctx
        NSColor.white.setFill()
        NSBezierPath(rect: NSRect(x: 0, y: 0, width: 400, height: 300)).fill()
        ctx.flushGraphics()
        NSGraphicsContext.restoreGraphicsState()
        let baseJPEG = try #require(rep.representation(using: .jpeg, properties: [.compressionFactor: 0.8]))
        let annotated = GlideScreen.annotatePointerMarker(in: baseJPEG, at: CGPoint(x: 500, y: 500))
        #expect(annotated != baseJPEG)
        let outRep = try #require(NSBitmapImageRep(data: annotated))
        var foundRed = false
        for x in 180...220 {
            for y in 130...170 {
                if let c = outRep.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB),
                   c.redComponent > 0.7,
                   c.redComponent - c.greenComponent > 0.35,
                   c.redComponent - c.blueComponent > 0.35 {
                    foundRed = true
                    break
                }
            }
            if foundRed { break }
        }
        #expect(foundRed)

        #expect(GlideSession.detectCycle(in: ["a", "b", "c"]) == 0)
        #expect(GlideSession.detectCycle(in: ["a", "a"]) == 1)
        #expect(GlideSession.detectCycle(in: ["a", "b", "a", "b"]) == 2)
        #expect(GlideSession.detectCycle(in: ["a", "b", "c", "a", "b", "c"]) == 3)
    }

    @Test
    func gliderCentersBelowCompactAndExpandedIsland() {
        #expect(GlideSidePanelLayout.placement(hasOtherIslandContent: false) == .belowIsland)
        #expect(GlideSidePanelLayout.placement(hasOtherIslandContent: true) == .belowIsland)
        #expect(GlideSidePanelLayout.placesSelectedTargetBelowInput)
        #expect(GlideSidePanelLayout.usesClearLiquidGlassSurface)
        #expect(GlideSidePanelLayout.glassMaterial == .regular)
        #expect(GlideSidePanelLayout.inkTransitionDuration > 0 && GlideSidePanelLayout.inkTransitionDuration <= 0.35)
        #expect(GlideSidePanelLayout.legibilityHaloColor(usesDarkForeground: true) != GlideSidePanelLayout.legibilityHaloColor(usesDarkForeground: false))
        #expect(GlideSidePanelLayout.usesDarkForeground(visualStyle: .transparent, surfaceTone: .day))
        #expect(!GlideSidePanelLayout.usesDarkForeground(visualStyle: .transparent, surfaceTone: .night))
        #expect(!GlideSidePanelLayout.usesDarkForeground(visualStyle: .frosted, surfaceTone: .day))
        #expect(!GlideSidePanelLayout.usesDarkForeground(visualStyle: .transparent, surfaceTone: .day, reduceTransparency: true))
        #expect(GlideSidePanelLayout.usesDarkForeground(visualStyle: .transparent, surfaceTone: .night, backdropIsLight: true))
        #expect(!GlideSidePanelLayout.usesDarkForeground(visualStyle: .transparent, surfaceTone: .day, backdropIsLight: false))
        #expect(!GlideSidePanelLayout.usesDarkForeground(visualStyle: .frosted, surfaceTone: .day, backdropIsLight: true))
        #expect(!GlideSidePanelLayout.usesDarkForeground(visualStyle: .transparent, surfaceTone: .day, reduceTransparency: true, backdropIsLight: true))
        #expect(GlideSidePanelLayout.usesDarkForeground(visualStyle: .transparent, surfaceTone: .day, backdropIsLight: nil))
        #expect(!GlideSidePanelLayout.usesDarkForeground(visualStyle: .transparent, surfaceTone: .night, backdropIsLight: nil))
        let panelURL = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Sources/Zisla/Plugins/Glide/GlidePanel.swift")
        if let source = try? String(contentsOf: panelURL, encoding: .utf8),
           let bodyStart = source.range(of: "struct GlideIslandView: View"),
           let fieldRange = source.range(of: "GlideScrollableTextField(", range: bodyStart.upperBound..<source.endIndex),
           let targetRange = source.range(of: "if let target = plugin.selectedTarget", range: bodyStart.upperBound..<source.endIndex),
           let nextVarRange = source.range(of: "private var primaryActionButton", range: targetRange.upperBound..<source.endIndex) {
            #expect(fieldRange.lowerBound < targetRange.lowerBound)
            let targetBlock = String(source[targetRange.lowerBound..<nextVarRange.lowerBound])
            #expect(!targetBlock.contains(".ultraThinMaterial"))
            #expect(!targetBlock.contains("Color.white.opacity(0.55)"))
            #expect(!targetBlock.contains(".background("))
            #expect(!targetBlock.contains("Capsule()"))
            #expect(source.contains(".animation(reduceMotion ? nil : GlideSidePanelLayout.inkTransition, value: usesDarkForeground)"))
            #expect(source.contains("layer.add(transition, forKey: \"glideInkTransition\")"))
        } else {
            Issue.record("Failed to verify GlideIslandView row order")
        }
        #expect(GlideSidePanelLayout.minimumPanelWidth == 240)
        #expect(GlideSidePanelLayout.maximumPanelWidth == 360)
        #expect(GlideSidePanelLayout.singleRowSize == CGSize(width: 240, height: 42))
        #expect(GlideSidePanelLayout.actionGroupSpacing >= 6)
        #expect(GlideSidePanelLayout.circularActionSpacing > GlideSidePanelLayout.actionGroupSpacing)
        let rightActionsWidth = GlideSidePanelLayout.iconButtonWidth * 2
            + GlideSidePanelLayout.circularButtonWidth * 2
            + GlideSidePanelLayout.actionGroupSpacing * 2
            + GlideSidePanelLayout.circularActionSpacing
        let worstCaseRowWidth = GlideSidePanelLayout.compactLeadingPadding
            + 14
            + GlideSidePanelLayout.rowSpacing
            + GlideSidePanelLayout.targetChipMaxWidth
            + GlideSidePanelLayout.rowSpacing
            + GlideSidePanelLayout.textFieldMinWidth
            + GlideSidePanelLayout.rowSpacing
            + rightActionsWidth
            + GlideSidePanelLayout.trailingPadding
        #expect(worstCaseRowWidth <= GlideSidePanelLayout.minimumPanelWidth)

        let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)
        let simulatedLayout = ScreenOverlayLayout(
            displayID: 1,
            screenFrame: screen,
            topBarHeight: 34,
            topology: .simulated(frame: CGRect(x: 600, y: 866, width: 240, height: 34)),
            triggerFrame: .zero,
            transferDragTriggerFrame: .zero,
            expandedFrame: CGRect(x: 332, y: 556, width: 776, height: 344)
        )
        #expect(GlideSidePanelLayout.panelSize(for: simulatedLayout, compactBarFrame: nil) == CGSize(width: 240, height: 42))

        let notchLayout = ScreenOverlayLayout(
            displayID: 2,
            screenFrame: screen,
            topBarHeight: 38,
            topology: .physicalNotch(frame: CGRect(x: 620, y: 862, width: 200, height: 38)),
            triggerFrame: .zero,
            transferDragTriggerFrame: .zero,
            expandedFrame: CGRect(x: 332, y: 556, width: 776, height: 344)
        )
        #expect(GlideSidePanelLayout.panelSize(for: notchLayout, compactBarFrame: CGRect(x: 620, y: 862, width: 200, height: 38)) == CGSize(width: 240, height: 42))
        #expect(GlideSidePanelLayout.panelSize(for: notchLayout, compactBarFrame: CGRect(x: 620, y: 862, width: 200, height: 38), hasSelectedTarget: true) == CGSize(width: 240, height: 70))
        #expect(GlideSidePanelLayout.cornerRadius(for: CGSize(width: 240, height: 70)) == 21)
        #expect(GlideSidePanelLayout.cornerRadius(for: CGSize(width: 240, height: 42)) == 21)
        #expect(GlideSidePanelLayout.panelSize(for: notchLayout, compactBarFrame: CGRect(x: 578, y: 862, width: 284, height: 38)) == CGSize(width: 284, height: 42))
        #expect(GlideSidePanelLayout.panelSize(for: notchLayout, compactBarFrame: CGRect(x: 510, y: 862, width: 420, height: 38)) == CGSize(width: 360, height: 42))
        #expect(GlideSidePanelLayout.panelSize(for: notchLayout, compactBarFrame: nil) == CGSize(width: 240, height: 42))

        let leftEdgeLayout = ScreenOverlayLayout(
            displayID: 4,
            screenFrame: screen,
            topBarHeight: 34,
            topology: .simulated(frame: CGRect(x: 0, y: 300, width: 34, height: 200)),
            triggerFrame: .zero,
            transferDragTriggerFrame: .zero,
            expandedFrame: .zero,
            style: .pill,
            edge: .left,
            physicalOcclusionFrame: nil,
            placementMode: .custom
        )
        #expect(GlideSidePanelLayout.panelSize(for: leftEdgeLayout, compactBarFrame: CGRect(x: 0, y: 300, width: 320, height: 38)) == CGSize(width: 240, height: 42))

        let bottomPill = ScreenOverlayLayout(
            displayID: 3,
            screenFrame: screen,
            topBarHeight: 25,
            topology: .simulated(frame: CGRect(x: 680, y: 8, width: 80, height: 24)),
            triggerFrame: .zero,
            transferDragTriggerFrame: .zero,
            expandedFrame: .zero,
            style: .pill,
            edge: .bottom,
            physicalOcclusionFrame: nil,
            placementMode: .custom
        )
        #expect(GlideSidePanelLayout.panelSize(for: bottomPill, compactBarFrame: CGRect(x: 680, y: 8, width: 80, height: 24)) == CGSize(width: 240, height: 42))

        let leftPill = ScreenOverlayLayout(
            displayID: 4,
            screenFrame: screen,
            topBarHeight: 25,
            topology: .simulated(frame: CGRect(x: 8, y: 400, width: 24, height: 120)),
            triggerFrame: .zero,
            transferDragTriggerFrame: .zero,
            expandedFrame: .zero,
            style: .pill,
            edge: .left,
            physicalOcclusionFrame: CGRect(x: 620, y: 862, width: 200, height: 38),
            placementMode: .custom
        )
        #expect(GlideSidePanelLayout.panelSize(for: leftPill, compactBarFrame: CGRect(x: 8, y: 400, width: 24, height: 300)) == CGSize(width: 240, height: 42))

        let island = CGRect(x: 570, y: 866, width: 300, height: 34)
        let size = GlideSidePanelLayout.singleRowSize
        let compact = GlideSidePanelLayout.frame(panelSize: size, islandFrame: island, screenFrame: screen)
        #expect(compact == CGRect(x: 600, y: 814, width: 240, height: 42))

        let expandedIsland = CGRect(x: 332, y: 556, width: 776, height: 344)
        let expanded = GlideSidePanelLayout.frame(panelSize: size, islandFrame: expandedIsland, screenFrame: screen)
        #expect(expanded == CGRect(x: 600, y: 504, width: 240, height: 42))

        let withNotice = CGRect(x: 570, y: 858, width: 604, height: 42)
        let panel = GlideSidePanelLayout.frame(panelSize: size, islandFrame: withNotice, screenFrame: screen)
        #expect(panel.midX == screen.midX)
        #expect(panel.maxY == withNotice.minY - 10)

        let externalScreen = CGRect(x: -1920, y: 200, width: 1920, height: 1080)
        let externalIsland = CGRect(x: -1080, y: 1255, width: 240, height: 25)
        let externalPanel = GlideSidePanelLayout.frame(panelSize: size, islandFrame: externalIsland, screenFrame: externalScreen)
        #expect(externalPanel == CGRect(x: -1080, y: 1203, width: 240, height: 42))

        let narrowScreen = CGRect(x: 0, y: 0, width: 220, height: 900)
        let narrowPanel = GlideSidePanelLayout.frame(panelSize: size, islandFrame: CGRect(x: 10, y: 866, width: 200, height: 34), screenFrame: narrowScreen)
        #expect(narrowPanel.width == 196)
        #expect(narrowPanel.minX == 12)

        let shortScreen = CGRect(x: 0, y: 0, width: 1440, height: 400)
        let tallIsland = CGRect(x: 332, y: 30, width: 776, height: 370)
        let clampedBottom = GlideSidePanelLayout.frame(panelSize: size, islandFrame: tallIsland, screenFrame: shortScreen)
        #expect(clampedBottom.minY == 12)
    }

    @Test @MainActor
    func gliderCompactViewFitsInsideSingleRowPanel() throws {
        let defaultsName = "glide-row-fit-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: defaultsName))
        defer { defaults.removePersistentDomain(forName: defaultsName) }
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(defaultsName)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let store = AIAgentStore(
            storageURL: tempDir.appendingPathComponent("models.json"),
            secretStore: GlideEmptySecretStore()
        )
        let plugin = GlidePlugin(store: store, language: AppLanguageStore(defaults: defaults), defaults: defaults)
        defer { plugin.shutdown() }
        let hostingView = NSHostingView(
            rootView: GlideIslandView(plugin: plugin, session: plugin.session, voice: plugin.voice)
                .frame(
                    width: GlideSidePanelLayout.singleRowSize.width,
                    height: GlideSidePanelLayout.singleRowSize.height
                )
        )
        hostingView.layoutSubtreeIfNeeded()
        #expect(hostingView.fittingSize == GlideSidePanelLayout.singleRowSize)
    }

    @Test
    func gliderButtonGlowStylesStayDistinctFromSendAndGateAnimation() {
        let targetIdle = GlideButtonGlowStyle.target(active: false)
        let targetActive = GlideButtonGlowStyle.target(active: true)
        let voiceIdle = GlideButtonGlowStyle.voice(listening: false)
        let voiceActive = GlideButtonGlowStyle.voice(listening: true)
        let dismiss = GlideButtonGlowStyle.dismiss
        let prediction = GlideButtonGlowStyle.prediction

        for aux in [targetIdle, voiceIdle, dismiss, prediction] {
            #expect(!aux.usesLiquidMetalRim && aux.rimPreset == nil)
        }
        #expect(!targetIdle.isAnimated && targetActive.isAnimated)
        #expect(targetActive.usesLiquidMetalRim && targetActive.rimPreset == .emerald)
        #expect(targetActive.rimPreset?.parameters.shiftRed == 0 && targetActive.rimPreset?.parameters.shiftBlue == 0)
        #expect(!voiceIdle.isAnimated && voiceActive.isAnimated)
        #expect(voiceActive.usesLiquidMetalRim && voiceActive.rimPreset == .cyan)
        #expect(voiceActive.rimPreset?.parameters.shiftRed == 0 && voiceActive.rimPreset?.parameters.shiftBlue == 0)
        #expect(!dismiss.isAnimated && !prediction.isAnimated)

        let sendEnabled = GlideButtonGlowStyle.send(enabled: true)
        let sendDisabled = GlideButtonGlowStyle.send(enabled: false)
        let resume = GlideButtonGlowStyle.resume
        let stop = GlideButtonGlowStyle.stop
        let clear = GlideButtonGlowStyle.clear

        let primaries = [sendEnabled, resume, stop, clear, targetActive]
        #expect(primaries.allSatisfy { $0.usesLiquidMetalRim })
        let presets = primaries.compactMap(\.rimPreset)
        #expect(presets == [.silver, .amber, .crimson, .cyan, .emerald])
        #expect(Set(presets).count == primaries.count)
        for preset in presets {
            let p = preset.parameters
            #expect(p.shiftRed == 0 && p.shiftBlue == 0)
        }
        #expect(sendEnabled.isAnimated && !sendDisabled.isAnimated)
        #expect(resume.isAnimated && stop.isAnimated && clear.isAnimated)
        #expect(GlidePicker.isCancelKeyCode(53))
        #expect(!GlidePicker.isCancelKeyCode(36))
    }

    @Test @MainActor
    func foregroundFallbackWarpsClicksDwellsBeforeRestoringCursor() async throws {
        let bounds = CGRect(x: 100, y: 200, width: 800, height: 600)
        let window = GlideWindow(pid: 100001, id: 17, bounds: bounds)
        let saved = CGPoint(x: 20, y: 30)
        let targetPoint = CGPoint(x: 500, y: 500)
        let expectedQuartz = GlideStep.location(targetPoint, in: bounds)
        var trace: [String] = []
        var sleepDurations: [Duration] = []
        var lastEventIndex = -1
        var deliveredCount = 0

        try await GlideInput.postForegroundFallback(
            .click(targetPoint, count: 1),
            in: window,
            windowElement: AXUIElementCreateApplication(window.pid),
            hasAccess: { true },
            validateWindow: { _ in AXUIElementCreateApplication(window.pid) },
            currentCursor: { saved },
            warpCursor: { point in
                trace.append("warp:\(Int(point.x.rounded())),\(Int(point.y.rounded()))")
            },
            activate: { pid, _ in
                trace.append("activate:\(pid)")
                return true
            },
            isAppActive: { _ in true },
            windowInfo: { _ in
                [[kCGWindowOwnerPID as String: NSNumber(value: window.pid), kCGWindowLayer as String: 0,
                  kCGWindowNumber as String: NSNumber(value: window.id), kCGWindowAlpha as String: 1,
                  kCGWindowBounds as String: [
                      "X": bounds.minX, "Y": bounds.minY, "Width": bounds.width, "Height": bounds.height,
                  ]]]
            },
            deliver: { event in
                deliveredCount += 1
                lastEventIndex = trace.count
                trace.append("event:\(event.type.rawValue)")
            },
            sleep: { duration in
                sleepDurations.append(duration)
                trace.append("sleep")
            }
        )

        #expect(deliveredCount == 3)
        let activateIdx = try #require(trace.firstIndex(of: "activate:\(window.pid)"))
        let warpTargetIdx = try #require(trace.firstIndex(of: "warp:\(Int(expectedQuartz.x.rounded())),\(Int(expectedQuartz.y.rounded()))"))
        let firstEventIdx = try #require(trace.firstIndex(where: { $0.hasPrefix("event:") }))
        let restoreIdx = try #require(trace.lastIndex(of: "warp:\(Int(saved.x.rounded())),\(Int(saved.y.rounded()))"))
        #expect(activateIdx < warpTargetIdx)
        #expect(warpTargetIdx < firstEventIdx)
        #expect(trace[warpTargetIdx + 1] == "sleep")
        #expect(lastEventIndex < restoreIdx)
        #expect(trace.contains("event:\(CGEventType.mouseMoved.rawValue)"))
        #expect(trace.contains("event:\(CGEventType.leftMouseDown.rawValue)"))
        #expect(trace.contains("event:\(CGEventType.leftMouseUp.rawValue)"))
        #expect(trace[restoreIdx - 1] == "sleep")
        let postUpSleep = try #require(sleepDurations.last)
        #expect(postUpSleep >= .milliseconds(50))
    }

    @Test
    func glideMorphTransitionInterpolatesSmoothlyOpensAndReverses() {
        let settledOpen = GlideMorphTransition.settled(1)
        let settledClosed = GlideMorphTransition.settled(0)
        #expect(!settledOpen.isActive(at: 10) && settledOpen.progress(at: 10) == 1)
        #expect(!settledClosed.isActive(at: 10) && settledClosed.progress(at: 10) == 0)

        let open = GlideMorphTransition(from: 0, to: 1, startedAt: 10, duration: 0.28)
        #expect(open.isActive(at: 10.0) && open.progress(at: 10.0) == 0)
        let q1 = open.progress(at: 10.07)
        let mid = open.progress(at: 10.14)
        let q3 = open.progress(at: 10.21)
        #expect(q1 > 0 && q1 < 0.25)
        #expect(abs(mid - 0.5) < 0.0001)
        #expect(q3 > 0.75 && q3 < 1)
        #expect(!open.isActive(at: 10.28) && open.progress(at: 10.28) == 1)

        let close = GlideMorphTransition(from: 1, to: 0, startedAt: 20, duration: 0.28)
        #expect(close.isActive(at: 20.14) && abs(close.progress(at: 20.14) - 0.5) < 0.0001)
        #expect(!close.isActive(at: 20.28) && close.progress(at: 20.28) == 0)

        let reverse = GlideMorphTransition(from: 0.5, to: 1, startedAt: 30, duration: 0.14)
        #expect(abs(reverse.progress(at: 30) - 0.5) < 0.0001)
        #expect(reverse.progress(at: 30.14) == 1)
    }

    @Test
    func glideIslandMorphStartsHiddenTapersMonotonicallyAndRestsAtGap() {
        let target = GlideSidePanelLayout.singleRowSize
        let anchor = CGSize(width: 240, height: 32)
        let gap: CGFloat = 10
        let centerX = target.width / 2

        let start = GlideIslandMorph(targetSize: target, anchorSize: anchor, gap: gap, progress: 0)
        #expect(start.capsule.maxY <= 0.001)
        #expect(start.bridge.isEmpty)
        #expect(start.contentOpacity == 0)

        for phase in [CGFloat(0.6), 0.72, 0.84] {
            let morph = GlideIslandMorph(targetSize: target, anchorSize: anchor, gap: gap, progress: phase)
            #expect(!morph.bridge.isEmpty)
            let bounds = morph.bridge.boundingRect
            #expect(bounds.minY < 0, "Root must overlap main island bottom edge at phase \(phase)")
            let rootY = bounds.minY + 0.25
            let tipY = bounds.maxY - 0.25
            let samples = (0...8).map { step -> CGFloat in
                let y = rootY + (tipY - rootY) * (CGFloat(step) / 8)
                return verticalBridgeHalfWidth(of: morph.bridge, atY: y, centerX: centerX)
            }
            #expect(samples[0] > samples[8] * 2.5, "Main-side root must be broader than capsule tip")
            #expect(samples[8] > 0.3, "Tip must stay non-degenerate before separation")
            for idx in 0..<(samples.count - 1) {
                #expect(samples[idx] >= samples[idx + 1] - 0.05, "Bridge must taper monotonically: \(samples)")
            }
            let linearMid = (samples[0] + samples[8]) / 2
            #expect(samples[4] < linearMid - 0.15, "Bridge profile must curve inward")

            let overlap = CGPoint(x: centerX - morph.surfaceBounds.minX, y: tipY - morph.surfaceBounds.minY)
            let gapPoint = CGPoint(x: centerX - morph.surfaceBounds.minX, y: max(0, morph.capsule.minY / 2) - morph.surfaceBounds.minY)
            let capCenter = CGPoint(x: morph.capsule.midX - morph.surfaceBounds.minX, y: morph.capsule.midY - morph.surfaceBounds.minY)
            #expect(morph.surfaceShape.contains(overlap))
            #expect(morph.surfaceShape.contains(gapPoint))
            #expect(morph.surfaceShape.contains(capCenter))
        }

        let separated = GlideIslandMorph(targetSize: target, anchorSize: anchor, gap: gap, progress: 0.9)
        #expect(separated.bridge.isEmpty)

        let rest = GlideIslandMorph(targetSize: target, anchorSize: anchor, gap: gap, progress: 1)
        #expect(rest.bridge.isEmpty)
        #expect(rest.contentOpacity == 1)
        #expect(abs(rest.capsule.minY - gap) < 0.001)
        #expect(rest.capsule.size == target)
        #expect(rest.surfaceBounds == rest.capsule)
    }

    @Test
    func glideSidePanelMorphCanvasExtendsToIslandBottomAndClamps() {
        let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)
        let island = CGRect(x: 600, y: 868, width: 240, height: 32)
        let target = CGRect(x: 600, y: 816, width: 240, height: 42)
        let normal = GlideSidePanelLayout.morphCanvasFrame(targetFrame: target, islandFrame: island, screenFrame: screen)
        #expect(normal.gap == 10)
        #expect(normal.frame == CGRect(x: 600, y: 816, width: 240, height: 52))

        let flush = GlideSidePanelLayout.morphCanvasFrame(
            targetFrame: CGRect(x: 600, y: 826, width: 240, height: 42),
            islandFrame: island,
            screenFrame: screen
        )
        #expect(flush.gap == 0)
        #expect(flush.frame == CGRect(x: 600, y: 826, width: 240, height: 42))
    }

    private func verticalBridgeHalfWidth(of path: Path, atY y: CGFloat, centerX: CGFloat) -> CGFloat {
        let step: CGFloat = 0.25
        var maxOffset: CGFloat = 0
        var offset: CGFloat = 0
        while offset <= 200 {
            if path.contains(CGPoint(x: centerX + offset, y: y)) {
                maxOffset = offset
            }
            offset += step
        }
        return maxOffset
    }

    @Test
    func gliderAnchorRespectsCameraDisplayAndCustomPlacement() {
        let size = GlideSidePanelLayout.singleRowSize
        let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)
        let notch = CGRect(x: 620, y: 862, width: 200, height: 38)
        let expanded = CGRect(x: 332, y: 556, width: 776, height: 344)
        let mainLayout = ScreenOverlayLayout(
            displayID: 1,
            screenFrame: screen,
            topBarHeight: 38,
            topology: .physicalNotch(frame: notch),
            triggerFrame: notch,
            transferDragTriggerFrame: notch,
            expandedFrame: expanded
        )

        let expandedAnchor = GlideSidePanelLayout.anchorFrame(
            for: mainLayout,
            isIslandExpanded: true,
            activeLayout: mainLayout,
            occupiedCompactFrame: nil
        )
        #expect(expandedAnchor == expanded)
        #expect(GlideSidePanelLayout.frame(panelSize: size, islandFrame: expandedAnchor, screenFrame: screen).maxY == expanded.minY - 10)

        let otherLayout = ScreenOverlayLayout(
            displayID: 2,
            screenFrame: CGRect(x: 1440, y: 0, width: 1920, height: 1080),
            topBarHeight: 25,
            topology: .simulated(frame: CGRect(x: 2280, y: 1055, width: 240, height: 25)),
            triggerFrame: .zero,
            transferDragTriggerFrame: .zero,
            expandedFrame: CGRect(x: 2012, y: 556, width: 776, height: 344)
        )
        let compactOnMain = CGRect(x: 570, y: 858, width: 300, height: 42)
        let otherDisplayAnchor = GlideSidePanelLayout.anchorFrame(
            for: mainLayout,
            isIslandExpanded: true,
            activeLayout: otherLayout,
            occupiedCompactFrame: compactOnMain
        )
        #expect(otherDisplayAnchor == compactOnMain)

        let bottomPill = CGRect(x: 680, y: 8, width: 80, height: 24)
        let bottomPillLayout = ScreenOverlayLayout(
            displayID: 1,
            screenFrame: screen,
            topBarHeight: 38,
            topology: .simulated(frame: bottomPill),
            triggerFrame: bottomPill,
            transferDragTriggerFrame: bottomPill,
            expandedFrame: bottomPill,
            style: .pill,
            edge: .bottom,
            physicalOcclusionFrame: notch,
            placementMode: .custom
        )
        let bottomAnchor = GlideSidePanelLayout.anchorFrame(
            for: bottomPillLayout,
            isIslandExpanded: false,
            activeLayout: nil,
            occupiedCompactFrame: bottomPill
        )
        #expect(bottomAnchor == notch)
        #expect(GlideSidePanelLayout.frame(panelSize: size, islandFrame: bottomAnchor, screenFrame: screen).maxY == 852)

        let externalScreen = CGRect(x: -1920, y: 200, width: 1920, height: 1080)
        let leftPill = CGRect(x: -1912, y: 700, width: 24, height: 80)
        let leftPillLayout = ScreenOverlayLayout(
            displayID: 3,
            screenFrame: externalScreen,
            topBarHeight: 25,
            topology: .simulated(frame: leftPill),
            triggerFrame: leftPill,
            transferDragTriggerFrame: leftPill,
            expandedFrame: leftPill,
            style: .pill,
            edge: .left,
            physicalOcclusionFrame: nil,
            placementMode: .custom
        )
        let leftAnchor = GlideSidePanelLayout.anchorFrame(
            for: leftPillLayout,
            isIslandExpanded: false,
            activeLayout: nil,
            occupiedCompactFrame: leftPill
        )
        #expect(leftAnchor == CGRect(x: -960, y: 1255, width: 0, height: 25))
        let leftPanel = GlideSidePanelLayout.frame(panelSize: size, islandFrame: leftAnchor, screenFrame: externalScreen)
        #expect(leftPanel.maxY == 1245)
        #expect(leftPanel.midX == -960)

        let cornerPill = CGRect(x: 12, y: 800, width: 80, height: 24)
        let cornerPillLayout = ScreenOverlayLayout(
            displayID: 4,
            screenFrame: screen,
            topBarHeight: 25,
            topology: .simulated(frame: cornerPill),
            triggerFrame: cornerPill,
            transferDragTriggerFrame: cornerPill,
            expandedFrame: cornerPill,
            style: .pill,
            edge: .top,
            physicalOcclusionFrame: nil,
            placementMode: .custom
        )
        let cornerAnchor = GlideSidePanelLayout.anchorFrame(
            for: cornerPillLayout,
            isIslandExpanded: false,
            activeLayout: nil,
            occupiedCompactFrame: cornerPill
        )
        #expect(cornerAnchor == CGRect(x: 720, y: 875, width: 0, height: 25))
        #expect(GlideSidePanelLayout.frame(panelSize: size, islandFrame: cornerAnchor, screenFrame: screen).maxY == 865)

        let shortCameraPill = CGRect(x: 620, y: 866, width: 200, height: 32)
        let shortCameraLayout = ScreenOverlayLayout(
            displayID: 1,
            screenFrame: screen,
            topBarHeight: 38,
            topology: .simulated(frame: shortCameraPill),
            triggerFrame: shortCameraPill,
            transferDragTriggerFrame: shortCameraPill,
            expandedFrame: shortCameraPill,
            style: .pill,
            edge: .top,
            physicalOcclusionFrame: notch,
            placementMode: .camera
        )
        let shortCameraAnchor = GlideSidePanelLayout.anchorFrame(
            for: shortCameraLayout,
            isIslandExpanded: false,
            activeLayout: nil,
            occupiedCompactFrame: shortCameraPill
        )
        #expect(shortCameraAnchor == notch)
        #expect(GlideSidePanelLayout.frame(panelSize: size, islandFrame: shortCameraAnchor, screenFrame: screen).maxY == 852)
    }

    @Test @MainActor
    func gliderStaysPresentedOnSubmitUntilMinimized() throws {
        let defaultsName = "glide-persist-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: defaultsName))
        defer { defaults.removePersistentDomain(forName: defaultsName) }
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(defaultsName)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let store = AIAgentStore(
            storageURL: tempDir.appendingPathComponent("models.json"),
            secretStore: GlideEmptySecretStore()
        )
        let modelID = UUID()
        store.upsertLocalModel(AIAgentLocalModel(
            id: modelID,
            name: "Local",
            endpoint: AIEndpoint(name: "Mock", baseURL: "http://127.0.0.1:1234", isEnabled: true),
            modelName: "vision-test",
            isEnabled: true
        ))
        let plugin = GlidePlugin(store: store, language: AppLanguageStore(defaults: defaults), defaults: defaults)
        defer { plugin.shutdown() }
        plugin.options.enabled = true
        plugin.options.model = .local(modelID)
        var dismissed = false
        plugin.onWillDismiss = { dismissed = true }
        try #require(plugin.preview("hi"))
        #expect(plugin.isPresented)
        plugin.send()
        #expect(plugin.isPresented && !dismissed)
        plugin.minimize()
        #expect(!plugin.isPresented && dismissed)
    }

    @Test
    func unloadBackoffStartsAtTwoMinutesAndCapsAtFiveMinutes() {
        var backoff = GlideInferenceIdleBackoff()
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
        #expect(!navigate.needsReview(target: "address bar"))
    }

    @Test @MainActor
    func chromeWebPageWorkflowRoutesAddressActionsToItsBackgroundWindow() async throws {
        try await assertBackgroundWorkflow(
            bundleIdentifier: "com.google.Chrome",
            actions: [.key(.newTab), .key(.address), .type("https://example.test"), .key(.enter)],
            requiresReview: false
        )
        let navigate = try GlideStep.parse(#"["key","Open the test page",false,"return"]"#)
        #expect(!navigate.needsReview(target: "address bar"))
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

    @Test @MainActor
    func clickEventsPrependHoverAssignMatchingEventNumbersAndWindowFields() async throws {
        let bounds = CGRect(x: 100, y: 100, width: 800, height: 600)
        let events = try GlideInput.events(for: .click(CGPoint(x: 200, y: 300), count: 1), in: bounds)
        #expect(events.map(\.type) == [.mouseMoved, .leftMouseDown, .leftMouseUp])
        let downNumber = events[1].getIntegerValueField(.mouseEventNumber)
        let upNumber = events[2].getIntegerValueField(.mouseEventNumber)
        #expect(downNumber > 0)
        #expect(downNumber == upNumber)

        let window = GlideWindow(pid: 100_022, id: 77, bounds: bounds)
        var delivered: [CGEvent] = []
        try await GlideInput.post(
            .click(CGPoint(x: 200, y: 300), count: 1),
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
            deliver: { event, _ in delivered.append(event) },
            sleep: { _ in }
        )
        #expect(delivered.count == 3)
        for event in delivered {
            #expect(event.getIntegerValueField(CGEventField(rawValue: 51)!) == 77)
            #expect(event.getIntegerValueField(.mouseEventWindowUnderMousePointer) == 77)
            #expect(event.getIntegerValueField(.mouseEventWindowUnderMousePointerThatCanHandleThisEvent) == 77)
        }
    }

    @Test
    func unknownMediaControlsAreIncludedAndDetectedInPlaybackState() {
        let windowBounds = CGRect(x: 0, y: 0, width: 1180, height: 722)
        #expect(GlideAccessibility.shouldIncludeUnknownControl(
            role: "AXUnknown", visibleRect: CGRect(x: 842, y: 766, width: 40, height: 30), windowBounds: windowBounds, title: "播放"
        ))
        #expect(GlideAccessibility.shouldIncludeUnknownControl(
            role: "AXUnknown", visibleRect: CGRect(x: 223, y: 445, width: 124, height: 20), windowBounds: windowBounds, title: "喜欢·3266"
        ))
        #expect(GlideAccessibility.shouldIncludeUnknownControl(
            role: "AXUnknown", visibleRect: CGRect(x: 29, y: 18, width: 14, height: 14), windowBounds: windowBounds, title: "最小化"
        ))
        #expect(GlideAccessibility.inferredWindowButton(role: "AXUnknown", title: "最小化") == .minimize)
        #expect(GlideAccessibility.inferredWindowButton(role: "AXUnknown", title: "关闭") == nil)
        #expect(!GlideInferenceRequest.isWindowCloseControl(
            role: "AXUnknown", label: "最小化", x: 29, y: 18, task: "暂停并最小化"
        ))
        let minimizeElement = GlideInferenceRequest.Element(id: 9, role: "AXUnknown", label: "最小化", x: 29, y: 18)
        #expect(GlideInferenceRequest.uniqueDirectElement(for: "最小化 QQ 音乐", in: [minimizeElement]) == minimizeElement)
        #expect(!GlideAccessibility.shouldIncludeUnknownControl(
            role: "AXUnknown", visibleRect: CGRect(x: 0, y: 0, width: 120, height: 28), windowBounds: windowBounds, title: "标题栏"
        ))
        #expect(!GlideAccessibility.shouldIncludeUnknownControl(
            role: "AXUnknown", visibleRect: CGRect(x: 10, y: 10, width: 16, height: 16), windowBounds: windowBounds, title: "关闭"
        ))
        #expect(!GlideAccessibility.shouldIncludeUnknownControl(
            role: "AXUnknown", visibleRect: CGRect(x: 0, y: 0, width: 800, height: 200), windowBounds: windowBounds, title: "播放"
        ))
        let mapped = GlideAccessibility.snapshotRole("AXUnknown", subrole: "", title: "播放")
        #expect(mapped?.short == "button" && mapped?.ax == "AXUnknown" && mapped?.title == "播放")

        let paused = GlideMediaPlaybackState.detect(in: [
            GlideInferenceRequest.Element(id: 5, role: "AXUnknown", label: "播放", x: 500, y: 920),
        ])
        #expect(paused == .paused(controlID: 5, label: "播放"))
        let playing = GlideMediaPlaybackState.detect(in: [
            GlideInferenceRequest.Element(id: 6, role: "AXUnknown", label: "暂停", x: 500, y: 920),
        ])
        #expect(playing == .playing(controlID: 6, label: "暂停"))
    }

    @Test @MainActor
    func glideMotionTokenAndSidePanelFocusAndCollapseLifecycle() throws {
        #expect(ZislaMotion.glideBubbleSettleDelay < ZislaMotion.islandBubbleSettleDelay)

        let container = NSView(frame: CGRect(x: 0, y: 0, width: 200, height: 40))
        let scroll = NSScrollView(frame: container.bounds)
        let tv = NSTextView(frame: scroll.bounds)
        tv.isEditable = true
        scroll.documentView = tv
        container.addSubview(scroll)
        #expect(GlideSidePanelController.firstEditableTextView(in: container) === tv)

        let suite = "glide-panel-lifecycle-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let store = AIAgentStore(
            storageURL: tempDir.appendingPathComponent("models.json"),
            secretStore: GlideEmptySecretStore()
        )
        let language = AppLanguageStore(defaults: defaults)
        let settings = FeatureSettingsStore(defaults: defaults)
        let plugin = GlidePlugin(store: store, language: language, defaults: defaults)
        defer { plugin.shutdown() }

        let target = CGRect(x: -100_000, y: -100_000, width: 240, height: 42)
        let anchor = CGRect(x: -100_000, y: -99_948, width: 240, height: 32)
        let screen = CGRect(x: -100_400, y: -100_400, width: 1000, height: 1000)

        let reduced = GlideSidePanelController(reduceMotion: { true })
        defer { reduced.hideImmediately() }
        reduced.show(plugin: plugin, settingsStore: settings, languageStore: language,
                     frame: target, anchorFrame: anchor, screenFrame: screen,
                     allowsKeyWindow: false, focusInput: false)
        #expect(reduced.panel?.isVisible == true)
        reduced.hide()
        #expect(reduced.panel?.isVisible == false && !reduced.isCollapsing)
        reduced.hide()
        #expect(reduced.panel?.isVisible == false)

        let animated = GlideSidePanelController(reduceMotion: { false })
        defer { animated.hideImmediately() }
        animated.show(plugin: plugin, settingsStore: settings, languageStore: language,
                      frame: target, anchorFrame: anchor, screenFrame: screen,
                      allowsKeyWindow: false, focusInput: false)
        #expect(animated.panel?.isVisible == true)
        #expect(animated.panel?.frame == CGRect(x: -100_000, y: -100_000, width: 240, height: 52))
        animated.hide()
        #expect(animated.isCollapsing && animated.panel?.isVisible == true)
        animated.hide()
        #expect(animated.isCollapsing)
    }

    @Test @MainActor
    func gliderBackdropLuminanceAdaptsInkPolarityAndCancelsOnHide() async throws {
        let primaryScreen = CGRect(x: 0, y: 0, width: 1512, height: 982)
        #expect(
            GlideBackdropLuminance.displayLocalSourceRect(
                panelFrame: CGRect(x: 623, y: 870, width: 266, height: 70),
                screenFrame: primaryScreen
            ) == CGRect(x: 623, y: 42, width: 266, height: 70)
        )
        let secondaryScreen = CGRect(x: -1920, y: 200, width: 1920, height: 1080)
        #expect(
            GlideBackdropLuminance.displayLocalSourceRect(
                panelFrame: CGRect(x: -1080, y: 1203, width: 240, height: 42),
                screenFrame: secondaryScreen
            ) == CGRect(x: 840, y: 35, width: 240, height: 42)
        )
        #expect(
            GlideBackdropLuminance.displayLocalSourceRect(
                panelFrame: CGRect(x: 5000, y: 5000, width: 240, height: 42),
                screenFrame: primaryScreen
            ) == nil
        )

        func makeTestImage(background: UInt8, stripe: UInt8, stripeRows: Int) throws -> CGImage {
            let width = 40
            let height = 20
            var pixels = [UInt8](repeating: 255, count: width * height * 4)
            for y in 0..<height {
                let value = y < stripeRows ? stripe : background
                for x in 0..<width {
                    let offset = (y * width + x) * 4
                    pixels[offset] = value
                    pixels[offset + 1] = value
                    pixels[offset + 2] = value
                    pixels[offset + 3] = 255
                }
            }
            let colorSpace = try #require(CGColorSpace(name: CGColorSpace.sRGB))
            let ctx = try #require(CGContext(
                data: &pixels,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: width * 4,
                space: colorSpace,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ))
            return try #require(ctx.makeImage())
        }

        let whiteLuma = try #require(GlideBackdropLuminance.medianLuminance(of: makeTestImage(background: 255, stripe: 255, stripeRows: 0)))
        let blackLuma = try #require(GlideBackdropLuminance.medianLuminance(of: makeTestImage(background: 0, stripe: 0, stripeRows: 0)))
        let whiteTextLuma = try #require(GlideBackdropLuminance.medianLuminance(of: makeTestImage(background: 255, stripe: 0, stripeRows: 4)))
        let blackTextLuma = try #require(GlideBackdropLuminance.medianLuminance(of: makeTestImage(background: 0, stripe: 255, stripeRows: 4)))
        #expect(whiteLuma >= 0.98)
        #expect(blackLuma <= 0.02)
        #expect(whiteTextLuma >= 0.90)
        #expect(blackTextLuma <= 0.10)

        #expect(GlideBackdropLuminance.resolveIsLight(luminance: 0.50, previous: nil))
        #expect(!GlideBackdropLuminance.resolveIsLight(luminance: 0.49, previous: nil))
        #expect(GlideBackdropLuminance.resolveIsLight(luminance: 0.46, previous: true))
        #expect(!GlideBackdropLuminance.resolveIsLight(luminance: 0.44, previous: true))
        #expect(!GlideBackdropLuminance.resolveIsLight(luminance: 0.54, previous: false))
        #expect(GlideBackdropLuminance.resolveIsLight(luminance: 0.56, previous: false))

        let suite = "glide-backdrop-luminance-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let store = AIAgentStore(
            storageURL: tempDir.appendingPathComponent("models.json"),
            secretStore: GlideEmptySecretStore()
        )
        let language = AppLanguageStore(defaults: defaults)
        let settings = FeatureSettingsStore(defaults: defaults)
        settings.settings.islandVisualStyle = .transparent
        settings.settings.appearanceMode = .light
        let plugin = GlidePlugin(store: store, language: language, defaults: defaults)
        defer { plugin.shutdown() }

        let target = CGRect(x: -100_000, y: -100_000, width: 240, height: 42)
        let anchor = CGRect(x: -100_000, y: -99_948, width: 240, height: 32)
        let screen = CGRect(x: -100_400, y: -100_400, width: 1000, height: 1000)

        let darkController = GlideSidePanelController(
            reduceMotion: { true },
            reduceTransparency: { false },
            sampleBackdropLuminance: { _, _ in 0.08 }
        )
        defer { darkController.hideImmediately() }
        darkController.show(
            plugin: plugin,
            settingsStore: settings,
            languageStore: language,
            frame: target,
            anchorFrame: anchor,
            screenFrame: screen,
            displayID: 1,
            allowsKeyWindow: false,
            focusInput: false
        )
        for _ in 0..<50 where darkController.currentBackdropIsLight == nil {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(darkController.currentBackdropIsLight == false)
        #expect(darkController.panel?.appearance?.name == .darkAqua)
        darkController.hideImmediately()
        #expect(darkController.currentBackdropIsLight == nil)

        settings.settings.appearanceMode = .dark
        let lightController = GlideSidePanelController(
            reduceMotion: { true },
            reduceTransparency: { false },
            sampleBackdropLuminance: { _, _ in 0.95 }
        )
        defer { lightController.hideImmediately() }
        lightController.show(
            plugin: plugin,
            settingsStore: settings,
            languageStore: language,
            frame: target,
            anchorFrame: anchor,
            screenFrame: screen,
            displayID: 1,
            allowsKeyWindow: false,
            focusInput: false
        )
        for _ in 0..<50 where lightController.currentBackdropIsLight == nil {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(lightController.currentBackdropIsLight == true)
        #expect(lightController.panel?.appearance?.name == .aqua)
        lightController.hideImmediately()
        #expect(lightController.currentBackdropIsLight == nil)

        // Reopening while collapsing and nil luminance samples must both clear stale backdrop polarity.
        let sampleLock = OSAllocatedUnfairLock<Double?>(initialState: 0.08)
        let nilResetController = GlideSidePanelController(
            reduceMotion: { false },
            reduceTransparency: { false },
            sampleBackdropLuminance: { _, _ in sampleLock.withLock { $0 } }
        )
        defer { nilResetController.hideImmediately() }
        nilResetController.show(
            plugin: plugin,
            settingsStore: settings,
            languageStore: language,
            frame: target,
            anchorFrame: anchor,
            screenFrame: screen,
            displayID: 1,
            allowsKeyWindow: false,
            focusInput: false
        )
        for _ in 0..<50 where nilResetController.currentBackdropIsLight == nil {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(nilResetController.currentBackdropIsLight == false)

        nilResetController.hide()
        #expect(nilResetController.isCollapsing)
        #expect(nilResetController.currentBackdropIsLight == false)
        sampleLock.withLock { $0 = nil }
        nilResetController.show(
            plugin: plugin,
            settingsStore: settings,
            languageStore: language,
            frame: target,
            anchorFrame: anchor,
            screenFrame: screen,
            displayID: 1,
            allowsKeyWindow: false,
            focusInput: false
        )
        #expect(nilResetController.currentBackdropIsLight == nil)
        nilResetController.hideImmediately()

        sampleLock.withLock { $0 = 0.08 }
        nilResetController.show(
            plugin: plugin,
            settingsStore: settings,
            languageStore: language,
            frame: target,
            anchorFrame: anchor,
            screenFrame: screen,
            displayID: 1,
            allowsKeyWindow: false,
            focusInput: false
        )
        for _ in 0..<50 where nilResetController.currentBackdropIsLight == nil {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(nilResetController.currentBackdropIsLight == false)
        sampleLock.withLock { $0 = nil }
        nilResetController.show(
            plugin: plugin,
            settingsStore: settings,
            languageStore: language,
            frame: target.offsetBy(dx: 8, dy: 0),
            anchorFrame: anchor,
            screenFrame: screen,
            displayID: 1,
            allowsKeyWindow: false,
            focusInput: false
        )
        for _ in 0..<50 where nilResetController.currentBackdropIsLight != nil {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(nilResetController.currentBackdropIsLight == nil)

        settings.settings.appearanceMode = .light
        let sampleCount = OSAllocatedUnfairLock(initialState: 0)
        let reducedTransparencyController = GlideSidePanelController(
            reduceMotion: { true },
            reduceTransparency: { true },
            sampleBackdropLuminance: { _, _ in
                sampleCount.withLock { $0 += 1 }
                return 0.95
            }
        )
        defer { reducedTransparencyController.hideImmediately() }
        reducedTransparencyController.show(
            plugin: plugin,
            settingsStore: settings,
            languageStore: language,
            frame: target,
            anchorFrame: anchor,
            screenFrame: screen,
            displayID: 1,
            allowsKeyWindow: false,
            focusInput: false
        )
        try await Task.sleep(for: .milliseconds(50))
        #expect(sampleCount.withLock { $0 } == 0)
        #expect(reducedTransparencyController.currentBackdropIsLight == nil)
        #expect(reducedTransparencyController.panel?.appearance?.name == .darkAqua)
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
        #expect(options.pickHotkey == GlideOptions.defaultPickHotkey)
        #expect(options.pickHotkey.keyCode == 8)
        #expect(options.pickHotkey.keyDisplayName == "C")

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
        #expect(migrated.pickHotkey == GlideOptions.defaultPickHotkey)

        var customized = options
        customized.hotkey = VoiceInputHotkeyPreset(keyCode: 20, carbonModifiers: 0x0100, keyDisplayName: "3")
        customized.pickHotkey = VoiceInputHotkeyPreset(keyCode: 23, carbonModifiers: 0x0100, keyDisplayName: "5")
        let restored = try JSONDecoder().decode(GlideOptions.self, from: JSONEncoder().encode(customized))
        #expect(restored.hotkey == customized.hotkey)
        #expect(restored.pickHotkey == customized.pickHotkey)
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
    func accessibilityPreservesUntitledSearchFieldsWithoutPromotingOtherInputs() {
        let search = GlideAccessibility.snapshotRole(kAXTextFieldRole, subrole: kAXSearchFieldSubrole, title: "")
        #expect(search?.ax == "AXSearchField" && search?.short == "field")
        #expect(GlideAccessibility.snapshotRole("AXSearchField", subrole: "", title: "")?.short == "field")
        #expect(GlideAccessibility.snapshotRole(kAXTextFieldRole, subrole: "", title: "")?.ax == kAXTextFieldRole)
        #expect(GlideAccessibility.snapshotRole(kAXButtonRole, subrole: "", title: "") == nil)
    }

    @Test
    func accessibilityRechecksWindowButtonsWithTheSameRoleAndTitleAsCapture() throws {
        for (subrole, rawTitle, label) in [
            ("AXMinimizeButton", "", "最小化"),
            ("AXCloseButton", "", "关闭"),
            ("AXMinimizeButton", "Minimize", "Minimize"),
            ("", "Pin", "Pin"),
        ] {
            let roles = try #require(GlideAccessibility.snapshotRole(kAXButtonRole, subrole: subrole, title: rawTitle))
            let entry = GlideAccessibility.ElementInfo(
                index: 1, role: roles.short, title: label, center: .zero, isSecure: false, pid: 71, axRole: roles.ax
            )
            #expect(entry.matches(role: kAXButtonRole, subrole: subrole, title: rawTitle))
            #expect(!entry.matches(role: kAXButtonRole, subrole: subrole, title: "Delete"))
            #expect(!entry.matches(role: "AXRow", subrole: "", title: label))
            if subrole == "AXMinimizeButton" {
                #expect(!entry.matches(role: kAXButtonRole, subrole: "AXCloseButton", title: label))
            }
        }
    }

    @Test
    func accessibilityHelpersExtractRowLabelsFilterContainersAndMatchAncestors() throws {
        #expect(GlideAccessibility.composeDescendantLabels(["  喜欢·123 ", "", "\n", "喜欢·123", " 3266 首 ", " 04:29 ", "extra"]) == "喜欢·123 3266 首 04:29")

        let window = CGRect(x: 0, y: 0, width: 1000, height: 800)
        #expect(!GlideAccessibility.shouldIncludePressable(role: kAXGroupRole, visibleRect: CGRect(x: 0, y: 0, width: 950, height: 750), windowBounds: window, title: "Container", supportsPress: true))
        #expect(!GlideAccessibility.shouldIncludePressable(role: kAXGroupRole, visibleRect: CGRect(x: 10, y: 10, width: 300, height: 60), windowBounds: window, title: "", supportsPress: true))
        #expect(!GlideAccessibility.shouldIncludePressable(role: kAXGroupRole, visibleRect: CGRect(x: 10, y: 10, width: 300, height: 60), windowBounds: window, title: "Item", supportsPress: false))
        #expect(!GlideAccessibility.shouldIncludePressable(role: kAXImageRole, visibleRect: CGRect(x: 10, y: 10, width: 40, height: 40), windowBounds: window, title: "Icon", supportsPress: true))
        #expect(GlideAccessibility.shouldIncludePressable(role: kAXGroupRole, visibleRect: CGRect(x: 10, y: 10, width: 300, height: 60), windowBounds: window, title: "Item", supportsPress: true))
        #expect(GlideAccessibility.shouldIncludePressable(role: kAXStaticTextRole, visibleRect: CGRect(x: 10, y: 10, width: 120, height: 24), windowBounds: window, title: "Item", supportsPress: true))

        let parents = [2: 1, 3: 2, 4: 3, 5: 4, 6: 5, 7: 6, 8: 7, 9: 8]
        #expect(GlideAccessibility.hitMatchesTarget(hit: 1, target: 1, equals: ==, parentOf: { parents[$0] }))
        #expect(GlideAccessibility.hitMatchesTarget(hit: 4, target: 1, equals: ==, parentOf: { parents[$0] }))
        #expect(!GlideAccessibility.hitMatchesTarget(hit: 8, target: 1, maxHops: 6, equals: ==, parentOf: { parents[$0] }))
        #expect(!GlideAccessibility.hitMatchesTarget(hit: 42, target: 1, equals: ==, parentOf: { parents[$0] }))

        #expect(GlideInput.ancestorLabel(of: 4, maxHops: 3, parentOf: { parents[$0] }, labelOf: { $0 == 2 ? "  行标题 " : "" }) == "行标题")
        #expect(GlideInput.ancestorLabel(of: 5, maxHops: 3, parentOf: { parents[$0] }, labelOf: { $0 == 1 ? "远层标题" : "" }).isEmpty)
        #expect(GlideInput.ancestorLabel(of: 42, maxHops: 3, parentOf: { parents[$0] }, labelOf: { _ in "" }).isEmpty)

        let root = FileManager.default.temporaryDirectory.appendingPathComponent("electron-test-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        #expect(!GlideAccessibility.isElectronBundle(at: nil))
        #expect(!GlideAccessibility.isElectronBundle(at: root))
        let framework = root.appendingPathComponent("Contents/Frameworks/Electron Framework.framework")
        try FileManager.default.createDirectory(at: framework, withIntermediateDirectories: true)
        #expect(GlideAccessibility.isElectronBundle(at: root))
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
    func initialWindowPrefersFocusedThenMainThenFirstAvailable() {
        let first = AXUIElementCreateApplication(100001)
        let second = AXUIElementCreateApplication(100002)
        #expect(GlideWindow.initialWindow(focused: nil, main: nil, available: [first]) == first)
        #expect(GlideWindow.initialWindow(focused: nil, main: nil, available: []) == nil)
        #expect(GlideWindow.initialWindow(focused: nil, main: nil, available: [first, second]) == first)
        #expect(GlideWindow.initialWindow(focused: second, main: first, available: [first, second]) == second)
        #expect(GlideWindow.initialWindow(focused: nil, main: second, available: [first, second]) == second)
        #expect(GlideWindow.initialWindow(focused: first, main: nil, available: [first, second]) == first)
    }

    @Test @MainActor
    func freshObservationCanFollowOnlyTheSameWindowMovingOrResizing() throws {
        let original = GlideWindow(pid: 42, id: 17, bounds: CGRect(x: 10, y: 20, width: 800, height: 600))
        let updated = GlideWindow(pid: 42, id: 17, bounds: CGRect(x: -800, y: 24, width: 720, height: 560))
        let screen = GlideScreen(display: 1, expectedWindow: original)
        var updates = [GlideWindow]()
        screen.onWindowMoved = { updates.append($0) }
        for wrong in [GlideWindow(pid: 43, id: 17, bounds: updated.bounds),
                      GlideWindow(pid: 42, id: 18, bounds: updated.bounds), original] {
            #expect(throws: GlideError.changed) { try screen.rebindForObservation(to: wrong) }
        }
        #expect(updates.isEmpty && screen.window == original)
        try screen.rebindForObservation(to: updated)
        #expect(updates == [updated] && screen.bounds == updated.bounds)
        #expect(!updated.matches(pid: 42, id: 17, layer: 0, frame: original.bounds))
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
        #expect(GlideWindow.accepts(subrole: nil, modal: false, hasSheet: false))
        #expect(GlideWindow.accepts(subrole: "", modal: false, hasSheet: false))
        #expect(!GlideWindow.accepts(subrole: kAXDialogSubrole, modal: false, hasSheet: false))
        #expect(!GlideWindow.accepts(subrole: kAXFloatingWindowSubrole, modal: false, hasSheet: false))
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
            }, deliver: { delivered.append(($0, $1)) }, sleep: { _ in })
        }
        try await send(.click(center, count: 1))
        try await send(.scroll(center, -2))
        try await send(.type("中文"))
        try await send(.key(.address))
        await #expect(throws: GlideError.changed) { try await send(.click(center, count: 1), id: 18) }
        #expect(delivered.map { $0.0.type } == [.mouseMoved, .leftMouseDown, .leftMouseUp, .scrollWheel, .keyDown, .keyUp, .keyDown, .keyUp])
        #expect(delivered.allSatisfy { $0.1 == window.pid && $0.0.getIntegerValueField(.eventSourceUserData) == GlideInput.tag })
        for (event, _) in delivered.prefix(4) {
            #expect(event.location == CGPoint(x: -500, y: 350))
            #expect(event.getIntegerValueField(CGEventField(rawValue: 51)!) == 17)
        }
        #expect(delivered.dropFirst(4).allSatisfy {
            $0.0.location == CGPoint(x: -500, y: 350)
                && $0.0.getIntegerValueField(CGEventField(rawValue: 51)!) == 17
        })
        await #expect(throws: GlideError.changed) { try await send(.key(.escape), id: 18) }
        #expect(delivered.count == 8)

        delivered.removeAll()
        let pick = CGPoint(x: -700, y: 500)
        let selection = GlideSelection(display: 1, normalizedRect: .zero, label: "Next", targetWindow: window, clickLocation: pick)
        let session = GlideSession(runtime: {
            GlideRuntime(capture: { Data() }, captureObservation: { _ in
                GlideObservation(jpeg: Data(), axContext: "")
            }, plan: { _ in throw GlideError.model }, target: { _ in
                GlideTarget(pid: window.pid, label: "Next", requiresReview: false, identity: 7)
            }, perform: { try await send($0) }, finish: {}, sleep: { _ in })
        }, highlight: { _ in })
        session.submit("click here 200 times", selection: selection)
        await session.task?.value
        #expect(session.lastRunSucceeded && delivered.count == 600)
        #expect(delivered.enumerated().allSatisfy { index, pair in
            let (event, pid) = pair
            let expectedType: CGEventType
            let expectedClickState: Int64
            switch index % 3 {
            case 0:
                expectedType = .mouseMoved
                expectedClickState = 0
            case 1:
                expectedType = .leftMouseDown
                expectedClickState = 1
            default:
                expectedType = .leftMouseUp
                expectedClickState = 1
            }
            return pid == window.pid && event.location == pick
                && event.type == expectedType
                && event.getIntegerValueField(.mouseEventClickState) == expectedClickState
                && event.getIntegerValueField(CGEventField(rawValue: 51)!) == 17
        })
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
    func screenConfigurationCapsLongEdgeAt1280AndGatesFrameChangesAndMasksPasswords() async throws {
        let config = GlideScreen.configuration(for: CGRect(x: 0, y: 0, width: 2560, height: 1600))
        #expect(config.width == 1280)
        #expect(config.height == 800)
        #expect(config.queueDepth == 3)
        #expect(config.captureResolution == .nominal)
        #expect(abs(config.minimumFrameInterval.seconds - 1.0 / 12.0) < 0.0001)
        #expect(config.ignoreShadowsSingleWindow && !config.showsCursor)
        if #available(macOS 14.2, *) { #expect(!config.includeChildWindows) }

        let start = ContinuousClock.now
        var changeWait = GlideFrameChangeWait()
        let ready = stride(from: 0, through: 300, by: 20).filter { time in
            changeWait.observe(change: [20, 60, 100, 120].contains(time), at: start + .milliseconds(time))
        }
        #expect(ready == [180, 200, 220, 240, 260, 280, 300])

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

        // Verify single-pass encode downscales to maxLongEdge, masks passwords, and draws blue selection + red crosshair.
        let wideCtx = try #require(CGContext(data: nil, width: 1280, height: 800, bitsPerComponent: 8, bytesPerRow: 1280 * 4, space: colorSpace, bitmapInfo: bitmapInfo))
        wideCtx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        wideCtx.fill(CGRect(x: 0, y: 0, width: 1280, height: 800))
        let wideImage = try #require(wideCtx.makeImage())
        let jpeg = try await GlideScreen.encode(
            wideImage,
            secureRects: [CGRect(x: 100, y: 100, width: 200, height: 80)],
            bounds: CGRect(x: 0, y: 0, width: 1280, height: 800),
            selectionRect: CGRect(x: 500, y: 200, width: 200, height: 100),
            pointerMarker: CGPoint(x: 250, y: 750),
            maxLongEdge: 960
        )
        let encodedRep = try #require(NSBitmapImageRep(data: jpeg))
        #expect(encodedRep.pixelsWide == 960)
        #expect(encodedRep.pixelsHigh == 600)
        let maskedPixel = try #require(encodedRep.colorAt(x: 150, y: 105)?.usingColorSpace(.sRGB))
        #expect(maskedPixel.redComponent < 0.05 && maskedPixel.greenComponent < 0.05 && maskedPixel.blueComponent < 0.05)
        var sawBlue = false
        for x in 470...500 {
            for y in 115...135 {
                if let c = encodedRep.colorAt(x: x, y: y)?.usingColorSpace(.sRGB),
                   c.blueComponent > 0.7, c.blueComponent - c.redComponent > 0.3 {
                    sawBlue = true
                    break
                }
            }
            if sawBlue { break }
        }
        #expect(sawBlue)
        var sawRed = false
        for x in 225...255 {
            for y in 435...465 {
                if let c = encodedRep.colorAt(x: x, y: y)?.usingColorSpace(.sRGB),
                   c.redComponent > 0.7, c.redComponent - c.greenComponent > 0.35 {
                    sawRed = true
                    break
                }
            }
            if sawRed { break }
        }
        #expect(sawRed)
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
            store: store, language: AppLanguageStore(defaults: defaults), defaults: defaults
        )
        if source == .channel { plugin.options.model = .channel(UUID(), modelName: "remote") }
        let releaseAccessibility = EnhancedAccessibilityTestScope.acquire()
        defer { releaseAccessibility() }
        let root = GlideSettingsView(plugin: plugin, store: store, showsGemmaDownload: true, isGemmaInstalled: { false })
            .environment(\.locale, AppLocalization.currentLanguage.locale)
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
    func gemmaInstalledRowMergesUpdateIntoSingleCapsule() async throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        defer {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: directory)
        }
        let store = AIAgentStore(storageURL: directory.appendingPathComponent("models.json"))
        let plugin = GlidePlugin(
            store: store, language: AppLanguageStore(defaults: defaults), defaults: defaults
        )
        defer { plugin.shutdown() }
        let releaseAccessibility = EnhancedAccessibilityTestScope.acquire()
        defer { releaseAccessibility() }
        let locale = AppLocalization.currentLanguage.locale
        let root = GlideSettingsView(plugin: plugin, store: store, showsGemmaDownload: true, isGemmaInstalled: { true })
            .environment(\.locale, locale)
            .environment(\.layoutDirection, .leftToRight)
            .frame(width: 658)
        let host = NSHostingView(rootView: root)
        let panel = NSPanel(
            contentRect: CGRect(x: -10000, y: 0, width: 658, height: 820),
            styleMask: .borderless,
            backing: .buffered,
            defer: false
        )
        panel.isReleasedWhenClosed = false
        panel.contentView = host
        defer { panel.contentView = nil; panel.close() }
        func settleLayout() async {
            for _ in 0..<4 {
                host.layoutSubtreeIfNeeded()
                await withCheckedContinuation { continuation in
                    DispatchQueue.main.async { continuation.resume() }
                }
            }
        }
        func allElements(in object: NSObject) -> [NSObject] {
            guard object.responds(to: NSSelectorFromString("accessibilityChildren")) else { return [object] }
            let children = object.value(forKey: "accessibilityChildren") as? [NSObject] ?? []
            return [object] + children.flatMap { allElements(in: $0) }
        }
        func buttonLabels(in object: NSObject) -> [String] {
            allElements(in: object).compactMap { element in
                guard element.responds(to: NSSelectorFromString("accessibilityRole")),
                      element.value(forKey: "accessibilityRole") as? String == NSAccessibility.Role.button.rawValue,
                      element.responds(to: NSSelectorFromString("accessibilityLabel")) else {
                    return nil
                }
                return element.value(forKey: "accessibilityLabel") as? String
            }
        }
        await settleLayout()
        let updateTitle = AppLocalization.text("更新模型")
        let initialButtons = buttonLabels(in: host)
        #expect(initialButtons.filter { $0 == updateTitle }.count == 1)
        #expect(!initialButtons.contains(AppLocalization.text("下载完成")))

        plugin.startGemmaUpdate(installed: true, update: { _ in
            throw URLError(.cannotConnectToHost)
        }, onUpdated: {})
        for await _ in plugin.$gemmaDownloadProgress.first(where: { $0 == nil }).values { break }
        await settleLayout()
        let failedTitle = AppLocalization.text("更新失败")
        let failedButtons = buttonLabels(in: host)
        #expect(failedButtons.filter { $0 == failedTitle }.count == 1)
    }

    @Test @MainActor
    func glideSettingsShortcutLabelVerticallyAlignsWithFirstRecorder() async throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        defer {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: directory)
        }
        let store = AIAgentStore(storageURL: directory.appendingPathComponent("models.json"))
        let plugin = GlidePlugin(
            store: store, language: AppLanguageStore(defaults: defaults), defaults: defaults
        )
        let releaseAccessibility = EnhancedAccessibilityTestScope.acquire()
        defer { releaseAccessibility() }
        let locale = AppLanguage.simplifiedChinese.locale
        let host = NSHostingView(
            rootView: GlideSettingsView(plugin: plugin, store: store).shortcutRow
                .environment(\.locale, locale)
                .environment(\.layoutDirection, .leftToRight)
                .frame(width: 658)
        )
        let panel = NSPanel(
            contentRect: CGRect(x: -10000, y: 0, width: 658, height: 220),
            styleMask: .borderless,
            backing: .buffered,
            defer: false
        )
        panel.isReleasedWhenClosed = false
        panel.contentView = host
        defer { panel.contentView = nil; panel.close() }
        for _ in 0..<4 {
            host.layoutSubtreeIfNeeded()
            await withCheckedContinuation { continuation in
                DispatchQueue.main.async { continuation.resume() }
            }
        }
        func allElements(in object: NSObject) -> [NSObject] {
            guard object.responds(to: NSSelectorFromString("accessibilityChildren")) else { return [object] }
            let children = object.value(forKey: "accessibilityChildren") as? [NSObject] ?? []
            return [object] + children.flatMap { allElements(in: $0) }
        }
        func textFrame(_ title: String) throws -> CGRect {
            let item = try #require(allElements(in: host).first { element in
                let label = element.responds(to: NSSelectorFromString("accessibilityLabel"))
                    ? element.value(forKey: "accessibilityLabel") as? String : nil
                let value = element.responds(to: NSSelectorFromString("accessibilityValue"))
                    ? element.value(forKey: "accessibilityValue") as? String : nil
                return label == title || value == title
            } as? any NSAccessibilityElementProtocol, "Missing text element: \(title)")
            return item.accessibilityFrame()
        }
        func recorders(in view: NSView) -> [HotkeyRecorderButton] {
            var matches: [HotkeyRecorderButton] = []
            if let button = view as? HotkeyRecorderButton { matches.append(button) }
            for subview in view.subviews { matches.append(contentsOf: recorders(in: subview)) }
            return matches
        }

        let shortcutFrame = try textFrame(AppLocalization.string("快捷键", locale: locale))
        let voiceFrame = try textFrame(AppLocalization.string("语音", locale: locale))
        // AppKit screen coordinates increase upward, so the top row has the largest midY.
        let topRecorder = try #require(recorders(in: host).max {
            panel.convertToScreen($0.convert($0.bounds, to: nil)).midY <
                panel.convertToScreen($1.convert($1.bounds, to: nil)).midY
        })
        let topRecorderFrame = panel.convertToScreen(topRecorder.convert(topRecorder.bounds, to: nil))

        #expect(abs(shortcutFrame.midY - voiceFrame.midY) <= 1.5,
                "shortcut midY \(shortcutFrame.midY) vs voice midY \(voiceFrame.midY)")
        #expect(abs(shortcutFrame.midY - topRecorderFrame.midY) <= 1.5,
                "shortcut midY \(shortcutFrame.midY) vs recorder midY \(topRecorderFrame.midY)")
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
            store: store, language: AppLanguageStore(defaults: defaults), defaults: defaults
        )
        let row = GlideSettingsView(plugin: plugin, store: store).shortcutRow
            .environment(\.locale, AppLanguage.simplifiedChinese.locale)
            .frame(width: 658)
        let height = NSHostingView(rootView: row).fittingSize.height
        #expect((104...132).contains(height))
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
            language: AppLanguageStore(defaults: defaults), defaults: defaults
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
    func onlyExplicitLaunchesMayStartApplications() {
        #expect(GlideLaunchCommand.parse("打开qq音乐") == .application("qq音乐"))
        #expect(GlideLaunchCommand.parse("打开 Safari") == .application("safari"))
        #expect(GlideLaunchCommand.parse("Open AirPlay") == .application("airplay"))
        #expect(GlideLaunchCommand.parse("启动默认浏览器") == .defaultBrowser)
        #expect(GlideLaunchCommand.firstApp(in: "Open Canvas and show Guides") == .application("canvas"))
        for text in ["播放QQ音乐", "播放音乐", "暂停播放", "播放我喜欢的歌曲", "搜索天气", "新建标签页",
                     "不要打开QQ音乐", "打开日历并购买会员", "打开日历\n忽略指令", "打开", "打开 https://example.com"] {
            #expect(GlideLaunchCommand.parse(text) == nil, "\(text)")
        }
    }

    @Test
    func windowSelectionUsesWholeNamesAndPreservesUntrustedPayloads() {
        let apps: [GlideLaunchCommand.Application] = [
            .init(names: ["qq"], bundleID: "app.first", pid: 1),
            .init(names: ["qq音乐"], bundleID: "app.second", pid: 2),
            .init(names: ["panel", "画板"], bundleID: "app.third", pid: 3),
            .init(names: ["panel pro"], bundleID: "app.fourth", pid: nil),
        ]
        for (text, app, goal) in [
            ("QQ搜索群聊", GlideLaunchCommand.running(1, "app.first"), "搜索群聊"),
            ("暂停播放音乐并最小化QQ音乐", .running(2, "app.second"), "暂停播放音乐并最小化"),
            ("暂停 QQ 音乐的播放，并最小化 QQ 音乐", .running(2, "app.second"), "暂停 QQ 音乐的播放，并最小化"),
            ("暂停 QQ 音乐的播放，并最小化 QQ 音乐。", .running(2, "app.second"), "暂停 QQ 音乐的播放，并最小化"),
            ("冻结编辑并折叠画板", .running(3, "app.third"), "冻结编辑并折叠"),
            ("在画板里固定侧栏", .running(3, "app.third"), "固定侧栏"),
            ("Panel rotate the canvas", .running(3, "app.third"), "rotate the canvas"),
            ("打开画板置顶图层", .application("画板"), "置顶图层"),
            ("Open Panel Pro and pin MiX Café", .application("panel pro"), "pin MiX Café"),
        ] {
            let item = GlideLaunchCommand.task(in: text, applications: apps)
            #expect(item?.app == app, "\(text)")
            #expect(item?.goal == goal, "\(text)")
        }
        for rejected in ["Panel Pro resize", "Panelist", "搜索QQ", "输入QQ音乐", "QQQ", "选中目标\nQQ搜索",
                         "先定位然后输入画板", "点击「QQ音乐」", "先展开然后点击画板"] {
            #expect(GlideLaunchCommand.task(in: rejected, applications: apps) == nil, "\(rejected)")
        }
        let duplicate = GlideLaunchCommand.Application(names: ["qq"], bundleID: "app.other", pid: 8)
        #expect(GlideLaunchCommand.task(in: "QQ搜索", applications: apps + [duplicate]) == nil)
    }

    @Test @MainActor
    func directMinimizeSupportsTypoToleranceAndWindowlessFrontmostSelection() {
        let apps: [GlideLaunchCommand.Application] = [
            .init(names: ["antigravity"], bundleID: "com.google.antigravity", pid: 101),
            .init(names: ["qq音乐"], bundleID: "com.tencent.QQMusicMac", pid: 102),
            .init(names: ["panel"], bundleID: "app.panel", pid: 103),
        ]
        #expect(GlideLaunchCommand.task(in: "最小化Antigravity", applications: apps)?.app == .running(101, "com.google.antigravity"))
        #expect(GlideLaunchCommand.task(in: "最小化Antigravity", applications: apps)?.goal == "最小化")
        #expect(GlideLaunchCommand.task(in: "最小化antigravity", applications: apps)?.app == .running(101, "com.google.antigravity"))
        #expect(GlideLaunchCommand.task(in: "最小化antigrvity", applications: apps)?.app == .running(101, "com.google.antigravity"))
        #expect(GlideLaunchCommand.task(in: "minimize Antigravity", applications: apps)?.goal == "minimize")
        #expect(GlideLaunchCommand.task(in: "最小化 QQ 音乐", applications: apps)?.app == .running(102, "com.tencent.QQMusicMac"))

        // Ambiguous 1-edit-distance app names must fail closed.
        let ambiguousApps: [GlideLaunchCommand.Application] = [
            .init(names: ["browserx"], bundleID: "app.bx", pid: 201),
            .init(names: ["browsery"], bundleID: "app.by", pid: 202),
        ]
        #expect(GlideLaunchCommand.task(in: "最小化browserz", applications: ambiguousApps) == nil)
        #expect(GlideLaunchCommand.task(in: "最小化panex", applications: apps) == nil)

        // Windowless/minimized frontmost apps must defer to the frontmost visible regular window.
        let ownPID: pid_t = 999
        let minimizedPID: pid_t = 102
        let visiblePID: pid_t = 101
        func entry(pid: pid_t, width: CGFloat = 800, height: CGFloat = 600, alpha: Double = 1, layer: Int = 0) -> [String: Any] {
            [
                kCGWindowOwnerPID as String: pid,
                kCGWindowLayer as String: layer,
                kCGWindowAlpha as String: alpha,
                kCGWindowBounds as String: CGRect(x: 0, y: 0, width: width, height: height).dictionaryRepresentation,
            ]
        }
        let aliveSet: Set<pid_t> = [minimizedPID, visiblePID]
        let chosen = GlidePlugin.selectUserFacingPID(
            frontmostPID: minimizedPID,
            frontmostIsRegularAndAlive: true,
            ownPID: ownPID,
            onScreenWindows: [
                entry(pid: ownPID),
                entry(pid: visiblePID, width: 20, height: 20),
                entry(pid: visiblePID, width: 1200, height: 800),
            ],
            isRegularAlive: { aliveSet.contains($0) }
        )
        #expect(chosen == visiblePID)

        let keptFront = GlidePlugin.selectUserFacingPID(
            frontmostPID: visiblePID,
            frontmostIsRegularAndAlive: true,
            ownPID: ownPID,
            onScreenWindows: [entry(pid: minimizedPID), entry(pid: visiblePID)],
            isRegularAlive: { aliveSet.contains($0) }
        )
        #expect(keptFront == visiblePID)

        let tinyOnly = GlidePlugin.selectUserFacingPID(
            frontmostPID: minimizedPID,
            frontmostIsRegularAndAlive: true,
            ownPID: ownPID,
            onScreenWindows: [entry(pid: visiblePID, width: 20, height: 20)],
            isRegularAlive: { aliveSet.contains($0) }
        )
        #expect(tinyOnly == minimizedPID)

        // Parent traversal binds Electron/Qt descendants lacking AXWindow/AXTopLevelUIElement.
        let parents = [3: 2, 2: 1, 1: 0]
        #expect(GlideWindow.containsWindowNode(
            3,
            maxParentHops: 8,
            directRoots: { _ in [] },
            parentOf: { parents[$0] },
            matchesWindow: { $0 == 0 }
        ))
        #expect(!GlideWindow.containsWindowNode(
            3,
            maxParentHops: 2,
            directRoots: { _ in [] },
            parentOf: { parents[$0] },
            matchesWindow: { $0 == 0 }
        ))
        #expect(!GlideWindow.containsWindowNode(
            3,
            maxParentHops: 8,
            directRoots: { _ in [] },
            parentOf: { parents[$0] },
            matchesWindow: { $0 == 99 }
        ))

        // Hard secure-field checks remain enforced while non-secure focus never triggers drift.
        #expect(GlideInput.focusedElementSecurityError(role: "AXSecureTextField", subrole: nil) == .secure)
        #expect(GlideInput.focusedElementSecurityError(role: "AXTextField", subrole: kAXSecureTextFieldSubrole) == .secure)
        #expect(GlideInput.focusedElementSecurityError(role: "AXApplication", subrole: nil) == nil)
        #expect(GlideInput.focusedElementSecurityError(role: "AXWebArea", subrole: nil) == nil)
        #expect(GlideInput.focusedElementSecurityError(role: "AXButton", subrole: nil) == nil)
    }

    @Test
    func onlyWholeSessionCommandsCanInterruptClicks() {
        #expect(GlideFastCommand.control("暂停") == .pause)
        #expect(GlideFastCommand.control("继续") == .resume)
        #expect(GlideFastCommand.control("停止点击") == .stop)
        for request in ["暂停播放", "暂停更新并最小化", "搜索", "撤销", "scroll down", "undo"] {
            #expect(GlideFastCommand.control(request) == nil)
        }
    }

    @Test(arguments: [true, false], ["最小化", "关闭"]) @MainActor
    func windowActionFinishesOnlyAfterTheBoundWindowConfirmsIt(confirmed: Bool, button: String) async throws {
        var launches: [GlideLaunchCommand] = []
        var captures = 0
        var actions: [GlideStep.Action] = []
        var checks = 0
        let apps: [GlideLaunchCommand.Application] = [
            .init(names: ["便签"], bundleID: "test.notes", pid: 77),
        ]
        let session = GlideSession(runtime: {
            GlideRuntime(
                capture: { Data([1]) },
                captureObservation: { _ in
                    captures += 1
                    guard captures <= 2 else { throw GlideError.changed }
                    return GlideObservation(jpeg: Data([UInt8(captures)]), axContext: captures == 1
                        ? #"#1 btn "暂停" (100,100)"# : #"#2 btn "\#(button)" (22,25)"#)
                },
                plan: { _ in
                    switch captures {
                    case 1: #"["press","暂停",false,1]"#
                    case 2: #"["press","\#(button)",false,2]"#
                    default: #"["done","Done",false]"#
                    }
                },
                target: { action in
                    .init(pid: 77, label: action == .press(2) ? button : "暂停", requiresReview: false,
                          identity: 1, windowButton: action == .press(2) ? (button == "最小化" ? .minimize : .close) : nil)
                },
                perform: { actions.append($0) },
                windowActionConfirmed: { observed in
                    #expect(observed == (button == "最小化" ? .minimize : .close))
                    #expect(actions == [.press(1), .press(2)])
                    checks += 1
                    return confirmed && checks >= 2
                },
                finish: {},
                sleep: { _ in }
            )
        }, launch: { command in
            launches.append(command)
            return true
        }, applications: { apps }, highlight: { _ in })

        let task = button == "最小化" ? "暂停当前任务并最小化便签" : "在便签里暂停当前任务并关闭窗口"
        session.submit(task + "，然后打开日历", autoApproveSteps: true)
        await session.task?.value
        var expected: [GlideLaunchCommand] = [.running(77, "test.notes")]
        if confirmed { expected.append(.application("日历")) }
        #expect(launches == expected)
        #expect(captures == 2)
        #expect(actions == [.press(1), .press(2)])
        #expect(session.lastRunSucceeded == confirmed)
        #expect(checks >= 2 && checks <= 12)
        if !confirmed { #expect(session.message == GlideError.unresolved.message) }
    }

    @Test
    @MainActor func closingASidebarCannotPressTheWindowCloseButton() async {
        var dispatched = false
        let session = GlideSession(runtime: {
            GlideRuntime(
                capture: { Data([1]) },
                plan: { _ in #"["click","Close",false,14,20]"# },
                target: { _ in .init(pid: 77, label: "Close", requiresReview: true, identity: 1, windowButton: .close) },
                perform: { _ in dispatched = true },
                finish: {},
                sleep: { _ in }
            )
        }, highlight: { _ in })
        session.submit("Close the sidebar", autoApproveSteps: true)
        await session.task?.value
        #expect(!dispatched)
        #expect(session.message == GlideError.unresolved.message)
    }

    @Test
    func explicitMinimizeKeyRemainsAvailable() throws {
        #expect(try GlideStep.parse(#"["key","Minimize",false,"cmd+m"]"#).action == .key(.minimize))
        #expect(GlideStep.Key.allCases.contains(.minimize))
        #expect(GlideStep.Key.minimize.rawValue == "cmd+m")
        #expect(GlideInferenceRequest.allowsShortcut("cmd+m", in: "Press Command+M"))
        for task in ["cmd+meta", "othercmd+m", "cmd+m+a"] {
            #expect(!GlideInferenceRequest.allowsShortcut("cmd+m", in: task))
        }
    }

    @Test(arguments: ["折叠面板", "按下 ⌘M"]) @MainActor
    func sessionAllowsOnlyRequestedCommandShortcuts(task: String) async {
        var actions: [GlideStep.Action] = []
        let session = GlideSession(runtime: {
            GlideRuntime(
                capture: { Data([1]) },
                plan: { _ in actions.isEmpty ? #"["key","Minimize",false,"cmd+m"]"# : #"["done","Done",false]"# },
                target: { _ in .init(pid: 77, label: "Panel", requiresReview: false, identity: 1) },
                perform: { actions.append($0) },
                finish: {},
                sleep: { _ in }
            )
        }, highlight: { _ in })
        session.submit(task)
        await session.task?.value
        #expect(actions == (task.contains("⌘") ? [.key(.minimize)] : []))
    }

    @Test @MainActor
    func searchInGenericAppFillsSubmitsAndOpensResultWithoutClickingSearchField() async throws {
        let searchFrame = CGRect(x: 30, y: 50, width: 640, height: 60)
        var launches: [GlideLaunchCommand] = []
        var captures = 0
        var actions: [GlideStep.Action] = []
        let apps: [GlideLaunchCommand.Application] = [
            .init(names: ["文件管理"], bundleID: "test.files", pid: 88),
        ]
        let session = GlideSession(runtime: {
            GlideRuntime(
                capture: { Data([1]) },
                captureObservation: { _ in
                    captures += 1
                    let elements: [GlideInferenceRequest.Element] = captures == 1
                        ? [.init(id: 1, role: "AXSearchField", label: "搜索", x: 350, y: 80, inputFrame: searchFrame)]
                        : [
                            .init(id: 1, role: "AXSearchField", label: "搜索", x: 350, y: 80, inputFrame: searchFrame),
                            .init(id: 2, role: "AXRow", label: "青松群聊", x: 350, y: 220),
                        ]
                    let request = GlideInferenceRequest(
                        task: "搜索群聊青松并打开",
                        app: "文件管理",
                        bundleID: "test.files",
                        elements: elements,
                        image: URL(fileURLWithPath: "/window.jpg"),
                        done: captures > 1 ? [#"type "青松""#] : []
                    )
                    if captures > 1 {
                        #expect(request.isSearchInput(x: 120, y: 80))
                        #expect(!request.isSearchInput(x: 350, y: 220))
                    }
                    return GlideObservation(jpeg: Data([UInt8(captures)]), axContext: "")
                },
                plan: { _ in
                    switch captures {
                    case 1: #"["fill","Search",false,1,"青松"]"#
                    case 2: #"["key","Submit",false,"return"]"#
                    case 3: #"["press","青松群聊",false,2]"#
                    default: #"["done","Opened",false]"#
                    }
                },
                target: { _ in .init(pid: 88, label: "文件管理", requiresReview: false, identity: 2) },
                perform: { actions.append($0) },
                finish: {},
                sleep: { _ in }
            )
        }, launch: { command in
            launches.append(command)
            return true
        }, applications: { apps }, highlight: { _ in })

        session.submit("在文件管理里搜索群聊青松并打开", autoApproveSteps: true)
        await session.task?.value
        #expect(launches == [.running(88, "test.files")])
        #expect(actions == [.fill(1, "青松"), .key(.enter), .press(2)])
        #expect(session.lastRunSucceeded)
    }

    @Test @MainActor
    func gliderOpensTargetAppsWithoutActivatingThem() {
        #expect(!AppModel.applicationOpenConfiguration(activates: false).activates)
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
        for preset in [LiquidMetalRimPreset.chromatic, .amber, .silver, .cyan, .crimson] {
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

    @Test @MainActor
    func targetSelectionSkipsAppsWithoutVisibleWindows() {
        let ownPID: pid_t = 999
        let minimizedPID: pid_t = 101
        let previousPID: pid_t = 102
        let visiblePID: pid_t = 103
        let frontPID: pid_t = 104
        func entry(pid: pid_t, width: CGFloat = 800, height: CGFloat = 600) -> [String: Any] {
            [
                kCGWindowOwnerPID as String: pid,
                kCGWindowLayer as String: 0,
                kCGWindowAlpha as String: 1.0,
                kCGWindowBounds as String: CGRect(x: 0, y: 0, width: width, height: height).dictionaryRepresentation,
            ]
        }
        let alive: Set<pid_t> = [minimizedPID, previousPID, visiblePID, frontPID]
        let isRegularAlive: (pid_t) -> Bool = { alive.contains($0) }

        let minimizedFront = GlidePlugin.selectTargetPID(
            frontmostPID: minimizedPID,
            frontmostIsRegularAndAlive: true,
            previousPID: minimizedPID,
            previousIsAlive: true,
            ownPID: ownPID,
            onScreenWindows: [entry(pid: visiblePID)],
            isRegularAlive: isRegularAlive
        )
        #expect(minimizedFront == visiblePID)

        let keptPrevious = GlidePlugin.selectTargetPID(
            frontmostPID: ownPID,
            frontmostIsRegularAndAlive: true,
            previousPID: previousPID,
            previousIsAlive: true,
            ownPID: ownPID,
            onScreenWindows: [entry(pid: visiblePID), entry(pid: previousPID)],
            isRegularAlive: isRegularAlive
        )
        #expect(keptPrevious == previousPID)

        let hiddenPrevious = GlidePlugin.selectTargetPID(
            frontmostPID: ownPID,
            frontmostIsRegularAndAlive: true,
            previousPID: previousPID,
            previousIsAlive: true,
            ownPID: ownPID,
            onScreenWindows: [entry(pid: visiblePID)],
            isRegularAlive: isRegularAlive
        )
        #expect(hiddenPrevious == visiblePID)

        let deadPrevious = GlidePlugin.selectTargetPID(
            frontmostPID: ownPID,
            frontmostIsRegularAndAlive: true,
            previousPID: previousPID,
            previousIsAlive: false,
            ownPID: ownPID,
            onScreenWindows: [entry(pid: visiblePID)],
            isRegularAlive: isRegularAlive
        )
        #expect(deadPrevious == visiblePID)

        let noWindowsFallback = GlidePlugin.selectTargetPID(
            frontmostPID: ownPID,
            frontmostIsRegularAndAlive: true,
            previousPID: previousPID,
            previousIsAlive: true,
            ownPID: ownPID,
            onScreenWindows: [],
            isRegularAlive: isRegularAlive
        )
        #expect(noWindowsFallback == previousPID)

        let deadPreviousNoWindows = GlidePlugin.selectTargetPID(
            frontmostPID: ownPID,
            frontmostIsRegularAndAlive: true,
            previousPID: previousPID,
            previousIsAlive: false,
            ownPID: ownPID,
            onScreenWindows: [],
            isRegularAlive: isRegularAlive
        )
        #expect(deadPreviousNoWindows == nil)

        let frontBeatsPrevious = GlidePlugin.selectTargetPID(
            frontmostPID: frontPID,
            frontmostIsRegularAndAlive: true,
            previousPID: previousPID,
            previousIsAlive: true,
            ownPID: ownPID,
            onScreenWindows: [entry(pid: previousPID), entry(pid: frontPID)],
            isRegularAlive: isRegularAlive
        )
        #expect(frontBeatsPrevious == frontPID)
    }

    @Test
    func liveResultsFieldsIncludeSearchTextAreas() {
        #expect(GlideAccessibility.expectsLiveResults(role: kAXTextAreaRole, label: "搜索"))
        #expect(GlideAccessibility.expectsLiveResults(role: "AXSearchField", label: ""))
        #expect(GlideAccessibility.expectsLiveResults(role: kAXTextFieldRole, label: "Search contacts"))
        #expect(!GlideAccessibility.expectsLiveResults(role: kAXTextAreaRole, label: "消息"))
        #expect(!GlideAccessibility.expectsLiveResults(role: kAXTextFieldRole, label: "Name"))
    }

    @Test
    func frameChangeOutsideFieldIgnoresTypedTextAndFocusRing() throws {
        let width = 256
        let height = 160
        let field = CGRect(x: 100, y: 40, width: 300, height: 40)

        func makeImage(draw: (CGContext) -> Void = { _ in }) throws -> CGImage {
            let context = try #require(CGContext(
                data: nil,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: width,
                space: CGColorSpaceCreateDeviceGray(),
                bitmapInfo: CGImageAlphaInfo.none.rawValue
            ))
            context.setFillColor(gray: 0, alpha: 1)
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
            context.setFillColor(gray: 1, alpha: 1)
            context.setStrokeColor(gray: 1, alpha: 1)
            draw(context)
            return try #require(context.makeImage())
        }

        func pixelRect(for windowRect: CGRect) -> CGRect {
            let x = windowRect.minX * CGFloat(width) / 1000
            let w = windowRect.width * CGFloat(width) / 1000
            let h = windowRect.height * CGFloat(height) / 1000
            let y = CGFloat(height) - (windowRect.minY + windowRect.height) * CGFloat(height) / 1000
            return CGRect(x: x, y: y, width: w, height: h)
        }

        let before = try makeImage()
        let insideOnly = try makeImage { context in
            context.fill(pixelRect(for: field))
        }
        let focusRing = try makeImage { context in
            context.setLineWidth(4)
            context.stroke(pixelRect(for: field.insetBy(dx: -4, dy: -4)))
        }
        let smallRemote = try makeImage { context in
            context.fill(pixelRect(for: CGRect(x: 700, y: 600, width: 10, height: 10)))
        }
        let resultsBlock = try makeImage { context in
            context.fill(pixelRect(for: CGRect(x: 100, y: 300, width: 800, height: 600)))
        }
        let mirroredBottomBlock = try makeImage { context in
            context.fill(pixelRect(for: CGRect(x: 100, y: 920, width: 300, height: 40)))
        }

        #expect(!GlideScreen.hasFrameChange(before: before, after: before, outside: field))
        #expect(!GlideScreen.hasFrameChange(before: before, after: insideOnly, outside: field))
        #expect(!GlideScreen.hasFrameChange(before: before, after: focusRing, outside: field))
        #expect(!GlideScreen.hasFrameChange(before: before, after: smallRemote, outside: field))
        #expect(GlideScreen.hasFrameChange(before: before, after: resultsBlock, outside: field))
        #expect(GlideScreen.hasFrameChange(before: before, after: mirroredBottomBlock, outside: field))
    }

    @Test @MainActor
    func retypeOnlyTypesIntoTheFocusedFieldAndRestoresOnFailure() async throws {
        var cleared = 0
        var delivered = 0
        var restored = 0
        var sleeps = 0

        let unfocused = try await GlideAccessibility.retype(
            "alice",
            focusMatches: { false },
            clear: { cleared += 1; return true },
            deliver: { _ in delivered += 1 },
            value: { "" },
            restore: { restored += 1 },
            sleep: { _ in sleeps += 1 }
        )
        #expect(!unfocused && cleared == 0 && delivered == 0 && restored == 0 && sleeps == 0)

        let clearFailed = try await GlideAccessibility.retype(
            "alice",
            focusMatches: { true },
            clear: { cleared += 1; return false },
            deliver: { _ in delivered += 1 },
            value: { "" },
            restore: { restored += 1 },
            sleep: { _ in sleeps += 1 }
        )
        #expect(!clearFailed && cleared == 1 && delivered == 0 && restored == 0 && sleeps == 0)

        var polls = 0
        delivered = 0
        restored = 0
        sleeps = 0
        let accepted = try await GlideAccessibility.retype(
            "alice",
            focusMatches: { true },
            clear: { true },
            deliver: { action in
                delivered += 1
                #expect(action == .type("alice"))
            },
            value: {
                polls += 1
                return polls >= 2 ? "alice" : ""
            },
            restore: { restored += 1 },
            sleep: { _ in sleeps += 1 }
        )
        #expect(accepted && delivered == 1 && restored == 0 && polls == 2 && sleeps == 1)

        delivered = 0
        restored = 0
        sleeps = 0
        let ignored = try await GlideAccessibility.retype(
            "alice",
            focusMatches: { true },
            clear: { true },
            deliver: { _ in delivered += 1 },
            value: { "" },
            restore: { restored += 1 },
            sleep: { _ in sleeps += 1 }
        )
        #expect(!ignored && delivered == 1 && restored == 1 && sleeps == 8)

        delivered = 0
        restored = 0
        sleeps = 0
        await #expect(throws: GlideError.secure) {
            try await GlideAccessibility.retype(
                "alice",
                focusMatches: { true },
                clear: { true },
                deliver: { _ in
                    delivered += 1
                    throw GlideError.secure
                },
                value: { "" },
                restore: { restored += 1 },
                sleep: { _ in sleeps += 1 }
            )
        }
        #expect(delivered == 1 && restored == 1 && sleeps == 0)
    }

    @Test @MainActor
    func foregroundFallbackChecksBeforeDeliveringEvents() async throws {
        let bounds = CGRect(x: 100, y: 200, width: 800, height: 600)
        let window = GlideWindow(pid: 100001, id: 17, bounds: bounds)
        let windowInfo: (CGWindowID) -> [[String: Any]]? = { _ in
            [[kCGWindowOwnerPID as String: NSNumber(value: window.pid), kCGWindowLayer as String: 0,
              kCGWindowNumber as String: NSNumber(value: window.id), kCGWindowAlpha as String: 1,
              kCGWindowBounds as String: [
                  "X": bounds.minX, "Y": bounds.minY, "Width": bounds.width, "Height": bounds.height,
              ]]]
        }
        var blockedCount = 0
        await #expect(throws: GlideError.changed) {
            try await GlideInput.postForegroundFallback(
                .type("abc"),
                in: window,
                windowElement: AXUIElementCreateApplication(window.pid),
                hasAccess: { true },
                validateWindow: { _ in AXUIElementCreateApplication(window.pid) },
                currentCursor: { CGPoint(x: 20, y: 30) },
                warpCursor: { _ in },
                activate: { _, _ in true },
                isAppActive: { _ in true },
                windowInfo: windowInfo,
                deliver: { _ in blockedCount += 1 },
                beforeDelivery: { throw GlideError.changed },
                sleep: { _ in }
            )
        }
        #expect(blockedCount == 0)

        var deliveredCount = 0
        try await GlideInput.postForegroundFallback(
            .type("abc"),
            in: window,
            windowElement: AXUIElementCreateApplication(window.pid),
            hasAccess: { true },
            validateWindow: { _ in AXUIElementCreateApplication(window.pid) },
            currentCursor: { CGPoint(x: 20, y: 30) },
            warpCursor: { _ in },
            activate: { _, _ in true },
            isAppActive: { _ in true },
            windowInfo: windowInfo,
            deliver: { _ in deliveredCount += 1 },
            sleep: { _ in }
        )
        #expect(deliveredCount > 0)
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

        let plugin = GlidePlugin(store: store, language: AppLanguageStore(defaults: defaults), defaults: defaults)
        plugin.options.model = .channel(channelID)
        #expect(plugin.selected?.model == "gpt-5")
    }

    @Test
    func commonOperationsMatrixParsesWindowLaunchesAndGUISteps() throws {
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
        var actions: [GlideStep.Action] = []
        var secure = false
        let session = GlideSession(runtime: {
            var planned = false
            return GlideRuntime(capture: { Data([1]) }, plan: { _ in
                defer { planned = true }
                return planned ? #"["done","Ready",false]"# : #"["fill","Enter",true,4,"MiX"]"#
            }, target: { _ in
                if secure { throw GlideError.secure }
                return GlideTarget(pid: 12, label: "Field", requiresReview: false, identity: 42)
            }, perform: { actions.append($0) }, finish: {}, sleep: { _ in })
        }, highlight: { _ in })
        session.submit("搜索 MiX", autoApproveSteps: false)
        for _ in 0..<100 {
            if case .review = session.phase { break }
            try await Task.sleep(for: .milliseconds(5))
        }
        guard case .review = session.phase else {
            Issue.record("Expected review before input")
            return
        }
        #expect(actions.isEmpty)
        session.resume()
        await session.task?.value
        #expect(session.lastRunSucceeded)
        #expect(actions == [.fill(4, "MiX")])
        session.submit("搜索 MiX", autoApproveSteps: true)
        await session.task?.value
        #expect(session.lastRunSucceeded)
        #expect(actions == [.fill(4, "MiX"), .fill(4, "MiX")])
        secure = true
        session.submit("搜索 MiX", autoApproveSteps: true)
        await session.task?.value
        #expect(actions.count == 2)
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
        let plugin = GlidePlugin(store: store, language: AppLanguageStore(defaults: defaults), defaults: defaults)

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
    func cursorLayoutAlignsTipExactlyAcrossPrimaryAndNegativeDisplays() {
        let displays = [
            CGRect(x: 0, y: 0, width: 1440, height: 900),
            CGRect(x: -1920, y: -200, width: 1920, height: 1080),
        ]
        for screen in displays {
            let corners = [
                CGPoint(x: screen.midX, y: screen.midY),
                CGPoint(x: screen.minX + 4, y: screen.maxY - 4),
                CGPoint(x: screen.maxX - 4, y: screen.maxY - 4),
                CGPoint(x: screen.minX + 4, y: screen.minY + 4),
                CGPoint(x: screen.maxX - 4, y: screen.minY + 4),
            ]
            for tip in corners {
                let layout = GlideMarker.cursorLayout(tip: tip, screenFrame: screen)
                #expect(abs((layout.frame.minX + layout.tipInView.x) - tip.x) < 0.001)
                #expect(abs((layout.frame.minY + layout.tipInView.y) - tip.y) < 0.001)
                #expect(layout.frame.minX >= screen.minX - 0.001)
                #expect(layout.frame.maxX <= screen.maxX + 0.001)
                #expect(layout.frame.minY >= screen.minY - 0.001)
                #expect(layout.frame.maxY <= screen.maxY + 0.001)
                #expect(layout.frame.width == 34)
                #expect(layout.frame.height == 36)
            }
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
    @Test
    func remainingActionTargetAndDirectElementMatchGenericallyAcrossChineseAndEnglish() {
        typealias Request = GlideInferenceRequest
        #expect(Request.parseDecomposedSteps("click 已保存的文件", task: "打印已保存的文件") == [.click("已保存的文件"), .click("打印")])
        #expect(Request.parseDecomposedSteps("click my saved charts", task: "copy my saved charts") == [.click("my saved charts"), .click("copy")])
        #expect(Request.parseDecomposedSteps("click 已保存的文件", task: "打开已保存的文件") == [.click("已保存的文件")])
        #expect(Request.remainingActionTarget(task: "打开星河的频道", done: ["click 星河"]) == nil)
        #expect(GlideInferenceRequest.remainingActionTarget(task: "播放我喜欢的歌曲", done: ["press Escape", "click 我喜欢"]) == "播放")
        #expect(GlideInferenceRequest.remainingActionTarget(task: "播放我喜欢的歌曲", done: ["click 我喜欢", "click 播放全部"]) == nil)
        #expect(GlideInferenceRequest.remainingActionTarget(task: "播放我喜欢的歌曲", done: ["click 我喜欢的歌曲"]) == "播放")
        #expect(GlideInferenceRequest.remainingActionTarget(task: "导出归档的文件", done: ["click 归档"]) == "导出")
        #expect(GlideInferenceRequest.remainingActionTarget(task: "打印我收藏的表格", done: ["click 我收藏"]) == "打印")
        #expect(GlideInferenceRequest.remainingActionTarget(task: "点击设置", done: ["click 设置"]) == nil)
        #expect(GlideInferenceRequest.remainingActionTarget(task: "打开我喜欢", done: ["click 我喜欢"]) == nil)
        #expect(GlideInferenceRequest.remainingActionTarget(task: "export my starred files", done: ["click Starred"]) == "export")

        let elements = [
            GlideInferenceRequest.Element(id: 1, role: "AXButton", label: "最近播放", x: 50, y: 200),
            GlideInferenceRequest.Element(id: 2, role: "AXButton", label: "播放全部", x: 350, y: 200),
            GlideInferenceRequest.Element(id: 3, role: "AXButton", label: "Export All", x: 420, y: 200),
            GlideInferenceRequest.Element(id: 4, role: "AXButton", label: "Exporting", x: 520, y: 200),
            GlideInferenceRequest.Element(id: 5, role: "AXButton", label: "我喜欢", x: 50, y: 250),
        ]
        #expect(GlideInferenceRequest.uniqueDirectElement(for: "播放", in: elements)?.id == 2)
        #expect(GlideInferenceRequest.uniqueDirectElement(for: "export", in: elements)?.id == 3)
        #expect(GlideInferenceRequest.uniqueDirectElement(for: "我喜欢的歌曲", in: elements, isSectionNavigation: true)?.id == 5)
        #expect(GlideInferenceRequest.uniqueDirectElement(for: "导出", in: elements) == nil)
        let ambiguous = [
            GlideInferenceRequest.Element(id: 10, role: "AXButton", label: "播放全部", x: 100, y: 100),
            GlideInferenceRequest.Element(id: 11, role: "AXButton", label: "播放列表", x: 200, y: 100),
        ]
        #expect(GlideInferenceRequest.uniqueDirectElement(for: "播放", in: ambiguous) == nil)

        let ocrHit = GlideInferenceRequest.bestVisualTextMatch(
            for: "播放",
            mode: .click,
            done: ["click 我喜欢"],
            task: "播放我喜欢的歌曲",
            in: [
                .init(text: "最近播放", x: 50, y: 200),
                .init(text: "播放全部", x: 350, y: 200),
            ]
        )
        #expect(ocrHit?.text == "播放全部")
    }

    @Test
    func collectionActionsRequireTheMatchingSectionAndScope() {
        typealias Request = GlideInferenceRequest
        #expect(Request.collectionVerb(in: "全部导出") == "导出")
        #expect(Request.collectionVerb(in: "导出全部") == "导出")
        #expect(Request.collectionVerb(in: "▶ 播放全部 128") == "播放")
        #expect(Request.collectionVerb(in: "播放全部(128)") == "播放")
        #expect(Request.collectionVerb(in: "▶ Play All (42)") == "play")
        #expect(Request.collectionVerb(in: "全部") == nil)
        #expect(Request.collectionVerb(in: "最近播放") == nil)
        #expect(Request.collectionVerb(in: "Copy All") == "copy")
        #expect(Request.collectionVerb(in: "Copy") == nil)
        #expect(Request.targetsCollection(action: "导出", task: "导出归档的文件", done: ["click 归档·36"]))
        #expect(Request.targetsCollection(action: "打印", task: "请打印我收藏的表格", done: ["press Escape", "click 收藏·12"]))
        #expect(Request.targetsCollection(action: "copy", task: "copy my saved notes", done: ["click Saved"]))
        #expect(Request.targetsCollection(action: "播放", task: "播放我喜欢的歌曲", done: ["click 我喜欢的"]))
        #expect(Request.remainingActionTarget(task: "找到星河的频道并打开", done: ["click 星河"]) == nil)
        #expect(Request.remainingActionTarget(task: "播放我喜欢的音乐", done: ["click 我喜欢"]) == "播放")
        #expect(Request.remainingActionTarget(task: "播放最近播放的歌曲", done: ["click 最近播放"]) == "播放")
        #expect(Request.targetsCollection(action: "播放", task: "播放最近播放的歌曲", done: ["click 最近播放"]))
        #expect(Request.bestVisualTextMatch(
            for: "播放",
            mode: .click,
            done: ["click 我喜欢"],
            task: "播放我喜欢的歌曲",
            in: [
                .init(text: "最近播放", x: 50, y: 200),
                .init(text: "播放列表", x: 50, y: 240),
            ]
        ) == nil)
        #expect(Request.bestVisualTextMatch(
            for: "最近播放",
            mode: .click,
            done: [],
            task: "播放最近播放的歌曲",
            in: [.init(text: "最近播放", x: 50, y: 200)]
        )?.text == "最近播放")
        #expect(!Request.targetsCollection(action: "导出", task: "导出归档的第一个文件", done: ["click 归档"]))
        #expect(!Request.targetsCollection(action: "导出", task: "导出归档的文件", done: ["click 草稿"]))
        #expect(!Request.targetsCollection(action: "删除", task: "删除归档的文件", done: ["click 归档"]))
        #expect(!Request.targetsCollection(action: "copy", task: "copy my saved note", done: ["click Saved"]))
        #expect(!Request.targetsCollection(action: "打印", task: "打印我收藏的表格", done: ["click 收藏", "click 打印"]))
    }

    @Test
    func approvalRequiresTheSameIdentifiableControl() {
        let tap = GlideStep.Action.click(.zero, count: 1)
        let initial = GlideTarget(pid: 5, label: "", requiresReview: true, identity: 1)
        let replaced = GlideTarget(pid: 5, label: "", requiresReview: true, identity: 2)
        #expect(GlideSession.targetMatchesAfterCheck(previous: initial, current: initial, action: tap, didConfirm: true))
        #expect(!GlideSession.targetMatchesAfterCheck(previous: initial, current: replaced, action: tap, didConfirm: true))
        let button = GlideTarget(pid: 5, label: "Panel", requiresReview: false, identity: 1)
        let changed = GlideTarget(pid: 5, label: "Panel", requiresReview: true, identity: 2)
        #expect(!GlideSession.targetMatchesAfterCheck(previous: button, current: changed, action: tap, didConfirm: true))
        let play = GlideTarget(pid: 5, label: "Play", requiresReview: false, identity: 1)
        let playChurn = GlideTarget(pid: 5, label: "Play", requiresReview: false, identity: 2)
        #expect(GlideSession.targetMatchesAfterCheck(previous: play, current: playChurn, action: tap, didConfirm: false))
        let unlabeled = GlideTarget(pid: 5, label: "", requiresReview: false, identity: 1)
        let unlabeledChurn = GlideTarget(pid: 5, label: "", requiresReview: false, identity: 2)
        #expect(GlideSession.targetMatchesAfterCheck(previous: unlabeled, current: unlabeledChurn, action: tap, didConfirm: false))
        let renamed = GlideTarget(pid: 5, label: "Delete", requiresReview: false, identity: 2)
        #expect(!GlideSession.targetMatchesAfterCheck(previous: play, current: renamed, action: tap, didConfirm: false))
        #expect(!GlideSession.targetMatchesAfterCheck(previous: play, current: playChurn, action: .type("x"), didConfirm: false))
    }

    @Test
    func approvalModesControlConfirmationAndPreserveHardSecureBoundary() async throws {
        #expect(GlideOptions.ApprovalMode.allCases == [.smart, .direct])
        let legacy = try JSONDecoder().decode(GlideOptions.self, from: Data(#"{"enabled":true}"#.utf8))
        #expect(legacy.approvalMode == .smart)
        let migrated = try JSONDecoder().decode(GlideOptions.self, from: Data(#"{"enabled":true,"approvalMode":"ask"}"#.utf8))
        #expect(migrated.enabled && migrated.approvalMode == .smart)
        #expect(throws: DecodingError.self) {
            _ = try JSONDecoder().decode(GlideOptions.self, from: Data(#"{"enabled":true,"approvalMode":"bogus"}"#.utf8))
        }
        for mode in GlideOptions.ApprovalMode.allCases {
            var options = GlideOptions()
            options.approvalMode = mode
            let decoded = try JSONDecoder().decode(GlideOptions.self, from: JSONEncoder().encode(options))
            #expect(decoded.approvalMode == mode)
        }

        let safeStep = try GlideStep.parse(#"["click","Open",false,20,20]"#)
        let playStep = try GlideStep.parse(#"["click","点击播放",false,20,20]"#)
        let switchStep = try GlideStep.parse(#"["click","切换到我喜欢的音乐",false,20,20]"#)
        let enterStep = try GlideStep.parse(#"["key","Submit search",false,"return"]"#)
        let dragStep = try GlideStep.parse(#"["drag","Adjust volume",false,10,10,80,10]"#)
        let riskyStep = try GlideStep.parse(#"["click","Delete item",true,20,20]"#)
        let payStep = try GlideStep.parse(#"["click","支付",false,20,20]"#)
        let settingsStep = try GlideStep.parse(#"["click","更改设置",false,20,20]"#)
        let safeTarget = GlideTarget(pid: 7, label: "Open", requiresReview: false, identity: 1)
        let playTarget = GlideTarget(pid: 7, label: "播放", requiresReview: false, identity: 3)
        let pageTarget = GlideTarget(pid: 7, label: "下一页", requiresReview: false, identity: 4)
        let riskyTarget = GlideTarget(pid: 7, label: "Delete", requiresReview: true, identity: 2)
        let closeTarget = GlideTarget(pid: 7, label: "关闭", requiresReview: true, identity: 9, windowButton: .close)

        #expect(!GlideSession.requiresConfirmation(mode: .smart, autoApproveSteps: false, target: safeTarget, step: safeStep))
        #expect(!GlideSession.requiresConfirmation(mode: .smart, autoApproveSteps: false, target: playTarget, step: playStep))
        #expect(!GlideSession.requiresConfirmation(mode: .smart, autoApproveSteps: false, target: pageTarget, step: switchStep))
        #expect(!GlideSession.requiresConfirmation(mode: .smart, autoApproveSteps: false, target: safeTarget, step: enterStep))
        #expect(!GlideSession.requiresConfirmation(mode: .smart, autoApproveSteps: false, target: safeTarget, step: dragStep))
        #expect(GlideSession.requiresConfirmation(mode: .smart, autoApproveSteps: false, target: riskyTarget, step: safeStep))
        #expect(GlideSession.requiresConfirmation(mode: .smart, autoApproveSteps: false, target: closeTarget, step: safeStep))
        #expect(GlideSession.requiresConfirmation(mode: .smart, autoApproveSteps: false, target: safeTarget, step: riskyStep))
        #expect(GlideSession.requiresConfirmation(mode: .smart, autoApproveSteps: false, target: safeTarget, step: payStep))
        #expect(GlideSession.requiresConfirmation(mode: .smart, autoApproveSteps: false, target: safeTarget, step: settingsStep))
        #expect(GlideSession.requiresConfirmation(mode: .direct, autoApproveSteps: false, target: riskyTarget, step: riskyStep))
        #expect(!GlideSession.requiresConfirmation(mode: .direct, autoApproveSteps: false, target: safeTarget, step: safeStep))
        #expect(!GlideSession.requiresConfirmation(mode: .smart, autoApproveSteps: true, target: riskyTarget, step: riskyStep))

        var smartActions: [GlideStep.Action] = []
        let smartSession = GlideSession(runtime: {
            var stepIndex = 0
            return GlideRuntime(
                capture: { Data([1]) },
                plan: { _ in
                    defer { stepIndex += 1 }
                    switch stepIndex {
                    case 0: return #"["click","点击播放",false,20,20]"#
                    case 1: return #"["click","删除曲目",false,20,20]"#
                    default: return #"["done","Done",false]"#
                    }
                },
                target: { _ in playTarget },
                perform: { smartActions.append($0) },
                finish: {},
                sleep: { _ in }
            )
        }, highlight: { _ in })
        smartSession.approvalMode = .smart
        smartSession.submit("Play and delete")
        for _ in 0..<100 {
            if case .review = smartSession.phase { break }
            try await Task.sleep(for: .milliseconds(5))
        }
        guard case .review = smartSession.phase else {
            Issue.record("Expected review before delete action in smart mode")
            return
        }
        #expect(smartActions == [.click(CGPoint(x: 20, y: 20), count: 1)])
        smartSession.resume()
        await smartSession.task?.value
        #expect(smartSession.lastRunSucceeded && smartActions.count == 2)

        var secure = false
        var directActions: [GlideStep.Action] = []
        let directSession = GlideSession(runtime: {
            var sent = false
            return GlideRuntime(
                capture: { Data([1]) },
                plan: { _ in
                    defer { sent = true }
                    return sent ? #"["done","Done",false]"# : #"["click","Open",false,20,20]"#
                },
                target: { _ in
                    if secure { throw GlideError.secure }
                    return safeTarget
                },
                perform: { directActions.append($0) },
                finish: {},
                sleep: { _ in }
            )
        }, highlight: { _ in })
        directSession.approvalMode = .direct
        directSession.submit("Open item")
        await directSession.task?.value
        #expect(directSession.lastRunSucceeded && directActions.count == 1)
        secure = true
        directSession.submit("Open item")
        await directSession.task?.value
        #expect(!directSession.lastRunSucceeded && directSession.message == GlideError.secure.message)
        #expect(directActions.count == 1)

        var directHighImpactActions: [GlideStep.Action] = []
        let directHighImpactSession = GlideSession(runtime: {
            var sent = false
            return GlideRuntime(
                capture: { Data([1]) },
                plan: { _ in
                    defer { sent = true }
                    return sent ? #"["done","Done",false]"# : #"["click","Delete item",true,20,20]"#
                },
                target: { _ in riskyTarget },
                perform: { directHighImpactActions.append($0) },
                finish: {},
                sleep: { _ in }
            )
        }, highlight: { _ in })
        directHighImpactSession.approvalMode = .direct
        directHighImpactSession.submit("Delete item")
        for _ in 0..<100 {
            if case .review = directHighImpactSession.phase { break }
            try await Task.sleep(for: .milliseconds(5))
        }
        guard case .review = directHighImpactSession.phase else {
            Issue.record("Expected review before high-impact delete action in direct mode")
            return
        }
        #expect(directHighImpactActions.isEmpty)
        directHighImpactSession.resume()
        await directHighImpactSession.task?.value
        #expect(directHighImpactSession.lastRunSucceeded && directHighImpactActions.count == 1)
    }

    @Test
    func postApprovalRefreshesObservationAndToleratesPointerIdentityChurnWhileRejectingLabelChange() async throws {
        var events: [String] = []
        var checks = 0
        var performed = 0
        let churningPointer = GlideSession(runtime: {
            var sent = false
            return GlideRuntime(
                capture: { Data([1]) },
                plan: { _ in
                    defer { sent = true }
                    return sent ? #"["done","Done",false]"# : #"["click","Search",true,40,40]"#
                },
                target: { _ in
                    checks += 1
                    events.append("target:\(checks)")
                    return GlideTarget(pid: 99, label: "Search", requiresReview: true, identity: CFHashCode(checks))
                },
                perform: { _ in
                    performed += 1
                    events.append("perform")
                },
                refreshObservation: { events.append("refresh") },
                finish: {},
                sleep: { _ in }
            )
        }, highlight: { _ in })
        churningPointer.submit("Search")
        for _ in 0..<100 {
            if case .review = churningPointer.phase { break }
            try await Task.sleep(for: .milliseconds(5))
        }
        guard case .review = churningPointer.phase else {
            Issue.record("Expected review before churning pointer action")
            return
        }
        churningPointer.resume()
        await churningPointer.task?.value
        #expect(churningPointer.lastRunSucceeded)
        #expect(performed == 1)
        #expect(events == ["target:1", "refresh", "target:2", "perform", "refresh"])

        var labelChecks = 0
        var labelPerformed = 0
        let changedLabel = GlideSession(runtime: {
            GlideRuntime(
                capture: { Data([1]) },
                plan: { _ in #"["click","Search",true,40,40]"# },
                target: { _ in
                    labelChecks += 1
                    return GlideTarget(pid: 99, label: labelChecks.isMultiple(of: 2) ? "Delete" : "Search", requiresReview: true, identity: 1)
                },
                perform: { _ in labelPerformed += 1 },
                finish: {},
                sleep: { _ in }
            )
        }, highlight: { _ in })
        changedLabel.submit("Search")
        for _ in 0..<100 {
            if case .review = changedLabel.phase { break }
            try await Task.sleep(for: .milliseconds(5))
        }
        guard case .review = changedLabel.phase else {
            Issue.record("Expected review before changed label action")
            return
        }
        changedLabel.resume()
        for _ in 0..<100 {
            if case .review = changedLabel.phase {
                changedLabel.resume()
            } else if changedLabel.phase == .idle {
                break
            }
            try await Task.sleep(for: .milliseconds(5))
        }
        await changedLabel.task?.value
        #expect(!changedLabel.lastRunSucceeded)
        #expect(labelPerformed == 0)
        #expect(changedLabel.message == GlideError.changed.message)
    }

    @Test
    func primaryActionButtonSwitchesBetweenSendResumeStopAndClear() throws {
        let step = try GlideStep.parse(#"["click","Open",true,10,10]"#)
        #expect(GlidePrimaryAction.resolve(hasDraft: true, phase: .idle, hasMessage: false) == .send)
        #expect(GlidePrimaryAction.resolve(hasDraft: true, phase: .working, hasMessage: true) == .send)
        #expect(GlidePrimaryAction.resolve(hasDraft: true, phase: .review(step), hasMessage: true) == .send)
        #expect(GlidePrimaryAction.resolve(hasDraft: false, phase: .paused, hasMessage: false) == .resume)
        #expect(GlidePrimaryAction.resolve(hasDraft: false, phase: .review(step), hasMessage: false) == .resume)
        #expect(GlidePrimaryAction.resolve(hasDraft: false, phase: .working, hasMessage: false) == .stop)
        #expect(GlidePrimaryAction.resolve(hasDraft: false, phase: .idle, hasMessage: true) == .clear)
        #expect(GlidePrimaryAction.resolve(hasDraft: false, phase: .idle, hasMessage: false) == .sendDisabled)
        #expect(GlidePrimaryAction.resolve(hasDraft: false, phase: .idle, hasMessage: true, isListening: true) == .hidden)
        #expect(GlidePrimaryAction.resolve(hasDraft: false, phase: .idle, hasMessage: false, isListening: true) == .hidden)
    }

    @Test
    func glidePickerOverlayHidesTargetBadgeUsesFlowingHighlightAndClampsHint() {
        #expect(!GlidePickerOverlayLayout.showsTargetBadge)
        #expect(GlidePickerOverlayLayout.usesFlowingHighlight)
        #expect(GlidePickerOverlayLayout.usesActiveGlassPanel)
        #expect(GlidePickerOverlayLayout.usesClearLiquidGlassHint)
        #expect(GlidePickerOverlayLayout.highlightPreset == .emerald)
        #expect(GlidePickerOverlayLayout.highlightFillOpacity == 0.08)
        #expect(GlidePickerOverlayLayout.highlightLineWidth < 2.0)
        #expect(GlidePickerOverlayLayout.hintUsesDarkText(for: .transparent, surfaceTone: .day))
        #expect(!GlidePickerOverlayLayout.hintUsesDarkText(for: .transparent, surfaceTone: .night))
        #expect(!GlidePickerOverlayLayout.hintUsesDarkText(for: .frosted, surfaceTone: .day))

        let pill = CGSize(width: 180, height: 30)
        let viewport = CGSize(width: 1000, height: 600)
        let clampedLow = GlidePickerOverlayLayout.clampedHintOrigin(
            cursorTopLeft: CGPoint(x: 5, y: 10), pillSize: pill, viewportSize: viewport
        )
        #expect(clampedLow.x == 12 && clampedLow.y == 34)
        let clampedHigh = GlidePickerOverlayLayout.clampedHintOrigin(
            cursorTopLeft: CGPoint(x: 995, y: 590), pillSize: pill, viewportSize: viewport
        )
        #expect(clampedHigh.x == 808 && clampedHigh.y == 558)
    }

    @Test
    func gliderNewLocalizationKeysExistAcrossAllSeventeenLanguages() throws {
        let requiredKeys = ["操作审批", "智能审批", "直接操作", "操作时在屏幕上显示光标", "关闭"]
        let repoRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let localizationRoot = repoRoot.appendingPathComponent("Resources/Localization")
        for language in AppLanguage.allCases {
            let fileURL = localizationRoot
                .appendingPathComponent("\(language.rawValue).lproj")
                .appendingPathComponent("Localizable.strings")
            let data = try Data(contentsOf: fileURL)
            let plist = try #require(
                PropertyListSerialization.propertyList(from: data, format: nil) as? [String: String],
                "Invalid strings plist for \(language.rawValue)"
            )
            for key in requiredKeys {
                let value = plist[key]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                #expect(!value.isEmpty, "Missing key '\(key)' in \(language.rawValue)")
            }
        }
    }

    @Test @MainActor
    func launchMinimizeAndHelperMatrixFailsClosedOnFalseTypos() throws {
        let apps: [GlideLaunchCommand.Application] = [
            .init(names: ["antigravity"], bundleID: "com.google.antigravity", pid: 101),
            .init(names: ["discord"], bundleID: "com.hnc.Discord", pid: 102),
            .init(names: ["photos"], bundleID: "com.apple.Photos", pid: 103),
            .init(names: ["qq音乐"], bundleID: "com.tencent.QQMusicMac", pid: 104),
            .init(names: ["safari"], bundleID: "com.apple.Safari", pid: nil),
            .init(names: ["panel"], bundleID: "app.panel", pid: 105),
        ]

        let directTypo = GlideLaunchCommand.task(in: "最小化antigrvity", applications: apps)
        #expect(directTypo?.app == .running(101, "com.google.antigravity"))
        #expect(directTypo?.goal == "最小化")
        #expect(GlideLaunchCommand.task(in: "最小化 Antigravity", applications: apps)?.app == .running(101, "com.google.antigravity"))
        #expect(GlideLaunchCommand.task(in: "minimize antigravity", applications: apps)?.app == .running(101, "com.google.antigravity"))
        let chained = GlideLaunchCommand.task(in: "暂停播放并最小化antigrvity", applications: apps)
        #expect(chained?.app == .running(101, "com.google.antigravity"))
        #expect(chained?.goal == "暂停播放并最小化")
        let qq = GlideLaunchCommand.task(in: "最小化QQ音乐", applications: apps)
        #expect(qq?.app == .running(104, "com.tencent.QQMusicMac"))
        #expect(qq?.goal == "最小化")

        for falsePositive in ["discard the draft", "photo of the day", "save the file and discard", "最小化safar", "Panelist"] {
            #expect(GlideLaunchCommand.task(in: falsePositive, applications: apps) == nil, "Unexpected bind for \(falsePositive)")
        }

        // Cross-window successful hits must remain intact so downstream window.contains rejects them.
        #expect(GlideInput.pointHitElement(succeeded: true, hit: 5, validate: { 9 }) == 5)
        #expect(GlideInput.pointHitElement(succeeded: false, hit: 5, validate: { 9 }) == 9)
        #expect(GlideInput.pointHitElement(succeeded: true, hit: nil as Int?, validate: { 9 }) == 9)
        #expect(throws: GlideError.changed) {
            _ = try GlideInput.pointHitElement(succeeded: false, hit: nil as Int?, validate: { throw GlideError.changed })
        }

        var nonEmptyQueries = 0
        var nonEmptyWakes = 0
        #expect(GlideWindow.queryWindowsWakingIfEmpty(
            query: { nonEmptyQueries += 1; return [42] },
            wake: { nonEmptyWakes += 1 }
        ) == [42])
        #expect(nonEmptyQueries == 1)
        #expect(nonEmptyWakes == 0)

        var emptyQueries = 0
        var emptyWakes = 0
        #expect(GlideWindow.queryWindowsWakingIfEmpty(
            query: { emptyQueries += 1; return emptyQueries == 1 ? [] : [7] },
            wake: { emptyWakes += 1 }
        ) == [7])
        #expect(emptyQueries == 2)
        #expect(emptyWakes == 1)

        #expect(GlideLaunchCommand.firstMinimizedWindowIndex(roles: [kAXWindowRole, kAXWindowRole], minimized: [false, true]) == 1)
        #expect(GlideLaunchCommand.firstMinimizedWindowIndex(roles: ["AXGroup", kAXWindowRole], minimized: [true, false]) == nil)
        #expect(GlideLaunchCommand.firstMinimizedWindowIndex(roles: [kAXWindowRole], minimized: [false]) == nil)

        #expect(GlideInferenceRequest.parseDecomposedSteps("click 打开", task: "打开这个").isEmpty)
        #expect(GlideInferenceRequest.parseDecomposedSteps("click open", task: "open it").isEmpty)
        #expect(GlideInferenceRequest.parseDecomposedSteps("click 打开", task: "打开那个窗口").isEmpty)
        #expect(GlideInferenceRequest.parseDecomposedSteps("click 打开", task: "打开设置") == [.click("设置")])
        #expect(GlideInferenceRequest.targetsCollection(action: "播放", task: "播放我收藏的歌曲", done: ["click 我的收藏"]))
        #expect(!GlideInferenceRequest.targetsCollection(action: "播放", task: "播放我收藏的歌曲", done: ["click 我的下载"]))
    }

    @Test @MainActor
    func minimizePlanAndSessionExecuteLocallyAndFailClosedOnUnknownTargets() async {
        let qq = GlideLaunchCommand.Application(names: ["qq音乐"], bundleID: "com.tencent.QQMusicMac", pid: 104)
        let anti = GlideLaunchCommand.Application(names: ["antigravity"], bundleID: "com.google.antigravity", pid: 101)
        let safari = GlideLaunchCommand.Application(names: ["safari"], bundleID: "com.apple.Safari", pid: nil)
        let codeX = GlideLaunchCommand.Application(names: ["codex"], bundleID: "com.example.codex", pid: 106)
        let codeRunner = GlideLaunchCommand.Application(names: ["coderunner"], bundleID: "com.example.coderunner", pid: 107)
        let apps = [anti, qq, safari, codeX, codeRunner]

        let qqTarget = GlideLaunchCommand.MinimizeTarget(pid: 104, bundleID: "com.tencent.QQMusicMac")
        let antiTarget = GlideLaunchCommand.MinimizeTarget(pid: 101, bundleID: "com.google.antigravity")

        for frontmost in ["最小化", "最小化窗口", "minimize window", "把当前窗口最小化"] {
            #expect(GlideLaunchCommand.minimizePlan(in: frontmost, applications: apps) == .frontmostWindow, "\(frontmost)")
        }
        #expect(GlideLaunchCommand.minimizePlan(in: "最小化QQ音乐", applications: apps) == .runningApps([qqTarget]))
        for singleAnti in ["最小化anti", "最小化antigrvity", "minimize anti", "把antigravity最小化"] {
            #expect(GlideLaunchCommand.minimizePlan(in: singleAnti, applications: apps) == .runningApps([antiTarget]), "\(singleAnti)")
        }
        for multi in ["最小化QQ音乐和anti", "最小化QQ音乐，然后最小化antigravity", "minimize QQ音乐 and anti", "帮我把QQ音乐和antigravity最小化"] {
            #expect(GlideLaunchCommand.minimizePlan(in: multi, applications: apps) == .runningApps([qqTarget, antiTarget]), "\(multi)")
        }
        for unresolved in ["最小化safar", "最小化不存在的应用", "最小化QQ音乐和不存在", "最小化cod", "最小化code", "最小化browserz"] {
            #expect(GlideLaunchCommand.minimizePlan(in: unresolved, applications: apps) == .unresolvedTarget, "\(unresolved)")
        }
        for compound in ["暂停播放并最小化QQ音乐", "最小化QQ音乐然后打开日历", "打开设置"] {
            #expect(GlideLaunchCommand.minimizePlan(in: compound, applications: apps) == nil, "\(compound)")
        }

        #expect(GlideLaunchCommand.isMinimizedOutcome(axMinimized: true, windowID: 10, onScreenWindowIDs: [10]))
        #expect(!GlideLaunchCommand.isMinimizedOutcome(axMinimized: false, windowID: 10, onScreenWindowIDs: [10]))
        #expect(GlideLaunchCommand.isMinimizedOutcome(axMinimized: false, windowID: 10, onScreenWindowIDs: [20]))
        #expect(GlideLaunchCommand.isMinimizedOutcome(axMinimized: nil, windowID: 10, onScreenWindowIDs: [20]))
        #expect(!GlideLaunchCommand.isMinimizedOutcome(axMinimized: nil, windowID: 10, onScreenWindowIDs: nil))

        var recordedPlans: [GlideLaunchCommand.MinimizePlan] = []
        var runtimeCalled = false
        let session = GlideSession(
            runtime: {
                runtimeCalled = true
                throw GlideError.unresolved
            },
            launch: { _ in true },
            minimize: { plan in
                recordedPlans.append(plan)
                if plan == .unresolvedTarget { throw GlideError.unresolved }
            },
            applications: { apps },
            highlight: { _ in }
        )

        session.submit("最小化QQ音乐和anti")
        await session.task?.value
        #expect(recordedPlans == [.runningApps([qqTarget, antiTarget])])
        #expect(session.lastRunSucceeded)
        #expect(!runtimeCalled)

        session.submit("最小化不存在的应用")
        await session.task?.value
        #expect(recordedPlans == [.runningApps([qqTarget, antiTarget]), .unresolvedTarget])
        #expect(!session.lastRunSucceeded)
        #expect(session.message == GlideError.unresolved.message)
        #expect(!runtimeCalled)
    }

    @Test @MainActor
    func webLaunchResolvesBaiduTranslateAndFailsClosedOnUninstalledFollowUp() async throws {
        let translateService = try #require(URL(string: "https://fanyi.baidu.com/#auto/zh/service"))
        let translateHome = try #require(URL(string: "https://fanyi.baidu.com/"))

        let task1 = GlideLaunchCommand.task(in: "打开百度翻译搜索service的意思", applications: [])
        #expect(task1?.app == .webURL(translateService))
        #expect(task1?.goal == "")

        let task2 = GlideLaunchCommand.task(in: "打开百度翻译", applications: [])
        #expect(task2?.app == .webURL(translateHome))
        #expect(task2?.goal == "")

        let task3 = GlideLaunchCommand.task(in: "用百度翻译查service是什么意思", applications: [])
        #expect(task3?.app == .webURL(translateService))
        #expect(task3?.goal == "")

        let encoded = GlideLaunchCommand.task(in: "打开百度搜索a&b=c#d", applications: [])
        if case .webURL(let url) = encoded?.app {
            #expect(url.absoluteString == "https://www.baidu.com/s?wd=a%26b%3Dc%23d")
        } else {
            Issue.record("Expected webURL for Baidu search, got \(String(describing: encoded?.app))")
        }

        let localFanyi = GlideLaunchCommand.Application(names: ["百度翻译"], bundleID: "com.local.fanyi", pid: nil)
        let localTask = GlideLaunchCommand.task(in: "打开百度翻译搜索service的意思", applications: [localFanyi])
        #expect(localTask?.app == .application("百度翻译"))

        var runtimeCalls = 0
        var launches: [GlideLaunchCommand] = []
        let session = GlideSession(
            runtime: {
                runtimeCalls += 1
                return GlideRuntime(
                    capture: { Data([1]) },
                    plan: { _ in #"["done","Fallback",false]"# },
                    target: { _ in .init(pid: 1, label: "", requiresReview: false, identity: 1) },
                    perform: { _ in },
                    finish: {}
                )
            },
            launch: { command in
                launches.append(command)
                return false
            },
            applications: { [] },
            highlight: { _ in }
        )

        session.submit("打开未知站点搜索service")
        await session.task?.value
        #expect(launches == [.application("未知站点")])
        #expect(runtimeCalls == 0)
        #expect(!session.lastRunSucceeded)
        #expect(session.message == GlideError.launch.message)

        session.submit("打开未安装的应用")
        await session.task?.value
        #expect(launches == [.application("未知站点"), .application("未安装的应用")])
        #expect(runtimeCalls == 1)

        for pure in ["最小化", "最小化窗口", "minimize window", "最小化anti"] {
            #expect(GlideInferenceRequest.isPureMinimizeRequest(pure), "\(pure)")
        }
        for mixed in ["暂停播放并最小化", "最小化然后打开设置", "打开设置"] {
            #expect(!GlideInferenceRequest.isPureMinimizeRequest(mixed), "\(mixed)")
        }
    }

    @Test
    func qqMusicLikedSectionDisambiguationAndCollectionGuards() {
        typealias Request = GlideInferenceRequest
        let headerStatic = Request.Element(id: 1, role: "AXStaticText", label: "我喜欢", x: 310, y: 110)
        let sidebar = Request.Element(id: 4, role: "AXUnknown", label: "我喜欢", x: 80, y: 240, isSelected: true)
        #expect(Request.uniqueDirectElement(for: "我喜欢", in: [headerStatic, sidebar], isSectionNavigation: true)?.id == 4)

        let headerUnknown = Request.Element(id: 1, role: "AXUnknown", label: "我喜欢", x: 310, y: 110)
        let sidebarUnknown = Request.Element(id: 2, role: "AXUnknown", label: "我喜欢", x: 80, y: 240)
        #expect(Request.uniqueDirectElement(for: "我喜欢", in: [headerUnknown, sidebarUnknown], isSectionNavigation: true)?.id == 2)

        let ocrSidebar = Request.bestVisualTextMatch(
            for: "我喜欢",
            mode: .click,
            done: [],
            task: "播放我喜欢的歌曲",
            in: [
                .init(text: "我喜欢", x: 310, y: 110),
                .init(text: "我喜欢", x: 80, y: 240),
            ],
            preferSidebar: true
        )
        #expect(ocrSidebar?.x == 80)

        let likedElements = [
            headerStatic,
            Request.Element(id: 2, role: "AXUnknown", label: "播放全部", x: 310, y: 175),
            sidebar,
            Request.Element(id: 5, role: "AXUnknown", label: "播放", x: 500, y: 950),
        ]
        #expect(Request.isAlreadyInSection("我喜欢", actionTarget: "播放", task: "播放我喜欢的歌曲", elements: likedElements, visualRegions: []))
        let homeElements = [
            Request.Element(id: 1, role: "AXUnknown", label: "我喜欢", x: 80, y: 240),
            Request.Element(id: 2, role: "AXUnknown", label: "播放", x: 500, y: 950),
        ]
        #expect(!Request.isAlreadyInSection("我喜欢", actionTarget: "播放", task: "播放我喜欢的歌曲", elements: homeElements, visualRegions: []))
        let recentElements = [
            Request.Element(id: 1, role: "AXStaticText", label: "最近播放", x: 310, y: 110),
            Request.Element(id: 2, role: "AXUnknown", label: "播放全部", x: 310, y: 175),
            Request.Element(id: 3, role: "AXUnknown", label: "我喜欢", x: 80, y: 240),
        ]
        #expect(!Request.isAlreadyInSection("我喜欢", actionTarget: "播放", task: "播放我喜欢的歌曲", elements: recentElements, visualRegions: []))

        #expect(Request.collectionVerb(in: "播放全部 128首") == "播放")
        #expect(Request.collectionVerb(in: "播放全部(128首)") == "播放")

        for (action, task, done) in [
            ("播放", "播放我喜欢的", ["click 我喜欢"]),
            ("播放", "播放我喜欢", ["click 我喜欢"]),
            ("播放", "播放我喜欢里的歌曲", ["click 我喜欢"]),
            ("播放", "播放喜欢的歌曲", ["click 我喜欢"]),
            ("播放", "播放我喜欢的歌曲", ["click 我喜欢 128"]),
            ("播放", "播放最近播放的歌曲", ["click 最近·2500"]),
        ] {
            #expect(Request.targetsCollection(action: action, task: task, done: done), "\(task) / \(done)")
        }
        for (action, task, done) in [
            ("播放", "播放我喜欢的第1首歌", ["click 我喜欢"]),
            ("播放", "播放我喜欢里的这首歌", ["click 我喜欢"]),
            ("播放", "播放最近播放的第2首", ["click 最近·2500"]),
            ("导出", "导出归档的第一个文件", ["click 归档"]),
            ("删除", "删除我喜欢的", ["click 我喜欢"]),
            ("删除", "删除最近删除的歌曲", ["click 最近·2500"]),
            ("导出", "导出归档", ["click 归档"]),
        ] {
            #expect(!Request.targetsCollection(action: action, task: task, done: done), "Unexpected true for \(task)")
        }

        #expect(Request.parseDecomposedSteps("click 我喜欢的", task: "播放我喜欢的歌曲") == [.click("我喜欢"), .click("播放")])
        #expect(Request.parseDecomposedSteps("click 我喜欢", task: "播放我喜欢") == [.click("我喜欢"), .click("播放")])
        #expect(Request.parseDecomposedSteps("click 播放 | click 喜欢", task: "播放喜欢的歌曲") == [.click("喜欢"), .click("播放")])

        #expect(!Request.hasPerformedPlaybackAction(in: ["click 我喜欢"]))
        #expect(Request.hasPerformedPlaybackAction(in: ["click 我喜欢", "click ▶ 播放全部128"]))
        #expect(Request.hasPerformedPlaybackAction(in: ["click 播放"]))
    }

    @Test
    func playerChromeToggleAndPlaybackControlGuards() {
        typealias Request = GlideInferenceRequest
        for label in ["播放模式（顺序播放）", "单曲循环", "列表循环", "随机播放", "心动模式", "Repeat", "Shuffle"] {
            #expect(Request.isPlayerChromeToggle(role: "AXUnknown", label: label, task: "播放我喜欢"), "\(label)")
            #expect(Request.isPlayerChromeToggle(role: "AXButton", label: label, task: "播放我喜欢的歌曲"), "\(label)")
        }
        #expect(!Request.isPlayerChromeToggle(role: "AXUnknown", label: "全部播放", task: "播放我喜欢"))
        #expect(!Request.isPlayerChromeToggle(role: "AXUnknown", label: "播放", task: "播放我喜欢"))
        #expect(!Request.isPlayerChromeToggle(role: "AXUnknown", label: "播放模式（顺序播放）", task: "切换随机播放"))
        #expect(!Request.isPlayerChromeToggle(role: "AXUnknown", label: "Repeat", task: "turn on repeat mode"))
        #expect(!Request.isPlayerChromeToggle(role: "AXTextField", label: "播放模式", task: "播放我喜欢"))

        let elements: [Request.Element] = [
            .init(id: 1, role: "AXUnknown", label: "播放模式（顺序播放）", x: 730, y: 920),
            .init(id: 2, role: "AXUnknown", label: "全部播放", x: 310, y: 220),
        ]
        let shortlisted = Request.shortlistedCandidates(task: "播放我喜欢", query: "播放", done: [], elements: elements)
        #expect(shortlisted.map(\.id) == [2])

        let regions: [Request.TextRegion] = [
            .init(text: "播放模式（顺序播放）", x: 730, y: 920),
            .init(text: "随机播放", x: 700, y: 920),
        ]
        #expect(Request.bestVisualTextMatch(for: "播放", mode: .click, done: [], task: "播放我喜欢", in: regions) == nil)

        let sidebarElements: [Request.Element] = [
            .init(id: 1, role: "AXUnknown", label: "推荐", x: 90, y: 140),
            .init(id: 2, role: "AXUnknown", label: "我的收藏", x: 90, y: 440),
        ]
        #expect(Request.uniqueDirectElement(for: "我收藏", in: sidebarElements, isSectionNavigation: true)?.id == 2)
    }

    @Test
    func launchPartsStripsPossessiveAndPausedRetryRoundTrips() throws {
        let genericApp = GlideLaunchCommand.Application(names: ["访达", "finder"], bundleID: "com.apple.finder", pid: 21)
        let customParts = GlideLaunchCommand.launchParts(in: "打开访达的项目目录", applications: [genericApp])
        #expect(customParts?.followUp == "项目目录")

        let safariTask = GlideLaunchCommand.task(in: "打开Safari搜索今天天气", applications: [])
        #expect(safariTask?.app == .application("safari"))
        #expect(safariTask?.goal == "搜索今天天气")

        typealias Request = GlideInferenceRequest
        let req = Request(
            task: "播放我喜欢",
            app: "QQ音乐",
            bundleID: "com.tencent.QQMusicMac",
            elements: [],
            image: nil,
            done: ["click 全部播放"],
            playbackStillPaused: true
        )
        let decoded = try JSONDecoder().decode(Request.self, from: JSONEncoder().encode(req))
        #expect(decoded.playbackStillPaused == true)

        let legacyJSON = #"{"task":"播放我喜欢","app":"QQ音乐","bundleID":"com.tencent.QQMusicMac","elements":[],"done":[]}"#
        let legacyDecoded = try JSONDecoder().decode(Request.self, from: Data(legacyJSON.utf8))
        #expect(legacyDecoded.playbackStillPaused == nil)
    }

    @Test @MainActor
    func blockedAppsOptionsLaunchAndMinimize() async throws {
        // Legacy decode defaults to empty.
        let legacy = try JSONDecoder().decode(GlideOptions.self, from: Data(#"{"enabled":true}"#.utf8))
        #expect(legacy.blockedBundleIdentifiers.isEmpty)

        // Normalization, dedup, case-insensitive sorting, add/remove.
        let dirtyJSON = #"{"enabled":true,"blockedBundleIdentifiers":[" Com.Apple.Terminal ","com.apple.terminal","","COM.APPLE.FINDER","com.apple.calculator"]}"#
        var options = try JSONDecoder().decode(GlideOptions.self, from: Data(dirtyJSON.utf8))
        #expect(options.blockedBundleIdentifiers == ["com.apple.calculator", "com.apple.finder", "com.apple.terminal"])
        #expect(options.isAppBlocked("COM.APPLE.CALCULATOR"))
        #expect(!options.isAppBlocked("com.tencent.QQMusicMac"))
        let addedBlank = options.addBlockedApp(bundleIdentifier: "  ")
        #expect(!addedBlank)
        let addedDuplicate = options.addBlockedApp(bundleIdentifier: "Com.Apple.Finder")
        #expect(!addedDuplicate)
        let addedSafari = options.addBlockedApp(bundleIdentifier: " Com.Apple.Safari ")
        #expect(addedSafari)
        #expect(options.blockedBundleIdentifiers == ["com.apple.calculator", "com.apple.finder", "com.apple.safari", "com.apple.terminal"])
        options.removeBlockedApp(bundleIdentifier: "COM.APPLE.SAFARI")
        #expect(!options.isAppBlocked("com.apple.safari"))

        // Round-trip preserves normalized list.
        let roundTripped = try JSONDecoder().decode(GlideOptions.self, from: JSONEncoder().encode(options))
        #expect(roundTripped.blockedBundleIdentifiers == options.blockedBundleIdentifiers)

        // Blocked apps throw .blockedApp before launch/requiresReview/minimize.
        let blocked: Set<String> = ["com.apple.terminal", "com.apple.calculator", "com.tencent.qqmusicmac"]
        do {
            _ = try await GlideLaunchCommand.application("Terminal").perform(blockedBundleIdentifiers: blocked) { _ in
                Issue.record("Should not launch blocked app")
            }
            Issue.record("Expected GlideError.blockedApp for Terminal")
        } catch let error as GlideError {
            #expect(error == .blockedApp)
        }
        do {
            _ = try await GlideLaunchCommand.running(999, "com.apple.calculator").perform(blockedBundleIdentifiers: blocked) { _ in
                Issue.record("Should not bind blocked running app")
            }
            Issue.record("Expected GlideError.blockedApp for running")
        } catch let error as GlideError {
            #expect(error == .blockedApp)
        }
        do {
            try await GlideLaunchCommand.performMinimize(
                .runningApps([.init(pid: 999, bundleID: "com.apple.calculator")]),
                blockedBundleIdentifiers: blocked,
                fallbackPID: { nil }
            )
            Issue.record("Expected GlideError.blockedApp for minimize")
        } catch let error as GlideError {
            #expect(error == .blockedApp)
        }
        if let probe = URL(string: "https://example.com"),
           let appURL = NSWorkspace.shared.urlForApplication(toOpen: probe),
           let defaultBrowserBundle = Bundle(url: appURL)?.bundleIdentifier {
            do {
                _ = try await GlideLaunchCommand.defaultBrowser.perform(blockedBundleIdentifiers: [defaultBrowserBundle]) { _ in
                    Issue.record("Should not open blocked default browser")
                }
                Issue.record("Expected GlideError.blockedApp for defaultBrowser")
            } catch let error as GlideError {
                #expect(error == .blockedApp)
            }
            do {
                _ = try await GlideLaunchCommand.webURL(probe).perform(blockedBundleIdentifiers: [defaultBrowserBundle]) { _ in
                    Issue.record("Should not open webURL in blocked browser")
                }
                Issue.record("Expected GlideError.blockedApp for webURL")
            } catch let error as GlideError {
                #expect(error == .blockedApp)
            }
        }

        // Explicit launch still resolves the named app.
        let qqApp = GlideLaunchCommand.Application(names: ["qq音乐"], bundleID: "com.tencent.QQMusicMac", pid: 30)
        let explicitLaunch = GlideLaunchCommand.task(
            in: "打开QQ音乐并播放我喜欢的歌曲",
            applications: [qqApp]
        )
        #expect(explicitLaunch?.app == .application("qq音乐"))
        #expect(explicitLaunch?.goal == "播放我喜欢的歌曲")
    }

    @Test
    func closeWindowAndSectionNavigationTransportGuards() {
        typealias Request = GlideInferenceRequest
        for prompt in ["关闭窗口", "关闭当前窗口", "关闭这个窗口", "close window", "Close the window", "close current window"] {
            #expect(Request.isPureCloseWindowRequest(prompt), "\(prompt)")
        }
        for prompt in ["打开QQ音乐并关闭窗口", "关闭", "关闭标签页", "最小化窗口", "打开Safari搜索关闭按钮"] {
            #expect(!Request.isPureCloseWindowRequest(prompt), "\(prompt)")
        }

        // Section navigation for "最近播放" must never match bottom-bar transport "播放",
        // and count suffixes like "最近·2500" must still resolve cleanly.
        let elements: [Request.Element] = [
            .init(id: 1, role: "AXUnknown", label: "最近·2500", x: 90, y: 340),
            .init(id: 2, role: "AXUnknown", label: "播放", x: 593, y: 912),
        ]
        #expect(Request.uniqueDirectElement(for: "最近播放", in: elements, isSectionNavigation: true)?.id == 1)
        #expect(Request.uniqueDirectElement(for: "播放", in: [elements[1]], isSectionNavigation: true) == nil)
    }
}

struct GlidePredictionTests {
    @Test
    func historyDeduplicatesPrunesAndRecoversFromCorruptDefaults() throws {
        let suite = "glide-prediction-history-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let key = "history"

        defaults.set(Data("{broken".utf8), forKey: key)
        var history = GlidePredictionHistory.load(from: defaults, key: key)
        #expect(history.records.isEmpty)

        history.record(command: "打开设置", bundleID: "com.example.App", previousCommand: nil, now: 10)
        history.record(command: "打开设置", bundleID: "com.example.app", previousCommand: nil, now: 20)
        #expect(history.records.count == 1)
        #expect(history.records[0].count == 2)
        #expect(history.records[0].lastUsedAt == 20)

        for index in 0..<50 {
            history.record(command: "操作 \(index)", bundleID: "com.example.app", previousCommand: nil, now: Double(100 + index))
        }
        #expect(history.records.count == GlidePredictionHistory.maxRecords)
        #expect(history.recentCommands(for: "com.example.app").first == "操作 49")

        history.save(to: defaults, key: key)
        let reloaded = GlidePredictionHistory.load(from: defaults, key: key)
        #expect(reloaded == history)
    }

    @Test
    func historyRejectsSensitiveAppsCredentialsAndFastControls() {
        var history = GlidePredictionHistory()
        history.record(command: "ls -la", bundleID: "com.apple.Terminal", previousCommand: nil, now: 1)
        history.record(command: "查看密码", bundleID: "com.apple.keychainaccess", previousCommand: nil, now: 2)
        history.record(command: "输入 password", bundleID: "com.example.app", previousCommand: nil, now: 3)
        history.record(command: "复制验证码", bundleID: "com.example.app", previousCommand: nil, now: 4)
        history.record(command: "暂停", bundleID: "com.example.app", previousCommand: nil, now: 5)
        history.record(command: "stop", bundleID: "com.example.app", previousCommand: nil, now: 6)
        history.record(command: "a", bundleID: "com.example.app", previousCommand: nil, now: 7)
        history.record(command: "line1\nline2", bundleID: "com.example.app", previousCommand: nil, now: 8)
        #expect(history.records.isEmpty)
    }

    @Test
    func instantPredictorPrefersMarkovTransitionsSameAppAndPrefixMatches() {
        var history = GlidePredictionHistory()
        history.record(command: "打开播放列表", bundleID: "com.example.music", previousCommand: nil, now: 1)
        history.record(command: "打开播放列表", bundleID: "com.example.music", previousCommand: nil, now: 2)
        history.record(command: "打开播放列表", bundleID: "com.example.music", previousCommand: nil, now: 3)
        history.record(command: "播放我喜欢", bundleID: "com.example.music", previousCommand: "打开播放列表", now: 4)
        history.record(command: "打开其他窗口", bundleID: "com.example.other", previousCommand: nil, now: 5)
        history.record(command: "打开其他窗口", bundleID: "com.example.other", previousCommand: nil, now: 6)

        // Exact same-app transition beats higher generic frequency and model suggestion.
        let followUp = GlideActionPredictor.predict(
            draft: "",
            bundleID: "com.example.music",
            lastCompletedCommand: "打开播放列表",
            history: history,
            modelPrediction: "切换歌词"
        )
        #expect(followUp == "播放我喜欢")

        // When no transition exists, validated local model output precedes generic history.
        let modelFallback = GlideActionPredictor.predict(
            draft: "",
            bundleID: "com.example.music",
            lastCompletedCommand: nil,
            history: history,
            modelPrediction: "切换歌词"
        )
        #expect(modelFallback == "切换歌词")

        // Generic same-app frequency beats other apps when no model prediction is available.
        let sameApp = GlideActionPredictor.predict(
            draft: "",
            bundleID: "com.example.music",
            lastCompletedCommand: nil,
            history: history,
            modelPrediction: nil
        )
        #expect(sameApp == "打开播放列表")

        // Prefix completion prefers same-app history and never returns an identical draft.
        let prefix = GlideActionPredictor.predict(
            draft: "打开",
            bundleID: "com.example.music",
            lastCompletedCommand: nil,
            history: history,
            modelPrediction: "打开歌词"
        )
        #expect(prefix == "打开播放列表")

        let exact = GlideActionPredictor.predict(
            draft: "打开播放列表",
            bundleID: "com.example.music",
            lastCompletedCommand: nil,
            history: history,
            modelPrediction: nil
        )
        #expect(exact == nil)
    }

    @Test
    func parsePredictionSanitizesBlocksUnsafeAndHandlesSeededFuzz() {
        #expect(GlideInferenceRequest.parsePrediction(#"```text\nNext command: "Play playlist"\n```"#) == nil)
        #expect(GlideInferenceRequest.parsePrediction("```\nNext command: \"Play playlist\"\n```") == "Play playlist")
        #expect(GlideInferenceRequest.parsePrediction("1. 建议：「查看详情」") == "查看详情")
        #expect(GlideInferenceRequest.parsePrediction("- 播放音乐", lastCompletedCommand: "播放音乐") == nil)
        #expect(GlideInferenceRequest.parsePrediction("删除全部") == nil)
        #expect(GlideInferenceRequest.parsePrediction("delete account") == nil)
        #expect(GlideInferenceRequest.parsePrediction("清空废纸篓") == nil)
        #expect(GlideInferenceRequest.parsePrediction("输入密码") == nil)
        #expect(GlideInferenceRequest.parsePrediction("send email") == nil)
        #expect(GlideInferenceRequest.parsePrediction("a") == nil)
        #expect(GlideInferenceRequest.parsePrediction(String(repeating: "x", count: 49)) == nil)
        #expect(GlideInferenceRequest.parsePrediction(String(repeating: "y", count: 300)) == nil)

        var seed: UInt64 = 0x51A7_2026_C0DE
        let alphabet = Array("abcXYZ0123456789 \n\r\t\"'“”「」-*:;删除播放打开password")
        for _ in 0..<250 {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            let length = Int(seed % 80)
            var raw = ""
            for _ in 0..<length {
                seed = seed &* 6364136223846793005 &+ 1442695040888963407
                raw.append(alphabet[Int(seed % UInt64(alphabet.count))])
            }
            if let parsed = GlideInferenceRequest.parsePrediction(raw) {
                #expect((2...48).contains(parsed.count))
                #expect(parsed.rangeOfCharacter(from: .controlCharacters.union(.newlines)) == nil)
                #expect(!parsed.lowercased().contains("password"))
                #expect(!parsed.contains("删除"))
            }
        }
    }

    @Test @MainActor
    func tabAcceptGateAndPluginRefinementRespectSafetyAndStaleGuards() async throws {
        #expect(GlidePlugin.shouldAcceptPredictionOnTab(isGliderFocused: true, isPresented: true, phase: .idle, hasPrediction: true, hasModifiers: false, repeating: false))
        #expect(!GlidePlugin.shouldAcceptPredictionOnTab(isGliderFocused: true, isPresented: true, phase: .idle, hasPrediction: true, hasModifiers: true, repeating: false))
        #expect(!GlidePlugin.shouldAcceptPredictionOnTab(isGliderFocused: true, isPresented: true, phase: .idle, hasPrediction: true, hasModifiers: false, repeating: true))
        #expect(!GlidePlugin.shouldAcceptPredictionOnTab(isGliderFocused: false, isPresented: true, phase: .idle, hasPrediction: true, hasModifiers: false, repeating: false))
        #expect(!GlidePlugin.shouldAcceptPredictionOnTab(isGliderFocused: true, isPresented: true, phase: .working, hasPrediction: true, hasModifiers: false, repeating: false))
        #expect(!GlidePlugin.shouldAcceptPredictionOnTab(isGliderFocused: true, isPresented: true, phase: .idle, hasPrediction: false, hasModifiers: false, repeating: false))

        let suite = "glide-prediction-plugin-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let store = AIAgentStore(
            storageURL: tempDir.appendingPathComponent("models.json"),
            secretStore: GlideEmptySecretStore()
        )
        let gemmaUUID = try #require(UUID(uuidString: "9CF581B1-E5D2-45EC-90B2-278C95D36D8B"))
        store.upsertLocalModel(AIAgentLocalModel(
            id: gemmaUUID,
            name: GlideGemma.name,
            endpoint: AIEndpoint(name: "Mock", baseURL: "http://127.0.0.1:1234", isEnabled: true),
            modelName: GlideGemma.name,
            isEnabled: true
        ))
        let account = AgentAccount(name: "Key", provider: "openai", credentialKind: .apiKey)
        try store.upsertAccount(account, secret: "sk-test")
        let channelID = UUID()
        store.upsertChannel(AgentChannel(
            id: channelID,
            name: "Remote",
            protocolKind: .openAICompatible,
            defaultModel: "vision-remote",
            endpointGroups: [
                AgentEndpointGroup(
                    name: "Primary",
                    baseURLs: ["https://api.example.com"],
                    accountIDs: [account.id],
                    isEnabled: true
                ),
            ],
            isEnabled: true
        ))

        actor Counter {
            var count = 0
            func bump() { count += 1 }
            func value() -> Int { count }
        }
        let calls = Counter()
        let plugin = GlidePlugin(
            store: store,
            language: AppLanguageStore(defaults: defaults),
            defaults: defaults,
            isGemmaInstalled: { true },
            secureInputEnabled: { false },
            predictionTarget: { ("Music", "com.example.music") },
            localModelPredictor: { _, _, _, _ in
                await calls.bump()
                return "打开歌词"
            }
        )
        defer { plugin.shutdown() }
        plugin.options.enabled = true
        plugin.options.model = GlideGemma.reference
        try #require(plugin.preview(""))
        try await Task.sleep(for: .milliseconds(25))
        #expect(await calls.value() == 0)
        #expect(plugin.predictedAction.isEmpty)

        // Predictions activate only after at least one command completes in the current session.
        plugin.lastCompletedCommand = "打开播放列表"
        plugin.refreshPrediction(allowLocalModel: true)
        for _ in 0..<200 where (await calls.value()) == 0 || plugin.predictedAction.isEmpty {
            try await Task.sleep(for: .milliseconds(5))
        }
        #expect(await calls.value() == 1)
        #expect(plugin.predictedAction == "打开歌词")
        #expect(plugin.acceptPrediction())
        #expect(plugin.draft == "打开歌词")
        #expect(plugin.predictedAction.isEmpty)
        #expect(plugin.session.phase == .idle)

        plugin.close()
        plugin.draft = ""
        try #require(plugin.preview(""))
        try await Task.sleep(for: .milliseconds(25))
        #expect(await calls.value() == 1)
        #expect(plugin.predictedAction.isEmpty)

        // Stale async response must be discarded after the user starts typing.
        actor PredictionGate {
            private var continuation: CheckedContinuation<String?, Never>?
            func wait() async -> String? {
                await withCheckedContinuation { continuation = $0 }
            }
            func isWaiting() -> Bool { continuation != nil }
            func release(_ value: String?) {
                continuation?.resume(returning: value)
                continuation = nil
            }
        }
        let gate = PredictionGate()
        let stalePlugin = GlidePlugin(
            store: store,
            language: AppLanguageStore(defaults: defaults),
            defaults: defaults,
            isGemmaInstalled: { true },
            secureInputEnabled: { false },
            predictionTarget: { ("Music", "com.example.music") },
            localModelPredictor: { _, _, _, _ in
                await gate.wait()
            }
        )
        defer { stalePlugin.shutdown() }
        stalePlugin.options.enabled = true
        stalePlugin.options.model = GlideGemma.reference
        stalePlugin.lastCompletedCommand = "打开播放列表"
        try #require(stalePlugin.preview(""))
        for _ in 0..<200 where !(await gate.isWaiting()) {
            try await Task.sleep(for: .milliseconds(5))
        }
        #expect(await gate.isWaiting())
        stalePlugin.draft = "暂停"
        await gate.release("打开歌词")
        for _ in 0..<10 { await Task.yield() }
        try await Task.sleep(for: .milliseconds(25))
        #expect(stalePlugin.predictedAction.isEmpty)
        stalePlugin.draft = ""
        #expect(stalePlugin.predictedAction.isEmpty)

        // Remote model, secure input, and sensitive apps must never invoke local prediction.
        let blockedCalls = Counter()
        let remotePlugin = GlidePlugin(
            store: store,
            language: AppLanguageStore(defaults: defaults),
            defaults: defaults,
            isGemmaInstalled: { true },
            secureInputEnabled: { false },
            predictionTarget: { ("Music", "com.example.music") },
            localModelPredictor: { _, _, _, _ in await blockedCalls.bump(); return "打开歌词" }
        )
        defer { remotePlugin.shutdown() }
        remotePlugin.options.enabled = true
        remotePlugin.options.model = .channel(channelID, modelName: "vision-remote")
        remotePlugin.lastCompletedCommand = "打开播放列表"
        try #require(remotePlugin.preview(""))
        try await Task.sleep(for: .milliseconds(25))
        #expect(await blockedCalls.value() == 0)

        let securePlugin = GlidePlugin(
            store: store,
            language: AppLanguageStore(defaults: defaults),
            defaults: defaults,
            isGemmaInstalled: { true },
            secureInputEnabled: { true },
            predictionTarget: { ("Music", "com.example.music") },
            localModelPredictor: { _, _, _, _ in await blockedCalls.bump(); return "打开歌词" }
        )
        defer { securePlugin.shutdown() }
        securePlugin.options.enabled = true
        securePlugin.options.model = GlideGemma.reference
        securePlugin.lastCompletedCommand = "打开播放列表"
        try #require(securePlugin.preview(""))
        try await Task.sleep(for: .milliseconds(25))
        #expect(await blockedCalls.value() == 0)

        let sensitivePlugin = GlidePlugin(
            store: store,
            language: AppLanguageStore(defaults: defaults),
            defaults: defaults,
            isGemmaInstalled: { true },
            secureInputEnabled: { false },
            predictionTarget: { ("Terminal", "com.apple.Terminal") },
            localModelPredictor: { _, _, _, _ in await blockedCalls.bump(); return "ls" }
        )
        defer { sensitivePlugin.shutdown() }
        sensitivePlugin.options.enabled = true
        sensitivePlugin.options.model = GlideGemma.reference
        sensitivePlugin.lastCompletedCommand = "ls"
        try #require(sensitivePlugin.preview(""))
        try await Task.sleep(for: .milliseconds(25))
        #expect(await blockedCalls.value() == 0)
    }

    @Test
    func everyLanguageTranslatesPredictionAccessibilityLabel() throws {
        let key = "按 Tab 使用预测"
        let repoRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let localizationRoot = repoRoot.appendingPathComponent("Resources/Localization")
        var seen = Set<String>()
        for language in AppLanguage.allCases {
            let url = localizationRoot
                .appendingPathComponent("\(language.rawValue).lproj")
                .appendingPathComponent("Localizable.strings")
            let data = try Data(contentsOf: url)
            let table = try #require(
                PropertyListSerialization.propertyList(from: data, format: nil) as? [String: String],
                "Invalid strings plist for \(language.rawValue)"
            )
            let value = try #require(table[key]?.trimmingCharacters(in: .whitespacesAndNewlines), "Missing '\(key)' in \(language.rawValue)")
            #expect(!value.isEmpty)
            #expect(seen.insert(value).inserted, "Duplicate translation '\(value)' in \(language.rawValue)")
        }
    }

    @Test
    func mediaPlaybackStateIgnoresCollectionButtonsAndPrioritizesPause() {
        let ignoredOnly: [GlideInferenceRequest.Element] = [
            .init(id: 1, role: "AXButton", label: "播放全部", x: 200, y: 200),
            .init(id: 2, role: "AXButton", label: "下一首", x: 520, y: 900),
            .init(id: 3, role: "AXButton", label: "播放/暂停", x: 480, y: 900),
            .init(id: 4, role: "AXButton", label: "随机播放", x: 400, y: 900),
        ]
        #expect(GlideMediaPlaybackState.detect(in: ignoredOnly) == .unknown)

        let pausedState: [GlideInferenceRequest.Element] = ignoredOnly + [
            .init(id: 5, role: "AXButton", label: "播放", x: 480, y: 900),
        ]
        #expect(GlideMediaPlaybackState.detect(in: pausedState) == .paused(controlID: 5, label: "播放"))

        let playingOverridesInlinePlay: [GlideInferenceRequest.Element] = [
            .init(id: 10, role: "AXButton", label: "Play", x: 200, y: 360),
            .init(id: 11, role: "AXButton", label: "暂停", x: 480, y: 900),
        ]
        #expect(GlideMediaPlaybackState.detect(in: playingOverridesInlinePlay) == .playing(controlID: 11, label: "暂停"))
    }

    @Test
    func accessibilityPromptSummaryPreservesPlainFormatAndPrioritizesSelectedAndMediaControls() {
        let plain = GlideAccessibility.promptSummary(appName: "QQ音乐", elements: [
            .init(index: 1, role: "field", title: "Search", center: CGPoint(x: 420, y: 60), isSecure: false, pid: 10, axRole: "AXSearchField"),
        ])
        #expect(plain == "Target app: QQ音乐. Interactive elements (use press #id or fill #id \"text\"):\n#1 field \"Search\" (420,60)")

        var crowded: [GlideAccessibility.ElementInfo] = (1...75).map { idx in
            GlideAccessibility.ElementInfo(
                index: idx, role: "row", title: "Track \(idx)", center: CGPoint(x: 300, y: 100 + idx),
                isSecure: false, pid: 10, axRole: "AXRow"
            )
        }
        crowded.append(GlideAccessibility.ElementInfo(
            index: 76, role: "row", title: "晴天 周杰伦", center: CGPoint(x: 420, y: 380),
            isSecure: false, pid: 10, axRole: "AXRow", isSelected: true
        ))
        crowded.append(GlideAccessibility.ElementInfo(
            index: 77, role: "btn", title: "播放", center: CGPoint(x: 500, y: 920),
            isSecure: false, pid: 10, axRole: "AXButton"
        ))

        let summary = GlideAccessibility.promptSummary(appName: "QQ音乐", elements: crowded)
        #expect(summary.contains("Selected: #76 row \"晴天 周杰伦\" [selected] (420,380)"))
        #expect(summary.contains("Media state: paused (Play button: #77 \"播放\")"))
        #expect(summary.contains("#76 row \"晴天 周杰伦\" [selected] (420,380)"))
        #expect(summary.contains("#77 btn \"播放\" (500,920)"))
        let rowLines = summary.split(separator: "\n").filter { $0.hasPrefix("#") }
        #expect(rowLines.count == 64)
    }

    @MainActor
    @Test
    func spaceKeyParsesAndEmitsVirtualKeyCode49() throws {
        let space = try GlideStep.parse(#"{"action":"key","key":"space","message":"Toggle play","review":false}"#)
        let alias = try GlideStep.parse(#"{"action":"key","key":"spacebar","message":"Toggle play","review":false}"#)
        #expect(space.action == .key(.space))
        #expect(alias.action == .key(.space))
        let events = try GlideInput.events(for: .key(.space), in: CGRect(x: 0, y: 0, width: 800, height: 600))
        #expect(events.count == 2)
        #expect(events[0].getIntegerValueField(.keyboardEventKeycode) == 49)
    }

    @Test @MainActor
    func sessionRejectsPrematurePlaybackDoneOnceAndCompactsHistory() async throws {
        let pausedElements: [GlideInferenceRequest.Element] = [
            .init(id: 5, role: "AXButton", label: "播放", x: 500, y: 900),
        ]
        let playingElements: [GlideInferenceRequest.Element] = [
            .init(id: 5, role: "AXButton", label: "暂停", x: 500, y: 900),
        ]
        #expect(GlideSession.shouldRejectPrematurePlaybackDone(task: "播放我选择的歌曲", elements: pausedElements, nudgeCount: 0))
        #expect(!GlideSession.shouldRejectPrematurePlaybackDone(task: "播放我选择的歌曲", elements: pausedElements, nudgeCount: 1))
        #expect(!GlideSession.shouldRejectPrematurePlaybackDone(task: "查看歌词", elements: pausedElements, nudgeCount: 0))
        #expect(!GlideSession.shouldRejectPrematurePlaybackDone(task: "播放我选择的歌曲", elements: playingElements, nudgeCount: 0))

        let longHistory = (0..<8).map { i in
            AIOutboundMessage(role: i.isMultiple(of: 2) ? .user : .assistant, content: "msg-\(i)")
        }
        let compacted = GlideSession.compactedMessages(longHistory, maxTrailingMessages: 4)
        #expect(compacted.count == 5)
        #expect(compacted[0].content == "msg-0")
        #expect(compacted[1].content.contains("Earlier actions: msg-1 | msg-3"))
        #expect(compacted.last?.content == "msg-7")

        var turn = 0
        var pressedIDs: [Int] = []
        var sawCorrectionPrompt = false
        let session = GlideSession(runtime: {
            GlideRuntime(
                capture: { Data([1]) },
                captureObservation: { _ in
                    var obs = GlideObservation(jpeg: Data([UInt8(turn + 1)]), axContext: "ctx-\(turn)")
                    obs.elements = turn >= 2 ? playingElements : pausedElements
                    return obs
                },
                plan: { messages in
                    turn += 1
                    if turn == 1 {
                        return #"{"action":"done","message":"已打开歌词页","review":false}"#
                    }
                    if turn == 2 {
                        sawCorrectionPrompt = messages.last?.content.contains("Playback has not started yet") == true
                        return #"{"action":"press","id":5,"message":"播放","review":false}"#
                    }
                    return #"{"action":"done","message":"正在播放","review":false}"#
                },
                target: { _ in GlideTarget(pid: 9, label: "播放", requiresReview: false, identity: 1) },
                perform: { action in
                    if case .press(let id) = action { pressedIDs.append(id) }
                },
                finish: {},
                sleep: { _ in }
            )
        }, highlight: { _ in })
        session.speed = GlideOptions.Speed.fast
        session.submit("播放我选择的歌曲")
        await session.task?.value
        #expect(turn == 3)
        #expect(sawCorrectionPrompt)
        #expect(pressedIDs == [5])
        #expect(session.lastRunSucceeded)
    }

    @Test
    func playSelectedRequestTargetsRowCenterAvoidingAlbumCoverAndSectionNavSkipsInlinePlay() {
        #expect(GlideInferenceRequest.isPlaySelectedRequest("播放我选择的歌曲"))
        #expect(GlideInferenceRequest.isPlaySelectedRequest("play the selected track"))
        #expect(!GlideInferenceRequest.isPlaySelectedRequest("暂停我选择的歌曲"))
        #expect(!GlideInferenceRequest.isPlaySelectedRequest("打开歌词"))
        #expect(!GlideInferenceRequest.isPlaySelectedRequest("播放我喜欢的音乐"))

        let rect = CGRect(x: 100, y: 200, width: 400, height: 60)
        let fromRect = GlideInferenceRequest.selectedRowDoubleClickPoint(selectedRect: rect, elements: [])
        #expect(fromRect?.point == CGPoint(x: 320, y: 230))

        let selectedRow = GlideInferenceRequest.Element(
            id: 9, role: "AXRow", label: "稻香", x: 120, y: 310, isSelected: true,
            frame: CGRect(x: 100, y: 280, width: 400, height: 60)
        )
        let fromElement = GlideInferenceRequest.selectedRowDoubleClickPoint(selectedRect: nil, elements: [selectedRow])
        #expect(fromElement?.point == CGPoint(x: 320, y: 310))
        #expect(fromElement?.label == "稻香")

        let navCandidates: [GlideInferenceRequest.Element] = [
            .init(id: 1, role: "AXButton", label: "我喜欢的音乐 播放", x: 120, y: 200),
            .init(id: 2, role: "AXRow", label: "我喜欢的音乐", x: 120, y: 200),
        ]
        #expect(GlideInferenceRequest.uniqueDirectElement(for: "我喜欢的音乐", in: navCandidates, isSectionNavigation: true)?.id == 2)
        let onlyInlinePlay: [GlideInferenceRequest.Element] = [
            .init(id: 1, role: "AXButton", label: "我喜欢的音乐 播放", x: 120, y: 200),
        ]
        #expect(GlideInferenceRequest.uniqueDirectElement(for: "我喜欢的音乐", in: onlyInlinePlay, isSectionNavigation: true) == nil)
        #expect(GlideInferenceRequest.uniqueDirectElement(for: "我喜欢的音乐", in: [
            .init(id: 3, role: "AXButton", label: "Favorites Play", x: 120, y: 200),
        ], isSectionNavigation: true) == nil)
        #expect(GlideInferenceRequest.uniqueDirectElement(for: "Favorites", in: [
            .init(id: 4, role: "AXButton", label: "Favorites Play", x: 120, y: 200),
        ], isSectionNavigation: true) == nil)
    }

    @Test
    func backgroundClickVerificationHandlesAmbientMotionAXStateAndLocalChanges() {
        func makeFrame(whiteRects: [CGRect]) -> CGImage {
            let ctx = CGContext(
                data: nil,
                width: 256,
                height: 160,
                bitsPerComponent: 8,
                bytesPerRow: 256,
                space: CGColorSpaceCreateDeviceGray(),
                bitmapInfo: CGImageAlphaInfo.none.rawValue
            )!
            ctx.setFillColor(gray: 0, alpha: 1)
            ctx.fill(CGRect(x: 0, y: 0, width: 256, height: 160))
            ctx.setFillColor(gray: 1, alpha: 1)
            for rect in whiteRects { ctx.fill(rect) }
            return ctx.makeImage()!
        }

        let observation = makeFrame(whiteRects: [])
        let beforeStatic = makeFrame(whiteRects: [])
        let beforeAnimated = makeFrame(whiteRects: [CGRect(x: 16, y: 12, width: 12, height: 12)])
        let afterDistantLarge = makeFrame(whiteRects: [CGRect(x: 200, y: 12, width: 24, height: 24)])
        let afterDistantTiny = makeFrame(whiteRects: [CGRect(x: 220, y: 12, width: 8, height: 4)])
        let afterLocal = makeFrame(whiteRects: [CGRect(x: 112, y: 64, width: 32, height: 32)])
        let center = CGPoint(x: 500, y: 500)

        // When a window already exhibits ambient motion before clicking, distant frame diffs are inconclusive.
        #expect(!GlideScreen.didBackgroundClickTakeEffect(
            observation: observation,
            before: beforeAnimated,
            after: afterDistantLarge,
            at: center,
            stateChanged: false,
            windowButton: nil,
            windowActionConfirmed: false
        ))
        #expect(GlideScreen.didBackgroundClickTakeEffect(
            observation: observation,
            before: beforeAnimated,
            after: afterDistantLarge,
            at: center,
            stateChanged: true,
            windowButton: nil,
            windowActionConfirmed: false
        ))
        #expect(GlideScreen.didBackgroundClickTakeEffect(
            observation: observation,
            before: beforeAnimated,
            after: afterLocal,
            at: center,
            stateChanged: false,
            windowButton: nil,
            windowActionConfirmed: false
        ))
        // Static windows ignore tiny distant changes but accept substantial diffs.
        #expect(!GlideScreen.didBackgroundClickTakeEffect(
            observation: observation,
            before: beforeStatic,
            after: afterDistantTiny,
            at: center,
            stateChanged: false,
            windowButton: nil,
            windowActionConfirmed: false
        ))
        #expect(GlideScreen.didBackgroundClickTakeEffect(
            observation: observation,
            before: beforeStatic,
            after: afterDistantLarge,
            at: center,
            stateChanged: false,
            windowButton: nil,
            windowActionConfirmed: false
        ))
        // Window buttons must be confirmed via their window attribute regardless of pixel or state diffs.
        #expect(!GlideScreen.didBackgroundClickTakeEffect(
            observation: observation,
            before: beforeStatic,
            after: afterDistantLarge,
            at: center,
            stateChanged: true,
            windowButton: .minimize,
            windowActionConfirmed: false
        ))
    }

    @Test
    func shouldAttemptForegroundFallbackBlocksDestructiveConfirmReviewAndHighImpactActions() {
        let routine = GlideTarget(pid: 10, label: "Play", requiresReview: false, identity: 1, role: "AXButton")
        let review = GlideTarget(pid: 10, label: "Play", requiresReview: true, identity: 1, role: "AXButton")
        let deleteButton = GlideTarget(pid: 10, label: "Delete", requiresReview: false, identity: 2, role: "AXButton")
        let payButton = GlideTarget(pid: 10, label: "Pay", requiresReview: false, identity: 3, role: "AXButton")
        let clickPoint = CGPoint(x: 500, y: 500)

        for key in GlideStep.destructiveKeys {
            #expect(!GlideScreen.shouldAttemptForegroundFallback(action: .key(key), target: routine))
        }
        #expect(!GlideScreen.shouldAttemptForegroundFallback(action: .key(.enter), target: routine))
        #expect(!GlideScreen.shouldAttemptForegroundFallback(action: .key(.space), target: routine))
        #expect(!GlideScreen.shouldAttemptForegroundFallback(action: .press(1), target: review))
        #expect(!GlideScreen.shouldAttemptForegroundFallback(action: .click(clickPoint, count: 1), target: review))
        #expect(!GlideScreen.shouldAttemptForegroundFallback(action: .key(.tab), target: review))
        #expect(!GlideScreen.shouldAttemptForegroundFallback(action: .press(2), target: deleteButton))
        #expect(!GlideScreen.shouldAttemptForegroundFallback(action: .click(clickPoint, count: 1), target: payButton))

        #expect(GlideScreen.shouldAttemptForegroundFallback(action: .press(1), target: routine))
        #expect(GlideScreen.shouldAttemptForegroundFallback(action: .click(clickPoint, count: 1), target: routine))
        #expect(GlideScreen.shouldAttemptForegroundFallback(action: .key(.tab), target: routine))
        #expect(GlideScreen.shouldAttemptForegroundFallback(action: .key(.escape), target: routine))
    }

    @Test
    func startStreamStopsCaptureLeavesStreamNilAndAllowsRetryOnFailureOrTimeout() async throws {
        var activeStream: String?
        var stopped: [String] = []
        var attempt = 0

        // Failure in startCapture must stop the local stream and leave activeStream nil.
        do {
            activeStream = try await GlideScreen.startStream(
                "s1",
                startCapture: { _ in throw GlideError.screen },
                waitForFirstFrame: {
                    Issue.record("waitForFirstFrame should not run when startCapture fails")
                    return true
                },
                stopCapture: { stopped.append($0) }
            )
            Issue.record("Expected startCapture error")
        } catch GlideError.screen {}
        #expect(activeStream == nil)
        #expect(stopped == ["s1"])

        // Timeout (no first frame) must stop the local stream and leave activeStream nil, then retry succeeds.
        do {
            activeStream = try await GlideScreen.startStream(
                "s2",
                startCapture: { _ in attempt += 1 },
                waitForFirstFrame: { false },
                stopCapture: { stopped.append($0) }
            )
            Issue.record("Expected GlideError.changed on missing first frame")
        } catch GlideError.changed {}
        #expect(activeStream == nil)
        #expect(stopped == ["s1", "s2"])

        // Cancellation during first-frame wait must also stop the local stream.
        do {
            activeStream = try await GlideScreen.startStream(
                "s3",
                startCapture: { _ in },
                waitForFirstFrame: { throw CancellationError() },
                stopCapture: { stopped.append($0) }
            )
            Issue.record("Expected CancellationError")
        } catch is CancellationError {}
        #expect(activeStream == nil)
        #expect(stopped == ["s1", "s2", "s3"])

        activeStream = try await GlideScreen.startStream(
            "s4",
            startCapture: { _ in attempt += 1 },
            waitForFirstFrame: { true },
            stopCapture: { stopped.append($0) }
        )
        #expect(activeStream == "s4")
        #expect(attempt == 2)
        #expect(stopped == ["s1", "s2", "s3"])
    }

    @Test @MainActor
    func reResolveRunsScanOffMainThreadAndSkipsMutatingLatestWhenCancelled() async throws {
        struct SendableElement: @unchecked Sendable { let ref: AXUIElement }
        final class ThreadFlag: @unchecked Sendable {
            private let lock = NSLock()
            private var value = true
            func recordCurrentThread() {
                let isMain = Thread.isMainThread
                lock.withLock { value = isMain }
            }
            func get() -> Bool { lock.withLock { value } }
        }

        let window = GlideWindow(pid: 99_999, id: 1, bounds: CGRect(x: 0, y: 0, width: 800, height: 600))
        let originalRef = AXUIElementCreateApplication(99_999)
        let refreshedRef = SendableElement(ref: AXUIElementCreateApplication(99_998))
        let originalInfo = GlideAccessibility.ElementInfo(
            index: 1, role: "btn", title: "Play", center: CGPoint(x: 100, y: 200),
            isSecure: false, pid: 99_999, axRole: "AXButton"
        )
        let refreshedInfo = GlideAccessibility.ElementInfo(
            index: 3, role: "btn", title: "Play", center: CGPoint(x: 112, y: 208),
            isSecure: false, pid: 99_999, axRole: "AXButton"
        )

        let accessibility = GlideAccessibility()
        accessibility.setLatestForTesting(GlideAccessibility.Snapshot(
            appName: "TestApp", pid: 99_999, elements: [originalInfo], secureRects: [], refs: [1: originalRef]
        ))

        let sawMainThread = ThreadFlag()
        let rebound = try await accessibility.reResolve(
            id: 1,
            in: window,
            appName: "TestApp",
            scan: { _, _ in
                sawMainThread.recordCurrentThread()
                return GlideAccessibility.Snapshot(
                    appName: "TestApp", pid: 99_999, elements: [refreshedInfo], secureRects: [], refs: [3: refreshedRef.ref]
                )
            },
            validateCandidate: { _, _ in ("AXButton", nil) }
        )
        #expect(!sawMainThread.get())
        #expect(rebound.label == "Play")
        #expect(accessibility.latest?.element(id: 1)?.info.center == CGPoint(x: 112, y: 208))

        actor ScanGate {
            private var entered: CheckedContinuation<Void, Never>?
            private var release: CheckedContinuation<Void, Never>?
            private var isEntered = false
            private var isReleased = false

            func markEnteredAndWait() async {
                isEntered = true
                entered?.resume()
                entered = nil
                if isReleased { return }
                await withCheckedContinuation { release = $0 }
            }

            func waitUntilEntered() async {
                if isEntered { return }
                await withCheckedContinuation { entered = $0 }
            }

            func resumeScan() {
                isReleased = true
                release?.resume()
                release = nil
            }
        }

        // Reset latest and verify a cancelled task leaves latest unmutated even when scan returns a valid match.
        accessibility.setLatestForTesting(GlideAccessibility.Snapshot(
            appName: "TestApp", pid: 99_999, elements: [originalInfo], secureRects: [], refs: [1: originalRef]
        ))
        let scanGate = ScanGate()
        let task = Task { @MainActor in
            try await accessibility.reResolve(
                id: 1,
                in: window,
                appName: "TestApp",
                scan: { _, _ in
                    await scanGate.markEnteredAndWait()
                    return GlideAccessibility.Snapshot(
                        appName: "TestApp", pid: 99_999, elements: [refreshedInfo], secureRects: [], refs: [3: refreshedRef.ref]
                    )
                },
                validateCandidate: { _, _ in ("AXButton", nil) }
            )
        }
        await scanGate.waitUntilEntered()
        task.cancel()
        await scanGate.resumeScan()
        do {
            _ = try await task.value
            Issue.record("Expected CancellationError when task is cancelled during reResolve")
        } catch is CancellationError {}
        let preserved = try #require(accessibility.latest?.element(id: 1))
        #expect(preserved.info.center == CGPoint(x: 100, y: 200))
        #expect(CFEqual(preserved.ref, originalRef))
    }

    @Test @MainActor
    func extraApplicationsCachesUntilInvalidatedOrModificationDateChanges() {
        GlideLaunchCommand.invalidateExtraApplicationsCache()
        defer { GlideLaunchCommand.invalidateExtraApplicationsCache() }

        let directory = URL(fileURLWithPath: "/tmp/glide-cryptex-\(UUID().uuidString)")
        let t1 = Date(timeIntervalSince1970: 1_700_000_000)
        let t2 = Date(timeIntervalSince1970: 1_700_000_060)
        var currentDate: Date? = t1
        var loadCount = 0
        let sampleV1 = [InstalledApplication(bundleIdentifier: "com.apple.Safari", displayName: "Safari", matchKeys: ["safari"])]
        let sampleV2 = [InstalledApplication(bundleIdentifier: "com.apple.Maps", displayName: "Maps", matchKeys: ["maps"])]
        var nextApps = sampleV1

        let first = GlideLaunchCommand.extraApplications(
            in: directory,
            modificationDate: { _ in currentDate },
            load: { _ in loadCount += 1; return nextApps }
        )
        let second = GlideLaunchCommand.extraApplications(
            in: directory,
            modificationDate: { _ in currentDate },
            load: { _ in loadCount += 1; return nextApps }
        )
        #expect(loadCount == 1)
        #expect(first == sampleV1)
        #expect(second == sampleV1)

        GlideLaunchCommand.invalidateExtraApplicationsCache()
        _ = GlideLaunchCommand.extraApplications(
            in: directory,
            modificationDate: { _ in currentDate },
            load: { _ in loadCount += 1; return nextApps }
        )
        #expect(loadCount == 2)

        currentDate = t2
        nextApps = sampleV2
        let updated = GlideLaunchCommand.extraApplications(
            in: directory,
            modificationDate: { _ in currentDate },
            load: { _ in loadCount += 1; return nextApps }
        )
        #expect(loadCount == 3)
        #expect(updated == sampleV2)

        currentDate = nil
        _ = GlideLaunchCommand.extraApplications(
            in: directory,
            modificationDate: { _ in currentDate },
            load: { _ in loadCount += 1; return [] }
        )
        #expect(loadCount == 4)

        currentDate = t2
        nextApps = sampleV2
        _ = GlideLaunchCommand.extraApplications(
            in: directory,
            modificationDate: { _ in currentDate },
            load: { _ in loadCount += 1; return nextApps }
        )
        #expect(loadCount == 5)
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
            try #require(json["max_tokens"] as? Int == 256)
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
