import Foundation
import Testing

@testable import ZislaCore

struct TeleprompterSpeechMatcherTests {
    @Test
    func emptyAndPunctuationOnlyInputsDoNotMatch() {
        var emptyMatcher = TeleprompterSpeechMatcher(script: "")
        #expect(emptyMatcher.tokens.isEmpty)
        #expect(emptyMatcher.advance(withTranscript: "hello world") == nil)
        #expect(emptyMatcher.cursor == 0)

        var punctuationMatcher = TeleprompterSpeechMatcher(script: "..., !? 。！？")
        #expect(punctuationMatcher.tokens.isEmpty)
        #expect(punctuationMatcher.advance(withTranscript: "test") == nil)

        var matcher = TeleprompterSpeechMatcher(script: "Hello world")
        #expect(matcher.advance(withTranscript: "   ") == nil)
        #expect(matcher.advance(withTranscript: "um uh 嗯 呃") == nil)
        #expect(matcher.cursor == 0)
    }

    @Test
    func tracksEnglishScriptWithCasePunctuationAndASRHypos() throws {
        let script = """
        Welcome everyone to the product walkthrough.
        Today we test the teleprompter voice feature.
        Thank you for joining us today.
        """
        var matcher = TeleprompterSpeechMatcher(script: script)

        let firstRaw = matcher.advance(withTranscript: "welcome everyone to the product")
        let first = try #require(firstRaw)
        #expect(first.lineIndex == 0)
        #expect(first.didAdvance)

        // "telepromter" is a single-edit ASR typo for "teleprompter".
        let secondRaw = matcher.advance(withTranscript: "today we test the telepromter voice feature")
        let second = try #require(secondRaw)
        #expect(second.lineIndex == 1)
        #expect(second.didAdvance)

        let thirdRaw = matcher.advance(withTranscript: "thank you for joining us")
        let third = try #require(thirdRaw)
        #expect(third.lineIndex == 2)
        #expect(third.didAdvance)
    }

    @Test
    func tracksCJKScriptWithHomophoneMisrecognitionAndFillers() throws {
        let script = "大家好\n欢迎使用提词器功能\n我们现在开始演示"
        var matcher = TeleprompterSpeechMatcher(script: script)

        let firstRaw = matcher.advance(withTranscript: "嗯 大家 好")
        let first = try #require(firstRaw)
        #expect(first.lineIndex == 0)
        #expect(first.didAdvance)

        // "题词器" simulates an ASR homophone substitution for "提词器".
        let secondRaw = matcher.advance(withTranscript: "呃 欢迎 使用 题词器 功能")
        let second = try #require(secondRaw)
        #expect(second.lineIndex == 1)
        #expect(second.didAdvance)

        let thirdRaw = matcher.advance(withTranscript: "我们 现在 开始 演示")
        let third = try #require(thirdRaw)
        #expect(third.lineIndex == 2)
        #expect(third.didAdvance)
    }

    @Test
    func tracksMixedCJKAndEnglishScript() throws {
        let script = "第一步打开 Xcode 项目\n然后运行 Swift Test 验证结果"
        var matcher = TeleprompterSpeechMatcher(script: script)

        let firstRaw = matcher.advance(withTranscript: "第一步 打开 xcode 项目")
        let first = try #require(firstRaw)
        #expect(first.lineIndex == 0)
        #expect(first.didAdvance)

        let secondRaw = matcher.advance(withTranscript: "然后 运行 swift test 验证")
        let second = try #require(secondRaw)
        #expect(second.lineIndex == 1)
        #expect(second.didAdvance)
    }

    @Test
    func skipsFillerWordsInBothLatinAndCJK() throws {
        let script = "First open the studio panel and check the audio."
        var matcher = TeleprompterSpeechMatcher(script: script)

        let matchRaw = matcher.advance(withTranscript: "um uh first erm open the hmm studio panel")
        let match = try #require(matchRaw)
        #expect(match.didAdvance)
        let matchedSlice = Self.utf16Slice(of: script, start: match.utf16Start, length: match.utf16Length)
        #expect(matchedSlice == "panel")
    }

    @Test
    func repeatedPhrasesDoNotJumpForwardDistantlyOrInsideWindow() throws {
        let refrain = "repeat this exact anchor phrase now"
        let fillerLines = (0..<12).map { "distinct middle sentence number \($0) with unique words" }
        let script = ([refrain] + fillerLines + [refrain]).joined(separator: "\n")
        var matcher = TeleprompterSpeechMatcher(script: script)

        let initialRaw = matcher.advance(withTranscript: refrain)
        let initial = try #require(initialRaw)
        #expect(initial.lineIndex == 0)
        let cursorAfterFirst = matcher.cursor

        // Repeating the same phrase must stay anchored on line 0 rather than jumping to line 13.
        let repeatedRaw = matcher.advance(withTranscript: refrain)
        let repeated = try #require(repeatedRaw)
        #expect(repeated.lineIndex == 0)
        #expect(!repeated.didAdvance)
        #expect(matcher.cursor == cursorAfterFirst)

        // Nearby repeat inside the lookahead window also prefers the earlier occurrence.
        let shortScript = "alpha beta gamma\nfoo bar baz\nalpha beta gamma\nend line here"
        var shortMatcher = TeleprompterSpeechMatcher(script: shortScript)
        let firstShortRaw = shortMatcher.advance(withTranscript: "alpha beta gamma")
        let firstShort = try #require(firstShortRaw)
        #expect(firstShort.lineIndex == 0)
        let secondShortRaw = shortMatcher.advance(withTranscript: "alpha beta gamma")
        let secondShort = try #require(secondShortRaw)
        #expect(secondShort.lineIndex == 0)
        #expect(!secondShort.didAdvance)
    }

    @Test
    func ignoresOffScriptSpeechAndDistantSingleWord() {
        let lines = (0..<8).map { "chapter \($0) unique extra sentence marker" }
        let script = lines.joined(separator: "\n")
        var matcher = TeleprompterSpeechMatcher(script: script)

        #expect(matcher.advance(withTranscript: "please pass the coffee mug over here") == nil)
        #expect(matcher.cursor == 0)

        // Single token beyond maxSingleTokenAdvance (4) must not pull the cursor forward.
        #expect(matcher.advance(withTranscript: "marker") == nil)
        #expect(matcher.cursor == 0)
    }

    @Test
    func singleWordMatchesOnlyCloseToCursor() throws {
        var matcher = TeleprompterSpeechMatcher(script: "Intro start next section")
        let closeRaw = matcher.advance(withTranscript: "Intro")
        let close = try #require(closeRaw)
        #expect(close.didAdvance)
        #expect(close.tokenIndex == 0)
        #expect(matcher.cursor == 1)
    }

    @Test
    func reanchorMovesCursorForwardAndBackwardAndSetScriptResets() throws {
        let script = "Line zero opening\nLine one middle\nLine two finale"
        var matcher = TeleprompterSpeechMatcher(script: script)

        let lineTwoStart = (script as NSString).range(of: "Line two").location
        matcher.reanchor(toUTF16Offset: lineTwoStart)
        let atEndRaw = matcher.advance(withTranscript: "line two finale")
        let atEnd = try #require(atEndRaw)
        #expect(atEnd.lineIndex == 2)
        #expect(atEnd.didAdvance)

        // Re-anchor back to start after already reaching the end.
        matcher.reanchor(toUTF16Offset: -50)
        #expect(matcher.cursor == 0)
        let backAtStartRaw = matcher.advance(withTranscript: "line zero opening")
        let backAtStart = try #require(backAtStartRaw)
        #expect(backAtStart.lineIndex == 0)
        #expect(backAtStart.didAdvance)

        // Clamping beyond script length prevents matching past end.
        matcher.reanchor(toUTF16Offset: 100_000)
        #expect(matcher.cursor == matcher.tokens.count)
        #expect(matcher.advance(withTranscript: "line two finale") == nil)

        matcher.setScript("Fresh script starts here")
        #expect(matcher.cursor == 0)
    }

    @Test
    func boundedFuzzOnLongScriptMaintainsInvariants() {
        let script = (0..<400)
            .map { index in
                if index % 2 == 0 {
                    return "第\(index)行 测试提词器语音跟随功能 🚀"
                }
                return "Line \(index) testing teleprompter voice tracking with crlf"
            }
            .joined(separator: "\r\n")
        let scriptUTF16Count = script.utf16.count
        var matcher = TeleprompterSpeechMatcher(script: script)
        #expect(matcher.tokens.count > 1_000)

        let vocabulary = ["line", "testing", "teleprompter", "测试", "提词", "功能", "um", "嗯", "noise", "行"]
        var rng = SeededGenerator(seed: 0x51A7_C0DE)
        var previousCursor = 0

        for step in 0..<250 {
            let tokenCount = Int(rng.next() % 10)
            let spoken = (0..<tokenCount)
                .map { _ in vocabulary[Int(rng.next() % UInt64(vocabulary.count))] }
                .joined(separator: " ")

            if let match = matcher.advance(withTranscript: spoken) {
                #expect(match.utf16Start >= 0)
                #expect(match.utf16Length > 0)
                #expect(match.utf16Start + match.utf16Length <= scriptUTF16Count)
                #expect(matcher.cursor >= previousCursor, "Cursor must stay monotonic without explicit reanchor")
                #expect(matcher.cursor <= matcher.tokens.count)
                #expect(matcher.cursor - previousCursor <= TeleprompterSpeechMatcher.forwardWindow)
                previousCursor = matcher.cursor
            }

            if step == 120 {
                let offset = Int(rng.next() % UInt64(max(1, scriptUTF16Count)))
                matcher.reanchor(toUTF16Offset: offset)
                previousCursor = matcher.cursor
                #expect(previousCursor >= 0 && previousCursor <= matcher.tokens.count)
            }
        }
    }

    private static func utf16Slice(of text: String, start: Int, length: Int) -> String {
        (text as NSString).substring(with: NSRange(location: start, length: length))
    }
}

private struct SeededGenerator {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed
    }

    mutating func next() -> UInt64 {
        state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        return state
    }
}
