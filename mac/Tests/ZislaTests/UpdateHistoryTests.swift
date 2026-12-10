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

        store.setExpectedLength(10)
        store.receiveDownloaded(bytes: 4)
        #expect(store.downloadFraction == 0.4)
        store.beginDownload()
        store.receiveDownloaded(bytes: 9)
        #expect(store.downloadFraction == nil)
        store.setExpectedLength(10)
        #expect(store.downloadFraction == 0.9)
        store.receiveDownloaded(bytes: 20)
        #expect(store.downloadFraction == 1)
        store.beginExtracting()
        #expect(store.downloadPhase == .extracting)
        store.receiveDownloaded(bytes: 1)
        #expect(store.downloadFraction == 1)
        store.markDownloadReady()
        #expect(store.downloadPhase == .ready)
        store.resetDownload()
        #expect(store.downloadPhase == .idle)
        #expect(store.downloadFraction == nil)
        #expect(store.availableVersion == "1.2.3")
        store.clearAvailable()
        #expect(store.availableVersion == nil)

        store.beginDownload()
        #expect(store.downloadPhase == .downloading)
    }

    @Test
    func everyLanguageLocalizesUpdateHistoryControls() throws {
        let keys = [
            "正在下载更新", "下载更新", "新", "查看发布页面", "正在安装…",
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

        #expect(releases.count == 25)
        #expect(Set(releases.map(\.id)).count == releases.count)
        #expect(releases.allSatisfy { !$0.notes(for: .english).isEmpty })
        #expect(releases.filter { $0.translations["zh-Hans"] != nil }.count == 7)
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
            try await MotionPreview.simulateDownload(in: store) { _ in
                if store.downloadPhase == .downloading, let fraction = store.downloadFraction {
                    fractions.append(fraction)
                } else {
                    #expect(store.downloadPhase == .extracting)
                    #expect(store.downloadFraction == 1)
                }
            }
            #expect(fractions == (0..<10).map { Double($0) / 10 })
            #expect(store.downloadPhase == .ready)
            #expect(store.downloadFraction == 1)
            #expect(store.installedVersion == nil)
        }

        @Test
        func cancelledMotionPreviewResetsDownload() async {
            let store = UpdateHistoryStore(releases: [])
            await #expect(throws: CancellationError.self) {
                try await MotionPreview.simulateDownload(in: store) { _ in throw CancellationError() }
            }
            #expect(store.downloadPhase == .idle)
            #expect(store.downloadFraction == nil)
        }
    #endif
}
