import Foundation
import Testing
import ZislaCore
@testable import Zisla

struct PluginDirectoryTests {
    private let en = Locale(identifier: "en")
    private let indexURL = "https://gitlab.com/acme/tools/list/-/raw/main/plugins.json"

    private func entry(_ id: String, _ title: String = "Focus Timer") -> [String: String] {
        [
            "id": id, "title": title, "url": "https://github.com/example/tools/tree/main/\(id)",
            "sourceURL": "https://raw.githubusercontent.com/example/tools/main/\(id)/Plugin.swift",
            "license": "MIT", "licenseURL": "https://github.com/example/tools/blob/main/LICENSE",
        ]
    }

    private func decode(_ official: [Any], _ thirdParty: [Any] = [], version: Int = 1) throws -> PluginDirectoryCatalog {
        let data = try JSONSerialization.data(withJSONObject: [
            "schemaVersion": version, "official": official, "thirdParty": thirdParty,
        ])
        return try PluginDirectoryCatalog.decode(data)
    }

    @Test
    func bundledDirectoryLoads() throws {
        let catalog = try PluginDirectoryCatalog.bundled()
        #expect(catalog.schemaVersion == 1)
        let ids = (catalog.official + catalog.thirdParty).map(\.id)
        #expect(Set(ids).count == ids.count)
    }

    @Test
    func expandsSnapshotsInOrderWithoutTrustingAnEntryToChooseItsCategory() throws {
        var item = entry("community.clock")
        item["official"] = "true"
        let group: [String: Any] = ["indexURL": indexURL, "plugins": [item, entry("community.notes")]]
        let catalog = try decode([entry("official.calendar")], [entry("other.timer"), group])
        #expect(catalog.official.map(\.id) == ["official.calendar"])
        #expect(catalog.thirdParty.map(\.id) == ["other.timer", "community.clock", "community.notes"])
        #expect(throws: PluginDirectoryError.invalidCatalog) { try decode([item], [group]) }
        #expect(throws: PluginDirectoryError.invalidCatalog) { try decode([["indexURL": indexURL]]) }
        #expect(throws: PluginDirectoryError.invalidCatalog) { try decode([["indexURL": indexURL, "plugins": [group]]]) }
        #expect(throws: PluginDirectoryError.invalidCatalog) { try decode([["indexURL": "https://example.org/list", "plugins": []]]) }
    }

    @Test
    func searchFiltersBothDirectoryAndLocalImportsBySource() throws {
        let catalog = try decode([entry("official.cafe", "Café Timer")], [entry("community.timer")])
        let local = LocalPluginManifest(schemaVersion: 1, id: "local.timer", version: "1", title: "Timer", message: "Hello")
        func search(_ query: String, _ filter: PluginDirectoryFilter = .all) -> PluginDirectoryResults {
            PluginDirectoryResults(catalog: catalog, installed: [local], filter: filter, query: query, locale: en)
        }
        #expect(search("  ").official.count == 1)
        #expect(search("cafe MIT").official.map(\.id) == ["official.cafe"])
        #expect(search("plugin:community.timer").thirdParty.map(\.id) == ["community.timer"])
        #expect(search("plugin:local.timer").installed == [local])
        #expect(search("raw.githubusercontent.com").thirdParty.count == 1)
        #expect(search("github.com/example/tools/tree").official.count == 1)
        #expect(search("missing timer").isEmpty)
        #expect(search("timer", .official).thirdParty.isEmpty)
        #expect(search("timer", .official).installed.isEmpty)
        #expect(search("timer", .thirdParty).official.isEmpty)
        #expect(search("timer", .thirdParty).installed == [local])
        #expect(search("timer", .thirdParty).thirdParty.count == 1)
        #expect(search("cafe", .thirdParty).isEmpty)
        #expect(PluginDirectoryResults.matches(id: GlidePlugin.id, values: [GlidePlugin.name, "Skydive"],
                                               query: "glide", locale: en))
        #expect(PluginDirectoryResults.matches(id: GlidePlugin.id, values: [GlidePlugin.name, "Skydive"],
                                               query: "plugin:\(GlidePlugin.id)", locale: en))
        #expect(!PluginDirectoryResults.matches(id: GlidePlugin.id, values: [GlidePlugin.name, "Skydive"],
                                                query: "timer", locale: en))
    }

    @Test
    func acceptsPublicProjectFilesAcrossSupportedHosts() throws {
        for (root, separator) in [("https://gitee.com/team/plugin", "/"), ("https://gitlab.com/a/b/plugin", "/-/")] {
            var plugin = entry("example.timer")
            plugin["url"] = root
            plugin["sourceURL"] = root + separator + "raw/main/Plugin.swift"
            plugin["licenseURL"] = root + separator + "blob/main/LICENSE"
            #expect(try decode([plugin]).official.count == 1)
        }
    }

    @Test
    func rejectsInvalidLinksMetadataAndMalformedCatalogs() {
        for (field, value) in [
            ("url", "http://github.com/example/tools"),
            ("url", "https://user:pass@github.com/example/tools"),
            ("url", "https://example.com/plugin"),
            ("url", "https://github.com/example/tools?ref=main"),
            ("url", "https://github.com/example/tools/tree/main/other"),
            ("sourceURL", "https://example.org/Plugin.swift"),
            ("sourceURL", "https://github.com/example/tools"),
            ("licenseURL", "https://github.com/example/other/blob/main/LICENSE"),
            ("licenseURL", "https://github.com/example/tools/blob/old/LICENSE"),
            ("license", "Proprietary"), ("id", "builtin:mail"), ("title", "  "),
        ] {
            var item = entry("plugin.one")
            item[field] = value
            #expect(throws: PluginDirectoryError.invalidCatalog, "\(field) = \(value)") { try decode([item]) }
        }
        #expect(throws: PluginDirectoryError.invalidCatalog) { try decode([], version: 2) }
        #expect(throws: PluginDirectoryError.invalidCatalog) { try PluginDirectoryCatalog.decode(Data("{".utf8)) }
    }

    @Test
    func normalizesCompleteGitRefsWhileKeepingDistinctRefKindsSeparate() throws {
        var heads = entry("example.heads")
        heads["sourceURL"] = "https://raw.githubusercontent.com/example/tools/refs/heads/main/example.heads/Plugin.swift"
        heads["licenseURL"] = "https://github.com/example/tools/blob/main/LICENSE"
        #expect(try decode([heads]).official.count == 1)

        var tags = entry("example.tags")
        tags["url"] = "https://github.com/example/tools/tree/v1.0/example.tags"
        tags["sourceURL"] = "https://raw.githubusercontent.com/example/tools/refs/tags/v1.0/example.tags/Plugin.swift"
        tags["licenseURL"] = "https://github.com/example/tools/blob/v1.0/LICENSE"
        #expect(try decode([tags]).official.count == 1)

        var mismatchedKind = heads
        mismatchedKind["licenseURL"] = "https://raw.githubusercontent.com/example/tools/refs/tags/main/LICENSE"
        #expect(throws: PluginDirectoryError.invalidCatalog) { try decode([mismatchedKind]) }

        var sameFile = heads
        sameFile["sourceURL"] = "https://raw.githubusercontent.com/example/tools/refs/heads/main/LICENSE"
        #expect(throws: PluginDirectoryError.invalidCatalog) { try decode([sameFile]) }

        var unsupportedRef = heads
        unsupportedRef["sourceURL"] = "https://raw.githubusercontent.com/example/tools/refs/pull/1/head/Plugin.swift"
        #expect(throws: PluginDirectoryError.invalidCatalog) { try decode([unsupportedRef]) }
    }

    @Test
    func thirdPartyStarTargetAcceptsSupportedGitRepositoriesAndRejectsOthers() throws {
        let accepted: [(String, ThirdPartyPluginStarTarget.Host)] = [
            ("https://github.com/owner/repo", .github),
            ("https://www.github.com/owner/repo/tree/main/plugin", .github),
            ("https://gitee.com/team/plugin", .gitee),
            ("https://gitlab.com/group/sub/plugin", .gitlab),
            ("https://codeberg.org/org/repo", .codeberg),
            ("https://bitbucket.org/org/repo", .bitbucket),
            ("https://gitcode.com/org/repo", .gitcode),
        ]
        for (raw, expectedHost) in accepted {
            let url = try #require(URL(string: raw))
            let target = try #require(ThirdPartyPluginStarTarget(url: url), "Expected valid target for \(raw)")
            #expect(target.host == expectedHost)
            #expect(target.url == url)
        }

        let rejected = [
            "https://example.com/owner/repo",
            "https://evil-github.com/owner/repo",
            "https://github.com.evil.com/owner/repo",
            "https://raw.githubusercontent.com/owner/repo/main/a.swift",
            "https://github.com",
            "https://github.com/owner",
            "http://github.com/owner/repo",
            "https://user:pass@github.com/owner/repo",
            "https://github.com:8443/owner/repo",
            "https://github.com/owner/../other",
            "https://github.com/owner/%2e%2e/other",
            "file:///tmp/repo",
            "javascript:alert(1)",
        ]
        for raw in rejected {
            let url = try #require(URL(string: raw))
            #expect(ThirdPartyPluginStarTarget(url: url) == nil, "Expected rejection for \(raw)")
        }
    }

    #if DEBUG
        @Test
        func thirdPartyStarDebugPreviewRequiresExplicitDebugFlag() {
            #expect(ThirdPartyPluginStarDebugPreview.isEnabled(environment: ["ZISLA_DEBUG_THIRD_PARTY_PLUGINS": "1"]))
            for value in [nil, "0", "true", ""] {
                let env = value.map { ["ZISLA_DEBUG_THIRD_PARTY_PLUGINS": $0] } ?? [:]
                #expect(!ThirdPartyPluginStarDebugPreview.isEnabled(environment: env))
            }

            let hosts = Set((ThirdPartyPluginStarDebugPreview.directoryEntries.map(\.url)
                    + ThirdPartyPluginStarDebugPreview.installedPlugins.compactMap(\.url))
                .compactMap(ThirdPartyPluginStarTarget.init(url:))
                .map(\.host))
            #expect(hosts == [.github, .gitee, .gitlab])
            #expect(ThirdPartyPluginStarDebugPreview.installedPlugins.contains {
                $0.url?.host == "example.com" && $0.url.flatMap(ThirdPartyPluginStarTarget.init(url:)) == nil
            })
        }
    #endif

    @Test
    func supportsOptionalMarketplaceMetadataCategoryFilteringAndValidation() throws {
        var rich: [String: Any] = entry("community.ci", "CI Watcher")
        rich["summary"] = "Shows live build status."
        rich["category"] = "developer"
        rich["tags"] = ["CI", "Status"]
        rich["capabilities"] = ["live-activity", "status-card"]

        let minimal = entry("community.minimal", "Minimal")
        let catalog = try decode([], [rich, minimal])
        #expect(catalog.thirdParty.first?.category == .developer)
        #expect(catalog.thirdParty.first?.tags == ["CI", "Status"])
        #expect(catalog.thirdParty.last?.summary == nil)

        let devOnly = PluginDirectoryResults(
            catalog: catalog,
            installed: [],
            filter: .thirdParty,
            category: .developer,
            query: "live-activity",
            locale: en
        )
        #expect(devOnly.thirdParty.map(\.id) == ["community.ci"])

        let mediaOnly = PluginDirectoryResults(
            catalog: catalog,
            installed: [],
            filter: .thirdParty,
            category: .media,
            query: "",
            locale: en
        )
        #expect(mediaOnly.isEmpty)

        var badCategory: [String: Any] = entry("bad.cat")
        badCategory["category"] = "invalid"
        #expect(throws: PluginDirectoryError.invalidCatalog) { try decode([badCategory]) }

        var badCapability: [String: Any] = entry("bad.cap")
        badCapability["capabilities"] = ["../escape"]
        #expect(throws: PluginDirectoryError.invalidCatalog) { try decode([badCapability]) }

        var dupTags: [String: Any] = entry("bad.tags")
        dupTags["tags"] = ["Build", "build"]
        #expect(throws: PluginDirectoryError.invalidCatalog) { try decode([dupTags]) }
    }
}
