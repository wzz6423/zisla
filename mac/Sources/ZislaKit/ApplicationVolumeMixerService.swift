import AppKit
import Combine
import CoreAudio
import Foundation
import ZislaCore

public struct ApplicationVolumeApplication: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let bundleIdentifier: String?
    public let iconData: Data?
    public var volume: Double
    public var isMuted: Bool
    public var isControlled: Bool
    public let browserTabStatus: BrowserTabVolumeStatus?
    public let hasApplicationControl: Bool

    public init(
        id: String, name: String, bundleIdentifier: String?, iconData: Data?,
        volume: Double, isMuted: Bool, isControlled: Bool,
        browserTabStatus: BrowserTabVolumeStatus? = nil, hasApplicationControl: Bool = true
    ) {
        self.id = id
        self.name = name
        self.bundleIdentifier = bundleIdentifier
        self.iconData = iconData
        self.volume = volume
        self.isMuted = isMuted
        self.isControlled = isControlled
        self.browserTabStatus = browserTabStatus
        self.hasApplicationControl = hasApplicationControl
    }
}

struct ApplicationVolumeRequest: Equatable, Sendable {
    let id: String
    let processIdentifiers: [pid_t]
    let gain: Float
}

enum ApplicationVolumeFailure: Error, Equatable, Sendable {
    case permissionDenied
    case outputUnavailable
    case unsupportedFormat
    case hardware(OSStatus)

    var messageKey: String {
        switch self {
        case .permissionDenied: "请允许音频录制以调整应用音量"
        case .outputUnavailable: "当前音频输出设备不可用"
        case .unsupportedFormat: "当前音频输出格式不支持应用音量调整"
        case .hardware: "无法调整应用音量，已恢复原始输出"
        }
    }
}

@MainActor
protocol ApplicationVolumeSourceMonitoring: AnyObject {
    var sources: [AudioPlaybackSource] { get }
    var onSourcesChanged: (@MainActor ([AudioPlaybackSource]) -> Void)? { get set }
    func start()
    func stop()
}

extension AudioPlaybackMonitor: ApplicationVolumeSourceMonitoring {}

@MainActor
protocol ApplicationVolumeMixing: AnyObject {
    var isSupported: Bool { get }
    var playingApplications: Set<String> { get }
    var onOutputChanged: (@MainActor () -> Void)? { get set }
    var onControlFailure: (@MainActor (String, ApplicationVolumeFailure) -> Void)? { get set }
    var onPlaybackChanged: (@MainActor (Set<String>) -> Void)? { get set }
    func start()
    func stop()
    func apply(
        _ requests: [ApplicationVolumeRequest], retryingApplication: String?,
        completion: @escaping @MainActor ([String: ApplicationVolumeFailure]) -> Void
    )
}

@MainActor
public final class ApplicationVolumeMixerService: ObservableObject {
    @Published public private(set) var applications: [ApplicationVolumeApplication] = []
    @Published public private(set) var errorMessage: String?

    public var isSupported: Bool { backend.isSupported }

    private struct Preference {
        var volume = 1.0
        var isMuted = false
    }

    static let preferencesKey = "application-volume-preferences-v1"

    private let monitor: any ApplicationVolumeSourceMonitoring
    private let backend: any ApplicationVolumeMixing
    private let browserTabs: BrowserTabVolumeController?
    private let defaults: UserDefaults
    private let ownProcessIdentifier: pid_t
    private let ownBundleIdentifier: String?
    private var preferences: [String: Preference] = [:]
    private var sources: [AudioPlaybackSource] = []
    private var isRunning = false
    private var generation: UInt64 = 0

    public convenience init(defaults: UserDefaults = .standard) {
        self.init(
            monitor: AudioPlaybackMonitor(), backend: CoreAudioApplicationVolumeBackend(),
            ownProcessIdentifier: ProcessInfo.processInfo.processIdentifier,
            ownBundleIdentifier: Bundle.main.bundleIdentifier, defaults: defaults,
            browserTabs: BrowserTabVolumeController()
        )
    }

    init(
        monitor: any ApplicationVolumeSourceMonitoring, backend: any ApplicationVolumeMixing,
        ownProcessIdentifier: pid_t, ownBundleIdentifier: String?, defaults: UserDefaults,
        browserTabs: BrowserTabVolumeController? = nil
    ) {
        self.monitor = monitor
        self.backend = backend
        self.defaults = defaults
        self.ownProcessIdentifier = ownProcessIdentifier
        self.ownBundleIdentifier = ownBundleIdentifier
        self.browserTabs = browserTabs
        for (id, value) in defaults.dictionary(forKey: Self.preferencesKey) ?? [:] {
            guard !id.hasPrefix("pid:"), let record = value as? [String: Any],
                  let volume = record["volume"] as? Double, (0...1).contains(volume),
                  let isMuted = record["isMuted"] as? Bool else { continue }
            preferences[id] = Preference(volume: volume, isMuted: isMuted)
        }
        monitor.onSourcesChanged = { [weak self] in self?.updateSources($0) }
        backend.onOutputChanged = { [weak self] in self?.reconcile() }
        backend.onPlaybackChanged = { [weak self] _ in self?.reconcile() }
        browserTabs?.onChange = { [weak self] in self?.refreshApplications() }
        backend.onControlFailure = { [weak self] id, failure in
            guard let self, self.isRunning, self.sources.contains(where: { $0.id == id }) else { return }
            if let index = self.applications.firstIndex(where: { $0.id == id }) {
                self.applications[index].isControlled = false
            }
            self.errorMessage = AppLocalization.text(failure.messageKey)
        }
    }

    public func start() {
        guard !isRunning, isSupported else { return }
        isRunning = true
        backend.start()
        monitor.start()
        updateSources(monitor.sources)
    }

    public func stop() {
        guard isRunning else { return }
        isRunning = false
        generation &+= 1
        monitor.stop()
        backend.stop()
        browserTabs?.stop()
        preferences = preferences.filter { !$0.key.hasPrefix("pid:") }
        sources = []
        applications = []
        errorMessage = nil
    }

    public func setVolume(_ value: Double, for id: String) {
        guard isRunning, value.isFinite,
              applications.contains(where: { $0.id == id && $0.hasApplicationControl }) else { return }
        var preference = preferences[id] ?? Preference()
        preference.volume = min(1, max(0, value))
        preference.isMuted = false
        preferences[id] = preference
        persistPreferences()
        reconcile(retryingApplication: id)
    }

    public func toggleMute(for id: String) {
        guard isRunning, applications.contains(where: { $0.id == id && $0.hasApplicationControl }) else { return }
        var preference = preferences[id] ?? Preference()
        preference.isMuted.toggle()
        preferences[id] = preference
        persistPreferences()
        reconcile(retryingApplication: id)
    }

    public func retry() {
        guard errorMessage != nil else { return }
        for source in sources { reconcile(retryingApplication: source.id) }
    }

    public func enableBrowserTabs(for id: String) {
        guard isRunning, applications.contains(where: { $0.id == id && $0.browserTabStatus != nil }),
              let browser = BrowserTabVolumeBrowser(rawValue: id) else { return }
        browserTabs?.connect(browser)
    }

    public func disableBrowserTabs(for id: String) {
        guard let browser = BrowserTabVolumeBrowser(rawValue: id) else { return }
        browserTabs?.disconnect(browser)
    }

    public func setTabVolume(_ value: Double, for tab: UUID, in id: String) {
        guard isRunning, let browser = BrowserTabVolumeBrowser(rawValue: id) else { return }
        browserTabs?.setVolume(value, for: tab, in: browser)
    }

    private func persistPreferences() {
        // PID-only identities can belong to a different process after a relaunch.
        let saved = preferences.filter { !$0.key.hasPrefix("pid:") }.mapValues {
            ["volume": $0.volume, "isMuted": $0.isMuted] as [String: Any]
        }
        defaults.set(saved, forKey: Self.preferencesKey)
    }

    private func updateSources(_ next: [AudioPlaybackSource]) {
        guard isRunning else { return }
        sources = next.compactMap { source in
            guard ownBundleIdentifier == nil || source.bundleIdentifier != ownBundleIdentifier else { return nil }
            var external = source
            external.processIdentifiers = source.processIdentifiers.filter { $0 != ownProcessIdentifier }
            return external.processIdentifiers.isEmpty ? nil : external
        }
        reconcile()
    }

    private func reconcile(retryingApplication: String? = nil) {
        guard isRunning else { return }
        generation &+= 1
        let currentGeneration = generation
        refreshApplications()
        let requests = sources.map { source in
            let preference = preferences[source.id] ?? Preference()
            return ApplicationVolumeRequest(
                id: source.id, processIdentifiers: source.processIdentifiers,
                gain: preference.isMuted ? 0 : Float(preference.volume)
            )
        }
        let requestedIDs = Set(requests.filter { $0.gain != 1 }.map(\.id))
        backend.apply(requests, retryingApplication: retryingApplication) { [weak self] failures in
            guard let self, self.isRunning, self.generation == currentGeneration else { return }
            for index in self.applications.indices {
                let id = self.applications[index].id
                self.applications[index].isControlled = requestedIDs.contains(id) && failures[id] == nil
            }
            self.errorMessage = requests.lazy.compactMap { failures[$0.id] }.first.map {
                AppLocalization.text($0.messageKey)
            }
        }
    }

    private func refreshApplications() {
        guard isRunning else { return }
        let playing = backend.playingApplications
        let visible = sources.filter { playing.contains($0.id) }
        let previous = Dictionary(uniqueKeysWithValues: applications.map { ($0.id, $0) })
        var rows = visible.map { source in
            let status = BrowserTabVolumeBrowser(rawValue: source.id).flatMap { browserTabs?.status(for: $0) }
            let preference = preferences[source.id] ?? Preference()
            return ApplicationVolumeApplication(
                id: source.id, name: source.applicationName, bundleIdentifier: source.bundleIdentifier,
                iconData: source.iconData, volume: preference.volume, isMuted: preference.isMuted,
                isControlled: previous[source.id]?.isControlled == true, browserTabStatus: status
            )
        }
        if let browserTabs {
            for browser in BrowserTabVolumeBrowser.allCases where !playing.contains(browser.rawValue) {
                let id = browser.rawValue
                let status = browserTabs.status(for: browser)
                let hasTabs = if case let .connected(tabs) = status { !tabs.isEmpty } else { false }
                // A Safari tab can play through a shared WebKit helper rather than a Safari Core Audio source.
                let usesWebKitHelper = browser == .safari && visible.contains { $0.id.hasPrefix("com.apple.WebKit.") }
                guard hasTabs || usesWebKitHelper, let running = browser.runningApplication else { continue }
                let existing = previous[id]
                let preference = preferences[id] ?? Preference()
                rows.append(ApplicationVolumeApplication(
                    id: id, name: running.localizedName ?? (browser == .safari ? "Safari" : "Google Chrome"),
                    bundleIdentifier: id, iconData: ApplicationIconDataCache.shared.data(
                        forApplication: id, bundleIdentifier: id, processIdentifier: running.processIdentifier
                    ), volume: preference.volume, isMuted: preference.isMuted, isControlled: false,
                    browserTabStatus: status, hasApplicationControl: existing?.hasApplicationControl == true
                ))
            }
        }
        if applications != rows { applications = rows }
    }
}
