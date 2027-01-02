import Foundation
import Testing

@testable import ZislaKit

/// The catalog indexes installed application names so copied text like "Safari"
/// or a localized Finder name can offer a launch action. Tests build throwaway `.app` bundles
/// instead of relying on the host machine's application set.
struct InstalledApplicationCatalogTests {
    @Test
    func scansBundlesAndMatchesEveryIndexedName() throws {
        let directory = try Self.makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        try Self.makeBundle(
            named: "Preview Tool",
            bundleIdentifier: "com.example.preview-tool",
            displayName: "预览工具",
            in: directory
        )

        let applications = InstalledApplicationCatalog.scanApplications(directories: [directory])
        #expect(applications.count == 1)
        let application = try #require(applications.first)
        #expect(application.bundleIdentifier == "com.example.preview-tool")
        #expect(application.displayName == "预览工具")
        #expect(application.matchKeys.contains("预览工具"))
        #expect(application.matchKeys.contains("preview tool"))

        #expect(InstalledApplicationCatalog.application(
            named: "Preview Tool", in: applications
        )?.bundleIdentifier == "com.example.preview-tool")
        #expect(InstalledApplicationCatalog.application(
            named: "预览工具", in: applications
        )?.bundleIdentifier == "com.example.preview-tool")
        // Matching trims stray whitespace and ignores case.
        #expect(InstalledApplicationCatalog.application(
            named: "  preview tool ", in: applications
        ) != nil)
        // Text that names no installed application resolves to nothing.
        #expect(InstalledApplicationCatalog.application(
            named: "Preview To", in: applications
        ) == nil)
        #expect(InstalledApplicationCatalog.application(named: "", in: applications) == nil)
    }

    @Test
    func indexesLocalizedNamesFromInfoPlistLoctableAndIgnoresMalformedTables() throws {
        let directory = try Self.makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let bundleURL = try Self.makeBundle(
            named: "ScriptTool",
            bundleIdentifier: "com.example.script-tool",
            displayName: "ScriptTool",
            in: directory
        )
        let resourcesURL = bundleURL.appendingPathComponent("Contents/Resources", isDirectory: true)
        try FileManager.default.createDirectory(at: resourcesURL, withIntermediateDirectories: true)
        let loctable: [String: Any] = [
            "zh_CN": [
                "CFBundleDisplayName": "脚本编辑器",
                "CFBundleName": "脚本工具",
            ],
        ]
        let loctableData = try PropertyListSerialization.data(fromPropertyList: loctable, format: .binary, options: 0)
        try loctableData.write(to: resourcesURL.appendingPathComponent("InfoPlist.loctable"))

        let localized = try #require(
            InstalledApplicationCatalog.installedApplication(at: bundleURL, preferredLanguages: ["zh-Hans-CN", "en"])
        )
        #expect(localized.displayName == "脚本编辑器")
        #expect(localized.matchKeys.contains("脚本编辑器"))
        #expect(localized.matchKeys.contains("脚本工具"))
        #expect(localized.matchKeys.contains("scripttool"))

        // Malformed loctable leaves the bundle resolvable via Info.plist and filename.
        try Data("not a plist".utf8).write(to: resourcesURL.appendingPathComponent("InfoPlist.loctable"))
        let fallback = try #require(
            InstalledApplicationCatalog.installedApplication(at: bundleURL, preferredLanguages: ["zh-Hans-CN", "en"])
        )
        #expect(fallback.displayName == "ScriptTool")
        #expect(fallback.matchKeys.contains("scripttool"))
    }

    @Test
    func bundleWithoutDisplayNamesFallsBackToTheFileName() throws {
        let directory = try Self.makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        try Self.makeBundle(
            named: "Fallback",
            bundleIdentifier: "com.example.fallback",
            displayName: nil,
            bundleName: nil,
            in: directory
        )

        let applications = InstalledApplicationCatalog.scanApplications(directories: [directory])
        let application = try #require(applications.first)
        #expect(application.displayName == "Fallback")
        #expect(InstalledApplicationCatalog.application(
            named: "fallback", in: applications
        )?.bundleIdentifier == "com.example.fallback")
    }

    @Test
    func bundlesWithoutAnIdentifierAndPlainFilesAreSkipped() throws {
        let directory = try Self.makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        try Data("plain".utf8).write(to: directory.appendingPathComponent("readme.txt"))
        let nameless = try Self.makeBundle(
            named: "Nameless",
            bundleIdentifier: "",
            in: directory
        )

        #expect(InstalledApplicationCatalog.scanApplications(directories: [directory]).isEmpty)
        #expect(InstalledApplicationCatalog.installedApplication(at: nameless) == nil)
    }

    @Test
    func duplicateBundleIdentifiersKeepTheFirstDirectoryEntry() throws {
        let system = try Self.makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: system) }
        let user = try Self.makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: user) }
        try Self.makeBundle(named: "Twice", bundleIdentifier: "com.example.twice", in: user)
        try Self.makeBundle(named: "Twice", bundleIdentifier: "com.example.twice", in: system)

        // User directories come first, so their copy wins and no duplicate is kept.
        let applications = InstalledApplicationCatalog.scanApplications(
            directories: [user, system]
        )
        #expect(applications.count == 1)
    }

    @Test
    func matchKeyFoldsCaseDiacriticsWidthAndWhitespace() {
        let matchKey = InstalledApplicationCatalog.matchKey(for:)
        #expect(matchKey("Safari") == matchKey("safari"))
        #expect(matchKey("Ｃａｆé") == matchKey("cafe"))
        #expect(matchKey("  Notes  ") == "notes")
    }

    @Test
    func directorySignatureChangesWhenContentsChange() throws {
        let directory = try Self.makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let before = InstalledApplicationCatalog.directorySignatures(for: [directory])
        try Data("x".utf8).write(to: directory.appendingPathComponent("New App"))
        let after = InstalledApplicationCatalog.directorySignatures(for: [directory])
        #expect(before != after)
    }

    @Test
    func oneOffLookupUsesExactNamesWithoutStartingClipboardMonitoring() async throws {
        let directory = try Self.makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        try Self.makeBundle(named: "Hello", bundleIdentifier: "com.example.hello", in: directory)
        let catalog = InstalledApplicationCatalog(scanDirectories: [directory])
        #expect(await catalog.application(named: "HELLO")?.bundleIdentifier == "com.example.hello")
        #expect(await catalog.application(named: "hell") == nil)
        #expect(catalog.currentApplications.isEmpty)
    }

    @Test
    func startPublishesTheFirstSnapshot() async throws {
        let directory = try Self.makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        try Self.makeBundle(named: "Hello", bundleIdentifier: "com.example.hello", in: directory)
        let catalog = InstalledApplicationCatalog(scanDirectories: [directory])
        defer { catalog.stop() }
        let counter = SnapshotCounter()

        catalog.start { applications in
            Task { await counter.record(applications) }
        }
        for _ in 0..<200 {
            if await counter.count != nil { break }
            try await Task.sleep(for: .milliseconds(25))
        }
        #expect(await counter.count == 1)
        #expect(catalog.currentApplications.count == 1)
        #expect(InstalledApplicationCatalog.application(
            named: "hello", in: catalog.currentApplications
        )?.bundleIdentifier == "com.example.hello")
    }

    @Test @MainActor
    func stopClearsPublishedStateAndRejectsQueuedScanUntilRestart() async throws {
        let directory = try Self.makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        try Self.makeBundle(named: "Restart", bundleIdentifier: "com.example.restart", in: directory)
        let queue = DispatchQueue(label: "zisla-app-catalog-lifecycle-test")
        let catalog = InstalledApplicationCatalog(scanDirectories: [directory], scanQueue: queue)
        defer { catalog.stop() }
        queue.suspend()
        catalog.start { _ in Issue.record("Stopped catalog published an obsolete scan") }
        catalog.stop()
        #expect(catalog.currentApplications.isEmpty)
        queue.resume()
        var snapshots: [[InstalledApplication]] = []
        catalog.start { snapshots.append($0) }
        await withCheckedContinuation { continuation in queue.async { continuation.resume() } }
        for _ in 0..<100 where snapshots.isEmpty {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(snapshots.count == 1)
        #expect(snapshots.first?.map(\.bundleIdentifier) == ["com.example.restart"])
        catalog.stop()
        #expect(catalog.currentApplications.isEmpty)
    }

    private actor SnapshotCounter {
        private(set) var count: Int?
        func record(_ applications: [InstalledApplication]) {
            count = applications.count
        }
    }

    // MARK: - Helpers

    private static func makeTemporaryDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("zisla-app-catalog-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    @discardableResult
    private static func makeBundle(
        named name: String,
        bundleIdentifier: String,
        displayName: String? = nil,
        bundleName: String? = nil,
        in directory: URL
    ) throws -> URL {
        let bundleURL = directory.appendingPathComponent("\(name).app", isDirectory: true)
        try FileManager.default.createDirectory(
            at: bundleURL.appendingPathComponent("Contents", isDirectory: true),
            withIntermediateDirectories: true
        )
        var info: [String: Any] = [:]
        if !bundleIdentifier.isEmpty { info["CFBundleIdentifier"] = bundleIdentifier }
        if let bundleName { info["CFBundleName"] = bundleName }
        if let displayName { info["CFBundleDisplayName"] = displayName }
        // Bundle(url:) reads Info.plist in plist formats only; JSON would silently
        // yield an empty infoDictionary.
        let data = try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
        try data.write(to: bundleURL.appendingPathComponent("Contents/Info.plist"))
        return bundleURL
    }
}
