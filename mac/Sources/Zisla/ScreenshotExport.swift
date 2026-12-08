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
        presentModal(alert.window, shouldPresent: shouldPresent, configure: {
            for title in buttonTitles {
                let button = alert.addButton(withTitle: AppLocalization.text(title))
                if title == "关闭" { button.keyEquivalent = "\u{1b}" }
            }
        }, onPresent: onPresent, runModal: { alert.runModal() }, completionHandler: completionHandler)
    }

    static func present(
        _ panel: ScreenshotRecognitionResultPanel,
        shouldPresent: @escaping @MainActor () -> Bool = { true },
        onPresent: @escaping @MainActor () -> Void = {},
        completionHandler: @escaping @MainActor (NSApplication.ModalResponse) -> Void = { _ in }
    ) {
        // AppKit repositions an OCR panel on first display; center only after that initial placement.
        presentModal(panel, shouldPresent: shouldPresent, configure: { panel.orderFront(nil) }, onPresent: onPresent,
                     runModal: { panel.runModal() }, completionHandler: completionHandler)
    }

    private static func presentModal(
        _ window: NSWindow,
        shouldPresent: @escaping @MainActor () -> Bool,
        configure: @escaping @MainActor () -> Void = {},
        onPresent: @escaping @MainActor () -> Void,
        runModal: @escaping @MainActor () -> NSApplication.ModalResponse,
        completionHandler: @escaping @MainActor (NSApplication.ModalResponse) -> Void
    ) {
        // Entering a modal loop from a main-queue callback prevents later main-queue work from running.
        RunLoop.main.perform(inModes: [.common]) {
            MainActor.assumeIsolated {
                guard shouldPresent() else { return }
                configure()
                prepare(window)
                // Active AppKit apps reset modal windows to `.modalPanel` after key focus without refocusing.
                let levelObserver = window.observe(\.level, options: [.new]) { window, _ in
                    MainActor.assumeIsolated { promoteAboveScreenshots(window) }
                }
                NSApp.activate(ignoringOtherApps: true)
                onPresent()
                let response = runModal()
                levelObserver.invalidate()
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
        var targetLevel = WindowPlacement.modalWindowLevel.rawValue
        for editor in NSApp.windows where editor is ScreenshotEditorWindow && editor.isVisible {
            targetLevel = max(targetLevel, editor.level.rawValue + 1)
        }
        if window.level.rawValue < targetLevel {
            window.level = NSWindow.Level(rawValue: targetLevel)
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
