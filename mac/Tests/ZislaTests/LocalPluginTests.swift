import AppKit
import Foundation
import SwiftUI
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

    @Test
    func localManifestSupportsOptionalValidatedURLAndRejectsUnsafeSchemes() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }

        let githubURL = "https://github.com/example/zisla-plugin"
        let websiteURL = "https://example.com/zisla-plugin"
        let githubFolder = try fixture.package(folder: "GitHubPkg", id: "com.example.github", url: githubURL)
        let websiteFolder = try fixture.package(folder: "WebsitePkg", id: "com.example.website", url: websiteURL)
        let websiteArchive = try await fixture.zip(websiteFolder, wrapped: true)

        let library = PluginLibrary(directory: fixture.registryDirectory)
        try await library.install(from: githubFolder)
        try await library.install(from: websiteArchive)

        let reloaded = PluginLibrary(directory: fixture.registryDirectory)
        try reloaded.reload()
        #expect(reloaded.installed.first { $0.id == "com.example.github" }?.url == URL(string: githubURL))
        #expect(reloaded.installed.first { $0.id == "com.example.website" }?.url == URL(string: websiteURL))

        let legacyJSON = try JSONSerialization.data(withJSONObject: [
            "schemaVersion": 1,
            "id": "com.example.legacy",
            "version": "1.0.0",
            "title": "Legacy Plugin",
            "message": "No URL field.",
        ])
        let legacyManifest = try JSONDecoder().decode(LocalPluginManifest.self, from: legacyJSON)
        #expect(legacyManifest.url == nil)

        for invalidURL in [
            "http://github.com/example/repo",
            "file:///etc/passwd",
            "javascript:alert(1)",
            "https://user:pass@github.com/example/repo",
            "https://example.com/" + String(repeating: "a", count: 2050),
        ] {
            let folder = try fixture.package(
                folder: "Invalid-\(UUID().uuidString)",
                id: "com.example.invalid",
                url: invalidURL
            )
            await #expect(throws: LocalPluginError.invalidManifest, "\(invalidURL)") {
                try await library.install(from: folder)
            }
        }
        #expect(library.installed.count == 2)
    }

    @Test
    func localManifestAcceptsOptionalMarketplaceMetadataAndRejectsInvalidValues() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let library = PluginLibrary(directory: fixture.registryDirectory)

        let richDir = fixture.root.appendingPathComponent("RichPkg", isDirectory: true)
        try FileManager.default.createDirectory(at: richDir, withIntermediateDirectories: true)
        let richPayload: [String: Any] = [
            "schemaVersion": 1,
            "id": "com.example.rich-local",
            "version": "1.2.0",
            "title": "Rich Local Plugin",
            "message": "Ready.",
            "summary": "Tracks deployments via the Live Activity SDK.",
            "category": "developer",
            "tags": ["CI", "Deploy"],
            "capabilities": ["live-activity"],
        ]
        try JSONSerialization.data(withJSONObject: richPayload)
            .write(to: richDir.appendingPathComponent("plugin.json"))
        try await library.install(from: richDir)
        let installed = try #require(library.installed.first { $0.id == "com.example.rich-local" })
        #expect(installed.category == .developer)
        #expect(installed.tags == ["CI", "Deploy"])
        #expect(installed.capabilities == ["live-activity"])

        let badDir = fixture.root.appendingPathComponent("BadMetaPkg", isDirectory: true)
        try FileManager.default.createDirectory(at: badDir, withIntermediateDirectories: true)
        var badPayload = richPayload
        badPayload["id"] = "com.example.bad-meta"
        badPayload["capabilities"] = ["Bad Cap!"]
        try JSONSerialization.data(withJSONObject: badPayload)
            .write(to: badDir.appendingPathComponent("plugin.json"))
        await #expect(throws: LocalPluginError.invalidManifest) {
            try await library.install(from: badDir)
        }
    }

    #if DEBUG
        @Test
        func thirdPartyStarButtonShowsLeftOfActionsForGitReposHidesForNonGitAndSupportsDebugEnv() async throws {
            let fixture = try Fixture()
            defer { fixture.cleanUp() }
            let suite = UUID().uuidString
            let defaults = try #require(UserDefaults(suiteName: suite))
            defer { defaults.removePersistentDomain(forName: suite) }

            let library = PluginLibrary(directory: fixture.registryDirectory)
            let settingsStore = FeatureSettingsStore(defaults: defaults)
            let languageStore = AppLanguageStore(defaults: defaults)
            let store = AIAgentStore(
                storageURL: fixture.root.appendingPathComponent("ai.json"),
                secretStore: EmptySecretStore()
            )
            let lipReading = LipReadingPlugin(
                settingsStore: settingsStore,
                modelDirectory: fixture.root.appendingPathComponent("lip-models")
            )
            let devPorts = DevPortsPlugin(settingsStore: settingsStore, notices: SideNoticeQueue())
            let cloudShare = CloudSharePlugin(
                shelf: FileShelfStore(storageURL: fixture.root.appendingPathComponent("file-shelf.json")),
                settingsStore: settingsStore,
                persistence: CloudSharePersistence(directory: fixture.root.appendingPathComponent("cloud-share")),
                credentialStore: EmptyCloudShareCredentialStore(),
                temporaryDirectory: fixture.root.appendingPathComponent("tmp")
            )
            let markdownVault = MarkdownVaultPlugin(
                settingsStore: settingsStore,
                store: MarkdownVaultStore(defaults: defaults, configKey: "test.md-vault.\(suite)")
            )
            let glide = GlidePlugin(store: store, language: languageStore, defaults: defaults)
            let agentChat = AgentChatPlugin(defaults: defaults, isOrbit: false)
            let orbit = AgentChatPlugin(defaults: defaults, isOrbit: true)
            let shortcutsPanel = ShortcutsPanelPlugin(
                settingsStore: settingsStore,
                store: ShortcutsPanelStore(fileURL: fixture.root.appendingPathComponent("shortcuts-pins.json"))
            )
            let scrollReverser = ScrollReverserPlugin(settingsStore: settingsStore)
            defer {
                glide.shutdown()
                cloudShare.shutdown()
                shortcutsPanel.shutdown()
                scrollReverser.shutdown()
            }

            let releaseAccessibility = EnhancedAccessibilityTestScope.acquire()
            defer { releaseAccessibility() }

            func accessibilityObjects(from root: NSObject) -> [NSObject] {
                var visited = Set<ObjectIdentifier>()
                var result: [NSObject] = []
                var stack: [NSObject] = [root]
                let childrenSel = NSSelectorFromString("accessibilityChildren")
                while let current = stack.popLast() {
                    guard visited.insert(ObjectIdentifier(current)).inserted else { continue }
                    result.append(current)
                    if current.responds(to: childrenSel),
                       let children = current.value(forKey: "accessibilityChildren") as? [NSObject] {
                        stack.append(contentsOf: children)
                    }
                }
                return result
            }

            func axString(_ object: NSObject, key: String) -> String? {
                guard object.responds(to: NSSelectorFromString(key)) else { return nil }
                return object.value(forKey: key) as? String
            }

            func axLabelOrTitle(_ object: NSObject) -> String? {
                if let label = axString(object, key: "accessibilityLabel"), !label.isEmpty { return label }
                if let title = axString(object, key: "accessibilityTitle"), !title.isEmpty { return title }
                return nil
            }

            func axFrame(_ object: NSObject) -> CGRect {
                guard object.responds(to: NSSelectorFromString("accessibilityFrame")),
                      let value = object.value(forKey: "accessibilityFrame") as? NSValue
                else { return .zero }
                return value.rectValue
            }

            func settle(_ host: NSView) async {
                for _ in 0..<12 {
                    host.layoutSubtreeIfNeeded()
                    await withCheckedContinuation { continuation in
                        DispatchQueue.main.async { continuation.resume() }
                    }
                }
            }

            func withMountedView(
                environment: [String: String],
                opened: @escaping (URL) -> Void,
                body: @MainActor (NSView) async throws -> Void
            ) async throws {
                let host = NSHostingView(
                    rootView: PluginSettingsView(
                        library: library,
                        glide: glide,
                        agentChat: agentChat,
                        orbit: orbit,
                        lipReading: lipReading,
                        devPorts: devPorts,
                        cloudShare: cloudShare,
                        shortcutsPanel: shortcutsPanel,
                        scrollReverser: scrollReverser,
                        markdownVault: markdownVault,
                        query: .constant(""),
                        environment: environment,
                        openURL: opened
                    )
                    .environment(\.locale, AppLanguage.simplifiedChinese.locale)
                    .frame(width: 680, height: 900)
                )
                host.sizingOptions = []
                let panel = NSPanel(
                    contentRect: CGRect(x: -100_000, y: 0, width: 680, height: 900),
                    styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false
                )
                panel.isReleasedWhenClosed = false
                panel.contentView = host
                defer {
                    panel.contentView = nil
                    panel.close()
                }
                await settle(host)
                try await body(host)
            }

            let pressSelector = NSSelectorFromString("accessibilityPerformPress")

            // Without the debug env var, preview plugins stay hidden.
            try await withMountedView(environment: [:], opened: { _ in }) { host in
                let defaultLabels = accessibilityObjects(from: host).compactMap(axLabelOrTitle)
                #expect(!defaultLabels.contains { $0.contains("GitHub Preview Plugin") })
                #expect(!defaultLabels.contains { $0.contains("Focus Timer (GitLab)") })
            }

            // With ZISLA_DEBUG_THIRD_PARTY_PLUGINS=1, Git host plugins expose Star buttons opening their exact URL.
            var openedURLs: [URL] = []
            try await withMountedView(
                environment: ["ZISLA_DEBUG_THIRD_PARTY_PLUGINS": "1"],
                opened: { openedURLs.append($0) }
            ) { host in
                let debugObjects = accessibilityObjects(from: host)
                let debugLabels = debugObjects.compactMap(axLabelOrTitle)
                let expectedTargets: [(label: String, url: String)] = [
                    ("在 GitHub 为 GitHub Preview Plugin 点 Star", "https://github.com/wzz6423/zisla"),
                    ("在 Gitee 为 Gitee Preview Plugin 点 Star", "https://gitee.com/wzz6423/zisla"),
                    ("在 GitLab 为 Focus Timer (GitLab) 点 Star", "https://gitlab.com/acme/zisla-focus-timer"),
                ]
                for expected in expectedTargets {
                    let candidate = debugObjects.first { $0.responds(to: pressSelector) && axLabelOrTitle($0) == expected.label }
                    let button = try #require(
                        candidate,
                        "Missing Star button '\(expected.label)' in AX labels: \(debugLabels)"
                    )
                    _ = button.perform(pressSelector)
                    #expect(openedURLs.last == URL(string: expected.url))
                }

                // Non-Git website preview plugin and official plugins never show a Star button.
                #expect(!debugLabels.contains { $0.contains("Website Preview Plugin") && $0.contains("Star") })
                for officialName in [GlidePlugin.name, AgentChatPlugin.titleKey, IslandModuleOrder.orbit.title, LipReadingPlugin.titleKey, DevPortsPlugin.titleKey, ScrollReverserPlugin.titleKey, MarkdownVaultPlugin.titleKey] {
                    #expect(!debugLabels.contains { $0.contains(officialName) && $0.contains("Star") })
                }

                // Verify Star buttons appear to the left of the row's Try button on the same row.
                let tryTitle = AppLocalization.text("试用")
                let deleteTitle = AppLocalization.text("删除")
                let tryButtons = debugObjects.filter {
                    axLabelOrTitle($0) == tryTitle && axFrame($0) != .zero
                }
                for expected in expectedTargets.prefix(2) {
                    let starCandidate = debugObjects.first { $0.responds(to: pressSelector) && axLabelOrTitle($0) == expected.label }
                    let starButton = try #require(starCandidate)
                    let starFrame = axFrame(starButton)
                    let sameRowCandidate = tryButtons.first { abs(axFrame($0).midY - starFrame.midY) < 20 }
                    let sameRowTry = try #require(
                        sameRowCandidate,
                        "Expected Try ('\(tryTitle)') button on same row as \(expected.label) (starFrame=\(starFrame), tryFrames=\(tryButtons.map(axFrame)))"
                    )
                    #expect(starFrame.maxX <= axFrame(sameRowTry).minX + 1)
                }

                // Pressing Delete on a debug preview plugin dismisses it in memory without touching disk.
                let firstStarCandidate = debugObjects.first { $0.responds(to: pressSelector) && axLabelOrTitle($0) == expectedTargets[0].label }
                let firstStar = try #require(firstStarCandidate)
                let firstStarY = axFrame(firstStar).midY
                let deleteCandidate = debugObjects.first {
                    $0.responds(to: pressSelector)
                        && axLabelOrTitle($0) == deleteTitle
                        && abs(axFrame($0).midY - firstStarY) < 20
                }
                let deleteButton = try #require(
                    deleteCandidate,
                    "Expected Delete ('\(deleteTitle)') button on same row as \(expectedTargets[0].label)"
                )
                _ = deleteButton.perform(pressSelector)
                await settle(host)
                let afterDeleteLabels = accessibilityObjects(from: host).compactMap(axLabelOrTitle)
                #expect(!afterDeleteLabels.contains { $0 == expectedTargets[0].label })
                #expect(!FileManager.default.fileExists(atPath: fixture.registryDirectory.path))
            }
        }
    #endif

    @Test(arguments: AppLanguage.allCases)
    func localizesAndFindsPluginSettings(language: AppLanguage) throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let url = root.appendingPathComponent("Resources/Localization/\(language.rawValue).lproj/Localizable.strings")
        let table = try #require(NSDictionary(contentsOf: url) as? [String: String])
        for key in [
            "插件", "添加插件", "将插件文件夹或 ZIP 拖到此处", "还没有安装插件", "试用",
            "官方插件", "第三方插件", "全部插件", "搜索名称、网址或 ID", "插件来源", "暂无插件", "没有匹配的插件",
            "无法读取插件目录，请检查 PluginDirectory.json。", "访问插件", "查看源码", "开源许可 %@",
            "觉得好用？在 %@ 为 %@ 点个 Star 支持一下", "在 %@ 为 %@ 点 Star",
            LocalPluginError.unsupportedSource.localizationKey, LocalPluginError.invalidManifest.localizationKey,
            LocalPluginError.duplicate.localizationKey, LocalPluginError.storage.localizationKey,
        ] {
            let localized = AppLocalization.string(key, language: language)
            #expect(!localized.isEmpty)
            #expect(table[key] == localized, "\(language) missing \(key)")
            let expectedPlaceholders = key.matches(of: /%(?:\d+\$)?@/).count
            let actualPlaceholders = localized.matches(of: /%(?:\d+\$)?@/).count
            #expect(actualPlaceholders == expectedPlaceholders, "\(language) placeholder mismatch for \(key): \(localized)")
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
                     message: String = "Plugin ran successfully.", url: String? = nil) throws -> URL {
            let directory = root.appendingPathComponent(folder, isDirectory: true)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            var payload: [String: Any] = [
                "schemaVersion": schema,
                "id": id,
                "version": "1.0.0",
                "title": "Hello from Zisla",
                "message": message,
            ]
            if let url { payload["url"] = url }
            let data = try JSONSerialization.data(withJSONObject: payload)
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

private struct EmptySecretStore: AIAgentSecretStoring {
    func secret(for reference: String) throws -> String? { nil }
    func setSecret(_ secret: String, for reference: String) throws {}
    func removeSecret(for reference: String) throws {}
}

private struct EmptyCloudShareCredentialStore: CloudShareCredentialStoring {
    func hasCredentials() -> Bool { false }
    func credentials() throws -> AWSSigV4Signer.Credentials? { nil }
    func save(_ credentials: AWSSigV4Signer.Credentials) throws {}
    func delete() throws {}
}
