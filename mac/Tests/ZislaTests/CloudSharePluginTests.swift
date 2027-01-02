import AppKit
import Foundation
import os
import SwiftUI
import Testing
import ZislaCore
import ZislaKit
@testable import Zisla

struct CloudSharePluginTests {
    @Test @MainActor
    func officialRegistrationSearchAndShelfMenuGating() {
        #expect(BuiltInOfficialPlugin.all.contains { $0.id == CloudSharePlugin.id && $0.section == .cloudShare })
        #expect(!SettingsSection.cloudShare.isVisible(settings: .default, enabledPlugins: []))
        #expect(SettingsSection.cloudShare.isVisible(settings: .default, enabledPlugins: [.cloudShare]))
        var aiDisabled = FeatureSettings.default
        aiDisabled.aiProgressEnabled = false
        #expect(!SettingsSection.ai.isVisible(settings: aiDisabled, enabledPlugins: [.cloudShare]))
        #expect(SettingsSection.ai.isVisible(settings: aiDisabled, enabledPlugins: [.agentChat]))
        #expect(SettingsSection.ai.isVisible(settings: aiDisabled, enabledPlugins: [.glide]))
        #expect(SettingsSection.ai.isVisible(settings: aiDisabled, enabledPlugins: [.orbit]))

        let disabledDirectory = PluginDirectoryResults(
            catalog: nil,
            installed: [],
            builtInOfficial: BuiltInOfficialPlugin.all,
            filter: .official,
            query: "plugin:\(CloudSharePlugin.id)",
            locale: AppLanguage.english.locale
        )
        #expect(disabledDirectory.builtInOfficial.map(\.id) == [CloudSharePlugin.id])

        let disabledSearch = SettingsSearchIndex.results(
            for: "Beam",
            settings: .default,
            locale: AppLanguage.english.locale,
            displayCount: 1,
            enabledPlugins: []
        )
        #expect(disabledSearch.contains { $0.section == .plugins && $0.title == CloudSharePlugin.titleKey })
        #expect(!disabledSearch.contains { $0.section == .cloudShare })

        let enabledSearch = SettingsSearchIndex.results(
            for: "Cloud Share",
            settings: .default,
            locale: AppLanguage.english.locale,
            displayCount: 1,
            enabledPlugins: [.cloudShare]
        )
        #expect(enabledSearch.contains { $0.section == .cloudShare && $0.title == CloudSharePlugin.titleKey })

        let commandIndex = CommandPaletteSearchIndex(
            CommandPaletteCatalog.commands(
                settings: .default,
                locale: AppLanguage.english.locale,
                enabledPlugins: [.cloudShare]
            ),
            locale: AppLanguage.english.locale
        )
        for alias in ["Beam", "Cloud Share", "云端分享", "S3", "R2", "二维码", "QR"] {
            #expect(
                commandIndex.results(matching: alias).contains { $0.action == .section(.cloudShare, nil) },
                "Missing command palette alias: \(alias)"
            )
        }

        #expect(ShelfModuleView.cloudShareMenuActions(pluginEnabled: false, isEnabled: true, share: {}).isEmpty)
        let menuActions = ShelfModuleView.cloudShareMenuActions(pluginEnabled: true, isEnabled: true, share: {})
        #expect(menuActions.map(\.title) == ["Beam"])
        let textItem = FileShelfItem(
            id: UUID(),
            url: URL(fileURLWithPath: "/tmp/note.txt"),
            addedAt: Date(),
            bookmarkData: Data(),
            text: "note"
        )
        let disabledTextActions = ShelfModuleView.cloudShareMenuActions(
            pluginEnabled: true,
            isEnabled: ShelfContextAction.compressFiles.supports([textItem]),
            share: {}
        )
        #expect(disabledTextActions.count == 1 && !disabledTextActions[0].isEnabled)
    }

    @Test func everyLanguageTranslatesCloudShareKeysWithMatchingPlaceholders() throws {
        let keys = try Self.cloudShareLocalizationKeys()
        #expect(keys.count >= 55, "Expected at least 55 CloudShare keys, found \(keys.count)")
        #expect(AppLanguage.allCases.count == 17)

        for language in AppLanguage.allCases {
            let table = try #require(Self.stringsTable(for: language), "Unable to read \(language.rawValue) Localizable.strings")
            for key in keys {
                let value = try #require(table[key], "\(language.rawValue) missing CloudShare key: \(key)")
                #expect(!value.isEmpty, "\(language.rawValue) empty translation for: \(key)")
                #expect(
                    Self.placeholders(in: value) == Self.placeholders(in: key),
                    "\(language.rawValue) placeholder mismatch for \(key): \(value)"
                )
            }
        }
        #expect(AppLocalization.string("Beam", locale: AppLanguage.english.locale) == "Beam")
        #expect(AppLocalization.string("Beam", locale: AppLanguage.simplifiedChinese.locale) == "Beam")
        #expect(AppLocalization.string("云端分享", locale: AppLanguage.english.locale) == "Cloud Share")
        #expect(AppLocalization.string("云端分享", locale: AppLanguage.arabic.locale) == "المشاركة السحابية")
        #expect(AppLocalization.string("删除远端文件", locale: AppLanguage.dutch.locale) == "Extern bestand verwijderen")
        #expect(!AppLocalization.text("无法访问钥匙串（状态 %@）", String(-25308)).contains(","))
        #expect(AppLocalization.text("无法访问钥匙串（状态 %@）", String(-25308)).contains("-25308"))
    }

    @Test @MainActor
    func settingsViewRegistersAnchorsForAllIndexedCloudShareRows() throws {
        let indexedRows = SettingsSearchIndex.items(
            settings: .default,
            displayCount: 1,
            enabledPlugins: [.cloudShare]
        )
        .filter { $0.section == .cloudShare && $0.title != CloudSharePlugin.titleKey }
        .compactMap { item -> String? in
            if case let .row(title) = item.anchor { return title }
            return nil
        }
        #expect(indexedRows.count == 9)

        let source = try String(
            contentsOf: Self.sourcesURL.appendingPathComponent("Zisla/Plugins/CloudShare/CloudShareSettingsView.swift"),
            encoding: .utf8
        )
        for title in indexedRows {
            #expect(
                source.contains("\"\(title)\""),
                "CloudShareSettingsView missing indexed row label: \(title)"
            )
        }
        #expect(source.contains(".settingsSearchAnchor(.row(AppLocalization.string(CloudSharePlugin.titleKey, locale: locale)))"))
        #expect(source.contains(".settingsSearchAnchor(.row(AppLocalization.string(titleKey, locale: locale)))"))
        #expect(source.contains(".settingsSearchAnchor(.row(AppLocalization.string(\"访问凭据（钥匙串）\", locale: locale)))"))
        #expect(source.contains(".settingsSearchAnchor(.row(AppLocalization.string(\"分享历史\", locale: locale)))"))
    }

    @Test @MainActor
    func pluginDisableCleansStateAndSecretsStayInCredentialStore() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("cloud-share-plugin-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let settingsStore = FeatureSettingsStore(defaults: defaults)
        let credentials = InMemoryCredentialStore()
        let persistence = CloudSharePersistence(directory: root.appendingPathComponent("state"))
        let plugin = CloudSharePlugin(
            shelf: FileShelfStore(storageURL: root.appendingPathComponent("shelf.json")),
            settingsStore: settingsStore,
            persistence: persistence,
            credentialStore: credentials,
            temporaryDirectory: root.appendingPathComponent("tmp")
        )
        defer { plugin.shutdown() }

        #expect(!plugin.isEnabled)
        // Disabled launch must not touch the credential store at all.
        #expect(credentials.hasCredentialsCalls == 0)
        #expect(credentials.credentialsCalls == 0)
        #expect(await plugin.saveCredentials(accessKeyID: "AKIA_TEST_KEY", secretAccessKey: "SECRET_TEST_VALUE"))
        #expect(plugin.hasStoredCredentials)
        #expect(plugin.storedAccessKeyHint == "AKIA••••_KEY")

        plugin.configuration.s3Bucket = "team-bucket"
        plugin.flushConfiguration()
        let configJSON = try String(contentsOf: persistence.configurationURL, encoding: .utf8)
        #expect(!configJSON.contains("AKIA_TEST_KEY"))
        #expect(!configJSON.contains("SECRET_TEST_VALUE"))
        #expect(!String(data: try JSONEncoder().encode(settingsStore.settings), encoding: .utf8)!.contains("SECRET_TEST_VALUE"))

        plugin.isEnabled = true
        #expect(settingsStore.settings.cloudShareEnabled)
        // Enabling refreshes presence via hasCredentials() without reading secret data.
        #expect(credentials.hasCredentialsCalls == 1)
        #expect(credentials.credentialsCalls == 0)
        plugin.isEnabled = false
        #expect(plugin.uploadState == .idle)
        #expect(plugin.connectionTestState == .idle)
    }

    @Test @MainActor
    func remoteDeletionEnforcesEndpointMatchAndUsesStoredDestination() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("cloud-share-del-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let transport = RecordingHTTPTransport(statusCodes: [204])
        let settingsStore = FeatureSettingsStore(defaults: defaults)
        settingsStore.settings.cloudShareEnabled = true
        let credentials = InMemoryCredentialStore()
        try credentials.save(.init(accessKeyID: "AKIA_TEST", secretAccessKey: "SECRET_TEST"))
        let persistence = CloudSharePersistence(directory: root.appendingPathComponent("state"))
        let plugin = CloudSharePlugin(
            shelf: FileShelfStore(storageURL: root.appendingPathComponent("shelf.json")),
            settingsStore: settingsStore,
            persistence: persistence,
            credentialStore: credentials,
            s3Provider: S3CloudShareProvider(transport: transport),
            temporaryDirectory: root.appendingPathComponent("tmp")
        )
        defer { plugin.shutdown() }

        let entry = CloudShareHistoryEntry(
            fileName: "a.txt",
            byteSize: 4,
            provider: .s3,
            shareURL: try #require(URL(string: "https://cdn.example.com/a.txt")),
            objectKey: "prefix/a.txt",
            bucket: "bucket-a",
            endpointURL: "https://acct-a.r2.cloudflarestorage.com",
            region: "auto",
            addressingStyle: .pathStyle
        )

        // Different endpoint must be rejected with zero HTTP requests.
        plugin.configuration.s3EndpointURL = "https://acct-b.r2.cloudflarestorage.com"
        plugin.configuration.s3Bucket = "bucket-b"
        await plugin.deleteHistoryEntry(entry, deleteRemote: true)
        #expect(transport.recordedRequests.isEmpty)
        #expect(plugin.historyErrorMessage == CloudShareError.remoteDestinationMismatch.localizedDescription)

        // Legacy entry without endpointURL must also be rejected.
        let legacy = CloudShareHistoryEntry(
            fileName: "legacy.txt",
            byteSize: 4,
            provider: .s3,
            shareURL: try #require(URL(string: "https://cdn.example.com/legacy.txt")),
            objectKey: "legacy.txt",
            bucket: "bucket-a"
        )
        plugin.configuration.s3EndpointURL = "https://acct-a.r2.cloudflarestorage.com"
        await plugin.deleteHistoryEntry(legacy, deleteRemote: true)
        #expect(transport.recordedRequests.isEmpty)
        #expect(plugin.historyErrorMessage == CloudShareError.remoteDestinationMismatch.localizedDescription)

        // Matching endpoint with uppercase host, default :443, and trailing slash still succeeds.
        plugin.configuration.s3EndpointURL = "https://ACCT-A.r2.cloudflarestorage.com:443/"
        await plugin.deleteHistoryEntry(entry, deleteRemote: true)
        #expect(transport.recordedRequests.count == 1)
        #expect(transport.recordedRequests[0].httpMethod == "DELETE")
        #expect(transport.recordedRequests[0].url?.absoluteString == "https://acct-a.r2.cloudflarestorage.com/bucket-a/prefix/a.txt")
        #expect(plugin.historyErrorMessage == nil)
    }

    @Test @MainActor
    func connectionTestIgnoresStaleCompletionAfterConfigOrCredentialChange() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("cloud-share-conn-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let gate = AsyncStream<Void>.makeStream()
        let started = AsyncStream<Void>.makeStream()
        let transport = GatedHTTPTransport(started: started.continuation, gate: gate.stream)
        let settingsStore = FeatureSettingsStore(defaults: defaults)
        settingsStore.settings.cloudShareEnabled = true
        let credentials = InMemoryCredentialStore()
        try credentials.save(.init(accessKeyID: "AKIA_TEST", secretAccessKey: "SECRET_TEST"))
        let plugin = CloudSharePlugin(
            shelf: FileShelfStore(storageURL: root.appendingPathComponent("shelf.json")),
            settingsStore: settingsStore,
            persistence: CloudSharePersistence(directory: root.appendingPathComponent("state")),
            credentialStore: credentials,
            s3Provider: S3CloudShareProvider(transport: transport),
            temporaryDirectory: root.appendingPathComponent("tmp")
        )
        defer { plugin.shutdown() }

        plugin.configuration.s3EndpointURL = "https://acct-a.r2.cloudflarestorage.com"
        plugin.configuration.s3Bucket = "bucket-a"
        plugin.testConnection()
        #expect(plugin.connectionTestState == .testing)
        for await _ in started.stream { break }

        // Changing endpoint invalidates the in-flight test.
        plugin.configuration.s3EndpointURL = "https://acct-b.r2.cloudflarestorage.com"
        #expect(plugin.connectionTestState == .idle)

        // Even after the old request completes, stale result must not overwrite .idle.
        gate.continuation.yield()
        gate.continuation.finish()
        await Task.yield()
        try await Task.sleep(for: .milliseconds(20))
        #expect(plugin.connectionTestState == .idle)
    }

    @Test @MainActor
    func cancelledUploadAfterCompletionDeletesRemoteObjectOrRecordsHistory() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("cloud-share-cancel-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let fileURL = root.appendingPathComponent("sample.txt")
        try Data("sample".utf8).write(to: fileURL)
        let item = FileShelfItem(
            id: UUID(),
            url: fileURL,
            addedAt: Date(),
            bookmarkData: try ShelfDropPreset.Destination.makeBookmark(for: fileURL)
        )

        // Case 1: upload finishes as cancellation fires -> DELETE cleans remote object.
        do {
            let suite = UUID().uuidString
            let defaults = try #require(UserDefaults(suiteName: suite))
            defer { defaults.removePersistentDomain(forName: suite) }

            let uploadStarted = AsyncStream<Void>.makeStream()
            let uploadGate = AsyncStream<Void>.makeStream()
            let transport = GatedUploadTransport(
                statusCodes: [200, 204],
                uploadStarted: uploadStarted.continuation,
                uploadGate: uploadGate.stream
            )
            let settingsStore = FeatureSettingsStore(defaults: defaults)
            settingsStore.settings.cloudShareEnabled = true
            let credentials = InMemoryCredentialStore()
            try credentials.save(.init(accessKeyID: "AKIA_TEST", secretAccessKey: "SECRET_TEST"))
            let plugin = CloudSharePlugin(
                shelf: FileShelfStore(storageURL: root.appendingPathComponent("shelf-1.json")),
                settingsStore: settingsStore,
                persistence: CloudSharePersistence(directory: root.appendingPathComponent("state-1")),
                credentialStore: credentials,
                s3Provider: S3CloudShareProvider(transport: transport),
                temporaryDirectory: root.appendingPathComponent("tmp-1")
            )
            defer { plugin.shutdown() }
            plugin.configuration.s3EndpointURL = "https://acct.r2.cloudflarestorage.com"
            plugin.configuration.s3Bucket = "bucket"

            plugin.startUpload(items: [item])
            for await _ in uploadStarted.stream { break }
            plugin.cancelUpload()
            uploadGate.continuation.yield()
            uploadGate.continuation.finish()
            for _ in 0..<50 {
                if transport.recordedRequests.count >= 2 { break }
                try await Task.sleep(for: .milliseconds(10))
            }
            #expect(transport.recordedRequests.map(\.httpMethod) == ["PUT", "DELETE"])
            #expect(plugin.history.isEmpty)
        }

        // Case 2: cleanup DELETE fails -> completed entry is preserved in history.
        do {
            let suite = UUID().uuidString
            let defaults = try #require(UserDefaults(suiteName: suite))
            defer { defaults.removePersistentDomain(forName: suite) }

            let uploadStarted = AsyncStream<Void>.makeStream()
            let uploadGate = AsyncStream<Void>.makeStream()
            let transport = GatedUploadTransport(
                statusCodes: [200, 500],
                uploadStarted: uploadStarted.continuation,
                uploadGate: uploadGate.stream
            )
            let settingsStore = FeatureSettingsStore(defaults: defaults)
            settingsStore.settings.cloudShareEnabled = true
            let credentials = InMemoryCredentialStore()
            try credentials.save(.init(accessKeyID: "AKIA_TEST", secretAccessKey: "SECRET_TEST"))
            let plugin = CloudSharePlugin(
                shelf: FileShelfStore(storageURL: root.appendingPathComponent("shelf-2.json")),
                settingsStore: settingsStore,
                persistence: CloudSharePersistence(directory: root.appendingPathComponent("state-2")),
                credentialStore: credentials,
                s3Provider: S3CloudShareProvider(transport: transport),
                temporaryDirectory: root.appendingPathComponent("tmp-2")
            )
            defer { plugin.shutdown() }
            plugin.configuration.s3EndpointURL = "https://acct.r2.cloudflarestorage.com"
            plugin.configuration.s3Bucket = "bucket"

            plugin.startUpload(items: [item])
            for await _ in uploadStarted.stream { break }
            plugin.cancelUpload()
            uploadGate.continuation.yield()
            uploadGate.continuation.finish()
            for _ in 0..<50 {
                if !plugin.history.isEmpty { break }
                try await Task.sleep(for: .milliseconds(10))
            }
            #expect(transport.recordedRequests.map(\.httpMethod) == ["PUT", "DELETE"])
            #expect(plugin.history.count == 1)
        }
    }

    @Test @MainActor
    func cancelledUploadUnwindDoesNotEraseSecondUploadStagingDirectory() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("cloud-share-stage-overlap-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let folderURL = root.appendingPathComponent("folder", isDirectory: true)
        let tempDir = root.appendingPathComponent("tmp", isDirectory: true)
        try FileManager.default.createDirectory(at: folderURL, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        let item = FileShelfItem(
            id: UUID(),
            url: folderURL,
            addedAt: Date(),
            bookmarkData: try ShelfDropPreset.Destination.makeBookmark(for: folderURL)
        )

        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let settingsStore = FeatureSettingsStore(defaults: defaults)
        settingsStore.settings.cloudShareEnabled = true
        let invocation = OSAllocatedUnfairLock(initialState: 0)
        let firstStarted = AsyncStream<URL>.makeStream()
        let secondStarted = AsyncStream<URL>.makeStream()
        let secondFinished = AsyncStream<Void>.makeStream()
        let firstGate = OSAllocatedUnfairLock<(released: Bool, continuation: CheckedContinuation<Void, Never>?)>(
            initialState: (false, nil)
        )
        let secondGate = OSAllocatedUnfairLock<(released: Bool, continuation: CheckedContinuation<Void, Never>?)>(
            initialState: (false, nil)
        )
        let releaseGate: @Sendable (OSAllocatedUnfairLock<(released: Bool, continuation: CheckedContinuation<Void, Never>?)>) -> Void = { gate in
            let continuation = gate.withLock { state -> CheckedContinuation<Void, Never>? in
                state.released = true
                defer { state.continuation = nil }
                return state.continuation
            }
            continuation?.resume()
        }

        let plugin = CloudSharePlugin(
            shelf: FileShelfStore(storageURL: root.appendingPathComponent("shelf.json")),
            settingsStore: settingsStore,
            persistence: CloudSharePersistence(directory: root.appendingPathComponent("state")),
            credentialStore: InMemoryCredentialStore(),
            s3Provider: S3CloudShareProvider(transport: RecordingHTTPTransport(statusCodes: [])),
            temporaryDirectory: tempDir,
            archive: { _, destination in
                let number = invocation.withLock { count -> Int in
                    count += 1
                    return count
                }
                let stagingDir = destination.deletingLastPathComponent()
                if number == 1 {
                    firstStarted.continuation.yield(stagingDir)
                    firstStarted.continuation.finish()
                    await withCheckedContinuation { continuation in
                        let shouldResume = firstGate.withLock { state -> Bool in
                            if !state.released { state.continuation = continuation }
                            return state.released
                        }
                        if shouldResume { continuation.resume() }
                    }
                } else {
                    defer {
                        secondFinished.continuation.yield()
                        secondFinished.continuation.finish()
                    }
                    secondStarted.continuation.yield(stagingDir)
                    secondStarted.continuation.finish()
                    await withCheckedContinuation { continuation in
                        let shouldResume = secondGate.withLock { state -> Bool in
                            if !state.released { state.continuation = continuation }
                            return state.released
                        }
                        if shouldResume { continuation.resume() }
                    }
                }
            }
        )
        defer {
            releaseGate(firstGate)
            releaseGate(secondGate)
            plugin.shutdown()
        }

        plugin.startUpload(items: [item])
        var firstIterator = firstStarted.stream.makeAsyncIterator()
        let firstDir = try #require(await firstIterator.next())

        plugin.cancelUpload()
        plugin.startUpload(items: [item])
        var secondIterator = secondStarted.stream.makeAsyncIterator()
        let secondDir = try #require(await secondIterator.next())

        #expect(firstDir != secondDir)
        #expect(FileManager.default.fileExists(atPath: secondDir.path))

        // Let upload #1 unwind and clear its own slot before shutdown runs.
        releaseGate(firstGate)
        let deadline = ContinuousClock.now.advanced(by: .seconds(2))
        while FileManager.default.fileExists(atPath: firstDir.path), ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(!FileManager.default.fileExists(atPath: firstDir.path))
        #expect(FileManager.default.fileExists(atPath: secondDir.path))

        plugin.shutdown()
        #expect(!FileManager.default.fileExists(atPath: secondDir.path))

        releaseGate(secondGate)
        for await _ in secondFinished.stream { break }
    }

    @Test @MainActor
    func switchingSelectionResetsUploadStateAndReopeningSameWindowPreservesReady() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("cloud-share-sel-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let fileA = root.appendingPathComponent("a.txt")
        let fileB = root.appendingPathComponent("b.txt")
        try Data("a".utf8).write(to: fileA)
        try Data("b".utf8).write(to: fileB)
        let itemA = FileShelfItem(id: UUID(), url: fileA, addedAt: Date(), bookmarkData: try ShelfDropPreset.Destination.makeBookmark(for: fileA))
        let itemB = FileShelfItem(id: UUID(), url: fileB, addedAt: Date(), bookmarkData: try ShelfDropPreset.Destination.makeBookmark(for: fileB))

        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let transport = RecordingHTTPTransport(statusCodes: [200])
        let settingsStore = FeatureSettingsStore(defaults: defaults)
        settingsStore.settings.cloudShareEnabled = true
        let credentials = InMemoryCredentialStore()
        try credentials.save(.init(accessKeyID: "AKIA_TEST", secretAccessKey: "SECRET_TEST"))
        let plugin = CloudSharePlugin(
            shelf: FileShelfStore(storageURL: root.appendingPathComponent("shelf.json")),
            settingsStore: settingsStore,
            persistence: CloudSharePersistence(directory: root.appendingPathComponent("state")),
            credentialStore: credentials,
            s3Provider: S3CloudShareProvider(transport: transport),
            temporaryDirectory: root.appendingPathComponent("tmp")
        )
        defer { plugin.shutdown() }
        plugin.configuration.s3EndpointURL = "https://acct.r2.cloudflarestorage.com"
        plugin.configuration.s3Bucket = "bucket"

        plugin.presentShareWindow([itemA], language: .english)
        plugin.startUpload(items: [itemA])
        for _ in 0..<50 {
            if case .ready = plugin.uploadState { break }
            try await Task.sleep(for: .milliseconds(10))
        }
        guard case .ready = plugin.uploadState else {
            Issue.record("Expected ready state after upload")
            return
        }

        // Re-presenting the same open window keeps .ready.
        plugin.presentShareWindow([itemA], language: .english)
        guard case .ready = plugin.uploadState else {
            Issue.record("Expected ready state preserved for same open selection")
            return
        }

        // Opening a different selection resets uploadState back to .idle.
        plugin.presentShareWindow([itemB], language: .english)
        #expect(plugin.uploadState == .idle)
    }

    @Test @MainActor
    func deletingEntryIDsBlocksDuplicateRemoteDeletes() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("cloud-share-dupdel-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let started = AsyncStream<Void>.makeStream()
        let gate = AsyncStream<Void>.makeStream()
        let transport = GatedCountingHTTPTransport(started: started.continuation, gate: gate.stream)
        let settingsStore = FeatureSettingsStore(defaults: defaults)
        settingsStore.settings.cloudShareEnabled = true
        let credentials = InMemoryCredentialStore()
        try credentials.save(.init(accessKeyID: "AKIA_TEST", secretAccessKey: "SECRET_TEST"))
        let plugin = CloudSharePlugin(
            shelf: FileShelfStore(storageURL: root.appendingPathComponent("shelf.json")),
            settingsStore: settingsStore,
            persistence: CloudSharePersistence(directory: root.appendingPathComponent("state")),
            credentialStore: credentials,
            s3Provider: S3CloudShareProvider(transport: transport),
            temporaryDirectory: root.appendingPathComponent("tmp")
        )
        defer { plugin.shutdown() }
        plugin.configuration.s3EndpointURL = "https://acct.r2.cloudflarestorage.com"

        let entry = CloudShareHistoryEntry(
            fileName: "dup.txt",
            byteSize: 4,
            provider: .s3,
            shareURL: try #require(URL(string: "https://cdn.example.com/dup.txt")),
            objectKey: "dup.txt",
            bucket: "bucket-a",
            endpointURL: "https://acct.r2.cloudflarestorage.com",
            region: "auto",
            addressingStyle: .pathStyle
        )

        let first = Task { await plugin.deleteHistoryEntry(entry, deleteRemote: true) }
        for await _ in started.stream { break }
        #expect(plugin.deletingEntryIDs.contains(entry.id))

        await plugin.deleteHistoryEntry(entry, deleteRemote: true)
        gate.continuation.yield()
        gate.continuation.finish()
        await first.value

        #expect(transport.recordedRequests.count == 1)
        #expect(plugin.deletingEntryIDs.isEmpty)
    }

    @Test @MainActor
    func configurationPersistenceDebouncesAndFlushesBeforeActions() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("cloud-share-debounce-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let settingsStore = FeatureSettingsStore(defaults: defaults)
        settingsStore.settings.cloudShareEnabled = true
        let persistence = CloudSharePersistence(directory: root.appendingPathComponent("state"))
        let plugin = CloudSharePlugin(
            shelf: FileShelfStore(storageURL: root.appendingPathComponent("shelf.json")),
            settingsStore: settingsStore,
            persistence: persistence,
            credentialStore: InMemoryCredentialStore(),
            temporaryDirectory: root.appendingPathComponent("tmp"),
            configPersistDebounce: .milliseconds(80)
        )
        defer { plugin.shutdown() }

        plugin.configuration.s3Bucket = "b"
        plugin.configuration.s3Bucket = "bucket-debounced"
        #expect(!FileManager.default.fileExists(atPath: persistence.configurationURL.path))

        for _ in 0..<50 {
            if FileManager.default.fileExists(atPath: persistence.configurationURL.path) { break }
            try await Task.sleep(for: .milliseconds(15))
        }
        #expect(try persistence.loadConfiguration().s3Bucket == "bucket-debounced")

        plugin.configuration.s3Bucket = "bucket-flushed"
        plugin.testConnection()
        #expect(try persistence.loadConfiguration().s3Bucket == "bucket-flushed")
    }

    @Test @MainActor
    func qrCodeHandlesLongCJKPresignedURLAndReturnsNilOverCapacity() throws {
        let longCJK = String(repeating: "报告", count: 85)
        let encoded = AWSSigV4Signer.uriEncode(longCJK)
        let longURL = try #require(URL(string: "https://acct.r2.cloudflarestorage.com/bucket/\(encoded)?X-Amz-Signature=abcdef"))
        #expect(longURL.absoluteString.utf8.count > 500)
        #expect(ShelfLANTransfer.qrImage(longURL) != nil)

        // With correctionLevel "L", QR Version 40 byte mode holds up to 2,953 bytes; 3,200 bytes exceeds capacity.
        let oversized = try #require(URL(string: "https://example.com/" + String(repeating: "a", count: 3200)))
        #expect(ShelfLANTransfer.qrImage(oversized) == nil)
    }

    @Test @MainActor
    func cloudSharePluginProgressThrottleEmitsStartDeltaIntervalAndCompletion() {
        var throttle = CloudShareProgressThrottle(minInterval: .seconds(60), minDelta: 0.05)
        let emitStart = throttle.shouldEmit(0.0)
        let skipTinyDelta = throttle.shouldEmit(0.01)
        let emitDelta = throttle.shouldEmit(0.06)
        let skipSmallDelta = throttle.shouldEmit(0.08)
        let emitDone = throttle.shouldEmit(1.0)
        #expect(emitStart)
        #expect(!skipTinyDelta)
        #expect(emitDelta)
        #expect(!skipSmallDelta)
        #expect(emitDone)
    }

    @Test @MainActor
    func settingsAndShareWindowViewsRenderCleanlyInLiquidGlassMode() async throws {
        _ = NSApplication.shared
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("cloud-share-ui-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let settingsStore = FeatureSettingsStore(defaults: defaults)
        settingsStore.settings.islandVisualStyle = .transparent
        let credentials = InMemoryCredentialStore()
        try credentials.save(AWSSigV4Signer.Credentials(accessKeyID: "AKIAEXAMPLE123", secretAccessKey: "secret-key"))
        let persistence = CloudSharePersistence(directory: root.appendingPathComponent("state"))
        let plugin = CloudSharePlugin(
            shelf: FileShelfStore(storageURL: root.appendingPathComponent("shelf.json")),
            settingsStore: settingsStore,
            persistence: persistence,
            credentialStore: credentials,
            temporaryDirectory: root.appendingPathComponent("tmp")
        )
        plugin.isEnabled = true
        defer { plugin.shutdown() }

        let settingsHost = NSHostingView(
            rootView: CloudShareSettingsView(plugin: plugin)
                .environment(\.islandVisualStyle, .transparent)
                .frame(width: 600)
        )
        settingsHost.layoutSubtreeIfNeeded()
        #expect(settingsHost.fittingSize.width <= 601)
        #expect(settingsHost.fittingSize.height > 200)

        let sampleFile = root.appendingPathComponent("demo.txt")
        try Data("beam".utf8).write(to: sampleFile)
        let item = FileShelfItem(id: UUID(), url: sampleFile, addedAt: Date(), bookmarkData: Data())
        let windowHost = NSHostingView(
            rootView: CloudShareWindowView(plugin: plugin, items: [item], language: .english)
                .environment(\.islandVisualStyle, .transparent)
        )
        windowHost.layoutSubtreeIfNeeded()
        #expect(windowHost.fittingSize.width <= 441)
        #expect(windowHost.fittingSize.height > 100)
    }

    private static let indirectKeys = [
        "S3 / R2",
        "路径样式", "虚拟主机样式",
        "15 分钟", "1 小时", "24 小时", "7 天",
        "Beam", "云端分享", "上传文件至自建 S3 / R2 存储，生成分享链接与二维码。",
        "已保存", "未保存", "已复制", "复制链接",
    ]

    private static let sourceFiles = [
        "ZislaKit/AWSSigV4Signer.swift",
        "ZislaKit/CloudShareService.swift",
        "Zisla/Plugins/CloudShare/CloudSharePlugin.swift",
        "Zisla/Plugins/CloudShare/CloudShareSettingsView.swift",
        "Zisla/Plugins/CloudShare/CloudShareWindow.swift",
    ]

    private static func cloudShareLocalizationKeys() throws -> [String] {
        let patterns = [
            try NSRegularExpression(pattern: #"AppLocalization\.(?:text|string|format)\(\s*"((?:[^"\\]|\\.)*)""#),
            try NSRegularExpression(pattern: #"AppLocalized(?:Format)?Text\(\s*"((?:[^"\\]|\\.)*)""#),
            try NSRegularExpression(pattern: #"(?:textFieldRow|row|glassOption)\(\s*"((?:[^"\\]|\\.)*)""#),
        ]
        var keys = Set(indirectKeys)
        for relative in sourceFiles {
            let source = try String(contentsOf: sourcesURL.appendingPathComponent(relative), encoding: .utf8)
            let range = NSRange(source.startIndex..., in: source)
            for pattern in patterns {
                for match in pattern.matches(in: source, range: range) {
                    if let keyRange = Range(match.range(at: 1), in: source) {
                        keys.insert(String(source[keyRange]))
                    }
                }
            }
        }
        return keys.sorted()
    }

    private static func stringsTable(for language: AppLanguage) -> [String: String]? {
        let url = packageRootURL
            .appendingPathComponent("Resources/Localization/\(language.rawValue).lproj/Localizable.strings")
        return NSDictionary(contentsOf: url) as? [String: String]
    }

    private static func placeholders(in text: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: #"%(?:ld|@|\d*\.?\d*[fd]|%)"#) else { return [] }
        return regex
            .matches(in: text, range: NSRange(text.startIndex..., in: text))
            .compactMap { Range($0.range, in: text).map { String(text[$0]) } }
            .sorted()
    }

    private static var sourcesURL: URL { packageRootURL.appendingPathComponent("Sources") }

    private static var packageRootURL: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }
}

private final class InMemoryCredentialStore: CloudShareCredentialStoring, @unchecked Sendable {
    private var stored: AWSSigV4Signer.Credentials?
    var hasCredentialsCalls = 0
    var credentialsCalls = 0
    func hasCredentials() -> Bool {
        hasCredentialsCalls += 1
        return stored != nil
    }
    func credentials() throws -> AWSSigV4Signer.Credentials? {
        credentialsCalls += 1
        return stored
    }
    func save(_ credentials: AWSSigV4Signer.Credentials) throws { stored = credentials }
    func delete() throws { stored = nil }
}

private final class GatedCountingHTTPTransport: CloudShareHTTPTransport, Sendable {
    private let state = OSAllocatedUnfairLock<[URLRequest]>(initialState: [])
    private let started: AsyncStream<Void>.Continuation
    private let gate: AsyncStream<Void>

    init(started: AsyncStream<Void>.Continuation, gate: AsyncStream<Void>) {
        self.started = started
        self.gate = gate
    }

    var recordedRequests: [URLRequest] { state.withLock { $0 } }

    func data(for request: URLRequest) async throws -> CloudShareHTTPResponse {
        let shouldGate = state.withLock { requests -> Bool in
            requests.append(request)
            return requests.count == 1
        }
        if shouldGate {
            started.yield()
            started.finish()
            for await _ in gate { break }
        }
        return CloudShareHTTPResponse(
            httpResponse: HTTPURLResponse(
                url: request.url ?? URL(string: "https://example.com")!,
                statusCode: 204,
                httpVersion: "HTTP/1.1",
                headerFields: nil
            )!
        )
    }

    func upload(
        for request: URLRequest,
        fromFile fileURL: URL,
        onProgress: @escaping @Sendable (Double) -> Void
    ) async throws -> CloudShareHTTPResponse {
        try await data(for: request)
    }
}

private final class RecordingHTTPTransport: CloudShareHTTPTransport, Sendable {
    private let state: OSAllocatedUnfairLock<(statusCodes: [Int], requests: [URLRequest])>

    init(statusCodes: [Int]) {
        state = OSAllocatedUnfairLock(initialState: (statusCodes, []))
    }

    var recordedRequests: [URLRequest] {
        state.withLock { $0.requests }
    }

    func data(for request: URLRequest) async throws -> CloudShareHTTPResponse {
        nextResponse(for: request)
    }

    func upload(
        for request: URLRequest,
        fromFile fileURL: URL,
        onProgress: @escaping @Sendable (Double) -> Void
    ) async throws -> CloudShareHTTPResponse {
        onProgress(1.0)
        return nextResponse(for: request)
    }

    private func nextResponse(for request: URLRequest) -> CloudShareHTTPResponse {
        let code = state.withLock { state -> Int in
            state.requests.append(request)
            return state.statusCodes.isEmpty ? 200 : state.statusCodes.removeFirst()
        }
        return CloudShareHTTPResponse(
            httpResponse: HTTPURLResponse(
                url: request.url ?? URL(string: "https://example.com")!,
                statusCode: code,
                httpVersion: "HTTP/1.1",
                headerFields: nil
            )!
        )
    }
}

private final class GatedHTTPTransport: CloudShareHTTPTransport, Sendable {
    private let started: AsyncStream<Void>.Continuation
    private let gate: AsyncStream<Void>

    init(started: AsyncStream<Void>.Continuation, gate: AsyncStream<Void>) {
        self.started = started
        self.gate = gate
    }

    func data(for request: URLRequest) async throws -> CloudShareHTTPResponse {
        started.yield()
        started.finish()
        for await _ in gate { break }
        return CloudShareHTTPResponse(
            httpResponse: HTTPURLResponse(
                url: request.url ?? URL(string: "https://example.com")!,
                statusCode: 200,
                httpVersion: "HTTP/1.1",
                headerFields: nil
            )!
        )
    }

    func upload(
        for request: URLRequest,
        fromFile fileURL: URL,
        onProgress: @escaping @Sendable (Double) -> Void
    ) async throws -> CloudShareHTTPResponse {
        try await data(for: request)
    }
}

private final class GatedUploadTransport: CloudShareHTTPTransport, Sendable {
    private let state: OSAllocatedUnfairLock<(statusCodes: [Int], requests: [URLRequest])>
    private let uploadStarted: AsyncStream<Void>.Continuation
    private let uploadGate: AsyncStream<Void>

    init(
        statusCodes: [Int],
        uploadStarted: AsyncStream<Void>.Continuation,
        uploadGate: AsyncStream<Void>
    ) {
        state = OSAllocatedUnfairLock(initialState: (statusCodes, []))
        self.uploadStarted = uploadStarted
        self.uploadGate = uploadGate
    }

    var recordedRequests: [URLRequest] {
        state.withLock { $0.requests }
    }

    func data(for request: URLRequest) async throws -> CloudShareHTTPResponse {
        try Task.checkCancellation()
        return nextResponse(for: request)
    }

    func upload(
        for request: URLRequest,
        fromFile fileURL: URL,
        onProgress: @escaping @Sendable (Double) -> Void
    ) async throws -> CloudShareHTTPResponse {
        uploadStarted.yield()
        uploadStarted.finish()
        for await _ in uploadGate { break }
        onProgress(1.0)
        return nextResponse(for: request)
    }

    private func nextResponse(for request: URLRequest) -> CloudShareHTTPResponse {
        let code = state.withLock { state -> Int in
            state.requests.append(request)
            return state.statusCodes.isEmpty ? 200 : state.statusCodes.removeFirst()
        }
        return CloudShareHTTPResponse(
            httpResponse: HTTPURLResponse(
                url: request.url ?? URL(string: "https://example.com")!,
                statusCode: code,
                httpVersion: "HTTP/1.1",
                headerFields: nil
            )!
        )
    }
}
