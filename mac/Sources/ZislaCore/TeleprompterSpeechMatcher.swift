import Foundation

/// Pure, deterministic speech-to-script matcher for teleprompter voice following.
///
/// Tracks a forward-biased cursor over normalized CJK character and Latin word tokens
/// with Traditional-to-Simplified folding, Mandarin Pinyin homophone/fuzzy matching,
/// progressive recovery when local tracking stalls, and audio/lip candidate fusion.
public struct TeleprompterSpeechMatcher: Sendable {
    public struct Token: Equatable, Sendable {
        public let text: String
        public let utf16Start: Int
        public let utf16Length: Int
        public let lineIndex: Int
        public let isCJK: Bool
        public let pinyin: String?
        public let fuzzyPinyin: String?

        public init(
            text: String,
            utf16Start: Int,
            utf16Length: Int,
            lineIndex: Int,
            isCJK: Bool,
            pinyin: String? = nil,
            fuzzyPinyin: String? = nil
        ) {
            self.text = text
            self.utf16Start = utf16Start
            self.utf16Length = utf16Length
            self.lineIndex = lineIndex
            self.isCJK = isCJK
            self.pinyin = pinyin
            self.fuzzyPinyin = fuzzyPinyin
        }
    }

    public struct Match: Equatable, Sendable {
        public let tokenIndex: Int
        public let lineIndex: Int
        public let utf16Start: Int
        public let utf16Length: Int
        public let didAdvance: Bool
    }

    private struct QueryToken {
        let text: String
        let isCJK: Bool
        let pinyin: String?
        let fuzzyPinyin: String?
    }

    private struct WindowSearchResult {
        let tokenIndex: Int
        let adjustedScore: Double
        let rawScore: Double
        let matchedCount: Int
    }

    public static let forwardWindow = 48
    public static let recoveryForwardWindow = 240
    public static let backtrackWindow = 3
    public static let maxQueryTokens = 12
    public static let maxSingleTokenAdvance = 4
    private static let recoveryTriggerCount = 2
    private static let recoveryMinQueryTokens = 4
    private static let recoveryMinMatchedCount = 4
    private static let recoveryMinMatchRatio = 0.72
    private static let visualFallbackMinMatchedCount = 2
    private static let visualFallbackMinMatchRatio = 0.6

    static let fillerTokens: Set<String> = [
        "um", "uh", "erm", "er", "hmm", "hm", "mm",
        "嗯", "呃", "额", "唔",
    ]

    private static let traditionalToSimplified = StringTransform("Traditional-Simplified")

    public private(set) var tokens: [Token] = []
    public private(set) var cursor = 0
    private var consecutiveUnmatchedUpdates = 0

    public init(script: String = "") {
        setScript(script)
    }

    public mutating func setScript(_ script: String) {
        tokens = Self.tokenize(script)
        cursor = 0
        consecutiveUnmatchedUpdates = 0
    }

    /// Re-anchors the cursor to the first token covering or following `offset`.
    public mutating func reanchor(toUTF16Offset offset: Int) {
        let clampedOffset = max(0, offset)
        cursor = tokens.firstIndex { $0.utf16Start + $0.utf16Length > clampedOffset } ?? tokens.count
        consecutiveUnmatchedUpdates = 0
    }

    @discardableResult
    public mutating func advance(withTranscript transcript: String) -> Match? {
        advance(withNormalizedTokens: Self.normalizedTokenTexts(from: transcript))
    }

    @discardableResult
    public mutating func advance(withNormalizedTokens rawTokens: [String]) -> Match? {
        advance(audioCandidates: [rawTokens], visualTokens: [])
    }

    /// Matches primary/alternative audio hypotheses and optional lip-reading tokens against the upcoming script.
    @discardableResult
    public mutating func advance(audioCandidates: [[String]], visualTokens: [String] = []) -> Match? {
        guard !tokens.isEmpty, cursor < tokens.count else { return nil }
        let audioQueries = audioCandidates
            .map { Self.makeQueryTokens(from: Array($0.suffix(Self.maxQueryTokens))) }
            .filter { !$0.isEmpty }
        let visualQuery = Self.makeQueryTokens(from: Array(visualTokens.suffix(Self.maxQueryTokens)))
        guard !audioQueries.isEmpty || !visualQuery.isEmpty else { return nil }

        let localStart = max(0, cursor - Self.backtrackWindow)
        let localEnd = min(tokens.count, cursor + Self.forwardWindow)

        let visualLocalResult = visualQuery.isEmpty
            ? nil
            : searchWindow(
                query: visualQuery,
                start: localStart,
                end: localEnd,
                distancePenalty: 0.08,
                requiresMatchThreshold: false
            )

        var bestAudioResult: WindowSearchResult?
        var bestAudioScore = -Double.infinity
        for query in audioQueries {
            guard let result = searchWindow(
                query: query,
                start: localStart,
                end: localEnd,
                distancePenalty: 0.08,
                requiresMatchThreshold: true
            ) else { continue }
            var combinedScore = result.adjustedScore
            if let visual = visualLocalResult,
               visual.matchedCount >= 1,
               abs(visual.tokenIndex - result.tokenIndex) <= 6 {
                combinedScore += 0.6 * Double(min(visual.matchedCount, 3))
            }
            if combinedScore > bestAudioScore {
                bestAudioScore = combinedScore
                bestAudioResult = result
            }
        }

        if let winner = bestAudioResult {
            consecutiveUnmatchedUpdates = 0
            return commitMatch(tokenIndex: winner.tokenIndex)
        }

        if let visual = visualLocalResult,
           visual.matchedCount >= Self.visualFallbackMinMatchedCount,
           Double(visual.matchedCount) / Double(visualQuery.count) >= Self.visualFallbackMinMatchRatio,
           meetsLocalThreshold(result: visual, queryCount: visualQuery.count) {
            consecutiveUnmatchedUpdates = 0
            return commitMatch(tokenIndex: visual.tokenIndex)
        }

        guard !audioQueries.isEmpty else { return nil }
        consecutiveUnmatchedUpdates += 1

        guard consecutiveUnmatchedUpdates >= Self.recoveryTriggerCount else { return nil }
        let recoveryEnd = min(tokens.count, cursor + Self.recoveryForwardWindow)
        guard recoveryEnd > localEnd else { return nil }

        let visualRecoveryResult = visualQuery.isEmpty
            ? nil
            : searchWindow(
                query: visualQuery,
                start: cursor,
                end: recoveryEnd,
                distancePenalty: 0.01,
                requiresMatchThreshold: false
            )

        var bestRecovery: WindowSearchResult?
        var bestRecoveryScore = -Double.infinity
        for query in audioQueries where query.count >= Self.recoveryMinQueryTokens {
            guard let result = searchWindow(
                query: query,
                start: cursor,
                end: recoveryEnd,
                distancePenalty: 0.01,
                requiresMatchThreshold: false
            ) else { continue }
            let ratio = Double(result.matchedCount) / Double(query.count)
            guard result.matchedCount >= Self.recoveryMinMatchedCount,
                  ratio >= Self.recoveryMinMatchRatio else {
                continue
            }
            var combinedScore = result.adjustedScore
            if let visual = visualRecoveryResult,
               visual.matchedCount >= 1,
               abs(visual.tokenIndex - result.tokenIndex) <= 6 {
                combinedScore += 0.6 * Double(min(visual.matchedCount, 3))
            }
            if combinedScore > bestRecoveryScore {
                bestRecoveryScore = combinedScore
                bestRecovery = result
            }
        }

        guard let recovered = bestRecovery else { return nil }
        consecutiveUnmatchedUpdates = 0
        return commitMatch(tokenIndex: recovered.tokenIndex)
    }

    public static func preferredRecognitionLocale(
        script: String,
        configuredLanguage: AppLanguage?,
        systemLocale: Locale = .autoupdatingCurrent
    ) -> Locale {
        if let configuredLanguage {
            return switch configuredLanguage {
            case .simplifiedChinese: Locale(identifier: "zh-CN")
            case .traditionalChinese: Locale(identifier: "zh-TW")
            case .english: Locale(identifier: "en-US")
            default: configuredLanguage.locale
            }
        }

        var ideographicCount = 0
        var latinCount = 0
        for scalar in script.unicodeScalars {
            if scalar.properties.isIdeographic {
                ideographicCount += 1
            } else if scalar.isASCII, Character(scalar).isLetter {
                latinCount += 1
            }
        }

        let systemLanguageCode = systemLocale.language.languageCode?.identifier.lowercased()
        if ideographicCount > latinCount {
            return systemLanguageCode == "zh" ? systemLocale : Locale(identifier: "zh-CN")
        }
        if latinCount > ideographicCount {
            return systemLanguageCode == "en" ? systemLocale : Locale(identifier: "en-US")
        }
        return systemLocale
    }

    public static func contextualStrings(from script: String, limit: Int = 120) -> [String] {
        guard !script.isEmpty, limit > 0 else { return [] }
        let separators = CharacterSet.newlines
            .union(.init(charactersIn: "，。！？；：、,.!?;:()（）「」『』“”\"'[]【】"))
        var result: [String] = []
        var seen = Set<String>()
        for rawPart in script.components(separatedBy: separators) {
            let trimmed = rawPart.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            let hasCJK = trimmed.contains(where: isCJKCharacter)
            guard hasCJK || trimmed.count >= 2 else { continue }
            if seen.insert(trimmed).inserted {
                result.append(trimmed)
                if result.count >= limit { break }
            }
        }
        return result
    }

    public static func normalizedTokenTexts(from text: String) -> [String] {
        tokenize(text).map(\.text)
    }

    public static func tokenize(_ text: String) -> [Token] {
        guard !text.isEmpty else { return [] }
        var result: [Token] = []
        var pinyinCache: [String: (pinyin: String, fuzzy: String)] = [:]
        var utf16Offset = 0
        var lineIndex = 0
        var wordStartOffset = 0
        var wordLength = 0
        var wordBuffer = ""
        var wordLineIndex = 0

        func flushWord() {
            guard !wordBuffer.isEmpty else { return }
            let normalized = normalize(wordBuffer)
            if !normalized.isEmpty, !fillerTokens.contains(normalized) {
                result.append(Token(
                    text: normalized,
                    utf16Start: wordStartOffset,
                    utf16Length: wordLength,
                    lineIndex: wordLineIndex,
                    isCJK: false
                ))
            }
            wordBuffer.removeAll(keepingCapacity: true)
            wordLength = 0
        }

        for character in text {
            let charUTF16Length = character.utf16.count
            if character.isNewline {
                flushWord()
                lineIndex += 1
            } else if isCJKCharacter(character) {
                flushWord()
                let normalized = normalizeCJK(String(character))
                if !normalized.isEmpty, !fillerTokens.contains(normalized) {
                    let keys = cachedMandarinKeys(for: normalized, cache: &pinyinCache)
                    result.append(Token(
                        text: normalized,
                        utf16Start: utf16Offset,
                        utf16Length: charUTF16Length,
                        lineIndex: lineIndex,
                        isCJK: true,
                        pinyin: keys?.pinyin,
                        fuzzyPinyin: keys?.fuzzy
                    ))
                }
            } else if character.isLetter || character.isNumber {
                if wordBuffer.isEmpty {
                    wordStartOffset = utf16Offset
                    wordLineIndex = lineIndex
                }
                wordBuffer.append(character)
                wordLength += charUTF16Length
            } else {
                flushWord()
            }
            utf16Offset += charUTF16Length
        }
        flushWord()
        return result
    }

    private mutating func commitMatch(tokenIndex: Int) -> Match {
        let matched = tokens[tokenIndex]
        let nextCursor = tokenIndex + 1
        // Hold steady when the best match lies behind the cursor to suppress partial-ASR jitter.
        let didAdvance = nextCursor > cursor
        if didAdvance {
            cursor = nextCursor
        }
        return Match(
            tokenIndex: tokenIndex,
            lineIndex: matched.lineIndex,
            utf16Start: matched.utf16Start,
            utf16Length: matched.utf16Length,
            didAdvance: didAdvance
        )
    }

    private func searchWindow(
        query: [QueryToken],
        start windowStart: Int,
        end windowEnd: Int,
        distancePenalty: Double,
        requiresMatchThreshold: Bool
    ) -> WindowSearchResult? {
        let windowCount = windowEnd - windowStart
        let queryCount = query.count
        guard windowCount > 0, queryCount > 0 else { return nil }

        var previousRow = [Double](repeating: 0, count: windowCount + 1)
        var currentRow = [Double](repeating: 0, count: windowCount + 1)
        var previousMatchCount = [Int](repeating: 0, count: windowCount + 1)
        var currentMatchCount = [Int](repeating: 0, count: windowCount + 1)

        var bestAdjustedScore = -Double.infinity
        var bestRawScore = 0.0
        var bestMatchedCount = 0
        var bestTokenIndex = windowStart

        for i in 1...queryCount {
            currentRow[0] = 0
            currentMatchCount[0] = 0
            let spokenToken = query[i - 1]
            for j in 1...windowCount {
                let scriptIndex = windowStart + j - 1
                let scriptToken = tokens[scriptIndex]
                let similarity = Self.tokenSimilarity(spoken: spokenToken, script: scriptToken)
                let substitution = previousRow[j - 1] + similarity
                let skipScript = currentRow[j - 1] - 1.0
                let skipSpoken = previousRow[j] - 0.8

                var cellScore = 0.0
                var cellMatched = 0
                if substitution >= skipScript, substitution >= skipSpoken, substitution > 0 {
                    cellScore = substitution
                    cellMatched = previousMatchCount[j - 1] + (similarity > 0 ? 1 : 0)
                } else if skipScript >= skipSpoken, skipScript > 0 {
                    cellScore = skipScript
                    cellMatched = currentMatchCount[j - 1]
                } else if skipSpoken > 0 {
                    cellScore = skipSpoken
                    cellMatched = previousMatchCount[j]
                }

                currentRow[j] = cellScore
                currentMatchCount[j] = cellMatched

                guard cellScore > 0 else { continue }
                let forwardDistance = max(0, scriptIndex - cursor - 2)
                let adjustedScore = cellScore - distancePenalty * Double(forwardDistance)
                if adjustedScore > bestAdjustedScore {
                    bestAdjustedScore = adjustedScore
                    bestRawScore = cellScore
                    bestMatchedCount = cellMatched
                    bestTokenIndex = scriptIndex
                }
            }
            swap(&previousRow, &currentRow)
            swap(&previousMatchCount, &currentMatchCount)
        }

        let result = WindowSearchResult(
            tokenIndex: bestTokenIndex,
            adjustedScore: bestAdjustedScore,
            rawScore: bestRawScore,
            matchedCount: bestMatchedCount
        )
        if requiresMatchThreshold, !meetsLocalThreshold(result: result, queryCount: queryCount) {
            return nil
        }
        return bestRawScore > 0 ? result : nil
    }

    private func meetsLocalThreshold(result: WindowSearchResult, queryCount: Int) -> Bool {
        if queryCount == 1 {
            return result.rawScore >= 2.0 && result.tokenIndex <= cursor + Self.maxSingleTokenAdvance
        }
        return result.adjustedScore >= 2.8
    }

    private static func makeQueryTokens(from rawTokens: [String]) -> [QueryToken] {
        var pinyinCache: [String: (pinyin: String, fuzzy: String)] = [:]
        return rawTokens.compactMap { raw in
            let isCJK = raw.contains(where: isCJKCharacter)
            let normalized = isCJK ? normalizeCJK(raw) : normalize(raw)
            guard !normalized.isEmpty, !fillerTokens.contains(normalized) else { return nil }
            let keys = isCJK ? cachedMandarinKeys(for: normalized, cache: &pinyinCache) : nil
            return QueryToken(
                text: normalized,
                isCJK: isCJK,
                pinyin: keys?.pinyin,
                fuzzyPinyin: keys?.fuzzy
            )
        }
    }

    private static func normalize(_ raw: String) -> String {
        raw.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
    }

    private static func normalizeCJK(_ raw: String) -> String {
        let simplified = raw.applyingTransform(traditionalToSimplified, reverse: false) ?? raw
        return normalize(simplified)
    }

    private static func cachedMandarinKeys(
        for simplifiedCJK: String,
        cache: inout [String: (pinyin: String, fuzzy: String)]
    ) -> (pinyin: String, fuzzy: String)? {
        if let existing = cache[simplifiedCJK] {
            return existing
        }
        guard simplifiedCJK.unicodeScalars.contains(where: { $0.properties.isIdeographic }),
              let latin = simplifiedCJK
                  .applyingTransform(.toLatin, reverse: false)?
                  .applyingTransform(.stripDiacritics, reverse: false) else {
            return nil
        }
        let pinyin = latin.lowercased().filter { $0.isASCII && $0.isLetter }
        guard !pinyin.isEmpty else { return nil }
        let entry = (pinyin: pinyin, fuzzy: fuzzyMandarinKey(pinyin))
        cache[simplifiedCJK] = entry
        return entry
    }

    private static func fuzzyMandarinKey(_ pinyin: String) -> String {
        pinyin
            .replacingOccurrences(of: "zh", with: "z")
            .replacingOccurrences(of: "ch", with: "c")
            .replacingOccurrences(of: "sh", with: "s")
            .replacingOccurrences(of: "ing", with: "in")
            .replacingOccurrences(of: "eng", with: "en")
            .replacingOccurrences(of: "ang", with: "an")
            .replacingOccurrences(of: "l", with: "n")
            .replacingOccurrences(of: "f", with: "h")
    }

    private static func tokenSimilarity(spoken: QueryToken, script: Token) -> Double {
        if spoken.text == script.text {
            return 2.0
        }
        if script.isCJK || spoken.isCJK {
            guard script.isCJK, spoken.isCJK else { return -0.8 }
            if let spokenPinyin = spoken.pinyin, let scriptPinyin = script.pinyin, spokenPinyin == scriptPinyin {
                return 1.65
            }
            if let spokenFuzzy = spoken.fuzzyPinyin, let scriptFuzzy = script.fuzzyPinyin, spokenFuzzy == scriptFuzzy {
                return 1.25
            }
            return -0.8
        }
        let minLength = min(spoken.text.count, script.text.count)
        let maxLength = max(spoken.text.count, script.text.count)
        guard maxLength <= 64 else { return -0.8 }
        if maxLength >= 4 {
            let maxAllowedDistance = maxLength >= 7 ? 2 : 1
            let distance = boundedEditDistance(Array(spoken.text), Array(script.text), limit: maxAllowedDistance)
            if distance <= maxAllowedDistance {
                return 1.4
            }
        }
        if minLength >= 3, spoken.text.hasPrefix(script.text) || script.text.hasPrefix(spoken.text) {
            return 1.2
        }
        return -0.8
    }

    private static func boundedEditDistance(_ lhs: [Character], _ rhs: [Character], limit: Int) -> Int {
        if abs(lhs.count - rhs.count) > limit { return limit + 1 }
        var previous = Array(0...rhs.count)
        var current = [Int](repeating: 0, count: rhs.count + 1)
        for i in 1...lhs.count {
            current[0] = i
            var rowMinimum = i
            for j in 1...rhs.count {
                let cost = lhs[i - 1] == rhs[j - 1] ? 0 : 1
                let value = min(
                    min(previous[j] + 1, current[j - 1] + 1),
                    previous[j - 1] + cost
                )
                current[j] = value
                rowMinimum = min(rowMinimum, value)
            }
            if rowMinimum > limit { return limit + 1 }
            swap(&previous, &current)
        }
        return previous[rhs.count]
    }

    private static func isCJKCharacter(_ character: Character) -> Bool {
        character.unicodeScalars.contains { scalar in
            switch scalar.value {
            case 0x3040...0x30FF, 0x3400...0x9FFF, 0xAC00...0xD7AF, 0xF900...0xFAFF, 0x20000...0x3134F:
                true
            default:
                false
            }
        }
    }
}
