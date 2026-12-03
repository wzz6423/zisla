import AppKit
import SwiftUI
import ZislaCore

typealias IslandMenuTracking = @MainActor @Sendable (NSMenu, NSView, () -> Void) -> Void

private struct IslandMenuTrackingKey: EnvironmentKey {
    static let defaultValue: IslandMenuTracking = { _, _, show in show() }
}

extension EnvironmentValues {
    var islandMenuTracking: IslandMenuTracking {
        get { self[IslandMenuTrackingKey.self] }
        set { self[IslandMenuTrackingKey.self] = newValue }
    }
}

@MainActor
final class IslandMenuTrackingHostingView<Content: View>: NSHostingView<Content> {
    var onWillOpenMenu: (@MainActor (NSMenu, NSView) -> Void)?
    var onDidCloseMenu: (@MainActor (NSMenu) -> Void)?

    override func willOpenMenu(_ menu: NSMenu, with event: NSEvent) {
        onWillOpenMenu?(menu, self)
        super.willOpenMenu(menu, with: event)
    }

    override func didCloseMenu(_ menu: NSMenu, with event: NSEvent?) {
        super.didCloseMenu(menu, with: event)
        onDidCloseMenu?(menu)
    }
}

struct ShelfSelectionMenu: NSViewRepresentable {
    let actions: [ShelfMenuAction]
    @Environment(\.islandMenuTracking) private var trackMenu

    func makeNSView(context: Context) -> ShelfSelectionMenuButton {
        ShelfSelectionMenuButton(frame: .zero)
    }

    func updateNSView(_ button: ShelfSelectionMenuButton, context: Context) {
        button.title = AppLocalization.string("操作", locale: context.environment.locale)
        button.isEnabled = context.environment.isEnabled
        button.actions = actions
        button.trackMenu = trackMenu
        button.userInterfaceLayoutDirection = context.environment.layoutDirection == .rightToLeft ? .rightToLeft : .leftToRight
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: ShelfSelectionMenuButton, context: Context) -> CGSize? {
        nsView.intrinsicContentSize
    }
}

@MainActor
final class ShelfSelectionMenuButton: NSButton {
    var actions: [ShelfMenuAction] = []
    var trackMenu: IslandMenuTracking = { _, _, show in show() }
    private weak var presentedMenu: NSMenu?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        isBordered = false
        font = .systemFont(ofSize: 10, weight: .medium)
        image = NSImage(systemSymbolName: "ellipsis.circle", accessibilityDescription: nil)
        imagePosition = .imageLeading
        setAccessibilityRole(.popUpButton)
        target = self
        action = #selector(openMenu)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        if newWindow !== window { presentedMenu?.cancelTracking() }
        super.viewWillMove(toWindow: newWindow)
    }

    @objc private func openMenu() {
        guard isEnabled, window != nil, presentedMenu == nil, !actions.isEmpty else { return }
        let menu = ShelfMenuAction.nativeMenu(for: actions)
        menu.userInterfaceLayoutDirection = userInterfaceLayoutDirection
        let origin = NSPoint(x: userInterfaceLayoutDirection == .rightToLeft ? bounds.maxX : bounds.minX,
                             y: isFlipped ? bounds.maxY : bounds.minY)
        presentedMenu = menu
        defer { presentedMenu = nil }
        trackMenu(menu, self) {
            menu.popUp(positioning: nil, at: origin, in: self)
        }
    }
}
