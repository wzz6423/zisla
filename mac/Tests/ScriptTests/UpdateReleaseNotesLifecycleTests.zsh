#!/bin/zsh
set -euo pipefail

ROOT="${0:A:h:h:h}"
TEST_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/zisla-release-notes-lifecycle.XXXXXX")"
trap 'find "$TEST_ROOT" -depth -delete' EXIT

# Exercise the production driver with window doubles without activating the user's app.
ruby - "$ROOT" "$TEST_ROOT" <<'RUBY'
root, temporary_root = ARGV
source = File.read(File.join(root, 'Sources/Zisla/SparkleUpdateController.swift'))
feeds = source[/^struct SparkleFeedPair:.*?(?=^struct SparkleUpdateConfiguration)/m]
delegate = source[/^@MainActor\nfinal class SparkleFeedDelegate:.*?(?=^@MainActor\nclass SparkleStandardUserDriver)/m]
driver = source[/^@MainActor\nclass SparkleStandardUserDriver:.*?(?=^@MainActor\nfinal class SparkleUpdateController)/m]
abort 'Missing production release-notes driver' unless feeds && delegate && driver
capsule = File.read(File.join(root, 'Sources/Zisla/UpdateProgressCapsule.swift'))
phase = capsule[/^    enum Phase:.*?(?=^    let title: String)/m]
presentation = capsule[/^    struct Presentation:.*?(?=^    private struct Ripple)/m]
abort 'Missing production update capsule presentation' unless phase && presentation
capsule_model = "enum UpdateProgressCapsule {\n#{phase}#{presentation}}\n"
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
struct SPUUserUpdateState { let stage: SPUUserUpdateStage }
struct SUAppcast {}
class SPUUpdater {}
protocol SPUUpdaterDelegate {}
struct SUAppcastItem {
    let displayVersionString: String
    let versionString: String
    let fileURL: URL?
    var isCriticalUpdate = false
    var isMajorUpgrade = false
    var isInformationOnlyUpdate = false
    var infoURL: URL?
}
@MainActor final class SUStandardVersionComparator {
    static let `default` = SUStandardVersionComparator()
    func compareVersion(_ left: String, toVersion right: String) -> ComparisonResult {
        left.compare(right, options: .numeric)
    }
}
@MainActor final class AppLanguageStore {}
@MainActor final class UpdateHistoryStore {
    enum Phase { case idle, downloading, extracting, ready }
    var availableVersion: String?
    var downloadFraction: Double?
    var cancelDownload: (() -> Void)?
    var restartToUpdate: (() -> Void)?
    var phase: Phase = .idle
    var expectedLength: UInt64 = 0
    var receivedLength: UInt64 = 0
    func markAvailable(_ release: UpdateRelease, notes: UpdateReleaseNotes?) { availableVersion = release.version }
    func setAvailableNotes(_ notes: UpdateReleaseNotes, for release: UpdateRelease) {}
    func beginDownload(cancel: (() -> Void)? = nil) { resetDownload(); cancelDownload = cancel; phase = .downloading }
    func setExpectedLength(_ length: UInt64) { expectedLength = length; phase = .downloading }
    func receiveDownloaded(bytes: UInt64) {
        receivedLength += bytes
        if expectedLength > 0 { downloadFraction = min(1, Double(receivedLength) / Double(expectedLength)) }
    }
    func beginExtracting() { cancelDownload = nil; phase = .extracting }
    func markDownloadReady(restart: (() -> Void)? = nil) { cancelDownload = nil; restartToUpdate = restart; phase = .ready }
    func resetDownload() {
        cancelDownload = nil; restartToUpdate = nil
        expectedLength = 0; receivedLength = 0; downloadFraction = nil; phase = .idle
    }
    func clearAvailable() { availableVersion = nil; resetDownload() }
}
@MainActor class SPUStandardUserDriver {
    var dismissals = 0
    var focusRequests = 0
    init(hostBundle: Bundle, delegate: AnyObject?) {}
    func showUserInitiatedUpdateCheck(cancellation: @escaping () -> Void) {}
    func showUpdateNotFoundWithError(_ error: Error, acknowledgement: @escaping () -> Void) { acknowledgement() }
    func showUpdateFound(with item: SUAppcastItem, state: SPUUserUpdateState, reply: @escaping (SPUUserUpdateChoice) -> Void) {}
    func showUpdateInFocus() { focusRequests += 1 }
    var standardCancel: (() -> Void)?
    var standardReady: ((SPUUserUpdateChoice) -> Void)?
    func showDownloadInitiated(cancellation: @escaping () -> Void) { standardCancel = cancellation }
    func showDownloadDidReceiveExpectedContentLength(_ length: UInt64) {}
    func showDownloadDidReceiveData(ofLength length: UInt64) {}
    func showDownloadDidStartExtractingUpdate() {}
    func showExtractionReceivedProgress(_ progress: Double) {}
    func showReady(toInstallAndRelaunch reply: @escaping (SPUUserUpdateChoice) -> Void) { standardReady = reply }
    func dismissUpdateInstallation() { dismissals += 1 }
    func showUpdaterError(_ error: Error, acknowledgement: @escaping () -> Void) { acknowledgement() }
}
enum UpdateReleaseNotesPresentation: Equatable {
    case available(stage: SPUUserUpdateStage, critical: Bool, informationURL: URL?)
    case installed
}
@MainActor final class UpdateReleaseNotesWindowController {
    static var created: [UpdateReleaseNotesWindowController] = []
    let model: UpdateReleaseNotesModel
    let presentation: UpdateReleaseNotesPresentation
    var shows = 0
    var dismissals = 0
    private var reply: ((SPUUserUpdateChoice) -> Void)?
    init(model: UpdateReleaseNotesModel, presentation: UpdateReleaseNotesPresentation, languageStore: AppLanguageStore, reply: @escaping (SPUUserUpdateChoice) -> Void) {
        self.model = model
        self.presentation = presentation
        self.reply = reply
        Self.created.append(self)
    }
    func show() { shows += 1 }
    func dismiss() { dismissals += 1; reply = nil }
    func choose(_ choice: SPUUserUpdateChoice) {
        let reply = reply
        self.reply = nil
        reply?(choice)
    }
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
        let driver = SparkleStandardUserDriver(
            hostBundle: .main,
            shouldSuppressUpdaterError: { false },
            releaseNotesStore: store,
            historyStore: history
        )
        driver.feedPreference = .githubFirst
        let release = UpdateRelease(version: "1.2.3", build: "23", tagName: "v1.2.3")
        let notes = UpdateReleaseNotes(markdown: "# Installed changes", releaseURL: URL(string: "https://github.com/wzz6423/zisla/releases/tag/v1.2.3")!)
        store.record(release, preference: .githubFirst, notes: notes)
        let installed = store.takeInstalledRelease(version: "1.2.3", build: "23")!
        require(installed.notes == notes && installed.preference == .githubFirst, "completed updates must retain cached notes")
        require(UpdateReleaseNotesWindowController.created.isEmpty, "completed updates must not open a notes window at startup")

        var choices: [SPUUserUpdateChoice] = []
        let item = SUAppcastItem(displayVersionString: "1.2.4", versionString: "24", fileURL: URL(string: "https://gitee.com/wzz6423/zisla/releases/download/v1.2.4/zisla.zip"))
        let feed = URL(string: "https://example.com/appcast.xml")!
        let delegate = SparkleFeedDelegate(feeds: SparkleFeedPair(gitee: feed, github: feed))
        delegate.onUpdateDiscovered = driver.recordAvailableUpdate
        delegate.updater(SPUUpdater(), didFindValidUpdate: item)
        require(history.availableVersion == "1.2.4" && UpdateReleaseNotesWindowController.created.isEmpty,
                "a background discovery must add history without presenting a window")
        driver.showUpdateFound(with: item, state: .init(stage: .notDownloaded)) { choices.append($0) }
        let available = UpdateReleaseNotesWindowController.created.last!
        require(available.presentation == .available(stage: .notDownloaded, critical: false, informationURL: nil), "new updates must show the available presentation")
        require(available.model.preference == .githubFirst, "notes must use the update package's mirror preference")
        require(driver.dismissals == 1, "finding an update must close Sparkle's checking progress")
        driver.showUpdateInFocus()
        require(available.shows == 2 && driver.focusRequests == 0, "manual checks must focus the active notes")

        driver.recordPendingUpdate(item)
        available.model.onNotesLoaded?(notes)
        let pending = store.takeInstalledRelease(version: "1.2.4", build: "24")!
        require(pending.notes == notes && pending.preference == .githubFirst, "late notes must reach the matching pending installation")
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
        history.cancelDownload?()
        require(history.phase == .idle && cancellations == 1, "settings must cancel the active download")
        driver.standardCancel?()
        require(history.phase == .idle && cancellations == 1, "both cancel controls must share one Sparkle reply")
        driver.showDownloadInitiated { cancellations += 1 }
        let lateCancel = history.cancelDownload
        driver.showDownloadDidReceiveExpectedContentLength(10)
        driver.showDownloadDidReceiveData(ofLength: 10)
        require(history.availableVersion == "1.2.4" && history.downloadFraction == 1, "download callbacks must update release history")
        driver.showDownloadDidStartExtractingUpdate()
        require(history.phase == .extracting, "extraction must switch to indeterminate progress")
        driver.showExtractionReceivedProgress(1)
        require(history.phase == .extracting, "extraction progress alone must not mark an update ready")
        lateCancel?()
        require(cancellations == 1 && history.phase == .extracting, "the cancel button must expire before extraction")
        var readyChoices: [SPUUserUpdateChoice] = []
        driver.showReady(toInstallAndRelaunch: { readyChoices.append($0) })
        require(history.phase == .ready && readyChoices.isEmpty, "readiness must wait for a choice")
        history.restartToUpdate?()
        driver.standardReady?(.dismiss)
        require(readyChoices == [.install], "the settings restart action must send exactly one install choice")
        driver.showReady(toInstallAndRelaunch: { readyChoices.append($0) })
        let oldRestart = history.restartToUpdate
        driver.standardReady?(.dismiss)
        oldRestart?()
        require(readyChoices == [.install, .dismiss], "a deferred update must disable the old restart control")
        driver.showReady(toInstallAndRelaunch: { readyChoices.append($0) })
        let failedRestart = history.restartToUpdate
        driver.showUpdaterError(NSError(domain: "test", code: 1)) {}
        failedRestart?()
        require(history.phase == .idle && readyChoices == [.install, .dismiss], "update failures must clear stale progress and actions")

        driver.showUpdateFound(with: item, state: .init(stage: .installing)) { choices.append($0) }
        let resumed = UpdateReleaseNotesWindowController.created.last!
        require(resumed.model === available.model, "resumed updates must reuse the same release-notes model")
        require(available.dismissals == 1, "resumed updates must dismiss the previous prompt")
        require(resumed.presentation == .available(stage: .installing, critical: false, informationURL: nil), "resumed updates must preserve the installing stage")
        resumed.choose(.dismiss)
        require(choices == [.dismiss], "deferral must be returned to Sparkle")
        driver.showUpdateInFocus()
        require(driver.focusRequests == 1, "after choosing, Sparkle must regain progress focus")

        driver.feedPreference = .giteeFirst
        driver.showUpdateFound(with: item, state: .init(stage: .downloaded)) { choices.append($0) }
        let reordered = UpdateReleaseNotesWindowController.created.last!
        require(reordered.model !== resumed.model && reordered.model.preference == .giteeFirst, "mirror changes must replace the cached model")
        reordered.choose(.install)
        require(choices == [.dismiss, .install], "installation must be returned to Sparkle")

        var informational = item
        informational.isInformationOnlyUpdate = true
        informational.infoURL = URL(string: "https://github.com/wzz6423/zisla/releases")
        informational.isCriticalUpdate = true
        driver.showUpdateFound(with: informational, state: .init(stage: .notDownloaded)) { choices.append($0) }
        let information = UpdateReleaseNotesWindowController.created.last!
        require(information.presentation == .available(stage: .notDownloaded, critical: true, informationURL: informational.infoURL), "informational and critical flags must reach the prompt")
        driver.dismissUpdateInstallation()
        require(information.dismissals == 1 && choices == [.dismiss, .install], "programmatic dismissal must not choose an update action")
        print("PASS: release-notes lifecycle, cached notes, progress, Sparkle replies and silent completed updates")
    }
    static func require(_ condition: Bool, _ message: String) {
        if !condition { print("FAIL: \(message)"); exit(1) }
    }
}
SWIFT

File.write(File.join(temporary_root, 'Lifecycle.swift'), support + capsule_model + feeds + notes + delegate + driver + probe)
RUBY

xcrun swiftc -swift-version 6 -parse-as-library \
  -module-cache-path "$TEST_ROOT/ModuleCache" \
  "$ROOT/Sources/ZislaCore/UpdateCore.swift" "$TEST_ROOT/Lifecycle.swift" \
  -o "$TEST_ROOT/Lifecycle"
"$TEST_ROOT/Lifecycle"
