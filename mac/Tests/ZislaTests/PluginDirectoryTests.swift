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
}
