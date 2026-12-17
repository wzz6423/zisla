#!/bin/zsh
set -euo pipefail

ROOT="${0:A:h:h:h}"
TEST_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/zisla-release-notes-lifecycle.XXXXXX")"
trap 'find "$TEST_ROOT" -depth -delete' EXIT

# Exercise the production driver with isolated Sparkle types without activating the user's app.
ruby - "$ROOT" "$TEST_ROOT" <<'RUBY'
root, temporary_root = ARGV
source = File.read(File.join(root, 'Sources/Zisla/SparkleUpdateController.swift'))
abort 'Updates must use a windowless Sparkle user driver' unless source.include?('class SparkleUserDriver: NSObject, SPUUserDriver')
%w[Sources/Zisla/UpdateReleaseNotesWindow.swift Sources/ZislaKit/ReleaseNotesHTML.swift].each do |path|
  abort "Legacy update UI must be deleted: #{path}" if File.exist?(File.join(root, path))
end
abort 'Updater errors must reach the inline check failure handler' unless source.include?('userDriver.onUpdaterErrorPresented = updaterDelegate.onCheckFailed')
feeds = source[/^struct SparkleFeedPair:.*?(?=^struct SparkleUpdateConfiguration)/m]
delegate = source[/^@MainActor\nfinal class SparkleFeedDelegate:.*?(?=^@MainActor\nclass SparkleUserDriver)/m]
driver = source[/^@MainActor\nclass SparkleUserDriver:.*?(?=^@MainActor\nfinal class SparkleUpdateController)/m]
abort 'Missing production release-notes driver' unless feeds && delegate && driver
capsule = File.read(File.join(root, 'Sources/Zisla/UpdateProgressCapsule.swift'))
phase = capsule[/^    enum Phase:.*?(?=^    let title: String)/m]
presentation = capsule[/^    struct Presentation:.*?(?=^    private struct Ripple)/m]
abort 'Missing production update capsule presentation' unless phase && presentation
capsule_model = "enum UpdateProgressCapsule {\n#{phase}#{presentation}}\n"
history = File.read(File.join(root, 'Sources/Zisla/UpdateHistory.swift'))[/^@MainActor\nfinal class UpdateHistoryStore:.*?(?=^struct UpdateHistorySection)/m]
release = File.read(File.join(root, 'Sources/ZislaKit/UpdateHistoryCatalog.swift'))[/^public struct UpdateHistoryRelease:.*?(?=^public enum UpdateHistoryCatalog)/m]
settings = File.read(File.join(root, 'Sources/Zisla/SettingsView.swift'))
status = settings[/^    private var updateStatusText:.*?(?=^    private var appVersion)/m]&.sub('private var', 'var')
action = settings[/^    private var updateStatusAction:.*?(?=^    private var updateStatusText)/m]&.sub('private var', 'var')
accessory = settings[/^    private var updateStatusAccessory:.*?(?=^    private var updateStatusAction)/m]
title = accessory&.match(/        let checking.*?(?=        return UpdateProgressCapsule)/m)&.[](0)
abort 'Missing production inline update state' unless history && release && status && action && title
abort 'The capsule must use its pending download action' unless settings.include?('history.downloadUpdate ??')
status_model = "@MainActor struct UpdateStatusProbe { let model: AppModel;\n#{status}#{action}var title: String { let history = model.updateHistory;\n#{title}return (title, phase).0 }\n}\n"
app_model = File.read(File.join(root, 'Sources/Zisla/AppModel.swift'))
abort 'Completed updates must not open a release-notes window' if app_model.include?('showInstalledReleaseNotes')
abort 'Completed updates must enter the local update history' unless app_model.include?('updateHistory.markInstalled')
notes = File.read(File.join(root, 'Sources/Zisla/UpdateReleaseNotes.swift'))
  .gsub(/^import (Sparkle|ZislaCore)\n/, '')

support = <<'SWIFT'
import Foundation
import Combine

enum SPUUserUpdateChoice { case skip, install, dismiss }
enum SPUUserUpdateStage { case notDownloaded, downloaded, installing }
enum SPUUpdateCheck { case updates }
struct SPUUserUpdateState { let stage: SPUUserUpdateStage; var userInitiated = false }
struct SPUDownloadData {}
struct SUAppcast {}
class SPUUpdater {}
protocol SPUUpdaterDelegate {}
struct SUAppcastItem {
    let displayVersionString: String
    let versionString: String
    let fileURL: URL?
    var isInformationOnlyUpdate = false
    var infoURL: URL?
}
@MainActor final class SUStandardVersionComparator {
    static let `default` = SUStandardVersionComparator()
    func compareVersion(_ left: String, toVersion right: String) -> ComparisonResult {
        left.compare(right, options: .numeric)
    }
}
public enum AppLanguage: String { case english = "en" }
enum UpdateHistoryCatalog { static func load() -> [UpdateHistoryRelease] { [] } }
enum UpdateState: Equatable { case idle, checking, current, available, failed(String) }
enum AppLocalization {
    static func text(_ key: String, _ values: CVarArg...) -> String { String(format: key, arguments: values) }
}
@MainActor final class AppModel {
    var updateState = UpdateState.idle
    var productUpdateAvailable = false
    let updateHistory: UpdateHistoryStore
    var manualChecks = 0
    init(history: UpdateHistoryStore) { updateHistory = history }
    func checkForUpdates(manual: Bool) { if manual { manualChecks += 1 } }
}
@MainActor final class NSWorkspace {
    static let shared = NSWorkspace()
    var openedURLs: [URL] = []
    @discardableResult
    func open(_ url: URL) -> Bool { openedURLs.append(url); return true }
}
protocol SPUUserDriver {}
struct SPUUpdatePermissionRequest {}
struct SUUpdatePermissionResponse {
    let automaticUpdateChecks: Bool
    let sendSystemProfile: Bool
}

SWIFT

probe = <<'SWIFT'
@main struct ReleaseNotesLifecycleProbe {
    @MainActor static func main() {
        let suite = "zisla-release-notes-lifecycle-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = UpdateReleaseNotesStore(defaults: defaults)
        let history = UpdateHistoryStore()
        let driver = SparkleUserDriver(
            shouldSuppressUpdaterError: { false },
            releaseNotesStore: store,
            historyStore: history
        )
        let model = AppModel(history: history)
        let status = UpdateStatusProbe(model: model)
        status.updateStatusAction?()
        require(model.manualChecks == 1, "idle controls must start a fresh check")
        driver.feedPreference = .githubFirst
        var permissionReplies = 0
        driver.show(SPUUpdatePermissionRequest()) { response in
            permissionReplies += 1
            require(!response.automaticUpdateChecks && !response.sendSystemProfile, "automatic checks and system profiling must remain controlled by app settings")
        }
        require(permissionReplies == 1, "permission requests must acknowledge without a window")
        let release = UpdateRelease(version: "1.2.3", build: "23", tagName: "v1.2.3")
        let notes = UpdateReleaseNotes(markdown: "# Installed changes", releaseURL: URL(string: "https://github.com/wzz6423/zisla/releases/tag/v1.2.3")!)
        store.record(release, preference: .githubFirst, notes: notes)
        let installed = store.takeInstalledRelease(version: "1.2.3", build: "23")!
        require(installed.notes == notes && installed.preference == .githubFirst, "completed updates must retain cached notes")

        var choices: [SPUUserUpdateChoice] = []
        let item = SUAppcastItem(displayVersionString: "1.2.4", versionString: "24", fileURL: URL(string: "https://gitee.com/wzz6423/zisla/releases/download/v1.2.4/zisla.zip"))
        let feed = URL(string: "https://example.com/appcast.xml")!
        let delegate = SparkleFeedDelegate(feeds: SparkleFeedPair(gitee: feed, github: feed))
        delegate.onUpdateDiscovered = driver.recordAvailableUpdate
        delegate.updater(SPUUpdater(), didFindValidUpdate: item)
        require(history.availableVersion == "1.2.4", "a background discovery must add the available version to inline history")
        driver.showUserInitiatedUpdateCheck {}
        var currentAcknowledgements = 0
        driver.showUpdateNotFoundWithError(NSError(domain: "test", code: 0)) { currentAcknowledgements += 1 }
        require(currentAcknowledgements == 1, "a current version must acknowledge without a dialog")
        history.markDownloadReady {}
        driver.showUpdateFound(with: item, state: .init(stage: .notDownloaded)) { choices.append($0) }
        require(history.downloadPhase == .idle && history.restartToUpdate == nil, "offering a download must clear prior progress and restart actions")
        require(choices.isEmpty && history.downloadUpdate != nil, "finding an update must wait for the inline download action")
        let startDownload = status.updateStatusAction
        startDownload?()
        startDownload?()
        require(choices == [.install] && history.downloadUpdate == nil, "the inline download action must reply exactly once")

        driver.recordPendingUpdate(item)
        let pending = store.takeInstalledRelease(version: "1.2.4", build: "24")!
        require(pending.release.version == "1.2.4" && pending.preference == .githubFirst, "the compact flow must preserve the pending installation")
        require(store.takeInstalledRelease(version: "1.2.4", build: "24") == nil, "installed notes must only be consumed once")

        let checking = UpdateProgressCapsule.Presentation(stage: .working, rippleID: nil, title: "Checking")
        let discovered = UpdateProgressCapsule.Presentation(stage: .idle, rippleID: item.displayVersionString, title: "Download")
        let downloading = UpdateProgressCapsule.Presentation(stage: .working, rippleID: item.displayVersionString, title: "Downloading")
        let ready = UpdateProgressCapsule.Presentation(stage: .completed, rippleID: item.displayVersionString, title: "Restart")
        require(!discovered.startsRipple(after: checking), "a discovered version must not replay the completion ripple")
        require(!downloading.startsRipple(after: discovered), "starting a known download must not replay discovery")
        require(ready.startsRipple(after: downloading), "a ready update must sweep even when its version is unchanged")
        require(!ready.startsRipple(after: ready), "repeated ready callbacks must not replay completion")
        require(!discovered.startsRipple(after: ready), "returning to a known version must not replay discovery")

        var cancellations = 0
        driver.showDownloadInitiated { cancellations += 1 }
        let cancel = history.cancelDownload
        cancel?()
        cancel?()
        require(history.downloadPhase == .idle && cancellations == 1, "the inline cancel action must reply exactly once")
        driver.showDownloadInitiated { cancellations += 1 }
        let lateCancel = history.cancelDownload
        driver.showDownloadDidReceiveExpectedContentLength(0)
        driver.showDownloadDidReceiveData(ofLength: 4)
        require(history.downloadFraction == nil, "unknown download length must keep indeterminate progress")
        driver.showDownloadDidReceiveExpectedContentLength(10)
        driver.showDownloadDidReceiveData(ofLength: 6)
        require(history.availableVersion == "1.2.4" && history.downloadFraction == 1, "download callbacks must update release history")
        driver.showDownloadDidStartExtractingUpdate()
        require(history.downloadPhase == .extracting && history.cancelDownload == nil, "extraction must remove the cancel action")
        driver.showExtractionReceivedProgress(1)
        require(history.downloadPhase == .extracting, "extraction progress alone must not mark an update ready")
        lateCancel?()
        require(cancellations == 1 && history.downloadPhase == .extracting, "the cancel button must expire before extraction")
        var readyChoices: [SPUUserUpdateChoice] = []
        driver.showReady(toInstallAndRelaunch: { readyChoices.append($0) })
        require(history.downloadPhase == .ready && readyChoices.isEmpty, "readiness must wait for an inline restart choice")
        let restart = status.updateStatusAction
        restart?()
        restart?()
        require(readyChoices == [.install], "the inline restart action must reply exactly once")
        driver.showReady(toInstallAndRelaunch: { readyChoices.append($0) })
        let oldRestart = history.restartToUpdate
        driver.dismissUpdateInstallation()
        oldRestart?()
        require(readyChoices == [.install] && history.downloadPhase == .idle, "dismissal must invalidate the old restart action")
        driver.showReady(toInstallAndRelaunch: { readyChoices.append($0) })
        let failedRestart = history.restartToUpdate
        var failures: [Int] = []
        var errorAcknowledgements = 0
        driver.onUpdaterErrorPresented = {
            failures.append(($0 as NSError).code)
            model.updateState = .failed($0.localizedDescription)
        }
        driver.showUpdaterError(NSError(domain: "test", code: 1)) { errorAcknowledgements += 1 }
        failedRestart?()
        require(history.downloadPhase == .idle && readyChoices == [.install], "update failures must clear stale progress and actions")
        require(failures == [1] && errorAcknowledgements == 1, "update failures must reach inline status and acknowledge Sparkle")
        require(status.updateStatusText == NSError(domain: "test", code: 1).localizedDescription, "a download failure must remain visible while its version is available")
        driver.showUpdateReleaseNotes(with: SPUDownloadData())
        driver.showUpdateReleaseNotesFailedToDownloadWithError(NSError(domain: "test", code: 2))

        for stage in [SPUUserUpdateStage.notDownloaded, .downloaded, .installing] {
            for userInitiated in [false, true] {
                var replies: [SPUUserUpdateChoice] = []
                driver.showUpdateFound(with: item, state: .init(stage: stage, userInitiated: userInitiated)) { replies.append($0) }
                let action = stage == .installing ? history.restartToUpdate : history.downloadUpdate
                require(action != nil && replies.isEmpty, "every background and manual update stage must wait for the inline action")
                action?()
                action?()
                require(replies == [.install], "every update stage must send one install choice")
            }
        }
        driver.showUpdateFound(with: item, state: .init(stage: .notDownloaded)) { choices.append($0) }
        let staleDownload = history.downloadUpdate
        driver.showUpdateFound(with: item, state: .init(stage: .downloaded)) { choices.append($0) }
        staleDownload?()
        require(choices == [.install], "a replaced download action must not answer a later prompt")
        let skippedDownload = history.downloadUpdate
        driver.clearAvailableUpdate()
        skippedDownload?()
        require(history.availableVersion == nil && history.downloadUpdate == nil && choices == [.install], "clearing an update must invalidate its download action")
        driver.showUpdateFound(with: item, state: .init(stage: .notDownloaded)) { choices.append($0) }
        let replacedDownload = history.downloadUpdate
        driver.showUpdateFound(with: item, state: .init(stage: .installing)) { choices.append($0) }
        replacedDownload?()
        require(history.downloadUpdate == nil && history.restartToUpdate != nil && choices == [.install], "resuming installation must replace the previous download action")

        var informational = item
        informational.isInformationOnlyUpdate = true
        informational.infoURL = URL(string: "https://example.com/update-advisory")!
        driver.showUpdateFound(with: informational, state: .init(stage: .notDownloaded)) { choices.append($0) }
        require(choices == [.install, .dismiss] && history.downloadUpdate == nil, "informational releases must never install or open a dialog")
        driver.dismissUpdateInstallation()
        model.productUpdateAvailable = true
        require(status.title == "查看发布页面", "information-only releases must label their browser action")
        status.updateStatusAction?()
        require(NSWorkspace.shared.openedURLs == [informational.infoURL!], "informational releases must keep their inline browser action after dismissal")
        require(choices == [.install, .dismiss] && model.manualChecks == 1, "informational actions must not install or start another check")
        driver.showUpdateFound(with: item, state: .init(stage: .notDownloaded)) { _ in }
        require(history.informationURL == nil, "a normal release must clear the previous information-only link")
        require(status.title == "下载更新", "normal releases must restore the download label")
        driver.dismissUpdateInstallation()
        let noHistory = SparkleUserDriver(shouldSuppressUpdaterError: { true }, releaseNotesStore: store)
        noHistory.showUpdateFound(with: item, state: .init(stage: .notDownloaded)) { choices.append($0) }
        require(choices == [.install, .dismiss, .dismiss], "a missing inline host must defer without hanging the update cycle")
        noHistory.showUpdaterError(NSError(domain: "test", code: 3)) { errorAcknowledgements += 1 }
        require(errorAcknowledgements == 2, "fallback errors must acknowledge silently")

        var terminationRetries = 0
        driver.showInstallingUpdate(withApplicationTerminated: false) { terminationRetries += 1 }
        require(history.downloadPhase == .ready && terminationRetries == 0, "delayed termination must expose an inline retry")
        let retryTermination = history.restartToUpdate
        retryTermination?()
        require(terminationRetries == 1 && history.downloadPhase == .ready && history.restartToUpdate != nil, "a cancelled termination must keep the inline retry available")
        history.restartToUpdate?()
        require(terminationRetries == 2, "termination retries must remain callable for the same pending installation")
        driver.showInstallingUpdate(withApplicationTerminated: false) { terminationRetries += 1 }
        retryTermination?()
        require(terminationRetries == 2, "a newer installation must invalidate the previous termination retry")
        let pendingRetry = history.restartToUpdate
        driver.showInstallingUpdate(withApplicationTerminated: true) { terminationRetries += 1 }
        pendingRetry?()
        require(history.downloadPhase == .extracting && history.restartToUpdate == nil && terminationRetries == 2, "a terminated app must not offer another termination action")
        retryTermination?()
        require(terminationRetries == 2, "a stale retry must not terminate an already terminated application")
        driver.showInstallingUpdate(withApplicationTerminated: false) { terminationRetries += 1 }
        let dismissedRetry = history.restartToUpdate
        driver.dismissUpdateInstallation()
        dismissedRetry?()
        require(terminationRetries == 2 && history.restartToUpdate == nil, "dismissing installation must invalidate its termination retry")
        var installedAcknowledgements = 0
        driver.showReady(toInstallAndRelaunch: { readyChoices.append($0) })
        let completedRestart = history.restartToUpdate
        for relaunched in [false, true] {
            driver.showUpdateInstalledAndRelaunched(relaunched) { installedAcknowledgements += 1 }
        }
        completedRestart?()
        require(readyChoices == [.install], "completed installations must invalidate pending restart actions")
        require(installedAcknowledgements == 2 && history.downloadPhase == .idle, "finished installations must clear progress and acknowledge silently")
        print("PASS: compact update lifecycle, 6 manual/background stages, cancellation, restart, failures and silent completion")
    }
    static func require(_ condition: Bool, _ message: String) {
        if !condition { print("FAIL: \(message)"); exit(1) }
    }
}
SWIFT

File.write(File.join(temporary_root, 'Lifecycle.swift'), support + release + history + status_model + capsule_model + feeds + notes + delegate + driver + probe)
RUBY

xcrun swiftc -swift-version 6 -parse-as-library \
  -module-cache-path "$TEST_ROOT/ModuleCache" \
  "$ROOT/Sources/ZislaCore/UpdateCore.swift" "$TEST_ROOT/Lifecycle.swift" \
  -o "$TEST_ROOT/Lifecycle"
"$TEST_ROOT/Lifecycle"
