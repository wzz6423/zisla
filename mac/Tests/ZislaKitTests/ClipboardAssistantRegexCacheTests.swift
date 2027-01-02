import Foundation
import Testing
import ZislaCore

@testable import ZislaKit

@Suite(.serialized)
struct ClipboardAssistantRegexCacheTests {
    private let allKinds = Set(ClipboardAssistantKind.allCases)
    private let utc = TimeZone(secondsFromGMT: 0)!
    private let now = Date(timeIntervalSince1970: 1_789_992_000)

    @Test
    func ordinaryTextsDoNotRecompileRegexesAfterColdPass() {
        ClipboardAssistantRegexCache.resetCompileCount()
        let probePattern = "^(?:zisla-regex-cache-probe-\(UUID().uuidString))$"
        #expect(ClipboardAssistantRegexCache.regex(probePattern) != nil)
        #expect(ClipboardAssistantRegexCache.currentCompileCount == 1, "Cold lookup must compile a new pattern once")
        #expect(ClipboardAssistantRegexCache.regex(probePattern) != nil)
        #expect(ClipboardAssistantRegexCache.currentCompileCount == 1, "Repeat lookup must reuse the cached regex")

        _ = ClipboardAssistantDetector.detect(
            text: "hello world",
            enabledKinds: allKinds,
            now: now,
            timeZone: utc,
            locale: Locale(identifier: "en_US")
        )
        let afterCold = ClipboardAssistantRegexCache.currentCompileCount

        let ordinaryInputs = [
            "good morning team",
            "please review this note",
            "coffee break at the lounge",
            "project status looks steady",
            "let us revisit later",
            "plain clipboard sentence",
            "another harmless snippet",
            "remember to check settings",
            "draft outline for next quarter",
            "simple reminder message",
            "random words without patterns",
            "quiet afternoon in the office",
            "reading documentation carefully",
            "updated changelog summary",
            "notes from the hallway chat",
            "nothing special to parse here",
            "keep this line unformatted",
            "ordinary English phrase",
            "just copying regular prose",
            "final warm cache iteration",
        ]
        #expect(ordinaryInputs.count == 20)

        for input in ordinaryInputs {
            _ = ClipboardAssistantDetector.detect(
                text: input,
                enabledKinds: allKinds,
                now: now,
                timeZone: utc,
                locale: Locale(identifier: "en_US")
            )
        }

        #expect(
            ClipboardAssistantRegexCache.currentCompileCount == afterCold,
            "Expected zero new regex compilations across 20 warm ordinary inputs"
        )
    }

    @Test
    func structuredDetectionsMatchAndReuseCompiledRegexes() {
        let samples: [(text: String, kind: ClipboardAssistantKind)] = [
            ("10 km to miles", .conversion),
            ("UA123", .flight),
            ("SF1234567890123", .tracking),
            ("北京市海淀区中关村大街27号", .address),
        ]

        for sample in samples {
            let result = ClipboardAssistantDetector.detect(
                text: sample.text,
                enabledKinds: allKinds,
                now: now,
                timeZone: utc,
                locale: Locale(identifier: "en_US"),
                countryCode: "CN"
            )
            #expect(result?.kind == sample.kind, "Expected \(sample.text) to detect as \(sample.kind)")
        }

        ClipboardAssistantRegexCache.resetCompileCount()
        for sample in samples {
            let result = ClipboardAssistantDetector.detect(
                text: sample.text,
                enabledKinds: allKinds,
                now: now,
                timeZone: utc,
                locale: Locale(identifier: "en_US"),
                countryCode: "CN"
            )
            #expect(result?.kind == sample.kind, "Expected repeat detection for \(sample.text) to remain \(sample.kind)")
        }

        #expect(
            ClipboardAssistantRegexCache.currentCompileCount == 0,
            "Expected zero regex recompilations when repeating structured detections"
        )
    }
}
