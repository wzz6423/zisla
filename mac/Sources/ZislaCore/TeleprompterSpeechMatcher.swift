import Foundation

/// Pure, deterministic speech-to-script matcher for teleprompter voice following.
///
/// Tracks a forward-biased cursor over normalized CJK character and Latin word tokens,
/// matching only a trailing spoken window against a bounded region around the cursor so
/// repeated phrases later in long scripts cannot hijack scrolling.
public struct TeleprompterSpeechMatcher: Sendable {
    public struct Token: Equatable, Sendable {
        public let text: String
        public let utf16Start: Int
        public let utf16Length: Int
        public let lineIndex: Int
        public let isCJK: Bool

        public init(text: String, utf16Start: Int, utf16Length: Int, lineIndex: Int, isCJK: Bool) {
            self.text = text
            self.utf16Start = utf16Start
            self.utf16Length = utf16Length
            self.lineIndex = lineIndex
            self.isCJK = isCJK
        }
    }

    public struct Match: Equatable, Sendable {
        public let tokenIndex: Int
        public let lineIndex: Int
        public let utf16Start: Int
        public let utf16Length: Int
        public let didAdvance: Bool
    }

    public static let forwardWindow = 36
    public static let backtrackWindow = 3
    public static let maxQueryTokens = 12
    public static let maxSingleTokenAdvance = 4

    static let fillerTokens: Set<String> = [
        "um", "uh", "erm", "er", "hmm", "hm", "mm",
        "嗯", "呃", "额", "唔",
    ]

    public private(set) var tokens: [Token] = []
    public private(set) var cursor = 0

    public init(script: String = "") {
        setScript(script)
    }

    public mutating func setScript(_ script: String) {
        tokens = Self.tokenize(script)
        cursor = 0
    }

    /// Re-anchors the cursor to the first token covering or following `offset`.
    public mutating func reanchor(toUTF16Offset offset: Int) {
        let clampedOffset = max(0, offset)
        cursor = tokens.firstIndex { $0.utf16Start + $0.utf16Length > clampedOffset } ?? tokens.count
    }

    @discardableResult
    public mutating func advance(withTranscript transcript: String) -> Match? {
        advance(withNormalizedTokens: Self.normalizedTokenTexts(from: transcript))
    }

    @discardableResult
    public mutating func advance(withNormalizedTokens rawTokens: [String]) -> Match? {
        guard !tokens.isEmpty, !rawTokens.isEmpty, cursor < tokens.count else { return nil }
        let query = Array(rawTokens.suffix(Self.maxQueryTokens))
        let windowStart = max(0, cursor - Self.backtrackWindow)
        let windowEnd = min(tokens.count, cursor + Self.forwardWindow)

        let windowCount = windowEnd - windowStart
        let queryCount = query.count
        var previousRow = [Double](repeating: 0, count: windowCount + 1)
        var currentRow = [Double](repeating: 0, count: windowCount + 1)

        var bestAdjustedScore = -Double.infinity
        var bestRawScore = 0.0
        var bestTokenIndex = windowStart

        for i in 1...queryCount {
            currentRow[0] = 0
            let spokenToken = query[i - 1]
            for j in 1...windowCount {
                let scriptIndex = windowStart + j - 1
                let scriptToken = tokens[scriptIndex]
                let substitution = previousRow[j - 1] + Self.tokenSimilarity(spoken: spokenToken, script: scriptToken)
                let skipScript = currentRow[j - 1] - 1.0
                let skipSpoken = previousRow[j] - 0.8
                let cellScore = max(0, max(substitution, max(skipScript, skipSpoken)))
                currentRow[j] = cellScore

                guard cellScore > 0 else { continue }
                let forwardDistance = max(0, scriptIndex - cursor - 2)
                let adjustedScore = cellScore - 0.08 * Double(forwardDistance)
                if adjustedScore > bestAdjustedScore {
                    bestAdjustedScore = adjustedScore
                    bestRawScore = cellScore
                    bestTokenIndex = scriptIndex
                }
            }
            swap(&previousRow, &currentRow)
        }

        if queryCount == 1 {
            guard bestRawScore >= 2.0, bestTokenIndex <= cursor + Self.maxSingleTokenAdvance else {
                return nil
            }
        } else {
            guard bestAdjustedScore >= 2.8 else {
                return nil
            }
        }

        let matched = tokens[bestTokenIndex]
        let nextCursor = bestTokenIndex + 1
        // Hold steady when the best match lies behind the cursor to suppress partial-ASR jitter.
        let didAdvance = nextCursor > cursor
        if didAdvance {
            cursor = nextCursor
        }
        return Match(
            tokenIndex: bestTokenIndex,
            lineIndex: matched.lineIndex,
            utf16Start: matched.utf16Start,
            utf16Length: matched.utf16Length,
            didAdvance: didAdvance
        )
    }

    public static func normalizedTokenTexts(from text: String) -> [String] {
        tokenize(text).map(\.text)
    }

    public static func tokenize(_ text: String) -> [Token] {
        guard !text.isEmpty else { return [] }
        var result: [Token] = []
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
                let normalized = normalize(String(character))
                if !normalized.isEmpty, !fillerTokens.contains(normalized) {
                    result.append(Token(
                        text: normalized,
                        utf16Start: utf16Offset,
                        utf16Length: charUTF16Length,
                        lineIndex: lineIndex,
                        isCJK: true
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

    private static func normalize(_ raw: String) -> String {
        raw.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
    }

    private static func tokenSimilarity(spoken: String, script: Token) -> Double {
        if spoken == script.text {
            return 2.0
        }
        guard !script.isCJK, !spoken.contains(where: isCJKCharacter) else {
            return -1.0
        }
        let maxLength = max(spoken.count, script.text.count)
        guard maxLength >= 4, maxLength <= 64 else {
            return -1.0
        }
        let maxAllowedDistance = maxLength >= 7 ? 2 : 1
        let distance = boundedEditDistance(Array(spoken), Array(script.text), limit: maxAllowedDistance)
        return distance <= maxAllowedDistance ? 1.4 : -1.0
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
