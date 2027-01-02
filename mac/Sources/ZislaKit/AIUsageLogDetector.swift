import CoreFoundation
import Darwin
import Foundation
import ZislaCore
import zstd

/// Reads recorded token usage from the structured session logs of local AI tools.
/// Persists only usage metadata; bounded in-memory document evidence verifies legacy identities during upgrades.
public final class AIUsageLogDetector: AIUsageDetecting {
    private struct TokenUsage {
        var input: Int
        var output: Int
    }

    private struct UsageContext {
        var usage: [String: Any]
        var model: String?
        var timestamp: Date
        var path: String
        var location: [AIGenericUsageContext.PathComponent]
    }

    private struct Candidate {
        var provider: AIProvider
        var url: URL
        var modificationDate: Date
        var changeDate: Date?
        var size: UInt64
        var originalCodexPath: String? = nil
    }

    private struct CachedSamples {
        var modificationDate: Date
        var changeDate: Date?
        var size: UInt64
        var samples: [AIUsageSample]
        var readerState: IncrementalJSONLReader.State?
        var parserState: ParserState?
        var edgeHash: UInt64?
    }

    private struct ParserState {
        var codexPriorTotal: TokenUsage?
        var codexModel: String?
        var genericRootOrdinal = 0
        var grokPriorUsageBySession: [String: TokenUsage] = [:]
        var grokPriorUsageByPrompt: [String: [String: TokenUsage]] = [:]
        var copilotHasDetailedUsage = false
    }

    private struct LogData {
        var data: Data
    }

    private struct RecordHeader: Decodable {
        var type: String?
    }

    public let codexSessionsDirectory: URL
    public let claudeProjectsDirectory: URL
    public let geminiSessionsDirectory: URL
    public let grokSessionsDirectory: URL
    public let qwenProjectsDirectory: URL
    public let piSessionsDirectory: URL
    public let museSessionsDirectory: URL
    public let qoderRoots: [URL]
    public let copilotUsageLogRoots: [URL]
    public let maxFilesPerProvider: Int
    public let maxBytesPerFile: Int
    public let maxSamplesPerFile: Int

    private var enabledProviders: Set<AIProvider>
    private let initiallyEnabledProviders: Set<AIProvider>
    private let additionalLogFiles: [AIProvider: [URL]]
    private let fileManager: FileManager
    private let scanInterval: TimeInterval
    private var cache: [String: CachedSamples] = [:]
    private var lastScanAt: Date = .distantPast
    private var remainingEvidenceBytes = AIGenericUsageContext.maximumEvidenceBytes

    private static let contentHashOffset: UInt64 = 14_695_981_039_346_656_037
    private static let contentHashPrime: UInt64 = 1_099_511_628_211
    static let incrementalVerificationBytes = 4 * 1_024

    static func incrementalVerificationByteCount(for fileSize: UInt64) -> UInt64 {
        guard fileSize > 0 else { return 0 }
        let bytesPerEdge = incrementalVerificationBytesPerEdge(for: fileSize)
        return fileSize > bytesPerEdge ? bytesPerEdge * 2 : bytesPerEdge
    }

    private static func incrementalVerificationBytesPerEdge(for fileSize: UInt64) -> UInt64 {
        min(UInt64(incrementalVerificationBytes), max(1, fileSize / 2))
    }

    public init(
        codexSessionsDirectory: URL? = nil,
        claudeProjectsDirectory: URL? = nil,
        geminiSessionsDirectory: URL? = nil,
        grokSessionsDirectory: URL? = nil,
        qwenProjectsDirectory: URL? = nil,
        piSessionsDirectory: URL? = nil,
        museSessionsDirectory: URL? = nil,
        qoderRoots: [URL]? = nil,
        copilotUsageLogRoots: [URL]? = nil,
        maxFilesPerProvider: Int = .max,
        maxBytesPerFile: Int = .max,
        maxSamplesPerFile: Int = .max,
        scanInterval: TimeInterval = 60,
        enabledProviders: Set<AIProvider> = Set(AIProvider.allCases),
        additionalLogFiles: [AIProvider: [URL]] = [:],
        environment: [String: String] = ProcessInfo.processInfo.environment,
        fileManager: FileManager = .default
    ) {
        func configuredHome(_ key: String, fallback: URL) -> URL {
            guard let path = environment[key], path.hasPrefix("/") else { return fallback }
            return URL(fileURLWithPath: path, isDirectory: true)
        }

        let home = fileManager.homeDirectoryForCurrentUser
        self.codexSessionsDirectory = codexSessionsDirectory
            ?? configuredHome("CODEX_HOME", fallback: home.appendingPathComponent(".codex", isDirectory: true))
            .appendingPathComponent("sessions", isDirectory: true)
        self.claudeProjectsDirectory = claudeProjectsDirectory
            ?? configuredHome("CLAUDE_CONFIG_DIR", fallback: home.appendingPathComponent(".claude", isDirectory: true))
            .appendingPathComponent("projects", isDirectory: true)
        self.geminiSessionsDirectory = geminiSessionsDirectory
            ?? configuredHome("GEMINI_CLI_HOME", fallback: home).appendingPathComponent(".gemini/tmp", isDirectory: true)
        self.grokSessionsDirectory = grokSessionsDirectory
            ?? home.appendingPathComponent(".grok/sessions", isDirectory: true)
        self.qwenProjectsDirectory = qwenProjectsDirectory
            ?? QwenSessionActivityDetector.defaultProjectsDirectory(home: home, environment: environment)
        self.piSessionsDirectory = piSessionsDirectory
            ?? home.appendingPathComponent(".pi/agent/sessions", isDirectory: true)
        self.museSessionsDirectory = museSessionsDirectory ?? MuseUsageParser.defaultSessionsDirectory(home: home)
        self.qoderRoots = qoderRoots
            ?? (enabledProviders.contains(.coder) ? QoderSessionActivityDetector.defaultConfigRoots(home: home, fileManager: fileManager) : [])
        self.copilotUsageLogRoots = copilotUsageLogRoots ?? [
            home.appendingPathComponent(".copilot/logs", isDirectory: true),
            home.appendingPathComponent(".copilot/diagnostics", isDirectory: true),
            home.appendingPathComponent(
                "Library/Application Support/Code/User/globalStorage/github.copilot-chat/diagnostics",
                isDirectory: true
            ),
            home.appendingPathComponent(
                "Library/Application Support/Code - Insiders/User/globalStorage/github.copilot-chat/diagnostics",
                isDirectory: true
            ),
        ]
        self.maxFilesPerProvider = max(1, maxFilesPerProvider)
        self.maxBytesPerFile = max(4_096, maxBytesPerFile)
        self.maxSamplesPerFile = max(1, maxSamplesPerFile)
        self.scanInterval = max(0, scanInterval)
        self.enabledProviders = enabledProviders
        self.initiallyEnabledProviders = enabledProviders
        self.additionalLogFiles = additionalLogFiles
        self.fileManager = fileManager
    }

    public func usageSamples() throws -> [AIUsageSample] {
        let now = Date()
        if now.timeIntervalSince(lastScanAt) < scanInterval {
            return uniqueSamples(cache.values.flatMap(\.samples))
        }
        lastScanAt = now
        remainingEvidenceBytes = AIGenericUsageContext.maximumEvidenceBytes
        for key in cache.keys {
            let storedSamples = cache[key]!.samples
            cache[key]?.samples = storedSamples.map { sample in
                var value = sample
                value.genericContext = nil
                return value
            }
        }
        let candidates = allCandidates()
        let keys = Set(candidates.map(cacheKey(for:)))
        cache = cache.filter { keys.contains($0.key) }

        var samples: [AIUsageSample] = []
        for candidate in candidates.sorted(by: { cacheKey(for: $0) < cacheKey(for: $1) }) {
            let key = cacheKey(for: candidate)
            if let cached = cache[key],
               cached.modificationDate == candidate.modificationDate,
               cached.changeDate == candidate.changeDate,
               cached.size == candidate.size {
                samples.append(contentsOf: cached.samples)
                continue
            }
            let updated = autoreleasepool {
                parsedSamples(for: candidate, cached: cache[key])
            }
            cache[key] = updated
            samples.append(contentsOf: updated.samples)
        }

        return uniqueSamples(samples)
    }

    public func usageDidPersist() {
        for key in cache.keys {
            cache[key]?.samples.removeAll(keepingCapacity: false)
        }
        lastScanAt = .distantPast
    }

    public func configureEnabledProviders(_ providers: Set<AIProvider>) {
        let narrowed = initiallyEnabledProviders.intersection(providers)
        guard enabledProviders != narrowed else { return }
        enabledProviders = narrowed
        lastScanAt = .distantPast
    }

    private func uniqueSamples(_ samples: [AIUsageSample]) -> [AIUsageSample] {
        var unique: [String: AIUsageSample] = [:]
        for sample in samples {
            guard let sourceID = sample.sourceID else { continue }
            if let existing = unique[sourceID] {
                if sample.legacySourceID != nil {
                    guard sample.inputTokens >= existing.inputTokens, sample.outputTokens >= existing.outputTokens,
                          sample.inputTokens > existing.inputTokens || sample.outputTokens > existing.outputTokens else { continue }
                } else if existing.timestamp <= sample.timestamp {
                    continue
                }
            }
            unique[sourceID] = sample
        }
        return unique.values.sorted {
            if $0.timestamp != $1.timestamp { return $0.timestamp < $1.timestamp }
            return ($0.sourceID ?? "") < ($1.sourceID ?? "")
        }
    }

    private func allCandidates() -> [Candidate] {
        var result: [Candidate] = []
        result.append(contentsOf: codexCandidates())
        result.append(contentsOf: candidates(
            provider: .claude,
            root: claudeProjectsDirectory
        ))
        result.append(contentsOf: candidates(
            provider: .gemini,
            root: geminiSessionsDirectory
        ))
        result.append(contentsOf: candidates(
            provider: .grok,
            root: grokSessionsDirectory
        ))
        result.append(contentsOf: candidates(
            provider: .qwen,
            root: qwenProjectsDirectory
        ))
        result.append(contentsOf: candidates(
            provider: .pi,
            root: piSessionsDirectory
        ))
        result.append(contentsOf: candidates(provider: .muse, root: museSessionsDirectory))
        for root in qoderRoots {
            result.append(contentsOf: candidates(provider: .coder, root: root))
        }
        for root in copilotUsageLogRoots {
            result.append(contentsOf: candidates(provider: .copilot, root: root))
        }
        for (provider, urls) in additionalLogFiles where enabledProviders.contains(provider) {
            for url in urls where accepts(url, for: provider, explicitFile: true) {
                guard let values = try? url.resourceValues(forKeys: [
                    .isRegularFileKey, .contentModificationDateKey, .fileSizeKey,
                ]), values.isRegularFile == true else { continue }
                result.append(Candidate(
                    provider: provider, url: url.standardizedFileURL,
                    modificationDate: values.contentModificationDate ?? .distantPast,
                    changeDate: Self.fileChangeDate(for: url), size: UInt64(max(0, values.fileSize ?? 0)),
                    originalCodexPath: provider == .codex ? originalCodexPath(for: url) : nil
                ))
            }
        }
        var seen: Set<String> = []
        return result.filter { seen.insert(cacheKey(for: $0)).inserted }
    }

    private func codexCandidates() -> [Candidate] {
        let active = candidates(provider: .codex, root: codexSessionsDirectory)
        guard codexSessionsDirectory.lastPathComponent == "sessions" else { return newestCandidates(active) }
        let archiveDirectory = codexSessionsDirectory.deletingLastPathComponent()
            .appendingPathComponent("archived_sessions", isDirectory: true)
        let archived = candidates(provider: .codex, root: archiveDirectory, isCodexArchive: true)
        guard !archived.isEmpty else { return newestCandidates(active) }
        let activePaths = Set(active.map(identityPath(for:)))
        return newestCandidates(active + archived.filter { !activePaths.contains(identityPath(for: $0)) })
    }

    private func candidates(provider: AIProvider, root: URL, isCodexArchive: Bool = false) -> [Candidate] {
        guard enabledProviders.contains(provider),
              fileManager.fileExists(atPath: root.path),
              let enumerator = fileManager.enumerator(
                  at: root,
                  includingPropertiesForKeys: [
                      .isRegularFileKey,
                      .contentModificationDateKey,
                      .fileSizeKey,
                  ],
                  options: isCodexArchive ? [.skipsHiddenFiles, .skipsSubdirectoryDescendants] : [.skipsHiddenFiles]
              ) else {
            return []
        }

        var result: [Candidate] = []
        for case let url as URL in enumerator {
            // Shallow enumeration can resolve aliases that the active scan kept in its source IDs.
            let originalCodexPath = isCodexArchive
                ? originalCodexPath(for: root.appendingPathComponent(url.lastPathComponent))
                : nil
            guard accepts(url, for: provider),
                  !isCodexArchive || originalCodexPath != nil,
                  let values = try? url.resourceValues(forKeys: [
                      .isRegularFileKey,
                      .contentModificationDateKey,
                      .fileSizeKey,
                  ]),
                  values.isRegularFile == true else {
                continue
            }
            result.append(Candidate(
                provider: provider,
                url: url,
                modificationDate: values.contentModificationDate ?? .distantPast,
                changeDate: Self.fileChangeDate(for: url),
                size: UInt64(max(0, values.fileSize ?? 0)),
                originalCodexPath: originalCodexPath
            ))
        }

        return provider == .codex ? result : newestCandidates(result)
    }

    private func newestCandidates(_ candidates: [Candidate]) -> [Candidate] {
        Array(candidates.sorted {
            if $0.modificationDate != $1.modificationDate {
                return $0.modificationDate > $1.modificationDate
            }
            return $0.url.path < $1.url.path
        }.prefix(maxFilesPerProvider))
    }

    private static func isCompressedJSONL(_ url: URL) -> Bool {
        url.pathExtension == "zst" && url.deletingPathExtension().pathExtension == "jsonl"
    }

    private func accepts(_ url: URL, for provider: AIProvider, explicitFile: Bool = false) -> Bool {
        if Self.isCompressedJSONL(url) {
            // Codex stores cold rollouts as rollout-*.jsonl.zst and prefers the plain
            // sibling while both representations exist, so the compressed copy must not
            // be counted a second time.
            guard provider == .codex,
                  !fileManager.fileExists(atPath: url.deletingPathExtension().path) else {
                return false
            }
        } else {
            guard url.pathExtension == "jsonl" || url.pathExtension == "json" else { return false }
        }
        switch provider {
        case .grok:
            return url.lastPathComponent == "updates.jsonl"
        case .gemini:
            return url.lastPathComponent.hasPrefix("session-")
                || (url.pathExtension == "jsonl"
                    && UUID(uuidString: url.deletingPathExtension().lastPathComponent) != nil
                    && url.deletingLastPathComponent().deletingLastPathComponent().lastPathComponent == "chats")
        case .coder:
            // A host-provided transcript is authoritative even outside Qoder's default tree.
            return explicitFile || url.path.contains("/logs/sessions/")
        case .copilot:
            return true
        case .pi:
            return url.lastPathComponent.hasSuffix(".jsonl")
        case .muse:
            return url.lastPathComponent == "session.jsonl"
        case .kimi, .zcode, .zed, .trae, .opencode, .harness, .doubao, .delta, .orca, .workbuddy, .workbuddyAI, .cursor, .grokBot, .antigravity:
            return false
        case .codex, .claude, .qwen, .gpt:
            return true
        }
    }

    private func parsedSamples(
        for candidate: Candidate,
        cached: CachedSamples?
    ) -> CachedSamples {
        if Self.isCompressedJSONL(candidate.url) {
            return parseCompressedJSONL(candidate)
        }
        if candidate.url.pathExtension == "jsonl" {
            return parseJSONL(candidate, cached: cached)
        }

        let samples = parse(candidate)
        return CachedSamples(
            modificationDate: candidate.modificationDate,
            changeDate: candidate.changeDate,
            size: candidate.size,
            samples: samples,
            readerState: nil,
            parserState: nil,
            edgeHash: nil
        )
    }

    private func parseCompressedJSONL(_ candidate: Candidate) -> CachedSamples {
        guard let data = try? ZStd.decompress(src: candidate.url) else {
            return CachedSamples(
                modificationDate: candidate.modificationDate,
                changeDate: candidate.changeDate,
                size: candidate.size,
                samples: [],
                readerState: nil,
                parserState: nil,
                edgeHash: nil
            )
        }

        var parserState = ParserState()
        var samples: [AIUsageSample] = []
        // Decompressed rollouts reach well over 100 MiB, so lines are parsed as slices that share
        // the buffer instead of being copied out one by one.
        var lineStart = data.startIndex
        while lineStart < data.endIndex {
            let lineEnd = data[lineStart...].firstIndex(of: 0x0A) ?? data.endIndex
            let line = data[lineStart..<lineEnd]
            lineStart = lineEnd + 1
            guard line.count <= maxBytesPerFile, let header = try? JSONDecoder().decode(RecordHeader.self, from: line),
                  mayContainUsage(header, provider: candidate.provider),
                  let root = try? JSONSerialization.jsonObject(with: line) as? [String: Any] else { continue }
            samples.append(contentsOf: parseRoot(
                from: root,
                candidate: candidate,
                parserState: &parserState
            ))
        }

        return CachedSamples(
            modificationDate: candidate.modificationDate,
            changeDate: candidate.changeDate,
            size: candidate.size,
            samples: Array(samples.suffix(maxSamplesPerFile)),
            readerState: nil,
            parserState: nil,
            edgeHash: nil
        )
    }

    private func parse(_ candidate: Candidate) -> [AIUsageSample] {
        guard let logData = trailingData(from: candidate) else { return [] }
        let roots = jsonRoots(from: logData.data, pathExtension: candidate.url.pathExtension)
        var samples: [AIUsageSample]
        switch candidate.provider {
        case .codex:
            var parserState = ParserState()
            samples = roots.flatMap { parseRoot(from: $0, candidate: candidate, parserState: &parserState) }
        case .claude:
            var parserState = ParserState()
            samples = roots.flatMap { parseRoot(from: $0, candidate: candidate, parserState: &parserState) }
        case .grok:
            var parserState = ParserState()
            samples = roots.flatMap { parseRoot(from: $0, candidate: candidate, parserState: &parserState) }
        case .gemini, .qwen, .coder, .gpt, .copilot, .pi, .muse:
            var parserState = ParserState()
            samples = roots.flatMap { parseRoot(from: $0, candidate: candidate, parserState: &parserState) }
            if parserState.copilotHasDetailedUsage {
                samples.removeAll(where: isCopilotShutdownSummary)
            }
        case .kimi, .zcode, .zed, .trae, .opencode, .harness, .doubao, .delta, .orca, .workbuddy, .workbuddyAI, .cursor, .grokBot, .antigravity:
            return []
        }
        return Array(samples.suffix(maxSamplesPerFile))
    }

    private func parseJSONL(
        _ candidate: Candidate,
        cached: CachedSamples?
    ) -> CachedSamples {
        let cachedEdgeMatches: Bool = {
            guard let cached,
                  let cachedEdgeHash = cached.edgeHash,
                  cached.readerState?.offset == cached.size,
                  candidate.size > cached.size else {
                return false
            }
            return edgeHash(of: candidate.url, byteCount: cached.size) == cachedEdgeHash
        }()

        let canContinue = candidate.size > (cached?.size ?? 0) && cachedEdgeMatches
        var readerState: IncrementalJSONLReader.State
        var parserState: ParserState
        var samples: [AIUsageSample]

        if canContinue,
           let cached,
           let cachedReaderState = cached.readerState,
           let cachedParserState = cached.parserState {
            readerState = cachedReaderState
            parserState = cachedParserState
            samples = cached.samples
        } else {
            readerState = IncrementalJSONLReader(initialTailBytes: .max)
                .initialState(fileSize: candidate.size)
            parserState = ParserState()
            samples = []
        }

        let reader = IncrementalJSONLReader(
            initialTailBytes: .max,
            maximumLineBytes: maxBytesPerFile
        )
        do {
            let parseLine: (Data) -> Bool = { line in
                if candidate.provider == .codex || candidate.provider == .claude {
                    guard let header = try? JSONDecoder().decode(RecordHeader.self, from: line) else { return false }
                    guard self.mayContainUsage(header, provider: candidate.provider) else { return true }
                }
                guard let root = try? JSONSerialization.jsonObject(with: line) as? [String: Any] else {
                    return false
                }
                samples.append(contentsOf: self.parseRoot(
                    from: root,
                    candidate: candidate,
                    parserState: &parserState
                ))
                return true
            }
            try reader.readLines(
                from: candidate.url,
                fileSize: candidate.size,
                state: &readerState
            ) { line in
                _ = parseLine(line)
            }
            readerState.consumePendingLineIfAccepted(parseLine)
        } catch {
            return cached ?? CachedSamples(
                modificationDate: candidate.modificationDate,
                changeDate: candidate.changeDate,
                size: candidate.size,
                samples: [],
                readerState: nil,
                parserState: nil,
                edgeHash: nil
            )
        }

        if parserState.copilotHasDetailedUsage {
            samples.removeAll(where: isCopilotShutdownSummary)
        }

        return CachedSamples(
            modificationDate: candidate.modificationDate,
            changeDate: candidate.changeDate,
            size: candidate.size,
            samples: Array(samples.suffix(maxSamplesPerFile)),
            readerState: readerState,
            parserState: parserState,
            edgeHash: edgeHash(of: candidate.url, byteCount: readerState.offset)
        )
    }

    private func mayContainUsage(_ header: RecordHeader, provider: AIProvider) -> Bool {
        switch provider {
        case .codex: header.type == "event_msg" || header.type == "turn_context"
        case .claude: header.type == "assistant"
        default: true
        }
    }

    /// Carries explicit Codex turn context between JSONL events and stable ordinals between generic roots.
    private func parseRoot(
        from root: [String: Any],
        candidate: Candidate,
        parserState: inout ParserState
    ) -> [AIUsageSample] {
        switch candidate.provider {
        case .codex:
            if root["type"] as? String == "turn_context" {
                parserState.codexModel = (root["payload"] as? [String: Any]).flatMap(codexModel)
                return []
            }
            return parseCodex(root, candidate: candidate, priorTotal: &parserState.codexPriorTotal,
                              model: parserState.codexModel).map { [$0] } ?? []
        case .claude:
            return parseClaude(root, candidate: candidate).map { [$0] } ?? []
        case .grok:
            return parseGrok(
                root,
                candidate: candidate,
                priorUsageBySession: &parserState.grokPriorUsageBySession,
                priorUsageByPrompt: &parserState.grokPriorUsageByPrompt
            ).map { [$0] } ?? []
        case .gemini, .qwen, .coder, .gpt:
            let ordinal = parserState.genericRootOrdinal
            parserState.genericRootOrdinal += 1
            let samples = parseGeneric(root, candidate: candidate, ordinal: ordinal)
            return candidate.provider == .gemini ? samples + parseGeminiUsage(root, candidate: candidate) : samples
        case .copilot:
            return parseCopilot(root, candidate: candidate, parserState: &parserState)
        case .pi:
            return parsePi(root, candidate: candidate).map { [$0] } ?? []
        case .muse:
            return MuseUsageParser.sample(from: root).map { [$0] } ?? []
        case .kimi, .zcode, .zed, .trae, .opencode, .harness, .doubao, .delta, .orca, .workbuddy, .workbuddyAI, .cursor, .grokBot, .antigravity:
            return []
        }
    }

    private func jsonRoots(from data: Data, pathExtension: String) -> [[String: Any]] {
        if pathExtension == "json",
           let object = try? JSONSerialization.jsonObject(with: data) {
            if let dictionary = object as? [String: Any] { return [dictionary] }
            return object as? [[String: Any]] ?? []
        }
        guard let string = String(data: data, encoding: .utf8) else { return [] }
        return string.split(separator: "\n").compactMap {
            guard let data = $0.data(using: .utf8) else { return nil }
            return try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        }
    }

    /// Uses recorded model context and cumulative deltas; a missing context remains unknown.
    private func parseCodex(
        _ root: [String: Any],
        candidate: Candidate,
        priorTotal: inout TokenUsage?,
        model: String?
    ) -> AIUsageSample? {
        guard root["type"] as? String == "event_msg",
              let payload = root["payload"] as? [String: Any],
              payload["type"] as? String == "token_count",
              let info = payload["info"] as? [String: Any],
              let usage = info["last_token_usage"] as? [String: Any] else {
            return nil
        }

        let current: TokenUsage
        let permitsZero: Bool
        if let totalUsage = info["total_token_usage"] as? [String: Any] {
            let total = tokenUsage(totalUsage)
            if let priorTotal,
               total.input >= priorTotal.input,
               total.output >= priorTotal.output {
                current = TokenUsage(
                    input: total.input - priorTotal.input,
                    output: total.output - priorTotal.output
                )
            } else {
                current = total
            }
            priorTotal = total
            permitsZero = true
        } else {
            current = tokenUsage(usage)
            permitsZero = false
        }

        return usageSample(
            provider: .codex,
            sourceID: codexEventSourceID(candidate: candidate, root: root),
            timestamp: timestamp(in: root, fallback: candidate.modificationDate),
            inputTokens: current.input,
            outputTokens: current.output,
            costUSD: nil,
            model: codexModel(payload) ?? codexModel(info) ?? model,
            permitsZero: permitsZero
        )
    }

    /// Normalizes only explicit model fields so surrounding unrelated strings cannot become model identities.
    private func codexModel(_ fields: [String: Any]) -> String? {
        AIUsageAnalytics.normalizedModel(fields["model"] as? String)
            ?? AIUsageAnalytics.normalizedModel(fields["model_name"] as? String)
            ?? AIUsageAnalytics.normalizedModel((fields["metadata"] as? [String: Any])?["model"] as? String)
    }

    private func parseClaude(_ root: [String: Any], candidate: Candidate) -> AIUsageSample? {
        guard root["type"] as? String == "assistant",
              let message = root["message"] as? [String: Any],
              let messageID = message["id"] as? String,
              let usage = message["usage"] as? [String: Any] else {
            return nil
        }
        return sample(
            provider: .claude,
            sourceID: sourceID(candidate, component: "message-\(messageID)"),
            timestamp: timestamp(in: root, fallback: candidate.modificationDate),
            usage: usage,
            model: message["model"] as? String,
            includeCacheInputTokens: true
        )
    }

    private func parsePi(_ root: [String: Any], candidate: Candidate) -> AIUsageSample? {
        guard root["type"] as? String == "message",
              let message = root["message"] as? [String: Any],
              (message["role"] as? String)?.lowercased() == "assistant",
              let usage = message["usage"] as? [String: Any] else {
            return nil
        }
        let input = AIUsageTokenMath.adding(
            AIUsageTokenMath.adding(integer(usage["input"]), integer(usage["cacheRead"])),
            integer(usage["cacheWrite"])
        )
        let output = integer(usage["output"])
        let messageID = (root["id"] as? String) ?? stableDigest(root)
        let cost = (usage["cost"] as? [String: Any]).flatMap { double($0["total"]) }
        return usageSample(
            provider: .pi,
            sourceID: sourceID(candidate, component: "message-\(messageID)"),
            timestamp: timestamp(in: root, fallback: candidate.modificationDate),
            inputTokens: input,
            outputTokens: output,
            costUSD: cost,
            model: message["model"] as? String
        )
    }

    /// Grok Build completes turns with per-prompt usage; older updates report session totals.
    private func parseGrok(
        _ root: [String: Any],
        candidate: Candidate,
        priorUsageBySession: inout [String: TokenUsage],
        priorUsageByPrompt: inout [String: [String: TokenUsage]]
    ) -> AIUsageSample? {
        guard root["method"] as? String == "_x.ai/session/update",
              let params = root["params"] as? [String: Any],
              let sessionID = params["sessionId"] as? String,
              let update = params["update"] as? [String: Any],
              let promptID = update["prompt_id"] as? String,
              let usage = update["usage"] as? [String: Any] else {
            return nil
        }
        let current = TokenUsage(
            input: integer(usage["inputTokens"]),
            output: integer(usage["outputTokens"])
        )
        guard AIUsageTokenMath.adding(current.input, current.output) > 0 else { return nil }
        let sessionUsage = priorUsageBySession[sessionID] ?? TokenUsage(input: 0, output: 0)
        let promptUsage = priorUsageByPrompt[sessionID]?[promptID] ?? TokenUsage(input: 0, output: 0)
        let completedTurn = update["sessionUpdate"] as? String == "turn_completed"
        let prior = completedTurn ? promptUsage : sessionUsage
        let delta = TokenUsage(
            input: max(0, current.input - prior.input),
            output: max(0, current.output - prior.output)
        )
        // Advancing both ledgers keeps mirrored legacy totals and completed turns from replaying each other.
        priorUsageBySession[sessionID] = TokenUsage(
            input: AIUsageTokenMath.adding(sessionUsage.input, delta.input),
            output: AIUsageTokenMath.adding(sessionUsage.output, delta.output)
        )
        priorUsageByPrompt[sessionID, default: [:]][promptID] = TokenUsage(
            input: AIUsageTokenMath.adding(promptUsage.input, delta.input),
            output: AIUsageTokenMath.adding(promptUsage.output, delta.output)
        )
        let models = (usage["modelUsage"] as? [String: Any])?.keys.sorted() ?? []
        let model = models.count == 1 ? models[0] : nil
        return sample(
            provider: .grok,
            sourceID: grokUpdateSourceID(
                candidate: candidate,
                promptID: promptID,
                root: root
            ),
            timestamp: timestamp(in: root, fallback: candidate.modificationDate),
            usage: ["inputTokens": delta.input, "outputTokens": delta.output],
            model: model
        )
    }

    private func parseCopilot(
        _ root: [String: Any],
        candidate: Candidate,
        parserState: inout ParserState
    ) -> [AIUsageSample] {
        let eventID = (root["id"] as? String) ?? stableDigest(root)
        let timestamp = timestamp(in: root, fallback: candidate.modificationDate)

        switch root["type"] as? String {
        case "assistant.usage":
            guard let data = root["data"] as? [String: Any] else { return [] }
            parserState.copilotHasDetailedUsage = true
            return copilotSample(
                sourceID: sourceID(candidate, component: "assistant-\(eventID)"),
                timestamp: timestamp,
                usage: data,
                model: data["model"] as? String
            ).map { [$0] } ?? []
        case "session.shutdown":
            guard !parserState.copilotHasDetailedUsage,
                  let data = root["data"] as? [String: Any],
                  let modelMetrics = data["modelMetrics"] as? [String: Any] else {
                return []
            }
            return modelMetrics.keys.sorted().compactMap { model in
                guard let metrics = modelMetrics[model] as? [String: Any],
                      let usage = metrics["usage"] as? [String: Any] else {
                    return nil
                }
                return copilotSample(
                    sourceID: sourceID(
                        candidate,
                        component: "shutdown-\(eventID)-model-\(stableDigest(model))"
                    ),
                    timestamp: timestamp,
                    usage: usage,
                    model: model
                )
            }
        default:
            let attributes: [String: Any]?
            if (root["name"] as? String)?.lowercased() == "llm_request" {
                attributes = root["attrs"] as? [String: Any]
            } else {
                attributes = ((root["llm_request"] as? [String: Any])?["attrs"] as? [String: Any])
            }
            guard let attributes else {
                return []
            }
            parserState.copilotHasDetailedUsage = true
            return copilotSample(
                sourceID: sourceID(candidate, component: "diagnostic-\(eventID)"),
                timestamp: timestamp,
                usage: attributes,
                model: attributes["model"] as? String
            ).map { [$0] } ?? []
        }
    }

    private func copilotSample(
        sourceID: String,
        timestamp: Date,
        usage: [String: Any],
        model: String?
    ) -> AIUsageSample? {
        let tokens = tokenUsage(usage)
        let inputTokens = AIUsageTokenMath.adding(
            AIUsageTokenMath.adding(tokens.input, integer(usage["cacheReadTokens"])),
            integer(usage["cacheWriteTokens"])
        )
        return usageSample(
            provider: .copilot,
            sourceID: sourceID,
            timestamp: timestamp,
            inputTokens: inputTokens,
            outputTokens: tokens.output,
            costUSD: double(usage["cost"]),
            model: model
        )
    }

    private func parseGeminiUsage(_ root: [String: Any], candidate: Candidate) -> [AIUsageSample] {
        let messages = root["messages"] as? [[String: Any]]
            ?? (root["$set"] as? [String: Any])?["messages"] as? [[String: Any]]
            ?? [root]
        let fallback = timestamp(in: root, fallback: candidate.modificationDate)
        return messages.compactMap { message in
            guard message["type"] as? String == "gemini",
                  let id = message["id"] as? String, !id.isEmpty,
                  let tokens = message["tokens"] as? [String: Any] else { return nil }
            // Gemini's prompt count already includes cached input. Tool prompts and thoughts are separate.
            let input = AIUsageTokenMath.adding(integer(tokens["input"]), integer(tokens["tool"]))
            let output = AIUsageTokenMath.adding(integer(tokens["output"]), integer(tokens["thoughts"]))
            // Gemini preserves the response ID when its session is rewritten as JSONL.
            return usageSample(provider: .gemini, sourceID: "gemini-message-\(stableDigest(id))",
                               timestamp: timestamp(in: message, fallback: fallback),
                               inputTokens: input, outputTokens: output, costUSD: nil,
                               model: AIUsageAnalytics.normalizedModel(message["model"] as? String))
        }
    }

    /// Uses stable message paths for new identities while retaining the old digest solely for migration.
    /// Only roots that emit numeric usage spend evidence, so metadata and invalid counters cannot starve later files.
    private func parseGeneric(_ root: [String: Any], candidate: Candidate, ordinal: Int) -> [AIUsageSample] {
        let rootIdentity = (root["id"] as? String) ?? "entry-\(ordinal)"
        let samples = usageContexts(in: root, model: nil, timestamp: candidate.modificationDate, path: rootIdentity, location: [])
            .compactMap { context -> (sample: AIUsageSample, location: [AIGenericUsageContext.PathComponent])? in
                guard let result = sample(
                    provider: candidate.provider,
                    sourceID: sourceID(candidate, component: "usage-v2-\(stableDigest(context.path))"),
                    timestamp: context.timestamp,
                    usage: context.usage,
                    model: context.model,
                    includeCacheInputTokens: true
                ) else { return nil }
                return (result, context.location)
            }
        guard !samples.isEmpty else { return [] }
        let document = try? JSONSerialization.data(withJSONObject: root, options: [.sortedKeys])
        let legacyPrefix = sourceID(candidate, component: "entry-\(document.map(AIUsageLogIdentity.digest) ?? stableDigest(root))-usage-")
        let evidence: Data?
        if let document, document.count <= AIGenericUsageContext.maximumDocumentBytes,
           document.count <= remainingEvidenceBytes {
            evidence = document
            remainingEvidenceBytes -= document.count
        } else {
            evidence = nil
        }
        return samples.map { context in
            var result = context.sample
            result.legacySourceID = legacyPrefix
            if let evidence {
                result.genericContext = AIGenericUsageContext(document: evidence, path: context.location)
            }
            return result
        }
    }

    private func sample(
        provider: AIProvider,
        sourceID: String,
        timestamp: Date,
        usage: [String: Any],
        model: String?,
        includeCacheInputTokens: Bool = false
    ) -> AIUsageSample? {
        var tokens = tokenUsage(usage)
        if includeCacheInputTokens {
            tokens.input = AIUsageTokenMath.adding(
                tokens.input,
                integer(usage["cache_creation_input_tokens"])
            )
            tokens.input = AIUsageTokenMath.adding(
                tokens.input,
                integer(usage["cache_read_input_tokens"])
            )
        }

        return usageSample(
            provider: provider,
            sourceID: sourceID,
            timestamp: timestamp,
            inputTokens: tokens.input,
            outputTokens: tokens.output,
            costUSD: double(usage["cost_usd"]) ?? double(usage["costUSD"]),
            model: model
        )
    }

    private func tokenUsage(_ usage: [String: Any]) -> TokenUsage {
        var input = integer(usage["input_tokens"])
        if input == 0 { input = integer(usage["inputTokens"])
        }
        if input == 0 { input = integer(usage["prompt_tokens"])
        }
        if input == 0 { input = integer(usage["promptTokens"])
        }
        if input == 0 { input = integer(usage["promptTokenCount"])
        }
        if input == 0 { input = integer(usage["prompt_token_count"])
        }
        var output = integer(usage["output_tokens"])
        if output == 0 { output = integer(usage["outputTokens"])
        }
        if output == 0 { output = integer(usage["completion_tokens"])
        }
        if output == 0 { output = integer(usage["completionTokens"])
        }
        if output == 0 { output = integer(usage["candidatesTokenCount"])
        }
        if output == 0 { output = integer(usage["candidates_token_count"])
        }
        return TokenUsage(input: input, output: output)
    }

    private func usageSample(
        provider: AIProvider,
        sourceID: String,
        timestamp: Date,
        inputTokens: Int,
        outputTokens: Int,
        costUSD: Double?,
        model: String?,
        permitsZero: Bool = false
    ) -> AIUsageSample? {
        guard permitsZero || AIUsageTokenMath.adding(inputTokens, outputTokens) > 0 else { return nil }
        return AIUsageSample(
            sourceID: sourceID,
            provider: provider,
            timestamp: timestamp,
            inputTokens: inputTokens,
            outputTokens: outputTokens,
            costUSD: costUSD,
            model: model
        )
    }

    private func isCopilotShutdownSummary(_ sample: AIUsageSample) -> Bool {
        sample.provider == .copilot && (sample.sourceID?.contains("-shutdown-") ?? false)
    }

    /// Inherits nearest model/date metadata and sorts dictionary traversal so sibling reordering cannot change identities.
    private func usageContexts(in value: Any, model: String?, timestamp date: Date, path: String,
                               location: [AIGenericUsageContext.PathComponent]) -> [UsageContext] {
        if let dictionary = value as? [String: Any] {
            let ownModel = AIUsageAnalytics.normalizedModel(dictionary["model"] as? String) ?? model
            let ownDate = timestamp(in: dictionary, fallback: date)
            var result: [UsageContext] = []
            let keys = Set(dictionary.keys)
            if !keys.intersection([
                "input_tokens", "inputTokens", "prompt_tokens", "promptTokens",
                "promptTokenCount", "prompt_token_count",
                "output_tokens", "outputTokens", "completion_tokens", "completionTokens",
                "candidatesTokenCount", "candidates_token_count",
            ]).isEmpty {
                result.append(UsageContext(usage: dictionary, model: ownModel, timestamp: ownDate, path: path, location: location))
            }
            for key in dictionary.keys.sorted() {
                result.append(contentsOf: usageContexts(in: dictionary[key]!, model: ownModel,
                                                        timestamp: ownDate, path: path + "/" + Data(key.utf8).base64EncodedString(), location: location + [.key(key)]))
            }
            return result
        }
        if let values = value as? [Any] {
            return values.enumerated().flatMap { index, value in
                let identity = ((value as? [String: Any])?["id"] as? String) ?? String(index)
                return usageContexts(in: value, model: model, timestamp: date,
                                     path: path + "/" + Data(identity.utf8).base64EncodedString(), location: location + [.index(index)])
            }
        }
        return []
    }

    private func timestamp(in root: [String: Any], fallback: Date) -> Date {
        for key in ["timestamp", "ts", "created_at", "createdAt"] {
            guard let value = root[key] else { continue }
            if let date = parseTimestamp(value) { return date }
        }
        return fallback
    }

    private func parseTimestamp(_ value: Any) -> Date? {
        if let number = value as? NSNumber {
            guard CFGetTypeID(number) != CFBooleanGetTypeID() else { return nil }
            let seconds = number.doubleValue
            guard seconds.isFinite else { return nil }
            return Date(timeIntervalSince1970: seconds > 10_000_000_000 ? seconds / 1_000 : seconds)
        }
        guard let string = value as? String else { return nil }
        if let date = try? Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse(string) {
            return date
        }
        if let date = try? Date.ISO8601FormatStyle().parse(string) { return date }
        if let seconds = Double(string), seconds.isFinite { return Date(timeIntervalSince1970: seconds) }
        return nil
    }

    private func trailingData(from candidate: Candidate) -> LogData? {
        (try? Data(contentsOf: candidate.url)).map { LogData(data: $0) }
    }

    private func cacheKey(for candidate: Candidate) -> String {
        "\(candidate.provider.rawValue):\(candidate.url.standardizedFileURL.path)"
    }

    private func sourceID(_ candidate: Candidate, component: String) -> String {
        "\(candidate.provider.rawValue)-\(stableDigest(identityPath(for: candidate)))-\(component)"
    }

    /// Codex moves the same rollout between active, archived and compressed paths.
    /// Use its original uncompressed path to match usage that an earlier scan already recorded.
    private func identityPath(for candidate: Candidate) -> String {
        if let path = candidate.originalCodexPath { return path }
        let url = candidate.url.standardizedFileURL
        guard Self.isCompressedJSONL(url) else { return url.path }
        return url.deletingPathExtension().path
    }

    private func originalCodexPath(for archivedURL: URL) -> String? {
        let plainURL = Self.isCompressedJSONL(archivedURL) ? archivedURL.deletingPathExtension() : archivedURL
        let archiveDirectory = plainURL.deletingLastPathComponent()
        let name = plainURL.lastPathComponent
        guard archiveDirectory.lastPathComponent == "archived_sessions",
              let match = name.wholeMatch(of: #/rollout-([0-9]{4})-([0-9]{2})-([0-9]{2})T[0-9]{2}-[0-9]{2}-[0-9]{2}-([0-9a-fA-F-]+)(?:_([0-9a-fA-F-]+))?\.jsonl/#),
              UUID(uuidString: String(match.4)) != nil,
              match.5.map({ UUID(uuidString: String($0)) != nil }) ?? true else { return nil }
        return archiveDirectory.deletingLastPathComponent()
            .appendingPathComponent("sessions/\(match.1)/\(match.2)/\(match.3)/\(name)", isDirectory: false)
            .standardizedFileURL.path
    }

    private func codexEventSourceID(candidate: Candidate, root: [String: Any]) -> String {
        var identity = root
        if var payload = identity["payload"] as? [String: Any],
           var info = payload["info"] as? [String: Any] {
            info.removeValue(forKey: "total_token_usage")
            info.removeValue(forKey: "last_token_usage")
            payload["info"] = info
            identity["payload"] = payload
        }
        return sourceID(candidate, component: "event-v2-\(stableDigest(identity))")
    }

    private func grokUpdateSourceID(
        candidate: Candidate,
        promptID: String,
        root: [String: Any]
    ) -> String {
        var identity = root
        if var params = identity["params"] as? [String: Any],
           var update = params["update"] as? [String: Any] {
            update.removeValue(forKey: "usage")
            params["update"] = update
            identity["params"] = params
        }
        return sourceID(
            candidate,
            component: "prompt-\(promptID)-update-v2-\(stableDigest(identity))"
        )
    }

    private func integer(_ value: Any?) -> Int {
        if let number = value as? NSNumber, CFGetTypeID(number) == CFBooleanGetTypeID() { return 0 }
        if let value = value as? Int { return max(0, value) }
        if let value = value as? NSNumber { return boundedInteger(value.doubleValue) }
        if let value = value as? String {
            if let parsed = Int(value) { return max(0, parsed) }
            if let parsed = UInt64(value) {
                return parsed > UInt64(Int.max) ? Int.max : Int(parsed)
            }
            return boundedInteger(Double(value) ?? .nan)
        }
        return 0
    }

    private func boundedInteger(_ value: Double) -> Int {
        guard value.isFinite, value > 0 else { return 0 }
        guard value < Double(Int.max) else { return Int.max }
        return Int(value)
    }

    private func double(_ value: Any?) -> Double? {
        if let number = value as? NSNumber, CFGetTypeID(number) == CFBooleanGetTypeID() { return nil }
        if let value = value as? Double { return value.isFinite ? value : nil }
        if let value = value as? NSNumber {
            let number = value.doubleValue
            return number.isFinite ? number : nil
        }
        if let value = value as? String, let number = Double(value), number.isFinite { return number }
        return nil
    }

    private static func fileChangeDate(for url: URL) -> Date? {
        var info = stat()
        guard lstat(url.path, &info) == 0 else { return nil }
        return Date(
            timeIntervalSince1970: TimeInterval(info.st_ctimespec.tv_sec)
                + TimeInterval(info.st_ctimespec.tv_nsec) / 1_000_000_000
        )
    }

    private func edgeHash(of url: URL, byteCount: UInt64) -> UInt64? {
        guard byteCount > 0 else { return Self.contentHashOffset }
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }

        let bytesPerEdge = Self.incrementalVerificationBytesPerEdge(for: byteCount)
        var hash = Self.contentHashOffset
        do {
            guard let first = try handle.read(upToCount: Int(bytesPerEdge)),
                  first.count == Int(bytesPerEdge) else {
                return nil
            }
            hash = Self.updateContentHash(hash, with: first)
            if byteCount > bytesPerEdge {
                try handle.seek(toOffset: byteCount - bytesPerEdge)
                guard let last = try handle.read(upToCount: Int(bytesPerEdge)),
                      last.count == Int(bytesPerEdge) else {
                    return nil
                }
                hash = Self.updateContentHash(hash, with: last)
            }
        } catch {
            return nil
        }
        return hash
    }

    private static func updateContentHash(_ hash: UInt64, with data: Data) -> UInt64 {
        data.reduce(hash) { partial, byte in
            var next = partial
            next ^= UInt64(byte)
            next &*= contentHashPrime
            return next
        }
    }

    private func stableDigest(_ value: String) -> String {
        AIUsageLogIdentity.digest(Data(value.utf8))
    }

    private func stableDigest(_ value: [String: Any]) -> String {
        guard JSONSerialization.isValidJSONObject(value),
              let data = try? JSONSerialization.data(withJSONObject: value, options: [.sortedKeys])
        else { return stableDigest(String(describing: value)) }
        return AIUsageLogIdentity.digest(data)
    }
}
