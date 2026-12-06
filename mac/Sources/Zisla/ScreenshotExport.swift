import AppKit
import Foundation
import ZislaCore
import ZislaKit

@MainActor
enum ScreenshotDialogPresentation {
    static func present(
        _ panel: NSSavePanel,
        completionHandler: @escaping (NSApplication.ModalResponse) -> Void
    ) {
        prepare(panel)
        panel.begin(completionHandler: completionHandler)
    }

    static func present(
        _ alert: NSAlert,
        buttonTitles: [String] = ["复制", "关闭"],
        shouldPresent: @escaping @MainActor () -> Bool = { true },
        onPresent: @escaping @MainActor () -> Void = {},
        completionHandler: @escaping @MainActor (NSApplication.ModalResponse) -> Void
    ) {
        // Entering a modal loop from a main-queue callback prevents later main-queue work from running.
        RunLoop.main.perform(inModes: [.common]) {
            MainActor.assumeIsolated {
                guard shouldPresent() else { return }
                for title in buttonTitles {
                    let button = alert.addButton(withTitle: AppLocalization.text(title))
                    if title == "关闭" { button.keyEquivalent = "\u{1b}" }
                }
                prepare(alert.window)
                // AppKit resets the alert's level while runModal() makes it key.
                let observer = NotificationCenter.default.addObserver(
                    forName: NSWindow.didBecomeKeyNotification, object: alert.window, queue: nil
                ) { _ in
                    MainActor.assumeIsolated { promoteAboveScreenshots(alert.window) }
                }
                defer { NotificationCenter.default.removeObserver(observer) }
                NSApp.activate(ignoringOtherApps: true)
                onPresent()
                let response = alert.runModal()
                guard shouldPresent() else { return }
                completionHandler(response)
            }
        }
    }

    private static func prepare(_ window: NSWindow) {
        WindowPlacement.prepareModal(window)
        promoteAboveScreenshots(window)
    }

    private static func promoteAboveScreenshots(_ window: NSWindow) {
        // Screenshot overlays stay open above the app's usual modal level, even when another window has focus.
        for editor in NSApp.windows where editor is ScreenshotEditorWindow && editor.isVisible {
            window.level = NSWindow.Level(rawValue: max(window.level.rawValue, editor.level.rawValue + 1))
        }
    }
}

/// Presents the PNG save panel shared by the shelf, editor toolbar, pinned image, and ⌘S shortcut.
@MainActor
enum ScreenshotImageExport {
    static func writePNG(_ data: Data, to url: URL) throws {
        try data.write(to: url, options: .atomic)
    }

    /// - Parameter status: Receives the result message, or `nil` when the panel closes without writing a file.
    static func presentSavePanel(
        for data: Data,
        directory: URL = AppModel.shared.saveLocations[.screenshot],
        panel: NSSavePanel = NSSavePanel(),
        systemPreferences: UserDefaults = .standard,
        themeNotifications: NotificationCenter = DistributedNotificationCenter.default(),
        status: @escaping @MainActor (String?) -> Void
    ) {
        panel.directoryURL = directory
        panel.nameFieldStringValue = AppLocalization.text("截图.png")
        panel.allowedContentTypes = [.png]
        panel.canCreateDirectories = true
        // System dialogs must not inherit the island's or app's explicit appearance override.
        let updateAppearance: @MainActor @Sendable () -> Void = {
            panel.appearance = NSAppearance(named:
                systemPreferences.string(forKey: "AppleInterfaceStyle") == "Dark" ? .darkAqua : .aqua)
        }
        updateAppearance()
        let themeObserver = themeNotifications.addObserver(
            forName: Notification.Name("AppleInterfaceThemeChangedNotification"), object: nil, queue: .main
        ) { _ in
            MainActor.assumeIsolated { updateAppearance() }
        }
        let response: (NSApplication.ModalResponse) -> Void = { response in
            themeNotifications.removeObserver(themeObserver)
            guard response == .OK, let url = panel.url else {
                Task { @MainActor in status(nil) }
                return
            }
            do {
                try writePNG(data, to: url)
                Task { @MainActor in status(AppLocalization.text("已保存：%@", url.lastPathComponent)) }
            } catch {
                Task { @MainActor in status(AppLocalization.text("保存失败：%@", error.localizedDescription)) }
            }
        }
        ScreenshotDialogPresentation.present(panel, completionHandler: response)
    }
}
