import AppKit
import Combine
import Foundation
import ZislaCore
import ZislaKit

@MainActor
final class MarkdownVaultPlugin: ObservableObject {
    nonisolated static let id = "dev.zisla.markdown-vault"
    nonisolated static let titleKey = "本地 Markdown"
    nonisolated static let subtitleKey = "浏览和编辑本地 Markdown 文件夹或 Obsidian 笔记库。"
    nonisolated static let symbol = "doc.text.magnifyingglass"

    let store: MarkdownVaultStore
    private let settingsStore: FeatureSettingsStore
    private var settingsCancellable: AnyCancellable?
    private var storeCancellable: AnyCancellable?

    init(
        settingsStore: FeatureSettingsStore,
        store: MarkdownVaultStore = MarkdownVaultStore()
    ) {
        self.settingsStore = settingsStore
        self.store = store

        storeCancellable = store.objectWillChange.sink { [weak self] _ in
            self?.objectWillChange.send()
        }
        settingsCancellable = settingsStore.$settings
            .map(\.markdownVaultEnabled)
            .removeDuplicates()
            .dropFirst()
            .sink { [weak self] enabled in
                guard let self else { return }
                self.objectWillChange.send()
                if enabled {
                    self.store.refreshAll()
                } else {
                    self.store.deactivate()
                }
            }
    }

    var isEnabled: Bool {
        get { settingsStore.settings.markdownVaultEnabled }
        set { settingsStore.settings.markdownVaultEnabled = newValue }
    }

    func chooseVaultFolder(
        present: (NSOpenPanel) -> (NSApplication.ModalResponse, URL?) = { panel in
            WindowPlacement.prepareModal(panel, on: WindowPlacement.screenUnderMouse())
            let response = panel.runModal()
            return (response, panel.url)
        }
    ) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.resolvesAliases = false
        panel.prompt = AppLocalization.text("选择笔记库")
        let (response, url) = present(panel)
        panel.orderOut(nil)
        guard response == .OK, let url else { return }
        addVault(from: url)
    }

    static func makeBookmarkData(
        for url: URL,
        scopedBookmark: (URL) throws -> Data = {
            try $0.bookmarkData(
                options: .withSecurityScope,
                includingResourceValuesForKeys: nil,
                relativeTo: nil
            )
        }
    ) -> Data? {
        if let scoped = try? scopedBookmark(url) {
            return scoped
        }
        // Ad-hoc binaries and headless runners can fail to fetch an app-scope key from scopedbookmarksagent.
        return try? url.bookmarkData(
            options: .minimalBookmark,
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        )
    }

    func addVault(from url: URL) {
        let bookmarkData = Self.makeBookmarkData(for: url)
        _ = try? store.addVault(url: url, bookmarkData: bookmarkData)
    }

    func refreshIfEnabled() {
        guard isEnabled else { return }
        store.refreshAll()
    }

    func shutdown() {
        store.deactivate()
    }
}
