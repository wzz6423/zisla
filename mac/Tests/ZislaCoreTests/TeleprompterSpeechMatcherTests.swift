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
    func matchesTraditionalSimplifiedHomophonesAndFuzzyMandarinPinyin() throws {
        let script = "欢迎使用提词器识别正式蓝天湖水"
        var matcher = TeleprompterSpeechMatcher(script: script)

        // Traditional Chinese + exact homophone ("題詞器" -> "题词器" vs "提词器" shares pinyin).
        let firstRaw = matcher.advance(withTranscript: "歡迎使用題詞器")
        let first = try #require(firstRaw)
        #expect(first.didAdvance)
        #expect(Self.utf16Slice(of: script, start: first.utf16Start, length: first.utf16Length) == "器")

        // Fuzzy Mandarin pinyin: 增是 -> 正式, 南天 -> 蓝天, 福水 -> 湖水.
        let secondRaw = matcher.advance(withTranscript: "十别 增是 南天 福水")
        let second = try #require(secondRaw)
        #expect(second.didAdvance)
        #expect(Self.utf16Slice(of: script, start: second.utf16Start, length: second.utf16Length) == "水")

        // Unrelated characters must not falsely advance.
        var unrelatedMatcher = TeleprompterSpeechMatcher(script: "今天天气真不错")
        #expect(unrelatedMatcher.advance(withTranscript: "电脑键盘鼠标屏幕") == nil)
        #expect(unrelatedMatcher.cursor == 0)
    }

    @Test
    func exactMandarinPinyinHomophonesCrossThresholdAndOutrankFuzzyMatches() throws {
        // Two-character pure homophone with zero exact character overlap:
        // exact Pinyin (+1.65 * 2 = 3.30 >= 2.8) matches, whereas fuzzy-only (+1.25 * 2 = 2.50 < 2.8) would not.
        let script = "提词"
        let spoken = "题瓷"
        let scriptTokens = TeleprompterSpeechMatcher.tokenize(script)
        let spokenTokens = TeleprompterSpeechMatcher.tokenize(spoken)
        #expect(scriptTokens.count == 2)
        #expect(spokenTokens.count == 2)
        for (scriptToken, spokenToken) in zip(scriptTokens, spokenTokens) {
            #expect(scriptToken.text != spokenToken.text)
            #expect(scriptToken.pinyin != nil)
            #expect(scriptToken.pinyin == spokenToken.pinyin)
        }

        var twoCharMatcher = TeleprompterSpeechMatcher(script: script)
        let matchRaw = twoCharMatcher.advance(withTranscript: spoken)
        let match = try #require(matchRaw)
        #expect(match.didAdvance)
        #expect(match.tokenIndex == 1)

        // Exact Pinyin homophones (+1.65) must outrank an earlier fuzzy-only span (+1.25) with zero exact overlap.
        let rankedScript = "增似南\n政事兰"
        var rankedMatcher = TeleprompterSpeechMatcher(script: rankedScript)
        let rankedRaw = rankedMatcher.advance(withTranscript: "正式蓝")
        let ranked = try #require(rankedRaw)
        #expect(ranked.didAdvance)
        #expect(ranked.lineIndex == 1)
    }

    @Test
    func fuzzyMandarinPinyinMatchesWithoutExactCharacterOrPinyinOverlap() throws {
        // Pure fuzzy Mandarin pairs covering zh/z, eng/en, sh/s, l/n, and f/h with zero exact character or Pinyin overlap.
        let script = "正式蓝湖"
        let spoken = "增似南福"
        let scriptTokens = TeleprompterSpeechMatcher.tokenize(script)
        let spokenTokens = TeleprompterSpeechMatcher.tokenize(spoken)
        #expect(scriptTokens.count == 4)
        #expect(spokenTokens.count == 4)
        for (scriptToken, spokenToken) in zip(scriptTokens, spokenTokens) {
            #expect(scriptToken.text != spokenToken.text)
            #expect(scriptToken.pinyin != nil)
            #expect(scriptToken.pinyin != spokenToken.pinyin)
            #expect(scriptToken.fuzzyPinyin != nil)
            #expect(scriptToken.fuzzyPinyin == spokenToken.fuzzyPinyin)
        }

        var matcher = TeleprompterSpeechMatcher(script: script)
        let matchRaw = matcher.advance(withTranscript: spoken)
        let match = try #require(matchRaw)
        #expect(match.didAdvance)
        #expect(match.tokenIndex == 3)
        #expect(Self.utf16Slice(of: script, start: match.utf16Start, length: match.utf16Length) == "湖")
    }

    @Test
    func recoveryWindowVisualCorroborationDisambiguatesDistantAudioCandidates() throws {
        // Two distant spans beyond forwardWindow (48) and within recoveryForwardWindow (240):
        // line 15 (tokens 60..63) has slightly lower distance penalty than line 22 (tokens 88..91),
        // so audio alone prefers line 15 while recovery-window visual corroboration shifts the winner to line 22.
        let lines = (0..<30).map { index -> String in
            switch index {
            case 15:
                return "cobalt harbor velvet compass"
            case 22:
                return "amber summit lantern beacon"
            default:
                return "pad\(index)a pad\(index)b pad\(index)c pad\(index)d"
            }
        }
        let script = lines.joined(separator: "\n")
        let audioCandidates = [
            ["cobalt", "harbor", "velvet", "compass"],
            ["amber", "summit", "lantern", "beacon"],
        ]

        // Control without visual tokens recovers to the closer line 15.
        var audioOnlyMatcher = TeleprompterSpeechMatcher(script: script)
        #expect(audioOnlyMatcher.advance(audioCandidates: audioCandidates, visualTokens: []) == nil)
        let audioOnlyRaw = audioOnlyMatcher.advance(audioCandidates: audioCandidates, visualTokens: [])
        let audioOnlyRecovered = try #require(audioOnlyRaw)
        #expect(audioOnlyRecovered.didAdvance)
        #expect(audioOnlyRecovered.lineIndex == 15)

        // With distant visual lip tokens matching line 22, recovery corroboration selects line 22.
        var corroboratedMatcher = TeleprompterSpeechMatcher(script: script)
        let visualTokens = ["lantern", "beacon"]
        #expect(corroboratedMatcher.advance(audioCandidates: audioCandidates, visualTokens: visualTokens) == nil)
        #expect(corroboratedMatcher.cursor == 0)

        let corroboratedRaw = corroboratedMatcher.advance(
            audioCandidates: audioCandidates,
            visualTokens: visualTokens
        )
        let corroborated = try #require(corroboratedRaw)
        #expect(corroborated.didAdvance)
        #expect(corroborated.lineIndex == 22)
    }

    @Test
    func matchesEnglishEditDistanceAndPrefix() throws {
        var matcher = TeleprompterSpeechMatcher(script: "Testing teleprompter recognition pipeline")
        // Exact "testing" (+2.0) + prefix "teleprom" (+1.2) = 3.2 >= 2.8.
        let prefixRaw = matcher.advance(withTranscript: "testing teleprom")
        let prefixMatch = try #require(prefixRaw)
        #expect(prefixMatch.didAdvance)
        #expect(prefixMatch.tokenIndex == 1)

        // "recognision" (distance 1, +1.4) and "pipelne" (distance 1, +1.4) = 2.8.
        let fuzzyRaw = matcher.advance(withTranscript: "recognision pipelne")
        let fuzzyMatch = try #require(fuzzyRaw)
        #expect(fuzzyMatch.didAdvance)
        #expect(fuzzyMatch.tokenIndex == 3)
    }

    @Test
    func progressiveRecoveryEscapesStuckCursorOnlyWithStrongMultiTokenAnchor() throws {
        let lines = (0..<30).map { index -> String in
            if index == 20 {
                return "quantum zephyr obsidian kaleidoscope"
            }
            let tag = "item\(index)"
            return "\(tag)alpha \(tag)beta \(tag)gamma \(tag)delta"
        }
        let script = lines.joined(separator: "\n")
        var matcher = TeleprompterSpeechMatcher(script: script)

        // Target is line 20 (80 tokens ahead), beyond forwardWindow=48 and within recoveryForwardWindow=240.
        let distantPhrase = "quantum zephyr obsidian kaleidoscope"
        // First unmatched update does not jump yet.
        #expect(matcher.advance(withTranscript: distantPhrase) == nil)
        #expect(matcher.cursor == 0)

        // Second consecutive unmatched update with 4 strong tokens recovers.
        let recoveredRaw = matcher.advance(withTranscript: distantPhrase)
        let recovered = try #require(recoveredRaw)
        #expect(recovered.didAdvance)
        #expect(recovered.lineIndex == 20)

        // Short/weak off-script text after being stuck must not jump.
        var shortMatcher = TeleprompterSpeechMatcher(script: script)
        #expect(shortMatcher.advance(withTranscript: "quantum zephyr") == nil)
        #expect(shortMatcher.advance(withTranscript: "quantum zephyr") == nil)
        #expect(shortMatcher.cursor == 0)

        // Low match-ratio text (4 matches mixed with 4 unrelated tokens) must not recover.
        var weakMatcher = TeleprompterSpeechMatcher(script: script)
        let noisyPhrase = "quantum foo zephyr bar obsidian baz kaleidoscope qux"
        #expect(weakMatcher.advance(withTranscript: noisyPhrase) == nil)
        #expect(weakMatcher.advance(withTranscript: noisyPhrase) == nil)
        #expect(weakMatcher.cursor == 0)
    }

    @Test
    func fusesAudioAlternativesAndVisualLipTokensWithStrongFallback() throws {
        let script = "Opening remarks about cloud latency\nSecond chapter explains caching"
        var matcher = TeleprompterSpeechMatcher(script: script)

        // Alternative candidate matches script while primary is noisy.
        let altRaw = matcher.advance(
            audioCandidates: [
                ["random", "noise", "phrase"],
                ["opening", "remarks", "about", "cloud"],
            ],
            visualTokens: ["about", "cloud"]
        )
        let altMatch = try #require(altRaw)
        #expect(altMatch.didAdvance)
        #expect(altMatch.lineIndex == 0)

        // Visual-only fallback advances when >= 2 tokens match with high precision.
        let visualFallbackRaw = matcher.advance(
            audioCandidates: [],
            visualTokens: ["second", "chapter", "explains"]
        )
        let visualFallback = try #require(visualFallbackRaw)
        #expect(visualFallback.didAdvance)
        #expect(visualFallback.lineIndex == 1)

        // Weak single visual token does not advance.
        var weakVisual = TeleprompterSpeechMatcher(script: "Opening remarks about cloud latency")
        #expect(weakVisual.advance(audioCandidates: [], visualTokens: ["cloud"]) == nil)
        #expect(weakVisual.cursor == 0)

        // Visual corroboration breaks tie toward the visually confirmed span.
        let repeatedScript = "hello world alpha beta\nfiller words one two\nhello world gamma delta"
        var tieMatcher = TeleprompterSpeechMatcher(script: repeatedScript)
        let tieBreakRaw = tieMatcher.advance(
            audioCandidates: [
                ["hello", "world", "alpha", "beta"],
                ["hello", "world", "gamma", "delta"],
            ],
            visualTokens: ["gamma", "delta"]
        )
        let tieBreak = try #require(tieBreakRaw)
        #expect(tieBreak.lineIndex == 2)
    }

    @Test
    func preferredRecognitionLocaleRespectsExplicitConfigAndScriptLanguage() {
        let zhSystem = Locale(identifier: "zh-CN")
        let enSystem = Locale(identifier: "en-US")

        #expect(
            TeleprompterSpeechMatcher.preferredRecognitionLocale(
                script: "Hello world",
                configuredLanguage: .traditionalChinese,
                systemLocale: enSystem
            ).identifier == "zh-TW"
        )
        #expect(
            TeleprompterSpeechMatcher.preferredRecognitionLocale(
                script: "大家好，欢迎来到今天的演示。",
                configuredLanguage: nil,
                systemLocale: enSystem
            ).identifier == "zh-CN"
        )
        #expect(
            TeleprompterSpeechMatcher.preferredRecognitionLocale(
                script: "Welcome everyone to our demo.",
                configuredLanguage: nil,
                systemLocale: zhSystem
            ).identifier == "en-US"
        )
        #expect(
            TeleprompterSpeechMatcher.preferredRecognitionLocale(
                script: "大家好，欢迎光临。",
                configuredLanguage: nil,
                systemLocale: Locale(identifier: "zh-HK")
            ).identifier == "zh-HK"
        )
    }

    @Test
    func contextualStringsDeduplicateSkipNoiseAndRespectLimit() {
        let script = "a，你好世界！你好世界。\nWelcome home, Xcode; Swift!"
        let phrases = TeleprompterSpeechMatcher.contextualStrings(from: script, limit: 3)
        #expect(phrases == ["你好世界", "Welcome home", "Xcode"])
        #expect(TeleprompterSpeechMatcher.contextualStrings(from: "", limit: 10).isEmpty)
        #expect(TeleprompterSpeechMatcher.contextualStrings(from: script, limit: 0).isEmpty)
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
                #expect(matcher.cursor - previousCursor <= TeleprompterSpeechMatcher.recoveryForwardWindow)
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
