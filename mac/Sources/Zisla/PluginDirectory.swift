import Foundation
import ZislaCore
import ZislaKit

enum PluginCategory: String, Codable, CaseIterable, Identifiable, Sendable {
    case ai
    case productivity
    case developer
    case media
    case system
    case utilities

    var id: String { rawValue }

    var titleKey: String {
        switch self {
        case .ai: "AI"
        case .productivity: "效率"
        case .developer: "开发"
        case .media: "媒体"
        case .system: "系统"
        case .utilities: "工具"
        }
    }

    var symbol: String {
        switch self {
        case .ai: "sparkles"
        case .productivity: "checklist"
        case .developer: "hammer"
        case .media: "play.rectangle"
        case .system: "gearshape"
        case .utilities: "wrench.and.screwdriver"
        }
    }
}

enum PluginMetadataValidator {
    static let maximumSummaryLength = 300
    static let maximumTagCount = 12
    static let maximumTagLength = 32
    static let maximumCapabilityCount = 16

    static func isValidSummary(_ summary: String?) -> Bool {
        guard let summary else { return true }
        let trimmed = summary.trimmingCharacters(in: .whitespacesAndNewlines)
        return !trimmed.isEmpty && summary.count <= maximumSummaryLength && hasNoControlOrBidiChars(summary)
    }

    static func isValidTags(_ tags: [String]?) -> Bool {
        guard let tags else { return true }
        guard tags.count <= maximumTagCount else { return false }
        var seen = Set<String>()
        for tag in tags {
            let trimmed = tag.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty,
                  tag.count <= maximumTagLength,
                  hasNoControlOrBidiChars(tag),
                  !tag.contains(where: \.isNewline),
                  seen.insert(trimmed.lowercased()).inserted
            else { return false }
        }
        return true
    }

    static func isValidCapabilities(_ capabilities: [String]?) -> Bool {
        guard let capabilities else { return true }
        guard capabilities.count <= maximumCapabilityCount else { return false }
        var seen = Set<String>()
        for capability in capabilities {
            guard capability.wholeMatch(of: /[a-z][a-z0-9._-]{0,63}/) != nil,
                  seen.insert(capability).inserted
            else { return false }
        }
        return true
    }

    private static func hasNoControlOrBidiChars(_ value: String) -> Bool {
        value.unicodeScalars.allSatisfy { scalar in
            scalar.properties.generalCategory != .control
                && !(0x202A...0x202E).contains(scalar.value)
                && !(0x2066...0x2069).contains(scalar.value)
        }
    }
}

struct PluginDirectoryEntry: Decodable, Equatable, Identifiable {
    let id: String
    let title: String
    let url: URL
    let sourceURL: URL
    let license: String
    let licenseURL: URL
    let summary: String?
    let category: PluginCategory?
    let tags: [String]?
    let capabilities: [String]?

    init(
        id: String,
        title: String,
        url: URL,
        sourceURL: URL,
        license: String,
        licenseURL: URL,
        summary: String? = nil,
        category: PluginCategory? = nil,
        tags: [String]? = nil,
        capabilities: [String]? = nil
    ) {
        self.id = id
        self.title = title
        self.url = url
        self.sourceURL = sourceURL
        self.license = license
        self.licenseURL = licenseURL
        self.summary = summary
        self.category = category
        self.tags = tags
        self.capabilities = capabilities
    }

    private static let supportedLicenses: Set<String> = [
        "0BSD", "Apache-2.0", "BSD-2-Clause", "BSD-3-Clause", "CC0-1.0", "GPL-2.0-only",
        "GPL-2.0-or-later", "GPL-3.0-only", "GPL-3.0-or-later", "ISC", "LGPL-2.1-only",
        "LGPL-2.1-or-later", "MIT", "MPL-2.0", "Unlicense",
    ]

    fileprivate var isValid: Bool {
        guard id.wholeMatch(of: /[a-z0-9]+(?:[.-][a-z0-9]+)*/) != nil,
              !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              Self.supportedLicenses.contains(license),
              PluginMetadataValidator.isValidSummary(summary),
              PluginMetadataValidator.isValidTags(tags),
              PluginMetadataValidator.isValidCapabilities(capabilities),
              let source = RepositoryFile(sourceURL), let notice = RepositoryFile(licenseURL),
              source.root == notice.root, source.matchesRef(notice), source.filePath != notice.filePath
        else { return false }
        let page = url.absoluteString.hasSuffix("/") ? String(url.absoluteString.dropLast()) : url.absoluteString
        return page == source.root || (page.hasPrefix(source.root + "/") && source.tree.hasPrefix(page + "/"))
    }
}

private struct RepositoryFile {
    let root: String
    let refKind: String
    let ref: Substring
    let filePath: [Substring]
    let tree: String

    init?(_ url: URL) {
        guard url.scheme == "https", let host = url.host, url.user == nil, url.password == nil,
              url.port == nil, url.query == nil, url.fragment == nil else { return nil }
        let parts = url.path(percentEncoded: true).dropFirst().split(separator: "/", omittingEmptySubsequences: false)
        let isGitLab = host == "gitlab.com"
        let isRaw = host == "raw.githubusercontent.com"
        let end = isGitLab ? parts.firstIndex(of: "-") ?? 0 : 2
        let marker = end + (isGitLab ? 1 : 0)
        let start = isRaw ? end : marker + 1
        guard ["github.com", "gitee.com", "gitlab.com", "raw.githubusercontent.com"].contains(host),
              end >= 2, parts.count >= start + 2, !parts.contains(""),
              isRaw || parts[marker] == "blob" || (host != "github.com" && parts[marker] == "raw")
        else { return nil }
        root = "https://" + (isRaw ? "github.com" : host) + "/" + parts.prefix(end).joined(separator: "/")
        let rawPath = Array(parts.dropFirst(start))
        if rawPath[0] == "refs" {
            guard rawPath.count >= 4, rawPath[1] == "heads" || rawPath[1] == "tags" else { return nil }
            refKind = String(rawPath[1])
            ref = rawPath[2]
            filePath = Array(rawPath.dropFirst(3))
        } else {
            refKind = "short"
            ref = rawPath[0]
            filePath = Array(rawPath.dropFirst())
        }
        tree = root + (isGitLab ? "/-/tree/" : "/tree/") + ref + "/" + filePath.joined(separator: "/")
    }

    func matchesRef(_ other: Self) -> Bool {
        ref == other.ref && (refKind == other.refKind || refKind == "short" || other.refKind == "short")
    }
}

struct PluginDirectoryCatalog: Decodable {
    let schemaVersion: Int
    let official: [PluginDirectoryEntry]
    let thirdParty: [PluginDirectoryEntry]

    // The enclosing, reviewed catalog determines the category, never the remote index.
    private struct Source: Decodable {
        let entries: [PluginDirectoryEntry]

        enum CodingKeys: CodingKey { case indexURL, plugins }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            if container.contains(.indexURL) {
                let index = try container.decode(URL.self, forKey: .indexURL)
                guard RepositoryFile(index) != nil else { throw PluginDirectoryError.invalidCatalog }
                entries = try container.decode([PluginDirectoryEntry].self, forKey: .plugins)
            } else {
                entries = [try PluginDirectoryEntry(from: decoder)]
            }
        }
    }

    private enum CodingKeys: CodingKey { case schemaVersion, official, thirdParty }

    init(schemaVersion: Int = 1, official: [PluginDirectoryEntry], thirdParty: [PluginDirectoryEntry]) {
        self.schemaVersion = schemaVersion
        self.official = official
        self.thirdParty = thirdParty
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try container.decode(Int.self, forKey: .schemaVersion)
        official = try container.decode([Source].self, forKey: .official).flatMap(\.entries)
        thirdParty = try container.decode([Source].self, forKey: .thirdParty).flatMap(\.entries)
        let entries = official + thirdParty
        guard schemaVersion == 1, Set(entries.map(\.id)).count == entries.count,
              entries.allSatisfy(\.isValid) else { throw PluginDirectoryError.invalidCatalog }
    }

    static func bundled() throws -> Self {
        #if SWIFT_PACKAGE && !SWIFT_MODULE_RESOURCE_BUNDLE_UNAVAILABLE
            let bundle = Bundle.module
        #else
            let bundle = Bundle.main
        #endif
        guard let url = bundle.url(forResource: "PluginDirectory", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { throw PluginDirectoryError.invalidCatalog }
        return try decode(data)
    }

    static func decode(_ data: Data) throws -> Self {
        guard let catalog = try? JSONDecoder().decode(Self.self, from: data) else {
            throw PluginDirectoryError.invalidCatalog
        }
        return catalog
    }
}

enum PluginDirectoryError: Error, Equatable {
    case invalidCatalog
}

enum PluginDirectoryFilter: CaseIterable {
    case all
    case official
    case thirdParty

    var titleKey: String {
        switch self {
        case .all: "全部插件"
        case .official: "官方插件"
        case .thirdParty: "第三方插件"
        }
    }

    var symbol: String {
        switch self {
        case .all: "square.grid.2x2"
        case .official: "checkmark.seal"
        case .thirdParty: "puzzlepiece.extension"
        }
    }
}

struct BuiltInOfficialPlugin: Equatable, Identifiable {
    static let liveActivityID = "dev.zisla.live-activity"

    let id: String
    let section: SettingsSection
    let keywords: [String]
    let category: PluginCategory

    var titleKey: String { section.title }
    var symbol: String { section.symbol }
    var hasSettingsPage: Bool {
        section == .glide || section == .agentChat || section == .orbit
            || section == .devPorts || section == .cloudShare || section == .shortcutsPanel
            || section == .liveActivity || section == .scrollReverser
            || section == .markdownVault
    }

    static func ownsTask(_ task: AIProgressTask) -> Bool {
        all.contains { $0.id == task.id }
    }

    static let all = [
        Self(id: GlidePlugin.id, section: .glide, keywords: ["Glide", "Skydive", "Gemma", "下载"], category: .ai),
        Self(id: AgentChatPlugin.id, section: .agentChat, keywords: ["Agent Chat", "智能体对话"], category: .ai),
        Self(id: AgentChatPlugin.orbitID, section: .orbit, keywords: ["Grok Bot", "桌面助手"], category: .ai),
        Self(id: LipReadingPlugin.id, section: .lipReading, keywords: ["唇读增强", "Lip Reading Enhancement", "Lip Reading", "唇读", "语音识别", "ONNX"], category: .utilities),
        Self(id: DevPortsPlugin.id, section: .devPorts, keywords: ["Harbor", "Dev Ports", "Local Ports", "本地端口", "本地开发服务器端口面板", "端口", "localhost", "server"], category: .developer),
        Self(id: CloudSharePlugin.id, section: .cloudShare, keywords: ["Beam", "Cloud Share", "云端分享", "S3", "R2", "Cloudflare R2", "二维码", "QR", "对象存储", "分享链接"], category: .utilities),
        Self(id: ShortcutsPanelPlugin.id, section: .shortcutsPanel, keywords: ["Relay", "Shortcuts", "Apple Shortcuts", "快捷指令", "快捷指令面板", "岛内一键快捷指令面板"], category: .productivity),
        Self(
            id: Self.liveActivityID,
            section: .liveActivity,
            keywords: ["Live Activity", "Live Activity SDK", "实时活动 SDK", "zislactl", "HTTP", "Unix Socket", "Webhook", "CI"],
            category: .developer
        ),
        Self(id: ScrollReverserPlugin.id, section: .scrollReverser, keywords: ["Invert", "Scroll Reverser", "滚轮反转", "自然滚动", "Scroll", "Mouse", "Trackpad", "滚轮", "鼠标", "触控板"], category: .utilities),
        Self(id: MarkdownVaultPlugin.id, section: .markdownVault, keywords: ["Folio", "Markdown", "Obsidian", "Vault", "MD", "笔记库", "本地 Markdown", "wikilink"], category: .productivity),
    ]
}

struct PluginDirectoryResults {
    let official: [PluginDirectoryEntry]
    let builtInOfficial: [BuiltInOfficialPlugin]
    let thirdParty: [PluginDirectoryEntry]
    let installed: [LocalPluginManifest]

    var isEmpty: Bool {
        official.isEmpty && builtInOfficial.isEmpty && thirdParty.isEmpty && installed.isEmpty
    }

    init(catalog: PluginDirectoryCatalog?, installed: [LocalPluginManifest],
         builtInOfficial: [BuiltInOfficialPlugin] = [],
         filter: PluginDirectoryFilter, category: PluginCategory? = nil, query: String, locale: Locale) {
        func include(_ entry: PluginDirectoryEntry) -> Bool {
            if let category, entry.category != category { return false }
            let metadataValues = [
                entry.summary,
                entry.category?.rawValue,
                entry.category.map { AppLocalization.string($0.titleKey, locale: locale) },
            ].compactMap { $0 } + (entry.tags ?? []) + (entry.capabilities ?? [])
            return Self.matches(
                id: entry.id,
                values: [entry.title, entry.url.absoluteString, entry.sourceURL.absoluteString,
                         entry.licenseURL.absoluteString, entry.license] + metadataValues,
                query: query,
                locale: locale
            )
        }
        official = filter == .thirdParty ? [] : (catalog?.official ?? []).filter(include)
        self.builtInOfficial = filter == .thirdParty ? [] : builtInOfficial.filter { plugin in
            if let category, plugin.category != category { return false }
            let keys = [plugin.titleKey, plugin.category.titleKey] + plugin.keywords
            let names = keys.flatMap { [$0, AppLocalization.string($0, locale: locale)] }
            return Self.matches(id: plugin.id, values: names + [AppLocalization.string("官方插件", locale: locale), plugin.category.rawValue],
                                query: query, locale: locale)
        }
        thirdParty = filter == .official ? [] : (catalog?.thirdParty ?? []).filter(include)
        self.installed = filter == .official ? [] : installed.filter { plugin in
            if let category, plugin.category != category { return false }
            let metadataValues = [
                plugin.summary,
                plugin.category?.rawValue,
                plugin.category.map { AppLocalization.string($0.titleKey, locale: locale) },
            ].compactMap { $0 } + (plugin.tags ?? []) + (plugin.capabilities ?? [])
            return Self.matches(id: plugin.id, values: [plugin.title, plugin.version, plugin.message] + metadataValues,
                                query: query, locale: locale)
        }
    }

    static func matches(id: String, values: [String], query: String, locale: Locale) -> Bool {
        let terms = query.split(whereSeparator: \.isWhitespace)
        let content = (["plugin:" + id] + values).joined(separator: "\n")
        return terms.allSatisfy {
            content.range(of: $0, options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: locale) != nil
        }
    }
}

struct ThirdPartyPluginStarTarget: Equatable, Sendable {
    enum Host: String, Equatable, Sendable {
        case github
        case gitee
        case gitlab
        case codeberg
        case bitbucket
        case gitcode

        var displayName: String {
            switch self {
            case .github: "GitHub"
            case .gitee: "Gitee"
            case .gitlab: "GitLab"
            case .codeberg: "Codeberg"
            case .bitbucket: "Bitbucket"
            case .gitcode: "GitCode"
            }
        }
    }

    let url: URL
    let host: Host

    init?(url: URL) {
        guard url.scheme?.lowercased() == "https",
              url.user == nil,
              url.password == nil,
              url.port == nil,
              let rawHost = url.host?.lowercased(),
              !rawHost.isEmpty
        else { return nil }
        let normalizedHost = rawHost.hasPrefix("www.") ? String(rawHost.dropFirst(4)) : rawHost
        let matchedHost: Host? = switch normalizedHost {
        case "github.com": .github
        case "gitee.com": .gitee
        case "gitlab.com": .gitlab
        case "codeberg.org": .codeberg
        case "bitbucket.org": .bitbucket
        case "gitcode.com": .gitcode
        default: nil
        }
        guard let matchedHost else { return nil }
        let rawPath = url.path(percentEncoded: true)
        let loweredPath = rawPath.lowercased()
        guard !loweredPath.contains("%2e"),
              !loweredPath.contains("%2f"),
              !loweredPath.contains("%5c")
        else { return nil }
        let segments = rawPath.split(separator: "/", omittingEmptySubsequences: true)
        guard segments.count >= 2,
              !segments.contains("."),
              !segments.contains("..")
        else { return nil }
        self.url = url
        host = matchedHost
    }
}

#if DEBUG
    enum ThirdPartyPluginStarDebugPreview {
        static let environmentKey = "ZISLA_DEBUG_THIRD_PARTY_PLUGINS"

        static func isEnabled(
            environment: [String: String] = ProcessInfo.processInfo.environment
        ) -> Bool {
            environment[environmentKey] == "1"
        }

        static let directoryEntries: [PluginDirectoryEntry] = [
            PluginDirectoryEntry(
                id: "debug.preview.gitlab-timer",
                title: "Focus Timer (GitLab)",
                url: URL(string: "https://gitlab.com/acme/zisla-focus-timer")!,
                sourceURL: URL(string: "https://gitlab.com/acme/zisla-focus-timer/-/blob/main/Plugin.swift")!,
                license: "MIT",
                licenseURL: URL(string: "https://gitlab.com/acme/zisla-focus-timer/-/blob/main/LICENSE")!
            ),
        ]

        static let installedPlugins: [LocalPluginManifest] = [
            LocalPluginManifest(
                schemaVersion: 1,
                id: "debug.preview.github-plugin",
                version: "1.0.0",
                title: "GitHub Preview Plugin",
                message: "Preview plugin linking to GitHub.",
                url: URL(string: "https://github.com/wzz6423/zisla")!
            ),
            LocalPluginManifest(
                schemaVersion: 1,
                id: "debug.preview.gitee-plugin",
                version: "1.0.0",
                title: "Gitee Preview Plugin",
                message: "Preview plugin linking to Gitee.",
                url: URL(string: "https://gitee.com/wzz6423/zisla")!
            ),
            LocalPluginManifest(
                schemaVersion: 1,
                id: "debug.preview.website-plugin",
                version: "1.0.0",
                title: "Website Preview Plugin",
                message: "Preview plugin with a non-Git URL (Star button stays hidden).",
                url: URL(string: "https://example.com/zisla-plugin")!
            ),
        ]
    }
#endif
