import AppKit
import SwiftUI
import ZislaCore

struct SettingsSplitView<Sidebar: View, Detail: View>: NSViewControllerRepresentable {
    @ObservedObject var input: SettingsInput
    let settings: FeatureSettings
    var enabledPluginSections: Set<SettingsSection> = []
    let onNavigate: (Bool) -> Void
    @ViewBuilder var sidebar: () -> Sidebar
    @ViewBuilder var detail: () -> Detail

    func makeNSViewController(context: Context) -> SettingsSplitViewController {
        SettingsSplitViewController(
            input: input,
            settings: settings,
            enabledPlugins: enabledPluginSections,
            locale: context.environment.locale,
            onNavigate: onNavigate
        )
    }

    func updateNSViewController(_ controller: SettingsSplitViewController, context: Context) {
        let env = context.environment
        let sidebarKey = SettingsSplitViewController.SidebarRenderKey(
            settings: settings,
            enabledPlugins: enabledPluginSections,
            locale: env.locale,
            layoutDirection: env.layoutDirection,
            colorScheme: env.colorScheme,
            isEnabled: env.isEnabled,
            reduceMotion: env.accessibilityReduceMotion,
            reduceTransparency: env.accessibilityReduceTransparency,
            selection: input.selection,
            settingsQuery: input.settingsQuery,
            visualStyle: env.islandVisualStyle,
            controlStyle: env.islandControlStyle,
            weatherEffect: env.settingsWeatherEffect,
            inputDecoration: env.settingsInputDecoration
        )
        controller.update(
            sidebarKey: sidebarKey,
            sidebar: { AnyView(sidebar().environment(\.self, env)) },
            detail: AnyView(detail().environment(\.self, env)),
            settings: settings,
            enabledPlugins: enabledPluginSections,
            locale: context.environment.locale,
            onNavigate: onNavigate
        )
    }

    static func dismantleNSViewController(_ controller: SettingsSplitViewController, coordinator: ()) {
        controller.detachToolbar()
    }
}

@MainActor
final class SettingsSplitViewController: NSSplitViewController, NSToolbarDelegate {
    static let sidebarIdentifier = NSToolbarItem.Identifier("settings.sidebar")
    static let navigationIdentifier = NSToolbarItem.Identifier("settings.navigation")

    private let input: SettingsInput
    private let sidebarHost = NSHostingController(rootView: AnyView(EmptyView()))
    private let detailHost = NSHostingController(rootView: AnyView(EmptyView()))
    private let backButton = NSButton()
    private let forwardButton = NSButton()
    private let settingsToolbar = NSToolbar(identifier: "SettingsToolbar")
    private weak var toolbarWindow: NSWindow?
    private var settings: FeatureSettings
    private var enabledPlugins: Set<SettingsSection>
    private var locale: Locale
    private var onNavigate: (Bool) -> Void
    private var lastSidebarKey: SidebarRenderKey?
    private var lastToolbarKey: ToolbarRenderKey?
    private var lastObservedInputSidebarVisible: Bool?
    private var pendingSidebarVisibilitySync = false

    struct SidebarRenderKey: Equatable {
        let settings: FeatureSettings
        let enabledPlugins: Set<SettingsSection>
        let locale: Locale
        let layoutDirection: LayoutDirection
        let colorScheme: ColorScheme
        let isEnabled: Bool
        let reduceMotion: Bool
        let reduceTransparency: Bool
        let selection: SettingsSection
        let settingsQuery: String
        let visualStyle: IslandVisualStyle
        let controlStyle: IslandControlStyle
        let weatherEffect: SettingsWeatherEffectKind
        let inputDecoration: SettingsWeatherEffectKind
    }

    private struct ToolbarRenderKey: Equatable {
        let locale: Locale
        let isSidebarVisible: Bool
        let canGoBack: Bool
        let canGoForward: Bool
    }

    init(
        input: SettingsInput,
        settings: FeatureSettings,
        enabledPlugins: Set<SettingsSection> = [],
        locale: Locale,
        onNavigate: @escaping (Bool) -> Void
    ) {
        self.input = input
        self.settings = settings
        self.enabledPlugins = enabledPlugins
        self.locale = locale
        self.onNavigate = onNavigate
        super.init(nibName: nil, bundle: nil)
        let split = SettingsTrackingSplitView()
        split.isVertical = true
        split.settingsController = self
        splitView = split
        // Keep hosting controllers from recomputing split constraints during scroll/background ticks.
        sidebarHost.sizingOptions = []
        detailHost.sizingOptions = []
        let sidebarItem = NSSplitViewItem(sidebarWithViewController: sidebarHost)
        sidebarItem.minimumThickness = 250
        sidebarItem.holdingPriority = NSLayoutConstraint.Priority(260)
        sidebarItem.titlebarSeparatorStyle = .none
        addSplitViewItem(sidebarItem)
        let detailItem = NSSplitViewItem(viewController: detailHost)
        detailItem.holdingPriority = NSLayoutConstraint.Priority(250)
        detailItem.titlebarSeparatorStyle = .none
        addSplitViewItem(detailItem)
        configureNavigationButton(backButton, symbol: "chevron.backward", identifier: "settings-history-back", action: #selector(goBack(_:)))
        configureNavigationButton(forwardButton, symbol: "chevron.forward", identifier: "settings-history-forward", action: #selector(goForward(_:)))
        settingsToolbar.delegate = self
        settingsToolbar.displayMode = .iconOnly
        settingsToolbar.allowsUserCustomization = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(
        sidebarKey: SidebarRenderKey,
        sidebar: () -> AnyView,
        detail: AnyView,
        settings: FeatureSettings,
        enabledPlugins: Set<SettingsSection> = [],
        locale: Locale,
        onNavigate: @escaping (Bool) -> Void
    ) {
        self.settings = settings
        self.enabledPlugins = enabledPlugins
        self.locale = locale
        self.onNavigate = onNavigate
        if lastSidebarKey != sidebarKey {
            lastSidebarKey = sidebarKey
            sidebarHost.rootView = sidebar()
        }
        detailHost.rootView = detail
        let inputChanged = lastObservedInputSidebarVisible != input.isSidebarVisible
        lastObservedInputSidebarVisible = input.isSidebarVisible
        let shouldCollapse = !input.isSidebarVisible
        if inputChanged {
            pendingSidebarVisibilitySync = false
        }
        if inputChanged || !pendingSidebarVisibilitySync, splitViewItems[0].isCollapsed != shouldCollapse {
            splitViewItems[0].isCollapsed = shouldCollapse
        }
        updateToolbar()
    }

    fileprivate func attachToolbar(to window: NSWindow?) {
        detachToolbar()
        toolbarWindow = window
        window?.toolbar = settingsToolbar
        window?.titlebarSeparatorStyle = .none
        lastToolbarKey = nil
        updateToolbar()
    }

    func detachToolbar() {
        if toolbarWindow?.toolbar === settingsToolbar {
            toolbarWindow?.toolbar = nil
        }
        toolbarWindow = nil
    }

    override func splitViewDidResizeSubviews(_ notification: Notification) {
        super.splitViewDidResizeSubviews(notification)
        let isVisible = !splitViewItems[0].isCollapsed
        if input.isSidebarVisible != isVisible, !pendingSidebarVisibilitySync {
            pendingSidebarVisibilitySync = true
            // Defer SwiftUI state publication out of AppKit's split-resize pass to avoid re-entrant hosting updates.
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.pendingSidebarVisibilitySync = false
                let currentVisible = !self.splitViewItems[0].isCollapsed
                self.lastObservedInputSidebarVisible = currentVisible
                if self.input.isSidebarVisible != currentVisible {
                    self.input.isSidebarVisible = currentVisible
                }
                self.updateToolbar()
            }
        }
        updateToolbar()
    }

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [.flexibleSpace, Self.sidebarIdentifier, .sidebarTrackingSeparator, Self.navigationIdentifier, .flexibleSpace]
    }

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        toolbarDefaultItemIdentifiers(toolbar)
    }

    func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier itemIdentifier: NSToolbarItem.Identifier, willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
        switch itemIdentifier {
        case Self.sidebarIdentifier:
            let item = NSToolbarItem(itemIdentifier: itemIdentifier)
            item.image = NSImage(systemSymbolName: "sidebar.left", accessibilityDescription: nil)
            item.target = self
            item.action = #selector(toggleSettingsSidebar(_:))
            return item
        case .sidebarTrackingSeparator:
            return NSTrackingSeparatorToolbarItem(identifier: itemIdentifier, splitView: splitView, dividerIndex: 0)
        case Self.navigationIdentifier:
            let group = NSToolbarItemGroup(itemIdentifier: itemIdentifier)
            let back = NSToolbarItem(itemIdentifier: NSToolbarItem.Identifier("settings.back"))
            back.view = backButton
            let forward = NSToolbarItem(itemIdentifier: NSToolbarItem.Identifier("settings.forward"))
            forward.view = forwardButton
            group.subitems = [back, forward]
            return group
        default:
            return nil
        }
    }

    @objc private func goBack(_ sender: Any?) { onNavigate(true) }
    @objc private func goForward(_ sender: Any?) { onNavigate(false) }

    @objc private func toggleSettingsSidebar(_ sender: Any?) {
        toggleSidebar(sender)
    }

    private func configureNavigationButton(_ button: NSButton, symbol: String, identifier: String, action: Selector) {
        button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        button.imagePosition = .imageOnly
        button.bezelStyle = .texturedRounded
        button.target = self
        button.action = action
        button.setAccessibilityIdentifier(identifier)
    }

    private func updateToolbar() {
        let canGoBack = input.canNavigate(backward: true, settings: settings, enabledPlugins: enabledPlugins)
        let canGoForward = input.canNavigate(backward: false, settings: settings, enabledPlugins: enabledPlugins)
        let isSidebarVisible = !splitViewItems[0].isCollapsed
        let key = ToolbarRenderKey(
            locale: locale,
            isSidebarVisible: isSidebarVisible,
            canGoBack: canGoBack,
            canGoForward: canGoForward
        )
        guard lastToolbarKey != key else { return }
        lastToolbarKey = key
        toolbarWindow?.title = AppLocalization.string("zisla 设置", locale: locale)
        backButton.isEnabled = canGoBack
        forwardButton.isEnabled = canGoForward
        for (button, key) in [(backButton, "后退"), (forwardButton, "前进")] {
            let label = AppLocalization.string(key, locale: locale)
            button.toolTip = label
            button.setAccessibilityLabel(label)
        }
        for item in settingsToolbar.items {
            if item.itemIdentifier == Self.sidebarIdentifier {
                item.label = AppLocalization.string(isSidebarVisible ? "隐藏侧边栏" : "显示侧边栏", locale: locale)
                item.toolTip = item.label
                item.view?.setAccessibilityIdentifier("settings-sidebar-toggle")
            } else if let group = item as? NSToolbarItemGroup {
                group.label = AppLocalization.string("设置", locale: locale)
                group.subitems[0].label = AppLocalization.string("后退", locale: locale)
                group.subitems[1].label = AppLocalization.string("前进", locale: locale)
            }
        }
    }
}

private final class SettingsTrackingSplitView: NSSplitView {
    weak var settingsController: SettingsSplitViewController?

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        settingsController?.attachToolbar(to: window)
    }
}
