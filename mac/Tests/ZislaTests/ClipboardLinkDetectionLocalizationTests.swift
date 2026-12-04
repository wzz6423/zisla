import Foundation
import Testing
import ZislaCore

@testable import Zisla

struct ClipboardLinkDetectionLocalizationTests {
    @Test
    func clipboardLinkDetectionToggleIsRemovedAndGovernedByQuickActions() throws {
        let settingsSource = try String(contentsOf: Self.sourceURL("SettingsView.swift"), encoding: .utf8)
        #expect(!settingsSource.contains("剪贴板链接检测"))
        #expect(!settingsSource.contains("clipboardDetectionEnabled"))

        let appModelSource = try String(contentsOf: Self.sourceURL("AppModel.swift"), encoding: .utf8)
        #expect(!appModelSource.contains("clipboardDetectionEnabled"))
        #expect(appModelSource.contains("clipboardMonitor.setEnabled(\n            settings.clipboardAssistantEnabled\n        )"))

        let downloadSource = try String(contentsOf: Self.sourceURL("DownloadModuleView.swift"), encoding: .utf8)
        #expect(!downloadSource.contains("clipboardDetectionEnabled"))
        #expect(downloadSource.contains("model.settingsStore.settings.clipboardAssistantEnabled"))

        let items = SettingsSearchIndex.items(settings: .default, displayCount: 2)
        #expect(!items.contains { $0.title == "剪贴板链接检测" })
    }

    private static func sourceURL(_ filename: String) -> URL {
        packageRootURL
            .appendingPathComponent("Sources", isDirectory: true)
            .appendingPathComponent("Zisla", isDirectory: true)
            .appendingPathComponent(filename)
    }

    private static var packageRootURL: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }
}
