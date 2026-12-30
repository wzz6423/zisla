import AppKit
import Combine
import Foundation
import ZislaCore
import ZislaKit

@MainActor
final class ScrollReverserPlugin: ObservableObject {
    nonisolated static let id = "dev.zisla.scroll-reverser"
    nonisolated static let titleKey = "滚轮反转"
    nonisolated static let subtitleKey = "独立反转鼠标与触控板的垂直或水平滚动方向，并支持按应用排除。"
    nonisolated static let symbol = "arrow.up.arrow.down.circle"

    struct RunningApp: Equatable, Identifiable {
        let bundleIdentifier: String
        let name: String

        var id: String { bundleIdentifier }
    }

    @Published private(set) var isPaused = false
    @Published private(set) var permissions = ScrollReverserPermissions(accessibility: false)
    @Published private(set) var status: ScrollReverserService.Status = .stopped
    @Published private(set) var openSettingsError: String?

    private let settingsStore: FeatureSettingsStore
    private let service: ScrollReverserService
    private let requestAccessibility: () -> Bool
    private let openURL: (URL) -> Bool
    private let runningAppsProvider: () -> [RunningApp]
    private var settingsCancellable: AnyCancellable?
    private var activationCancellable: AnyCancellable?

    init(
        settingsStore: FeatureSettingsStore,
        service: ScrollReverserService = ScrollReverserService(),
        requestAccessibility: @escaping () -> Bool = { AccessibilityPermission.promptIfNeeded() },
        openURL: @escaping (URL) -> Bool = { NSWorkspace.shared.open($0) },
        runningAppsProvider: @escaping () -> [RunningApp] = { ScrollReverserPlugin.defaultRunningApps() },
        notificationCenter: NotificationCenter = .default
    ) {
        self.settingsStore = settingsStore
        self.service = service
        self.requestAccessibility = requestAccessibility
        self.openURL = openURL
        self.runningAppsProvider = runningAppsProvider

        settingsCancellable = settingsStore.$settings
            .map {
                (
                    enabled: $0.scrollReverserEnabled,
                    configuration: ScrollReverserConfiguration(settings: $0)
                )
            }
            .removeDuplicates { $0.enabled == $1.enabled && $0.configuration == $1.configuration }
            .dropFirst()
            .sink { [weak self] state in
                guard let self else { return }
                self.objectWillChange.send()
                self.service.updateConfiguration(state.configuration)
                if !state.enabled {
                    self.isPaused = false
                }
                self.sync(enabled: state.enabled, configuration: state.configuration, requestPermissions: false)
            }

        activationCancellable = notificationCenter.publisher(for: NSApplication.didBecomeActiveNotification)
            .sink { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.refreshPermissions()
                }
            }
    }

    var isEnabled: Bool {
        get { settingsStore.settings.scrollReverserEnabled }
        set { setEnabled(newValue) }
    }

    var reverseMouseVertical: Bool {
        get { settingsStore.settings.scrollReverserReverseMouseVertical }
        set { settingsStore.settings.scrollReverserReverseMouseVertical = newValue }
    }

    var reverseMouseHorizontal: Bool {
        get { settingsStore.settings.scrollReverserReverseMouseHorizontal }
        set { settingsStore.settings.scrollReverserReverseMouseHorizontal = newValue }
    }

    var reverseTrackpadVertical: Bool {
        get { settingsStore.settings.scrollReverserReverseTrackpadVertical }
        set { settingsStore.settings.scrollReverserReverseTrackpadVertical = newValue }
    }

    var reverseTrackpadHorizontal: Bool {
        get { settingsStore.settings.scrollReverserReverseTrackpadHorizontal }
        set { settingsStore.settings.scrollReverserReverseTrackpadHorizontal = newValue }
    }

    var excludedBundleIDs: [String] {
        settingsStore.settings.scrollReverserExcludedBundleIDs
    }

    func setEnabled(_ enabled: Bool) {
        if enabled {
            isPaused = false
            let wasEnabled = settingsStore.settings.scrollReverserEnabled
            if !wasEnabled {
                _ = requestAccessibilityIfNeeded()
                settingsStore.settings.scrollReverserEnabled = true
            } else {
                sync(
                    enabled: true,
                    configuration: ScrollReverserConfiguration(settings: settingsStore.settings),
                    requestPermissions: true
                )
            }
        } else {
            isPaused = false
            settingsStore.settings.scrollReverserEnabled = false
            permissions = service.currentPermissions()
            service.stop()
            status = .stopped
        }
    }

    func setPaused(_ paused: Bool) {
        isPaused = paused
        if paused {
            service.stop()
            status = .stopped
        } else {
            syncIfEnabled(requestPermissions: false)
        }
    }

    func syncIfEnabled(requestPermissions: Bool = false) {
        sync(
            enabled: settingsStore.settings.scrollReverserEnabled,
            configuration: ScrollReverserConfiguration(settings: settingsStore.settings),
            requestPermissions: requestPermissions
        )
    }

    private func requestAccessibilityIfNeeded() -> ScrollReverserPermissions {
        let current = service.currentPermissions()
        if !current.accessibility {
            _ = requestAccessibility()
        }
        return service.currentPermissions()
    }

    private func sync(enabled: Bool, configuration: ScrollReverserConfiguration, requestPermissions: Bool) {
        guard enabled else {
            permissions = service.currentPermissions()
            service.stop()
            status = .stopped
            return
        }
        permissions = requestPermissions ? requestAccessibilityIfNeeded() : service.currentPermissions()
        guard !isPaused else {
            service.stop()
            status = .stopped
            return
        }
        status = service.start(configuration: configuration)
    }

    func refreshPermissions() {
        syncIfEnabled(requestPermissions: false)
    }

    func requestAccessibilityPermission() {
        _ = requestAccessibility()
        if !openURL(OnboardingPermissionID.accessibility.settingsURL) {
            openSettingsError = AppLocalization.text("无法打开系统设置的辅助功能页面")
        } else {
            openSettingsError = nil
        }
        refreshPermissions()
    }

    func addExcludedApp(bundleIdentifier: String) {
        let updated = FeatureSettings.normalizedScrollReverserBundleIDs(excludedBundleIDs + [bundleIdentifier])
        settingsStore.settings.scrollReverserExcludedBundleIDs = updated
    }

    func removeExcludedApp(bundleIdentifier: String) {
        let target = bundleIdentifier.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        settingsStore.settings.scrollReverserExcludedBundleIDs = excludedBundleIDs.filter { $0 != target }
    }

    func availableRunningApps() -> [RunningApp] {
        let excluded = Set(excludedBundleIDs)
        return runningAppsProvider().filter { !excluded.contains($0.bundleIdentifier) }
    }

    func shutdown() {
        isPaused = false
        service.stop()
        status = .stopped
    }

    private static func defaultRunningApps() -> [RunningApp] {
        let ownBundleID = Bundle.main.bundleIdentifier?.lowercased()
        var seen = Set<String>()
        return NSWorkspace.shared.runningApplications.compactMap { app in
            guard app.activationPolicy == .regular,
                  let rawID = app.bundleIdentifier?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
                  !rawID.isEmpty,
                  rawID != ownBundleID,
                  seen.insert(rawID).inserted
            else { return nil }
            let name = app.localizedName?.trimmingCharacters(in: .whitespacesAndNewlines)
            return RunningApp(
                bundleIdentifier: rawID,
                name: (name?.isEmpty == false ? name! : rawID)
            )
        }
        .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }
}
