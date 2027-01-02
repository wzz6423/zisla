import AppKit
import Combine
import Foundation
import ZislaCore
import ZislaKit

@MainActor
final class MarkdownVaultPlugin: ObservableObject {
    nonisolated static let id = "dev.zisla.markdown-vault"
    nonisolated static let titleKey = "Folio"
    nonisolated static let subtitleKey = "浏览和编辑本地 Markdown 文件夹或 Obsidian 笔记库。"
    nonisolated static let symbol = "doc.text.magnifyingglass"
    nonisolated static let errorNoticeID = "plugin:dev.zisla.markdown-vault:error"

    let store: MarkdownVaultStore
    private let settingsStore: FeatureSettingsStore
    private let notices: SideNoticeQueue?
    private let onTransientMessage: @MainActor (String) -> Void
    private var settingsCancellable: AnyCancellable?
    private var storeCancellable: AnyCancellable?
    private var errorCancellable: AnyCancellable?

    init(
        settingsStore: FeatureSettingsStore,
        store: MarkdownVaultStore = MarkdownVaultStore(),
        notices: SideNoticeQueue? = nil,
        onTransientMessage: @escaping @MainActor (String) -> Void = { _ in }
    ) {
        self.settingsStore = settingsStore
        self.store = store
        self.notices = notices
        self.onTransientMessage = onTransientMessage

        storeCancellable = store.objectWillChange.sink { [weak self] _ in
            self?.objectWillChange.send()
        }
        errorCancellable = store.$errorRevision
            .dropFirst()
            .sink { [weak self] _ in
                self?.forwardLatestStoreError()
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
                    self.notices?.remove(id: Self.errorNoticeID)
                    self.store.deactivate()
                }
            }
    }

    var isEnabled: Bool {
        get { settingsStore.settings.markdownVaultEnabled }
        set { settingsStore.settings.markdownVaultEnabled = newValue }
    }

    static func promoteModalAboveIsland(
        _ panel: NSWindow,
        on screen: NSScreen? = WindowPlacement.screenUnderMouse()
    ) -> NSKeyValueObservation {
        panel.collectionBehavior.insert([.moveToActiveSpace, .fullScreenAuxiliary])
        WindowPlacement.prepareModal(panel, on: screen)
        // Active AppKit apps reset modal windows to `.modalPanel` after key focus without refocusing.
        return panel.observe(\.level, options: [.new]) { window, _ in
            MainActor.assumeIsolated {
                if window.level.rawValue < WindowPlacement.modalWindowLevel.rawValue {
                    window.level = WindowPlacement.modalWindowLevel
                    if window.isVisible {
                        window.orderFrontRegardless()
                    }
                }
            }
        }
    }

    func chooseVaultFolder(
        onModalPresentationChanged: (Bool) -> Void = { _ in },
        present: (NSOpenPanel) -> (NSApplication.ModalResponse, URL?) = { panel in
            let levelObserver = MarkdownVaultPlugin.promoteModalAboveIsland(panel)
            defer { levelObserver.invalidate() }
            NSApp.activate(ignoringOtherApps: true)
            let response = panel.runModal()
            return (response, panel.url)
        }
    ) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.resolvesAliases = true
        panel.prompt = AppLocalization.text("选择笔记库")
        onModalPresentationChanged(true)
        defer { onModalPresentationChanged(false) }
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

    @discardableResult
    func addVault(
        from url: URL,
        startAccessing: (URL) -> Bool = { $0.startAccessingSecurityScopedResource() },
        stopAccessing: (URL) -> Void = { $0.stopAccessingSecurityScopedResource() }
    ) -> Bool {
        let accessed = startAccessing(url)
        defer {
            if accessed {
                stopAccessing(url)
            }
        }
        let bookmarkData = Self.makeBookmarkData(for: url)
        do {
            _ = try store.addVault(url: url, bookmarkData: bookmarkData)
            return true
        } catch {
            return false
        }
    }

    func refreshIfEnabled() {
        guard isEnabled else { return }
        store.refreshAll()
    }

    func shutdown() {
        notices?.remove(id: Self.errorNoticeID)
        store.deactivate()
    }

    private func forwardLatestStoreError() {
        guard let key = store.errorMessage, !key.isEmpty else { return }
        let locale = AppLocalization.currentLanguage.locale
        let message = AppLocalization.string(key, locale: locale)
        onTransientMessage(message)
        notices?.enqueue(
            IslandNotice(
                id: Self.errorNoticeID,
                title: AppLocalization.string(Self.titleKey, locale: locale),
                detail: message,
                kind: .error,
                side: .left,
                style: .status,
                symbolName: "exclamationmark.triangle.fill"
            ),
            expiresAfter: 4
        )
    }
}
