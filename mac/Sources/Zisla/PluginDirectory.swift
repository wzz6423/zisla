import Foundation
import ZislaCore
import ZislaKit

struct PluginDirectoryEntry: Decodable, Equatable, Identifiable {
    let id: String
    let title: String
    let url: URL
    let sourceURL: URL
    let license: String
    let licenseURL: URL

    private static let supportedLicenses: Set<String> = [
        "0BSD", "Apache-2.0", "BSD-2-Clause", "BSD-3-Clause", "CC0-1.0", "GPL-2.0-only",
        "GPL-2.0-or-later", "GPL-3.0-only", "GPL-3.0-or-later", "ISC", "LGPL-2.1-only",
        "LGPL-2.1-or-later", "MIT", "MPL-2.0", "Unlicense",
    ]

    fileprivate var isValid: Bool {
        guard id.wholeMatch(of: /[a-z0-9]+(?:[.-][a-z0-9]+)*/) != nil,
              !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              Self.supportedLicenses.contains(license),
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
    let id: String
    let section: SettingsSection
    let keywords: [String]

    var titleKey: String { section.title }
    var symbol: String { section.symbol }

    static func ownsTask(_ task: AIProgressTask) -> Bool {
        all.contains { $0.id == task.id }
    }

    static let all = [
        Self(id: GlidePlugin.id, section: .glide, keywords: ["Glide", "Skydive", "Gemma", "下载"]),
        Self(id: AgentChatPlugin.id, section: .agentChat, keywords: ["Agent Chat", "智能体对话"]),
        Self(id: AgentChatPlugin.orbitID, section: .orbit, keywords: ["Grok Bot", "桌面助手"]),
        Self(id: LipReadingPlugin.id, section: .lipReading, keywords: ["唇读增强", "Lip Reading Enhancement", "Lip Reading", "唇读", "语音识别", "ONNX"]),
        Self(id: DevPortsPlugin.id, section: .devPorts, keywords: ["Harbor", "Dev Ports", "Local Ports", "本地端口", "本地开发服务器端口面板", "端口", "localhost", "server"]),
        Self(id: CloudSharePlugin.id, section: .cloudShare, keywords: ["Beam", "Cloud Share", "云端分享", "S3", "R2", "Cloudflare R2", "二维码", "QR", "对象存储", "分享链接"]),
        Self(id: IMNotificationsPlugin.id, section: .imNotifications, keywords: ["Echo", "IM", "IM 通知", "IM Notifications", "Messages", "iMessage", "Slack", "Feishu", "Lark", "信息", "飞书", "通知", "快捷回复"]),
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
         filter: PluginDirectoryFilter, query: String, locale: Locale) {
        func include(_ entry: PluginDirectoryEntry) -> Bool {
            Self.matches(
                id: entry.id,
                values: [entry.title, entry.url.absoluteString, entry.sourceURL.absoluteString,
                         entry.licenseURL.absoluteString, entry.license],
                query: query,
                locale: locale
            )
        }
        official = filter == .thirdParty ? [] : (catalog?.official ?? []).filter(include)
        self.builtInOfficial = filter == .thirdParty ? [] : builtInOfficial.filter { plugin in
            let keys = [plugin.titleKey] + plugin.keywords
            let names = keys.flatMap { [$0, AppLocalization.string($0, locale: locale)] }
            return Self.matches(id: plugin.id, values: names + [AppLocalization.string("官方插件", locale: locale)],
                                query: query, locale: locale)
        }
        thirdParty = filter == .official ? [] : (catalog?.thirdParty ?? []).filter(include)
        self.installed = filter == .official ? [] : installed.filter {
            Self.matches(id: $0.id, values: [$0.title, $0.version, $0.message], query: query, locale: locale)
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
