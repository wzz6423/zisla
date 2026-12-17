@preconcurrency import Foundation
import Sparkle
import ZislaCore
import ZislaKit

struct SparkleFeedPair: Equatable {
    let gitee: URL
    let github: URL

    func url(
        for source: UpdateFeedSource,
        preference: UpdateFeedPreference = .giteeFirst
    ) -> URL {
        switch (preference, source) {
        case (.giteeFirst, .primary), (.githubFirst, .fallback): gitee
        case (.githubFirst, .primary), (.giteeFirst, .fallback): github
        }
    }
}

struct SparkleUpdateConfiguration: Equatable {
    private let feedURLs: [UpdateChannel: SparkleFeedPair]
    let publicKey: String

    init?(
        infoDictionary: [String: Any],
        architecture: String = SparkleUpdateConfiguration.hostArchitecture,
        installedSliceCount: Int = SparkleUpdateConfiguration.installedSliceCount
    ) {
        guard let releaseFeeds = Self.feedPair(
                  giteeKey: "SUFeedURL",
                  githubKey: "ZislaReleaseFallbackAppcastURL",
                  in: infoDictionary,
                  architecture: architecture,
                  installedSliceCount: installedSliceCount
              ),
              let previewFeeds = Self.feedPair(
                  giteeKey: "ZislaPreviewAppcastURL",
                  githubKey: "ZislaPreviewFallbackAppcastURL",
                  in: infoDictionary,
                  architecture: architecture,
                  installedSliceCount: installedSliceCount
              ),
              let publicKey = infoDictionary["SUPublicEDKey"] as? String,
              Data(base64Encoded: publicKey)?.count == 32 else {
            return nil
        }

        feedURLs = [
            .release: releaseFeeds,
            .preview: previewFeeds,
        ]
        self.publicKey = publicKey
    }

    func feedURL(for channel: UpdateChannel, source: UpdateFeedSource) -> URL? {
        feedURLs[channel]?.url(for: source)
    }

    fileprivate func feedPair(for channel: UpdateChannel) -> SparkleFeedPair? {
        feedURLs[channel]
    }

    private static func feedPair(
        giteeKey: String,
        githubKey: String,
        in infoDictionary: [String: Any],
        architecture: String,
        installedSliceCount: Int
    ) -> SparkleFeedPair? {
        guard let giteeURL = feedURL(
                  forKey: giteeKey,
                  in: infoDictionary,
                  architecture: architecture,
                  installedSliceCount: installedSliceCount
              ),
              let githubURL = feedURL(
                  forKey: githubKey,
                  in: infoDictionary,
                  architecture: architecture,
                  installedSliceCount: installedSliceCount
              ) else {
            return nil
        }
        return SparkleFeedPair(gitee: giteeURL, github: githubURL)
    }

    private static func feedURL(
        forKey key: String,
        in infoDictionary: [String: Any],
        architecture: String,
        installedSliceCount: Int
    ) -> URL? {
        guard let value = infoDictionary[key] as? String,
              let url = URL(string: value),
              url.scheme == "https",
              url.host != nil else {
            return nil
        }
        // Every release publishes one appcast per architecture next to the shared
        // appcast.xml, so an install stays on its own slice instead of being replaced by
        // the fat universal build. Info.plist keeps the shared name for both channels.
        // A universal install stays on that shared name: following a slice feed would
        // spend the portability it was installed for on one update's size saving.
        guard installedSliceCount == 1 else {
            return url
        }
        return url.deletingLastPathComponent()
            .appendingPathComponent("appcast-\(architecture).xml")
    }

    // Counts the slices in the running app, not the machine, so a universal install is
    // recognized even on a Mac that can only execute one of them.
    static let installedSliceCount: Int = Bundle.main.executableArchitectures?.count ?? 1

    static let hostArchitecture: String = {
        #if arch(arm64)
            "arm64"
        #else
            // A translated slice runs on Apple silicon, where following the slice would leave
            // this Mac on the Intel build, and therefore on Rosetta, for every later update.
            isTranslatedProcess() ? "arm64" : "x86_64"
        #endif
    }()

    private static func isTranslatedProcess() -> Bool {
        var translated: Int32 = 0
        var size = MemoryLayout<Int32>.size
        guard sysctlbyname("sysctl.proc_translated", &translated, &size, nil, 0) == 0 else {
            return false
        }
        return translated == 1
    }
}

@MainActor
final class SparkleFeedDelegate: NSObject, SPUUpdaterDelegate {
    var onFallbackRequested: ((SPUUpdateCheck) -> Void)?
    var onCheckFailed: ((Error) -> Void)?
    var onUpdateSkipped: (() -> Void)?
    var onUpdateDiscovered: ((SUAppcastItem) -> Void)?
    var onUpdatePrepared: ((SUAppcastItem) -> Void)?

    private var feeds: SparkleFeedPair
    private var preference: UpdateFeedPreference
    private var fallbackState = UpdateFeedFallbackState()
    private var fallbackRetryCheck: SPUUpdateCheck?

    var shouldSuppressUpdaterError: Bool {
        fallbackState.source == .primary
    }

    init(
        feeds: SparkleFeedPair,
        preference: UpdateFeedPreference = .giteeFirst
    ) {
        self.feeds = feeds
        self.preference = preference
    }

    @discardableResult
    func setFeeds(
        _ feeds: SparkleFeedPair,
        preference: UpdateFeedPreference
    ) -> Bool {
        let previousURL = self.feeds.url(
            for: fallbackState.source,
            preference: self.preference
        )
        self.feeds = feeds
        self.preference = preference
        fallbackState.beginCheck()
        fallbackRetryCheck = nil
        return previousURL != self.feeds.url(
            for: fallbackState.source,
            preference: self.preference
        )
    }

    func feedURLString(for updater: SPUUpdater) -> String? {
        feeds.url(
            for: fallbackState.source,
            preference: preference
        ).absoluteString
    }

    func updater(
        _ updater: SPUUpdater,
        mayPerformUpdateCheck updateCheck: SPUUpdateCheck,
        error: NSErrorPointer
    ) -> Bool {
        if fallbackRetryCheck == updateCheck {
            fallbackRetryCheck = nil
        } else {
            fallbackState.beginCheck()
        }
        return true
    }

    func updater(_ updater: SPUUpdater, didFinishLoading appcast: SUAppcast) {
        fallbackState.didLoadAppcast()
    }

    func updater(_ updater: SPUUpdater, didFindValidUpdate item: SUAppcastItem) {
        onUpdateDiscovered?(item)
    }

    func updater(
        _ updater: SPUUpdater,
        failedToDownloadUpdate item: SUAppcastItem,
        error: Error
    ) {
        fallbackState.didFailDownloadingUpdate()
    }

    func updater(
        _ updater: SPUUpdater,
        userDidMake choice: SPUUserUpdateChoice,
        forUpdate updateItem: SUAppcastItem,
        state: SPUUserUpdateState
    ) {
        handleUserChoice(choice)
    }

    func handleUserChoice(_ choice: SPUUserUpdateChoice) {
        if choice == .skip {
            onUpdateSkipped?()
        }
    }

    func updater(_ updater: SPUUpdater, didExtractUpdate item: SUAppcastItem) {
        // Persist before quitting: Sparkle's installer can finish after this process exits.
        onUpdatePrepared?(item)
    }

    func updater(
        _ updater: SPUUpdater,
        didFinishUpdateCycleFor updateCheck: SPUUpdateCheck,
        error: Error?
    ) {
        let didLoadAppcast = fallbackState.hasLoadedAppcast
        if fallbackState.finishCheck(failed: error != nil) {
            fallbackRetryCheck = updateCheck
            onFallbackRequested?(updateCheck)
            return
        }

        fallbackState.beginCheck()
        fallbackRetryCheck = nil
        if let error, !didLoadAppcast {
            onCheckFailed?(error)
        }
    }
}

@MainActor
class SparkleUserDriver: NSObject, SPUUserDriver {
    private let shouldSuppressUpdaterError: () -> Bool
    let releaseNotesStore: UpdateReleaseNotesStore
    private let historyStore: UpdateHistoryStore?
    private var releaseNotesModel: UpdateReleaseNotesModel?
    private var activeReplyID: UUID?
    var feedPreference: UpdateFeedPreference = .giteeFirst
    var onUpdaterErrorPresented: ((Error) -> Void)?

    init(
        shouldSuppressUpdaterError: @escaping () -> Bool,
        onUpdaterErrorPresented: ((Error) -> Void)? = nil,
        releaseNotesStore: UpdateReleaseNotesStore? = nil,
        historyStore: UpdateHistoryStore? = nil
    ) {
        self.shouldSuppressUpdaterError = shouldSuppressUpdaterError
        self.onUpdaterErrorPresented = onUpdaterErrorPresented
        self.releaseNotesStore = releaseNotesStore ?? UpdateReleaseNotesStore()
        self.historyStore = historyStore
        super.init()
    }

    func show(
        _ request: SPUUpdatePermissionRequest,
        reply: @escaping (SUUpdatePermissionResponse) -> Void
    ) {
        reply(SUUpdatePermissionResponse(automaticUpdateChecks: false, sendSystemProfile: false))
    }

    func showUserInitiatedUpdateCheck(cancellation: @escaping () -> Void) {
        // Settings displays check progress inline in UpdateProgressCapsule instead of a separate Sparkle dialog.
    }

    func showUpdateNotFoundWithError(
        _ error: Error,
        acknowledgement: @escaping () -> Void
    ) {
        acknowledgement()
    }

    func showUpdateFound(
        with appcastItem: SUAppcastItem,
        state: SPUUserUpdateState,
        reply: @escaping (SPUUserUpdateChoice) -> Void
    ) {
        let release = UpdateRelease(item: appcastItem)
        historyStore?.markAvailable(
            release,
            notes: nil,
            informationURL: appcastItem.isInformationOnlyUpdate ? appcastItem.infoURL : nil
        )
        guard let historyStore, !appcastItem.isInformationOnlyUpdate else {
            activeReplyID = nil
            historyStore?.resetDownload()
            reply(.dismiss)
            return
        }
        let respond = sharedReply(reply)
        if state.stage == .installing {
            historyStore.resetDownload()
            historyStore.markDownloadReady { respond(.install) }
        } else {
            historyStore.offerDownload { respond(.install) }
        }
    }

    func showUpdateReleaseNotes(with downloadData: SPUDownloadData) {}
    func showUpdateReleaseNotesFailedToDownloadWithError(_ error: Error) {}

    func recordAvailableUpdate(_ item: SUAppcastItem) {
        guard let historyStore else { return }
        let release = UpdateRelease(item: item)
        historyStore.markAvailable(release, notes: nil)
        let model = notesModel(for: release)
        Task { await model.load() }
    }

    private func notesModel(for release: UpdateRelease) -> UpdateReleaseNotesModel {
        if let releaseNotesModel, releaseNotesModel.release == release, releaseNotesModel.preference == feedPreference {
            return releaseNotesModel
        }
        let model = UpdateReleaseNotesModel(release: release, preference: feedPreference)
        model.onNotesLoaded = { [weak self] notes in
            self?.releaseNotesStore.updateNotes(notes, for: release)
            self?.historyStore?.setAvailableNotes(notes, for: release)
        }
        releaseNotesModel = model
        return model
    }

    func showDownloadInitiated(cancellation: @escaping () -> Void) {
        let cancel = sharedReply { (_: Void) in cancellation() }
        historyStore?.beginDownload { cancel(()) }
    }

    func showDownloadDidReceiveExpectedContentLength(_ expectedContentLength: UInt64) {
        historyStore?.setExpectedLength(expectedContentLength)
    }

    func showDownloadDidReceiveData(ofLength length: UInt64) {
        historyStore?.receiveDownloaded(bytes: length)
    }

    func showDownloadDidStartExtractingUpdate() {
        activeReplyID = nil
        historyStore?.beginExtracting()
    }

    func showExtractionReceivedProgress(_ progress: Double) {}

    func showReady(toInstallAndRelaunch reply: @escaping (SPUUserUpdateChoice) -> Void) {
        let respond = sharedReply(reply)
        historyStore?.markDownloadReady { respond(.install) }
    }

    // A stale control must never answer a later prompt or repeat an update action.
    private func sharedReply<Choice>(_ reply: @escaping (Choice) -> Void) -> (Choice) -> Void {
        let id = UUID()
        activeReplyID = id
        return { [weak self] choice in
            guard let self, activeReplyID == id else { return }
            activeReplyID = nil
            historyStore?.resetDownload()
            reply(choice)
        }
    }

    func showInstallingUpdate(
        withApplicationTerminated applicationTerminated: Bool,
        retryTerminatingApplication: @escaping () -> Void
    ) {
        activeReplyID = nil
        historyStore?.resetDownload()
        historyStore?.beginExtracting()
        if !applicationTerminated {
            let id = UUID()
            activeReplyID = id
            // Termination can be cancelled repeatedly while the same installation is pending.
            historyStore?.markDownloadReady { [weak self] in
                guard let self, activeReplyID == id else { return }
                retryTerminatingApplication()
            }
        }
    }

    func showUpdateInstalledAndRelaunched(
        _ relaunched: Bool,
        acknowledgement: @escaping () -> Void
    ) {
        activeReplyID = nil
        historyStore?.resetDownload()
        acknowledgement()
    }

    func dismissUpdateInstallation() {
        activeReplyID = nil
        historyStore?.resetDownload()
    }

    func recordPendingUpdate(_ item: SUAppcastItem) {
        let release = UpdateRelease(item: item)
        releaseNotesStore.record(
            release,
            preference: feedPreference,
            notes: releaseNotesModel?.release == release ? releaseNotesModel?.notes : nil
        )
    }

    func clearAvailableUpdate() {
        activeReplyID = nil
        historyStore?.clearAvailable()
    }

    func showUpdaterError(
        _ error: Error,
        acknowledgement: @escaping () -> Void
    ) {
        activeReplyID = nil
        historyStore?.resetDownload()
        if !shouldSuppressUpdaterError() {
            onUpdaterErrorPresented?(error)
        }
        acknowledgement()
    }
}

@MainActor
final class SparkleUpdateController {
    var onUpdateFound: (() -> Void)?
    var onNoUpdateFound: (() -> Void)?
    var onCheckFailed: ((Error) -> Void)?
    var onUpdateSkipped: (() -> Void)?

    private let configuration: SparkleUpdateConfiguration
    private let updaterDelegate: SparkleFeedDelegate
    private let userDriver: SparkleUserDriver
    private let updater: SPUUpdater
    private var notificationObservers: [NSObjectProtocol] = []
    private var didStart = false

    init?(
        configuration: SparkleUpdateConfiguration? = SparkleUpdateConfiguration(
            infoDictionary: Bundle.main.infoDictionary ?? [:]
        ),
        historyStore: UpdateHistoryStore? = nil
    ) {
        guard let configuration,
              let releaseFeeds = configuration.feedPair(for: .release) else {
            return nil
        }
        self.configuration = configuration
        let delegate = SparkleFeedDelegate(feeds: releaseFeeds)
        updaterDelegate = delegate
        let userDriver = SparkleUserDriver(
            shouldSuppressUpdaterError: { [weak delegate] in
                delegate?.shouldSuppressUpdaterError == true
            },
            historyStore: historyStore
        )
        self.userDriver = userDriver
        updater = SPUUpdater(
            hostBundle: Bundle.main,
            applicationBundle: Bundle.main,
            userDriver: userDriver,
            delegate: delegate
        )

        updaterDelegate.onFallbackRequested = { [weak self] updateCheck in
            DispatchQueue.main.async { [weak self] in
                self?.retryCheck(afterFailedCheck: updateCheck)
            }
        }
        updaterDelegate.onCheckFailed = { [weak self] error in
            self?.onCheckFailed?(error)
        }
        userDriver.onUpdaterErrorPresented = updaterDelegate.onCheckFailed
        updaterDelegate.onUpdateSkipped = { [weak self] in
            self?.userDriver.releaseNotesStore.clear()
            self?.userDriver.clearAvailableUpdate()
            self?.onUpdateSkipped?()
        }
        updaterDelegate.onUpdateDiscovered = { [weak self] item in
            self?.userDriver.recordAvailableUpdate(item)
            self?.onUpdateFound?()
        }
        updaterDelegate.onUpdatePrepared = { [weak self] item in
            self?.userDriver.recordPendingUpdate(item)
        }

        notificationObservers = [
            NotificationCenter.default.addObserver(
                forName: .SUUpdaterDidNotFindUpdate,
                object: updater,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.userDriver.clearAvailableUpdate()
                    self?.onNoUpdateFound?()
                }
            },
        ]
    }

    deinit {
        for observer in notificationObservers {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    @discardableResult
    func configure(
        channel: UpdateChannel,
        checksEnabled: Bool,
        automaticDownloadEnabled: Bool,
        feedPreference: UpdateFeedPreference
    ) -> Bool {
        guard let feeds = configuration.feedPair(for: channel) else { return false }
        let didChangeFeed = updaterDelegate.setFeeds(
            feeds,
            preference: feedPreference
        )
        let wasStarted = didStart
        guard startIfNeeded() else { return false }
        updater.automaticallyChecksForUpdates = checksEnabled
        updater.updateCheckInterval = 24 * 60 * 60
        updater.automaticallyDownloadsUpdates = checksEnabled && automaticDownloadEnabled
        userDriver.feedPreference = feedPreference
        if wasStarted && didChangeFeed {
            updater.resetUpdateCycle()
        }
        return true
    }

    @discardableResult
    func checkForUpdates(
        channel: UpdateChannel,
        checksEnabled: Bool,
        automaticDownloadEnabled: Bool,
        feedPreference: UpdateFeedPreference
    ) -> Bool {
        guard configure(
            channel: channel,
            checksEnabled: checksEnabled,
            automaticDownloadEnabled: automaticDownloadEnabled,
            feedPreference: feedPreference
        ) else {
            return false
        }
        updater.checkForUpdates()
        return true
    }

    private func retryCheck(afterFailedCheck updateCheck: SPUUpdateCheck) {
        guard didStart else { return }
        switch updateCheck {
        case .updates:
            updater.checkForUpdates()
        case .updatesInBackground:
            updater.checkForUpdatesInBackground()
        case .updateInformation:
            updater.checkForUpdateInformation()
        @unknown default:
            updater.checkForUpdatesInBackground()
        }
    }

    func takeInstalledRelease(hasExistingInstallation: Bool) -> UpdateReleaseNotesStore.InstalledRelease? {
        guard let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
              let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String else {
            return nil
        }
        return userDriver.releaseNotesStore.takeInstalledRelease(
            version: version,
            build: build,
            hasExistingInstallation: hasExistingInstallation
        )
    }

    private func startIfNeeded() -> Bool {
        guard !didStart else { return true }
        do {
            try updater.start()
            didStart = true
            return true
        } catch {
            return false
        }
    }
}
