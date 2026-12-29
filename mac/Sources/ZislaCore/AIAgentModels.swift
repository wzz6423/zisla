import Foundation

/// Protocols supported by remote model providers. Custom providers can use the OpenAI-compatible protocol.
public enum AgentChannelProtocol: String, Codable, CaseIterable, Sendable {
    case openAICompatible
    case openAIResponses
    case anthropicMessages
    case geminiGenerateContent

    public var displayName: String {
        switch self {
        case .openAICompatible: "OpenAI 兼容"
        case .openAIResponses: "OpenAI Responses"
        case .anthropicMessages: "Anthropic 兼容"
        case .geminiGenerateContent: "Gemini 兼容"
        }
    }
}

public enum AgentChannelIcon: Codable, Equatable, Hashable, Sendable {
    public static let maximumImageBytes = 128 * 1_024

    case symbol(String)
    case imageData(String)

    public var decodedImageData: Data? {
        guard case let .imageData(base64) = self,
              let data = Data(base64Encoded: base64),
              !data.isEmpty,
              data.count <= Self.maximumImageBytes
        else { return nil }
        return data
    }

    public static func validatedImage(_ data: Data) -> Self? {
        guard !data.isEmpty, data.count <= maximumImageBytes else { return nil }
        return .imageData(data.base64EncodedString())
    }
}

public enum AgentPermissionMode: String, Codable, CaseIterable, Sendable {
    case askEveryTime
    case autoApprove
    case fullAccess

    public var displayName: String {
        switch self {
        case .askEveryTime: "每次询问"
        case .autoApprove: "自动审批"
        case .fullAccess: "完整访问权限"
        }
    }
}

public enum AIContextWindowEstimator {
    public static let minimumTokens = 1_024
    public static let maximumTokens = 4_194_304
    private static let standardTiers = [8_192, 16_384, 32_768, 65_536, 131_072, 200_000, 262_144, 524_288, 1_048_576]

    /// Extracts an explicit context-window suffix such as `-128k` or `-1m` without matching parameter counts like `9b`.
    public static func inferFromModelName(_ name: String) -> Int? {
        let lower = name.lowercased()
        let pattern = #"(?:^|[^a-z0-9])(\d+(?:\.\d+)?)\s*(k|m)(?:$|[^a-z0-9])"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let range = NSRange(lower.startIndex..., in: lower)
        let matches = regex.matches(in: lower, range: range)
        for match in matches.reversed() {
            guard let valueRange = Range(match.range(at: 1), in: lower),
                  let unitRange = Range(match.range(at: 2), in: lower),
                  let raw = Double(lower[valueRange])
            else { continue }
            let unit = lower[unitRange]
            let scaled = unit == "m" ? raw * 1_048_576 : raw * 1_024
            let rounded = Int(scaled.rounded())
            if (minimumTokens...maximumTokens).contains(rounded) {
                return rounded
            }
        }
        return nil
    }

    public static func presetLimits(maximum: Int?) -> [Int] {
        guard let maximum, maximum >= minimumTokens else {
            return Array(standardTiers.prefix(6))
        }
        var tiers = standardTiers.filter { $0 <= maximum }
        if !tiers.contains(maximum) {
            tiers.append(maximum)
        }
        return tiers.sorted()
    }

    public static func formatTokens(_ count: Int) -> String {
        if count >= 1_000_000 {
            if count % 1_048_576 == 0 { return "\(count / 1_048_576)M" }
            let value = Double(count) / 1_000_000
            return value.truncatingRemainder(dividingBy: 1) == 0 ? "\(Int(value))M" : String(format: "%.1fM", value)
        }
        if count >= 1_000 {
            if count % 1_024 == 0 { return "\(count / 1_024)K" }
            let value = Double(count) / 1_000
            return value.truncatingRemainder(dividingBy: 1) == 0 ? "\(Int(value))K" : String(format: "%.1fK", value)
        }
        return "\(count)"
    }

    public static func estimateTokens(text: String, hasImage: Bool = false) -> Int {
        var ascii = 0
        var nonASCII = 0
        for scalar in text.unicodeScalars {
            if scalar.isASCII {
                ascii += 1
            } else {
                nonASCII += 1
            }
        }
        let textTokens = (ascii + 3) / 4 + (nonASCII * 2 + 2) / 3
        let total = textTokens + (hasImage ? 1_024 : 0)
        return text.isEmpty && !hasImage ? 0 : max(1, total)
    }
}

public enum AgentModelEffort: String, Codable, CaseIterable, Sendable {
    case low
    case medium
    case high
    case xhigh
    case max
    case ultra

    public var displayName: String {
        switch self {
        case .low: "Low"
        case .medium: "Medium"
        case .high: "High"
        case .xhigh: "XHigh"
        case .max: "Max"
        case .ultra: "Ultra"
        }
    }
}

public enum AgentBalanceProbeKind: String, Codable, CaseIterable, Sendable {
    /// OpenAI organization credit grants endpoint; requires an API Key with the appropriate permissions.
    case openAICredits
    /// Anthropic official usage report. This endpoint does not return a prepaid balance; it only records consumed quota.
    case anthropicUsage
    /// User quota endpoint for common compatible gateways such as New API and One API.
    case newAPIQuota
    /// User-specified local executable; stdout must be a balance JSON. Not shell-expanded.
    case customScript

    public var displayName: String {
        switch self {
        case .openAICredits: "OpenAI 官方额度"
        case .anthropicUsage: "Anthropic 官方用量"
        case .newAPIQuota: "New API 兼容额度"
        case .customScript: "自定义脚本"
        }
    }
}

public struct AgentBalanceProbe: Codable, Equatable, Sendable {
    public var kind: AgentBalanceProbeKind
    /// Absolute path to the custom script; not shell-expanded.
    public var scriptPath: String?
    public var minimumBalance: Double?

    public init(
        kind: AgentBalanceProbeKind = .newAPIQuota,
        scriptPath: String? = nil,
        minimumBalance: Double? = nil
    ) {
        self.kind = kind
        self.scriptPath = scriptPath
        self.minimumBalance = minimumBalance.map { max(0, $0) }
    }
}

public struct AgentBalanceSnapshot: Codable, Equatable, Sendable {
    public var available: Double?
    public var used: Double?
    public var currency: String
    public var checkedAt: Date
    public var detail: String?

    public init(
        available: Double?,
        used: Double? = nil,
        currency: String = "USD",
        checkedAt: Date = Date(),
        detail: String? = nil
    ) {
        self.available = available
        self.used = used
        self.currency = currency
        self.checkedAt = checkedAt
        self.detail = detail
    }
}

public enum AgentAccountCredentialKind: String, Codable, CaseIterable, Sendable {
    case apiKey
    case cliProfile

    public var displayName: String {
        switch self {
        case .apiKey: "API Key"
        case .cliProfile: "CLI 登录档案"
        }
    }
}

/// A CLI configuration consists of config and authentication files. Their contents are stored in secure credentials; state records only their target paths.
public struct AgentCLIProfile: Codable, Equatable, Sendable {
    public var cliKind: AgentCLIKind
    public var configurationFilePath: String
    public var authenticationFilePath: String

    public init(
        cliKind: AgentCLIKind,
        configurationFilePath: String? = nil,
        authenticationFilePath: String? = nil
    ) {
        let defaults = Self.defaultFilePaths(for: cliKind)
        self.cliKind = cliKind
        self.configurationFilePath = configurationFilePath ?? defaults.configuration
        self.authenticationFilePath = authenticationFilePath ?? defaults.authentication
    }

    public var isComplete: Bool {
        configurationFilePath.hasPrefix("/")
            && authenticationFilePath.hasPrefix("/")
            && configurationFilePath != authenticationFilePath
    }

    public static func defaultFilePaths(for kind: AgentCLIKind) -> (configuration: String, authentication: String) {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        return switch kind {
        case .codex:
            ("\(home)/.codex/config.toml", "\(home)/.codex/auth.json")
        case .claude:
            ("\(home)/.claude.json", "\(home)/.claude/.credentials.json")
        case .gemini:
            ("\(home)/.gemini/settings.json", "\(home)/.gemini/oauth_creds.json")
        case .grok:
            ("\(home)/.grok/config.toml", "\(home)/.grok/auth.json")
        case .opencode:
            ("\(home)/.config/opencode/opencode.json", "\(home)/.local/share/opencode/auth.json")
        case .agy, .kimi, .qwen, .qoder, .copilot, .glm, .dsh, .pi:
            ("", "")
        }
    }
}

/// Each account maps to one secure credential record; `secretReference` is not the API key itself.
public struct AgentAccount: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var name: String
    public var provider: String
    public var secretReference: String
    public var credentialKind: AgentAccountCredentialKind
    public var cliProfile: AgentCLIProfile?
    public var isEnabled: Bool
    public var balanceProbe: AgentBalanceProbe?
    public var balance: AgentBalanceSnapshot?
    public var consecutiveFailures: Int
    public var disabledUntil: Date?

    public init(
        id: UUID = UUID(),
        name: String,
        provider: String,
        secretReference: String? = nil,
        credentialKind: AgentAccountCredentialKind = .apiKey,
        cliProfile: AgentCLIProfile? = nil,
        isEnabled: Bool = true,
        balanceProbe: AgentBalanceProbe? = nil,
        balance: AgentBalanceSnapshot? = nil,
        consecutiveFailures: Int = 0,
        disabledUntil: Date? = nil
    ) {
        self.id = id
        self.name = name
        self.provider = provider
        self.secretReference = secretReference ?? id.uuidString
        self.credentialKind = credentialKind
        self.cliProfile = cliProfile
        self.isEnabled = isEnabled
        self.balanceProbe = balanceProbe
        self.balance = balance
        self.consecutiveFailures = max(0, consecutiveFailures)
        self.disabledUntil = disabledUntil
    }

    public func isEligible(at date: Date = Date()) -> Bool {
        guard isEnabled, disabledUntil.map({ $0 <= date }) != false else { return false }
        guard let threshold = balanceProbe?.minimumBalance,
              let available = balance?.available else {
            return true
        }
        return available >= threshold
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case name
        case provider
        case secretReference
        case credentialKind
        case cliProfile
        case isEnabled
        case balanceProbe
        case balance
        case consecutiveFailures
        case disabledUntil
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        provider = try container.decode(String.self, forKey: .provider)
        secretReference = try container.decodeIfPresent(String.self, forKey: .secretReference) ?? id.uuidString
        credentialKind = try container.decodeIfPresent(AgentAccountCredentialKind.self, forKey: .credentialKind) ?? .apiKey
        cliProfile = try container.decodeIfPresent(AgentCLIProfile.self, forKey: .cliProfile)
        isEnabled = try container.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? true
        balanceProbe = try container.decodeIfPresent(AgentBalanceProbe.self, forKey: .balanceProbe)
        balance = try container.decodeIfPresent(AgentBalanceSnapshot.self, forKey: .balance)
        consecutiveFailures = max(0, try container.decodeIfPresent(Int.self, forKey: .consecutiveFailures) ?? 0)
        disabledUntil = try container.decodeIfPresent(Date.self, forKey: .disabledUntil)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(name, forKey: .name)
        try container.encode(provider, forKey: .provider)
        try container.encode(secretReference, forKey: .secretReference)
        try container.encode(credentialKind, forKey: .credentialKind)
        try container.encodeIfPresent(cliProfile, forKey: .cliProfile)
        try container.encode(isEnabled, forKey: .isEnabled)
        try container.encodeIfPresent(balanceProbe, forKey: .balanceProbe)
        try container.encodeIfPresent(balance, forKey: .balance)
        try container.encode(consecutiveFailures, forKey: .consecutiveFailures)
        try container.encodeIfPresent(disabledUntil, forKey: .disabledUntil)
    }
}

/// Binds a set of URLs to a set of Keys so that multiple URLs and multiple Keys can be jointly rotated on the same channel.
public struct AgentEndpointGroup: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var name: String
    public var baseURLs: [String]
    public var accountIDs: [UUID]
    public var isEnabled: Bool
    public var priority: Int

    public init(
        id: UUID = UUID(),
        name: String,
        baseURLs: [String],
        accountIDs: [UUID],
        isEnabled: Bool = true,
        priority: Int = 0
    ) {
        self.id = id
        self.name = name
        self.baseURLs = Self.normalizedURLs(baseURLs)
        var seenAccountIDs = Set<UUID>()
        self.accountIDs = accountIDs.filter { seenAccountIDs.insert($0).inserted }
        self.isEnabled = isEnabled
        self.priority = priority
    }

    public static func normalizedURLs(_ urls: [String]) -> [String] {
        var seen = Set<String>()
        return urls.compactMap { raw in
            let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !value.isEmpty, seen.insert(value).inserted else { return nil }
            return value
        }
    }
}

public struct AgentChannel: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var name: String
    public var protocolKind: AgentChannelProtocol
    public var defaultModel: String
    public var models: [String]
    public var modelContextWindows: [String: Int]
    public var icon: AgentChannelIcon?
    public var effort: AgentModelEffort
    public var endpointGroups: [AgentEndpointGroup]
    public var isEnabled: Bool
    /// Retained solely to decode legacy persisted configurations and exclude them from active routing.
    public var officialCLI: AgentCLIKind?

    public init(
        id: UUID = UUID(),
        name: String,
        protocolKind: AgentChannelProtocol = .openAICompatible,
        defaultModel: String = "",
        models: [String] = [],
        modelContextWindows: [String: Int] = [:],
        icon: AgentChannelIcon? = nil,
        effort: AgentModelEffort = .high,
        endpointGroups: [AgentEndpointGroup] = [],
        isEnabled: Bool = true,
        officialCLI: AgentCLIKind? = nil
    ) {
        self.id = id
        self.name = name
        self.protocolKind = protocolKind
        let normalizedDefault = defaultModel.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalizedModels = Self.deduplicatedModels(models)
        self.defaultModel = normalizedDefault.isEmpty ? (normalizedModels.first ?? "") : normalizedDefault
        self.models = normalizedModels
        self.modelContextWindows = modelContextWindows.filter { !$0.key.isEmpty && $0.value > 0 }
        self.icon = icon
        self.effort = effort
        self.endpointGroups = endpointGroups
        self.isEnabled = isEnabled
        self.officialCLI = officialCLI
    }

    public var effectiveModels: [String] {
        let parsed = Self.deduplicatedModels(models)
        if !parsed.isEmpty { return parsed }
        let trimmed = defaultModel.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? [] : [trimmed]
    }

    public static func parseModelList(_ raw: String) -> [String] {
        deduplicatedModels(raw.components(separatedBy: CharacterSet(charactersIn: ",\n\r")))
    }

    private static func deduplicatedModels(_ raw: [String]) -> [String] {
        var seen = Set<String>()
        return raw.compactMap { entry in
            let trimmed = entry.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, trimmed.count <= 256, seen.insert(trimmed).inserted else { return nil }
            return trimmed
        }
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case name
        case protocolKind
        case defaultModel
        case models
        case modelContextWindows
        case icon
        case effort
        case endpointGroups
        case isEnabled
        case officialCLI
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        protocolKind = try container.decode(AgentChannelProtocol.self, forKey: .protocolKind)
        defaultModel = try container.decode(String.self, forKey: .defaultModel)
        models = Self.deduplicatedModels(try container.decodeIfPresent([String].self, forKey: .models) ?? [])
        modelContextWindows = (try container.decodeIfPresent([String: Int].self, forKey: .modelContextWindows) ?? [:])
            .filter { !$0.key.isEmpty && $0.value > 0 }
        icon = try container.decodeIfPresent(AgentChannelIcon.self, forKey: .icon)
        effort = try container.decodeIfPresent(AgentModelEffort.self, forKey: .effort) ?? .high
        endpointGroups = try container.decode([AgentEndpointGroup].self, forKey: .endpointGroups)
        isEnabled = try container.decode(Bool.self, forKey: .isEnabled)
        officialCLI = try container.decodeIfPresent(AgentCLIKind.self, forKey: .officialCLI)
    }
}

/// Voice settings select local models by ID without duplicating their connection URLs.
public struct AIAgentLocalModel: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var name: String
    public var endpoint: AIEndpoint
    public var modelName: String
    public var isEnabled: Bool
    public var thinkingEnabled: Bool
    public var contextWindow: Int?

    public var secretReference: String { "local-model.\(id.uuidString)" }

    public init(
        id: UUID = UUID(),
        name: String,
        endpoint: AIEndpoint,
        modelName: String,
        isEnabled: Bool = true,
        thinkingEnabled: Bool = false,
        contextWindow: Int? = nil
    ) {
        self.id = id
        self.name = name
        self.endpoint = endpoint
        self.modelName = modelName
        self.isEnabled = isEnabled
        self.thinkingEnabled = thinkingEnabled
        self.contextWindow = contextWindow.flatMap { $0 > 0 ? $0 : nil }
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case name
        case endpoint
        case modelName
        case isEnabled
        case thinkingEnabled
        case contextWindow
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        endpoint = try container.decode(AIEndpoint.self, forKey: .endpoint)
        modelName = try container.decode(String.self, forKey: .modelName)
        isEnabled = try container.decode(Bool.self, forKey: .isEnabled)
        thinkingEnabled = try container.decodeIfPresent(Bool.self, forKey: .thinkingEnabled) ?? false
        contextWindow = try container.decodeIfPresent(Int.self, forKey: .contextWindow).flatMap { $0 > 0 ? $0 : nil }
    }

    public mutating func selectEndpointKind(_ kind: AIEndpointKind) {
        let currentURL = endpoint.baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        if currentURL.isEmpty || currentURL == endpoint.kind.defaultBaseURL {
            endpoint.baseURL = kind.defaultBaseURL
        }
        endpoint.kind = kind
        endpoint.name = kind.defaultEndpointName
        name = kind.defaultEndpointName
    }
}

public struct AgentRoute: Equatable, Sendable {
    public var channelID: UUID
    public var endpointGroupID: UUID
    public var accountID: UUID
    public var baseURL: String
    public var protocolKind: AgentChannelProtocol
    public var model: String

    public init(
        channelID: UUID,
        endpointGroupID: UUID,
        accountID: UUID,
        baseURL: String,
        protocolKind: AgentChannelProtocol,
        model: String
    ) {
        self.channelID = channelID
        self.endpointGroupID = endpointGroupID
        self.accountID = accountID
        self.baseURL = baseURL
        self.protocolKind = protocolKind
        self.model = model
    }
}

/// Polls round-robin across the highest-priority available URL/Key combinations in stable order.
public struct AgentRouteRouter: Sendable {
    private struct EndpointKey: Hashable, Sendable {
        var channelID: UUID
        var endpointGroupID: UUID
        var baseURL: String
    }

    private struct EndpointFailure: Sendable {
        var count: Int
        var lastFailureAt: Date
        var disabledUntil: Date?
    }

    private var cursors: [UUID: Int] = [:]
    private var endpointFailures: [EndpointKey: EndpointFailure] = [:]

    public init() {}

    public mutating func nextRoute(
        for channel: AgentChannel,
        accounts: [AgentAccount],
        model: String? = nil,
        at date: Date = Date(),
        unavailableEndpointGroupIDs: Set<UUID> = []
    ) -> AgentRoute? {
        routes(
            for: channel,
            accounts: accounts,
            model: model,
            at: date,
            unavailableEndpointGroupIDs: unavailableEndpointGroupIDs
        ).first
    }

    public mutating func routes(
        for channel: AgentChannel,
        accounts: [AgentAccount],
        model: String? = nil,
        at date: Date = Date(),
        unavailableEndpointGroupIDs: Set<UUID> = []
    ) -> [AgentRoute] {
        guard channel.isEnabled else { return [] }
        let selectedModel = (model ?? channel.defaultModel).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !selectedModel.isEmpty else { return [] }
        let accountByID = Dictionary(uniqueKeysWithValues: accounts.map { ($0.id, $0) })
        let groups = channel.endpointGroups.enumerated()
            .filter { $0.element.isEnabled && !unavailableEndpointGroupIDs.contains($0.element.id) }
            .sorted {
                if $0.element.priority != $1.element.priority {
                    return $0.element.priority > $1.element.priority
                }
                return $0.offset < $1.offset
            }
            .map(\.element)
        let priorities = Array(Set(groups.map(\.priority))).sorted(by: >)
        var candidatesByPriority: [[(group: AgentEndpointGroup, url: String, account: AgentAccount)]] = []
        for priority in priorities {
            let candidates = groups.filter { $0.priority == priority }.flatMap { group in
                let eligibleAccounts = group.accountIDs.compactMap { id in
                    accountByID[id].flatMap { $0.isEligible(at: date) ? $0 : nil }
                }
                return group.baseURLs.filter { url in
                    endpointIsAvailable(
                        channelID: channel.id,
                        endpointGroupID: group.id,
                        baseURL: url,
                        at: date
                    )
                }.flatMap { url in
                    eligibleAccounts.map { (group: group, url: url, account: $0) }
                }
            }
            if !candidates.isEmpty { candidatesByPriority.append(candidates) }
        }
        guard let leadingCandidates = candidatesByPriority.first else { return [] }
        let cursor = cursors[channel.id, default: 0]
        cursors[channel.id] = (cursor + 1) % leadingCandidates.count
        return candidatesByPriority.flatMap { candidates in
            let offset = cursor % candidates.count
            let ordered = Array(candidates[offset...]) + Array(candidates[..<offset])
            return ordered.map { candidate in
                AgentRoute(
                    channelID: channel.id,
                    endpointGroupID: candidate.group.id,
                    accountID: candidate.account.id,
                    baseURL: candidate.url,
                    protocolKind: channel.protocolKind,
                    model: selectedModel
                )
            }
        }
    }

    public mutating func recordFailure(for route: AgentRoute, at date: Date = Date()) {
        let key = endpointKey(for: route)
        var failure = endpointFailures[key] ?? EndpointFailure(
            count: 0,
            lastFailureAt: date,
            disabledUntil: nil
        )
        if date.timeIntervalSince(failure.lastFailureAt) >= 5 * 60 {
            failure.count = 0
        }
        failure.count += 1
        failure.lastFailureAt = date
        if failure.count >= 2 {
            failure.disabledUntil = date.addingTimeInterval(5 * 60)
        }
        endpointFailures[key] = failure
    }

    public mutating func recordSuccess(for route: AgentRoute) {
        endpointFailures.removeValue(forKey: endpointKey(for: route))
    }

    private mutating func endpointIsAvailable(
        channelID: UUID,
        endpointGroupID: UUID,
        baseURL: String,
        at date: Date
    ) -> Bool {
        let key = EndpointKey(
            channelID: channelID,
            endpointGroupID: endpointGroupID,
            baseURL: baseURL
        )
        guard let failure = endpointFailures[key], let disabledUntil = failure.disabledUntil else {
            return true
        }
        guard disabledUntil > date else {
            endpointFailures.removeValue(forKey: key)
            return true
        }
        return false
    }

    private func endpointKey(for route: AgentRoute) -> EndpointKey {
        EndpointKey(
            channelID: route.channelID,
            endpointGroupID: route.endpointGroupID,
            baseURL: route.baseURL
        )
    }
}

public enum AgentChannelHealth: String, Codable, Sendable {
    case unknown
    case healthy
    case degraded
    case unavailable
}

public struct AgentChannelProbe: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var channelID: UUID
    public var endpointGroupID: UUID
    public var baseURL: String
    public var health: AgentChannelHealth
    public var latencyMilliseconds: Int?
    public var detail: String?
    public var checkedAt: Date

    public init(
        id: UUID = UUID(),
        channelID: UUID,
        endpointGroupID: UUID,
        baseURL: String,
        health: AgentChannelHealth,
        latencyMilliseconds: Int? = nil,
        detail: String? = nil,
        checkedAt: Date = Date()
    ) {
        self.id = id
        self.channelID = channelID
        self.endpointGroupID = endpointGroupID
        self.baseURL = baseURL
        self.health = health
        self.latencyMilliseconds = latencyMilliseconds
        self.detail = detail
        self.checkedAt = checkedAt
    }
}

/// Cached available models read from a channel's model-list endpoint; stores no authentication information.
public struct AgentChannelModelCatalog: Identifiable, Codable, Equatable, Sendable {
    public var id: String { "\(channelID.uuidString)|\(endpointGroupID.uuidString)|\(baseURL)" }
    public var channelID: UUID
    public var endpointGroupID: UUID
    public var baseURL: String
    public var models: [String]
    public var contextWindows: [String: Int]
    public var checkedAt: Date
    public var detail: String?

    public init(
        channelID: UUID,
        endpointGroupID: UUID,
        baseURL: String,
        models: [String],
        contextWindows: [String: Int] = [:],
        checkedAt: Date = Date(),
        detail: String? = nil
    ) {
        self.channelID = channelID
        self.endpointGroupID = endpointGroupID
        self.baseURL = baseURL
        self.models = Array(Set(models.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }))
            .sorted()
        self.contextWindows = contextWindows.filter { !$0.key.isEmpty && $0.value > 0 }
        self.checkedAt = checkedAt
        self.detail = detail
    }

    private enum CodingKeys: String, CodingKey {
        case channelID
        case endpointGroupID
        case baseURL
        case models
        case contextWindows
        case checkedAt
        case detail
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        channelID = try container.decode(UUID.self, forKey: .channelID)
        endpointGroupID = try container.decode(UUID.self, forKey: .endpointGroupID)
        baseURL = try container.decode(String.self, forKey: .baseURL)
        models = try container.decode([String].self, forKey: .models)
        contextWindows = (try container.decodeIfPresent([String: Int].self, forKey: .contextWindows) ?? [:])
            .filter { !$0.key.isEmpty && $0.value > 0 }
        checkedAt = try container.decode(Date.self, forKey: .checkedAt)
        detail = try container.decodeIfPresent(String.self, forKey: .detail)
    }
}

public enum AgentCLIKind: String, Codable, CaseIterable, Sendable {
    case claude
    case codex
    case gemini
    case grok
    case opencode
    case agy
    case kimi
    case qwen
    case qoder
    case glm
    case copilot
    case dsh
    case pi

    public static let detectableCases = allCases
    public static let relayCases: [Self] = [.claude, .codex, .gemini, .grok, .opencode]
    public static let profileCases = relayCases
    public static let managedCases = allCases

    public var displayName: String {
        switch self {
        case .kimi: "Kimi Code"
        case .qwen: "Qwen Code"
        case .qoder: "Qoder CLI"
        case .copilot: "GitHub Copilot"
        case .glm: "GLM Coding"
        case .dsh: "DeepSeek Harness"
        case .pi: "Pi"
        case .agy: "Antigravity CLI (agy)"
        default: rawValue.capitalized
        }
    }

    public var executableName: String {
        switch self {
        case .qoder: "qodercli"
        case .glm: "chelper"
        default: rawValue
        }
    }

    public var npmPackageName: String? {
        switch self {
        case .claude: "@anthropic-ai/claude-code"
        case .codex: "@openai/codex"
        case .gemini: "@google/gemini-cli"
        case .opencode: "opencode-ai"
        case .qwen: "@qwen-code/qwen-code"
        case .qoder: "@qoder-ai/qodercli"
        case .copilot: "@github/copilot"
        case .glm: "@z_ai/coding-helper"
        case .dsh: "@deepseek-ai/dsh"
        case .agy, .grok, .kimi: nil
        case .pi: "@earendil-works/pi-coding-agent"
        }
    }
}

public enum AgentSkillSyncMode: String, Codable, CaseIterable, Sendable {
    case symbolicLink
    case fileCopy

    public var displayName: String {
        switch self {
        case .symbolicLink: "软链接"
        case .fileCopy: "文件复制"
        }
    }

    public var detail: String {
        switch self {
        case .symbolicLink: "节省磁盘空间，修改后立即同步到已启用的 CLI。"
        case .fileCopy: "每次同步复制一份独立文件，适合不支持软链接的环境。"
        }
    }
}

public enum AgentSkillSyncDestination: String, Codable, CaseIterable, Sendable {
    case codex
    case claude
    case agents
    case gemini
    case grok
    case opencode
    case kimi
    case qwen
    case qoder
    case copilot
    case dsh
    case pi

    public var displayName: String {
        switch self {
        case .codex: "Codex"
        case .claude: "Claude Code / GLM Coding"
        case .agents: "Agents"
        case .gemini: "Gemini CLI"
        case .grok: "Grok"
        case .opencode: "OpenCode"
        case .kimi: "Kimi Code"
        case .qwen: "Qwen Code"
        case .qoder: "Qoder CLI"
        case .copilot: "GitHub Copilot"
        case .dsh: "DeepSeek Harness"
        case .pi: "Pi"
        }
    }

    public var relativeDirectoryPath: String {
        switch self {
        case .opencode: ".config/opencode/skills"
        case .pi: ".pi/agent/skills"
        default: ".\(rawValue)/skills"
        }
    }
}

public struct AgentSkillSyncConfiguration: Codable, Equatable, Sendable {
    public var mode: AgentSkillSyncMode
    public var enabledDestinations: Set<AgentSkillSyncDestination>

    public init(
        mode: AgentSkillSyncMode = .symbolicLink,
        enabledDestinations: Set<AgentSkillSyncDestination> = []
    ) {
        self.mode = mode
        self.enabledDestinations = enabledDestinations
    }
}

public struct AgentCLIStatus: Identifiable, Codable, Equatable, Sendable {
    public var id: AgentCLIKind { kind }
    public var kind: AgentCLIKind
    public var executablePath: String?
    public var version: String?
    public var checkedAt: Date

    public init(
        kind: AgentCLIKind,
        executablePath: String? = nil,
        version: String? = nil,
        checkedAt: Date = Date()
    ) {
        self.kind = kind
        self.executablePath = executablePath
        self.version = version
        self.checkedAt = checkedAt
    }
}

public struct AIAgentCLIUpdate: Identifiable, Equatable, Sendable {
    public var id: AgentCLIKind { kind }
    public var kind: AgentCLIKind
    public var installedVersion: String
    public var latestVersion: String

    public init(kind: AgentCLIKind, installedVersion: String, latestVersion: String) {
        self.kind = kind
        self.installedVersion = installedVersion
        self.latestVersion = latestVersion
    }
}

public struct AgentSkill: Identifiable, Codable, Equatable, Sendable {
    public var id: String { path }
    public var name: String
    public var description: String?
    public var path: String
    public var source: String
    public var isEnabled: Bool
    public var modifiedAt: Date?

    public init(
        name: String,
        description: String? = nil,
        path: String,
        source: String,
        isEnabled: Bool = true,
        modifiedAt: Date? = nil
    ) {
        self.name = name
        self.description = description
        self.path = path
        self.source = source
        self.isEnabled = isEnabled
        self.modifiedAt = modifiedAt
    }
}

public struct AIAgentState: Codable, Equatable, Sendable {
    public var accounts: [AgentAccount]
    public var channels: [AgentChannel]
    public var localModels: [AIAgentLocalModel]
    public var channelProbes: [AgentChannelProbe]
    public var channelModelCatalogs: [AgentChannelModelCatalog]
    public var cliStatuses: [AgentCLIStatus]
    /// Preserve the legacy preference as the default for CLIs without an override.
    public var cliAutoUpdateEnabled: Bool
    public var cliAutoUpdateOverrides: [String: Bool]
    public var skills: [AgentSkill]
    public var skillSyncConfiguration: AgentSkillSyncConfiguration
    /// The last activated CLI profile account, used to save refreshed auth files before switching.
    public var activeCLIProfileAccountID: UUID?
    /// Whether the active CLI profile intentionally leaves its authentication file under external ownership.
    public var activeCLIProfilePreservesAuthentication: Bool

    public init(
        accounts: [AgentAccount] = [],
        channels: [AgentChannel] = [],
        localModels: [AIAgentLocalModel] = [],
        channelProbes: [AgentChannelProbe] = [],
        channelModelCatalogs: [AgentChannelModelCatalog] = [],
        cliStatuses: [AgentCLIStatus] = [],
        cliAutoUpdateEnabled: Bool = false,
        cliAutoUpdateOverrides: [String: Bool] = [:],
        skills: [AgentSkill] = [],
        skillSyncConfiguration: AgentSkillSyncConfiguration = AgentSkillSyncConfiguration(),
        activeCLIProfileAccountID: UUID? = nil,
        activeCLIProfilePreservesAuthentication: Bool = false
    ) {
        self.accounts = accounts
        self.channels = channels
        self.localModels = localModels
        self.channelProbes = channelProbes
        self.channelModelCatalogs = channelModelCatalogs
        self.cliStatuses = cliStatuses
        self.cliAutoUpdateEnabled = cliAutoUpdateEnabled
        self.cliAutoUpdateOverrides = cliAutoUpdateOverrides
        self.skills = skills
        self.skillSyncConfiguration = skillSyncConfiguration
        self.activeCLIProfileAccountID = activeCLIProfileAccountID
        self.activeCLIProfilePreservesAuthentication = activeCLIProfilePreservesAuthentication
    }

    public func isCLIAutoUpdateEnabled(for kind: AgentCLIKind) -> Bool {
        cliAutoUpdateOverrides[kind.rawValue] ?? cliAutoUpdateEnabled
    }

    private enum CodingKeys: String, CodingKey {
        case accounts
        case channels
        case localModels
        case channelProbes
        case channelModelCatalogs
        case cliStatuses
        case cliAutoUpdateEnabled
        case cliAutoUpdateOverrides
        case skills
        case skillSyncConfiguration
        case activeCLIProfileAccountID
        case activeCLIProfilePreservesAuthentication
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        accounts = try container.decodeIfPresent([AgentAccount].self, forKey: .accounts) ?? []
        channels = try container.decodeIfPresent([AgentChannel].self, forKey: .channels) ?? []
        localModels = try container.decodeIfPresent([AIAgentLocalModel].self, forKey: .localModels) ?? []
        channelProbes = try container.decodeIfPresent([AgentChannelProbe].self, forKey: .channelProbes) ?? []
        channelModelCatalogs = try container.decodeIfPresent([AgentChannelModelCatalog].self, forKey: .channelModelCatalogs) ?? []
        cliStatuses = try container.decodeIfPresent([AgentCLIStatus].self, forKey: .cliStatuses) ?? []
        cliAutoUpdateEnabled = try container.decodeIfPresent(Bool.self, forKey: .cliAutoUpdateEnabled) ?? false
        cliAutoUpdateOverrides = try container.decodeIfPresent([String: Bool].self, forKey: .cliAutoUpdateOverrides) ?? [:]
        skills = try container.decodeIfPresent([AgentSkill].self, forKey: .skills) ?? []
        skillSyncConfiguration = try container.decodeIfPresent(AgentSkillSyncConfiguration.self, forKey: .skillSyncConfiguration) ?? AgentSkillSyncConfiguration()
        activeCLIProfileAccountID = try container.decodeIfPresent(UUID.self, forKey: .activeCLIProfileAccountID)
        activeCLIProfilePreservesAuthentication = try container.decodeIfPresent(
            Bool.self,
            forKey: .activeCLIProfilePreservesAuthentication
        ) ?? false
    }
}
