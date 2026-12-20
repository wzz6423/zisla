import AppKit
import Foundation
import Testing
import UniformTypeIdentifiers
import ZislaCore
import ZislaKit
@testable import Zisla

@MainActor
struct LocalPluginTests {
    @Test
    func localManifestsCannotReplaceTheOfficialAssistant() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let package = try fixture.package(folder: "Impostor", id: GlidePlugin.id)
        let library = PluginLibrary(directory: fixture.registryDirectory)
        await #expect(throws: LocalPluginError.duplicate) { try await library.install(from: package) }
        #expect(library.installed.isEmpty)
        let results = SettingsSearchIndex.results(for: GlidePlugin.name, settings: .default,
                                                  locale: AppLanguage.english.locale, displayCount: 1)
        #expect(results.first?.section == .plugins)
        #expect(results.first?.anchor == .row(GlidePlugin.name))
        let byID = SettingsSearchIndex.results(for: "plugin:\(GlidePlugin.id)", settings: .default,
                                               locale: AppLanguage.english.locale, displayCount: 1)
        #expect(byID.first?.section == .plugins)
        #expect(byID.first?.anchor == .row(GlidePlugin.name))
        let enabled = SettingsSearchIndex.results(for: GlidePlugin.name, settings: .default,
                                                  locale: AppLanguage.english.locale, displayCount: 1,
                                                  enabledPlugins: [.glide])
        #expect(enabled.first?.section == .glide)
    }

    @Test
    func aLocalManifestCannotClaimAgentChat() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let library = PluginLibrary(directory: fixture.registryDirectory)
        let package = try fixture.package(folder: "Lookalike", id: "dev.zisla.agent-chat")
        await #expect(throws: LocalPluginError.duplicate) { try await library.install(from: package) }
        #expect(library.installed.isEmpty)
    }

    @Test
    func folderInstallationKeepsASeparateLocalCopyAndRemovalPersists() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let package = try fixture.package(folder: "Hello")
        let other = try fixture.package(folder: "Other", id: "com.example.other")

        let library = PluginLibrary(directory: fixture.registryDirectory)
        try await library.install(from: package)
        try await library.install(from: other)
        let installed = try #require(library.installed.first)
        #expect(installed.title == "Hello from Zisla")
        #expect(installed.message == "Plugin ran successfully.")
        #expect(FileManager.default.fileExists(atPath: package.appendingPathComponent("plugin.json").path))

        let reopened = PluginLibrary(directory: fixture.registryDirectory)
        try reopened.reload()
        #expect(reopened.installed == library.installed)
        try reopened.remove(installed)
        try library.reload()
        #expect(library.installed.map(\.id) == ["com.example.other"])
        #expect(FileManager.default.fileExists(atPath: package.appendingPathComponent("plugin.json").path))
    }

    @Test(arguments: [false, true])
    func readsAFlatOrWrappedZipWithoutExtractingOtherFiles(wrapped: Bool) async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let package = try fixture.package(folder: "示例 [Plugin]")
        try Data("unrelated".utf8).write(to: package.appendingPathComponent("notes.txt"))
        let archive = try await fixture.zip(package, wrapped: wrapped)

        let library = PluginLibrary(directory: fixture.registryDirectory)
        try await library.install(from: archive)
        #expect(library.installed.first?.id == "com.example.hello")
        #expect(library.installed.first?.version == "1.0.0")
        #expect(try FileManager.default.contentsOfDirectory(atPath: fixture.registryDirectory.path) == ["local-plugins.json"])
        #expect(FileManager.default.fileExists(atPath: archive.path))
    }

    @Test
    func confirmedFolderAndZIPSelectionsRespectTheInstalledPluginID() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let first = try fixture.package(folder: "Original")
        let second = try fixture.package(folder: "Replacement", message: "Changed")
        let archive = try await fixture.zip(second, wrapped: true)

        let folderSelection = try #require(PluginSettingsView.choosePluginSource { panel in
            #expect(panel.canChooseDirectories && panel.canChooseFiles)
            #expect(Set(panel.allowedContentTypes) == [.directory, .zip])
            return (.OK, first)
        })
        let archiveSelection = try #require(PluginSettingsView.choosePluginSource { _ in (.OK, archive) })
        let library = PluginLibrary(directory: fixture.registryDirectory)
        try await library.install(from: folderSelection)
        let initial = try #require(library.installed.first)

        await #expect(throws: LocalPluginError.duplicate) { try await library.install(from: archiveSelection) }
        #expect(library.installed == [initial])
        try library.remove(initial)
        try await library.install(from: archiveSelection)
        #expect(library.installed.first?.message == "Changed")
    }

    @Test
    func cancellingThePickerIgnoresItsSelectedFolder() {
        let selectedFolder = URL(fileURLWithPath: "/tmp/example-plugin", isDirectory: true)
        let selection = PluginSettingsView.choosePluginSource { _ in (.cancel, selectedFolder) }
        #expect(selection == nil)
    }

    @Test
    func invalidPackagesLeaveThePluginRegistryUntouched() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let package = try fixture.package(folder: "Invalid", schema: 2)
        let missing = fixture.root.appendingPathComponent("Missing", isDirectory: true)
        try FileManager.default.createDirectory(at: missing, withIntermediateDirectories: true)
        let broken = fixture.root.appendingPathComponent("Broken.zip")
        try Data("not a zip".utf8).write(to: broken)
        let library = PluginLibrary(directory: fixture.registryDirectory)

        for source in [package, missing, broken] {
            await #expect(throws: LocalPluginError.invalidManifest) { try await library.install(from: source) }
        }
        let unsupported = fixture.root.appendingPathComponent("Manifest.json")
        try Data("{}".utf8).write(to: unsupported)
        await #expect(throws: LocalPluginError.unsupportedSource) { try await library.install(from: unsupported) }
        #expect(library.installed.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: fixture.registryDirectory.path))
    }

    @Test
    func rejectsAnArchiveWithTwoPossiblePluginManifests() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let package = try fixture.package(folder: "Ambiguous")
        let nested = package.appendingPathComponent("Nested", isDirectory: true)
        try FileManager.default.createDirectory(at: nested, withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: package.appendingPathComponent("plugin.json"),
                                         to: nested.appendingPathComponent("plugin.json"))
        let archive = try await fixture.zip(package, wrapped: false)
        let library = PluginLibrary(directory: fixture.registryDirectory)

        await #expect(throws: LocalPluginError.invalidManifest) { try await library.install(from: archive) }
        #expect(library.installed.isEmpty)
    }

    @Test
    func rejectsAnOversizedZipManifestAndASymbolicLinkManifest() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let invalid = try fixture.package(folder: "Oversized", message: String(repeating: "x", count: 64 * 1024))
        let archive = try await fixture.zip(invalid, wrapped: true)
        let valid = try fixture.package(folder: "Valid")
        let linked = fixture.root.appendingPathComponent("Linked", isDirectory: true)
        try FileManager.default.createDirectory(at: linked, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: linked.appendingPathComponent("plugin.json"),
                                                   withDestinationURL: valid.appendingPathComponent("plugin.json"))
        let library = PluginLibrary(directory: fixture.registryDirectory)

        for source in [archive, linked] {
            await #expect(throws: LocalPluginError.invalidManifest) { try await library.install(from: source) }
        }
        #expect(library.installed.isEmpty)
    }

    @Test
    func failedStorageWriteLeavesThePluginUninstalledAndAllowsRetry() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let package = try fixture.package(folder: "Hello")
        try Data().write(to: fixture.registryDirectory)
        let library = PluginLibrary(directory: fixture.registryDirectory)

        await #expect(throws: LocalPluginError.storage) { try await library.install(from: package) }
        #expect(library.installed.isEmpty)
        try FileManager.default.removeItem(at: fixture.registryDirectory)
        try await library.install(from: package)
        #expect(library.installed.count == 1)
    }

    @Test
    func pluginSettingsSearchTargetsItsFeaturePageSection() {
        let items = SettingsSearchIndex.results(for: "插件", settings: .default,
                                                locale: AppLanguage.simplifiedChinese.locale, displayCount: 1)
        #expect(items.first?.section == .plugins)
        #expect(items.first?.anchor == .group("插件"))
        let builtins = SettingsSearchIndex.results(for: "builtin:mail", settings: .default,
                                                   locale: AppLanguage.english.locale, displayCount: 1)
        #expect(builtins.first?.anchor == .group("灵动岛功能顺序"))
    }

    @Test(arguments: AppLanguage.allCases)
    func localizesAndFindsPluginSettings(language: AppLanguage) throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let url = root.appendingPathComponent("Resources/Localization/\(language.rawValue).lproj/Localizable.strings")
        let table = try #require(NSDictionary(contentsOf: url) as? [String: String])
        for key in [
            "插件", "添加插件", "将插件文件夹或 ZIP 拖到此处", "还没有安装插件", "试用",
            "官方插件", "第三方插件", "全部插件", "搜索名称、网址或 ID", "插件来源", "暂无插件", "没有匹配的插件",
            "无法读取插件目录，请检查 PluginDirectory.json。", "访问插件", "查看源码", "开源许可 %@",
            LocalPluginError.unsupportedSource.localizationKey, LocalPluginError.invalidManifest.localizationKey,
            LocalPluginError.duplicate.localizationKey, LocalPluginError.storage.localizationKey,
        ] {
            let localized = AppLocalization.string(key, language: language)
            #expect(!localized.isEmpty)
            #expect(table[key] == localized, "\(language) missing \(key)")
            #expect(localized.components(separatedBy: "%@").count == key.components(separatedBy: "%@").count)
            if language != .simplifiedChinese {
                #expect(localized != key, "Missing \(language) translation for \(key)")
            }
        }
        let query = AppLocalization.string("插件", language: language)
        let items = SettingsSearchIndex.results(for: query, settings: FeatureSettings.default,
                                                locale: language.locale, displayCount: 1)
        #expect(items.first?.section == .plugins)
        #expect(items.first?.anchor == .group("插件"))
        for category in ["官方插件", "第三方插件"] {
            let categoryQuery = AppLocalization.string(category, language: language)
            let categoryItems = SettingsSearchIndex.results(for: categoryQuery, settings: FeatureSettings.default,
                                                            locale: language.locale, displayCount: 1)
            #expect(categoryItems.first?.section == .plugins)
            #expect(categoryItems.first?.anchor == .group("插件"))
        }
    }

    private struct Fixture {
        let root: URL
        let registryDirectory: URL

        init() throws {
            root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
            registryDirectory = root.appendingPathComponent("Installed", isDirectory: true)
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        }

        func package(folder: String, id: String = "com.example.hello", schema: Int = 1,
                     message: String = "Plugin ran successfully.") throws -> URL {
            let directory = root.appendingPathComponent(folder, isDirectory: true)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let data = try JSONSerialization.data(withJSONObject: [
                "schemaVersion": schema,
                "id": id,
                "version": "1.0.0",
                "title": "Hello from Zisla",
                "message": message,
            ])
            try data.write(to: directory.appendingPathComponent("plugin.json"))
            return directory
        }

        func zip(_ directory: URL, wrapped: Bool) async throws -> URL {
            let archive = root.appendingPathComponent(UUID().uuidString + ".zip")
            let arguments = ["-q", "-r", archive.path, wrapped ? directory.lastPathComponent : "."]
            let result = try await AIAgentProcessRunner.run(
                executableURL: URL(fileURLWithPath: "/usr/bin/zip"), arguments: arguments,
                workingDirectoryURL: wrapped ? root : directory
            )
            try #require(result.status == 0)
            return archive
        }

        func cleanUp() {
            try? FileManager.default.removeItem(at: root)
        }
    }
}
