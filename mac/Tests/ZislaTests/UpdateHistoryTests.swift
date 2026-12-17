import Foundation
import Testing
import ZislaCore
import ZislaKit

@testable import Zisla

@MainActor
struct UpdateHistoryTests {
    @Test
    func findsCatalogReleaseWhenSparkleOmitsTheTagPrefix() throws {
        let release = UpdateHistoryRelease(
            version: "v1.2.3",
            date: "2026-01-01",
            baseNotes: ["old note"],
            translations: ["fr": ["note française"]]
        )
        let store = UpdateHistoryStore(releases: [release])

        store.markAvailable(
            UpdateRelease(version: "1.2.3", build: "23", tagName: "v1.2.3"),
            notes: nil
        )

        #expect(store.releases.count == 1)
        #expect(store.availableVersion == "1.2.3")
        #expect(release.notes(for: .french) == ["note française"])
    }

    @Test
    func replacesEnglishFallbackWithFetchedNotesAndRetainsTranslations() throws {
        let release = UpdateHistoryRelease(
            version: "v1.2.3",
            date: "2026-01-01",
            baseNotes: ["stale note"],
            translations: ["fr": ["note française"]]
        )
        let store = UpdateHistoryStore(releases: [release])
        let notes = UpdateReleaseNotes(
            markdown: "# Release\n- **New** `note` with [link](https://example.com)",
            releaseURL: URL(string: "https://example.com/releases/tag/v1.2.3")!
        )

        store.markAvailable(
            UpdateRelease(version: "1.2.3", build: "23", tagName: "v1.2.3"),
            notes: notes
        )

        #expect(store.releases.count == 1)
        #expect(store.releases[0].baseNotes == ["New note with link"])
        #expect(store.releases[0].notes(for: .french) == ["note française"])
    }

    @Test
    func downloadProgressClampsAndResetsAcrossEveryLifecycleStage() {
        let store = UpdateHistoryStore(releases: [])
        store.markAvailable(UpdateRelease(version: "1.2.3", build: "23", tagName: "v1.2.3"), notes: nil)

        store.beginDownload(cancel: {})
        #expect(store.cancelDownload != nil)
        store.setExpectedLength(10)
        store.receiveDownloaded(bytes: 4)
        #expect(store.downloadFraction == 0.4)
        store.beginDownload(cancel: {})
        store.receiveDownloaded(bytes: 9)
        #expect(store.downloadFraction == nil)
        store.setExpectedLength(10)
        #expect(store.downloadFraction == 0.9)
        store.receiveDownloaded(bytes: 20)
        #expect(store.downloadFraction == 1)
        store.beginExtracting()
        #expect(store.cancelDownload == nil && store.restartToUpdate == nil)
        #expect(store.downloadPhase == .extracting)
        store.receiveDownloaded(bytes: 1)
        #expect(store.downloadFraction == 1)
        store.markDownloadReady(restart: {})
        #expect(store.cancelDownload == nil && store.restartToUpdate != nil)
        #expect(store.downloadPhase == .ready)
        store.resetDownload()
        store.receiveDownloaded(bytes: 1)
        store.setExpectedLength(10)
        #expect(store.cancelDownload == nil && store.restartToUpdate == nil)
        #expect(store.downloadPhase == .idle)
        #expect(store.downloadFraction == nil)
        #expect(store.availableVersion == "1.2.3")
        store.clearAvailable()
        #expect(store.availableVersion == nil)

        store.beginDownload()
        #expect(store.downloadPhase == .downloading)
    }

    @Test
    func inlineDownloadActionResetsWithEveryUpdateLifecycle() {
        let store = UpdateHistoryStore(releases: [])
        var starts = 0
        store.markAvailable(UpdateRelease(version: "0.1.28", build: "28", tagName: "v0.1.28"), notes: nil)
        store.markDownloadReady(restart: {})

        store.offerDownload { starts += 1 }
        #expect(store.downloadPhase == .idle && store.downloadFraction == nil)
        #expect(store.cancelDownload == nil && store.restartToUpdate == nil)
        store.downloadUpdate?()
        #expect(starts == 1 && store.availableVersion == "0.1.28")

        store.beginDownload(cancel: {})
        #expect(store.downloadUpdate == nil && store.cancelDownload != nil)
        store.offerDownload { starts += 1 }
        store.resetDownload()
        #expect(store.downloadUpdate == nil)
        store.offerDownload { starts += 1 }
        store.clearAvailable()
        #expect(store.downloadUpdate == nil && store.availableVersion == nil)
        #expect(starts == 1)
    }

    @Test
    func informationalReleaseLinksSurviveDismissalAndExpireWithTheirRelease() {
        let store = UpdateHistoryStore(releases: [])
        let release = UpdateRelease(version: "1.2.3", build: "23", tagName: "v1.2.3")
        let url = URL(string: "https://example.com/update-advisory")!
        store.markAvailable(release, notes: nil, informationURL: url)
        store.resetDownload()
        #expect(store.informationURL == url)
        store.markAvailable(release, notes: nil)
        #expect(store.informationURL == nil)
        store.markAvailable(release, notes: nil, informationURL: url)
        store.clearAvailable()
        #expect(store.informationURL == nil)
        store.markAvailable(release, notes: nil, informationURL: url)
        store.markInstalled(release, notes: nil)
        #expect(store.informationURL == nil)
        store.markAvailable(release, notes: nil, informationURL: url)
        #expect(store.availableVersion == nil && store.informationURL == nil)
    }

    @Test
    func everyLanguageLocalizesUpdateHistoryControls() throws {
        let keys = [
            "正在下载更新", "下载更新", "新", "查看发布页面", "正在安装…", "重启以完成升级",
            "已更新至 %@，可在反馈与更新中查看更新日志", "第 %ld 页，共 %ld 页",
        ]
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

        #expect(AppLanguage.allCases.count == 17)
        for language in AppLanguage.allCases {
            let url = root.appendingPathComponent("Resources/Localization/\(language.rawValue).lproj/Localizable.strings")
            let table = try #require(NSDictionary(contentsOf: url) as? [String: String])
            for key in keys {
                let translated = try #require(table[key], "\(language.rawValue) is missing \(key)")
                #expect(!translated.isEmpty)
                #expect(AppLocalization.string(key, language: language) == translated)
                for placeholder in ["%@", "%ld"] {
                    #expect(translated.components(separatedBy: placeholder).count == key.components(separatedBy: placeholder).count)
                }
            }
        }
    }

    @Test
    func catalogLoadsEveryReleaseOnceWithEnglishNotes() {
        let releases = UpdateHistoryCatalog.load()

        #expect(releases.count == 27)
        #expect(Set(releases.map(\.id)).count == releases.count)
        #expect(releases.allSatisfy { !$0.notes(for: .english).isEmpty })
        #expect(releases.filter { $0.translations["zh-Hans"] != nil }.count == 9)
    }

    #if DEBUG
        @Test
        func motionPreviewRevealsLocalizedSampleAndSimulatesDownload() async throws {
            let store = UpdateHistoryStore(releases: [
                UpdateHistoryRelease(version: "v1.2.3", date: "", baseNotes: ["Sample note"], translations: ["fr": ["Note de test"]]),
            ])

            MotionPreview.revealUpdate(in: store, language: .french)
            #expect(store.availableVersion == "0.0.0-debug")
            #expect(store.releases.first?.baseNotes == ["Note de test"])
            #expect(store.releases.count == 2)

            var fractions: [Double] = []
            try await MotionPreview.simulateDownload(in: store, cancel: {}, restart: store.resetPreview) { _ in
                if store.downloadPhase == .downloading, let fraction = store.downloadFraction {
                    fractions.append(fraction)
                    #expect(store.cancelDownload != nil && store.restartToUpdate == nil)
                } else {
                    #expect(store.downloadPhase == .extracting)
                    #expect(store.downloadFraction == 1)
                    #expect(store.cancelDownload == nil && store.restartToUpdate == nil)
                }
            }
            #expect(fractions == (0..<100).map { Double($0) / 100 })
            #expect(store.downloadPhase == .ready)
            #expect(store.downloadFraction == 1)
            #expect(store.installedVersion == nil)
            store.restartToUpdate?()
            #expect(store.downloadPhase == .idle && store.availableVersion == nil)
            #expect(store.releases.map(\.id) == ["1.2.3"])
            #expect(store.installedVersion == nil)
        }

        @Test
        func cancelledMotionPreviewResetsDownload() async {
            let store = UpdateHistoryStore(releases: [])
            await #expect(throws: CancellationError.self) {
                try await MotionPreview.simulateDownload(in: store, cancel: {}, restart: {}) { _ in throw CancellationError() }
            }
            #expect(store.downloadPhase == .idle)
            #expect(store.downloadFraction == nil)
        }

        @Test(arguments: [UpdateHistoryStore.DownloadPhase.downloading, .extracting])
        func cancellationDuringPreviewPauseNeverLeavesReadyActions(_ phase: UpdateHistoryStore.DownloadPhase) async {
            let store = UpdateHistoryStore(releases: [])
            let task = Task { @MainActor in
                try await MotionPreview.simulateDownload(in: store, cancel: {}, restart: {}) { _ in
                    if store.downloadPhase == phase {
                        withUnsafeCurrentTask { $0?.cancel() }
                    }
                }
            }

            await #expect(throws: CancellationError.self) { try await task.value }
            #expect(store.downloadPhase == .idle)
            #expect(store.downloadFraction == nil)
            #expect(store.cancelDownload == nil && store.restartToUpdate == nil)
        }
    #endif
}
