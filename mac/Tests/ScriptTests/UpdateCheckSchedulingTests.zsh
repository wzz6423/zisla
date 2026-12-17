#!/bin/zsh
set -euo pipefail

ROOT="${0:A:h:h:h}"
TEST_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/zisla-update-scheduling.XXXXXX")"
trap 'find "$TEST_ROOT" -depth -delete' EXIT

# Compile the production update entry points with isolated settings and a fake
# Sparkle endpoint; constructing AppModel.shared would start unrelated services.
ruby - "$ROOT" "$TEST_ROOT" <<'RUBY'
root, temporary_root = ARGV
source = File.read(File.join(root, 'Sources/Zisla/AppModel.swift'))
check = source[/^[ \t]*func checkForUpdates\(manual:.*?(?=^[ \t]*func selectSystemMonitor)/m]
polling = source[/^[ \t]*private func configureUpdatePolling\(enabled:.*?(?=^[ \t]*private func configureVoiceRecordingCleanup)/m]
abort 'Missing production update entry points' unless check && polling
app = File.read(File.join(root, 'Sources/Zisla/ZislaApp.swift'))
menu_check = app[/^    @objc private func checkUpdates[(][)].*?(?=^    func openQuickNotesEditor)/m]&.sub('@objc private func', 'func')
abort 'Missing menu update entry point' unless menu_check
resolver = File.read(File.join(root, 'Sources/Zisla/UpdateFeedResolver.swift')).sub("import ZislaCore\n", '')
configuration = source[/^private struct AutomaticUpdateSettings:.*?(?=^@MainActor)/m]
abort 'Missing automatic update configuration' unless configuration

support = <<'SWIFT'
import Foundation
import Darwin

enum UpdateChannel: Equatable { case release, preview }
enum UpdateState: Equatable { case idle, checking, available, failed(String) }
enum SettingsSection { case updates }
enum CommandPaletteAction: Equatable { case section(SettingsSection, Int?) }
@MainActor final class UpdateHistoryStore {
    enum Phase: CaseIterable { case idle, downloading, extracting, ready }
    var downloadPhase = Phase.idle
    var downloadUpdate: (() -> Void)?
}
enum AppLocalization { static func text(_ text: String) -> String { text } }
struct Settings {
    var updateChannel: UpdateChannel = .release
    var updateChecksEnabled = true
    var automaticDownloadEnabled = false
}
@MainActor final class SettingsStore { var settings = Settings() }
@MainActor final class SparkleUpdateController {
    struct Event: Equatable {
        let manual: Bool
        let channel: UpdateChannel
        let checksEnabled: Bool
        let automaticDownloadEnabled: Bool
        let preference: UpdateFeedPreference
    }
    var events: [Event] = []
    var completion: CheckedContinuation<Void, Never>?
    func configure(channel: UpdateChannel, checksEnabled: Bool, automaticDownloadEnabled: Bool, feedPreference: UpdateFeedPreference) -> Bool {
        events.append(Event(manual: false, channel: channel, checksEnabled: checksEnabled, automaticDownloadEnabled: automaticDownloadEnabled, preference: feedPreference))
        return true
    }
    func checkForUpdates(channel: UpdateChannel, checksEnabled: Bool, automaticDownloadEnabled: Bool, feedPreference: UpdateFeedPreference) -> Bool {
        events.append(Event(manual: true, channel: channel, checksEnabled: checksEnabled, automaticDownloadEnabled: automaticDownloadEnabled, preference: feedPreference))
        completion?.resume()
        completion = nil
        return true
    }
    func waitForManualCheck(release: () -> Void) async {
        await withCheckedContinuation { completion = $0; release() }
    }
}
@MainActor final class LookupGate {
    var requests = 0
    var started: CheckedContinuation<Void, Never>?
    var pending: CheckedContinuation<UpdateFeedPreference, Never>?
    func load() async -> UpdateFeedPreference {
        requests += 1
        started?.resume()
        started = nil
        return await withCheckedContinuation { pending = $0 }
    }
    func waitUntilStarted() async {
        if requests == 0 { await withCheckedContinuation { started = $0 } }
    }
    func release(_ preference: UpdateFeedPreference) {
        pending?.resume(returning: preference)
        pending = nil
    }
}
@MainActor final class AppModel {
    static var sharedModel: AppModel?
    static var shared: AppModel { sharedModel! }
    let settingsStore = SettingsStore()
    let updateHistory = UpdateHistoryStore()
    let sparkleUpdateController: SparkleUpdateController? = SparkleUpdateController()
    let updateFeedResolver: UpdateFeedResolver
    var updateState = UpdateState.idle
    private var appliedAutomaticUpdateSettings: AutomaticUpdateSettings?
    init(gate: LookupGate) {
        updateFeedResolver = UpdateFeedResolver { await gate.load() }
    }
    func applySettings() { configureUpdatePolling(enabled: settingsStore.settings.updateChecksEnabled) }
SWIFT

probe = <<'SWIFT'
@main struct UpdateSchedulingProbe {
    @MainActor static func main() async {
        alarm(15)
        for countryCode: String? in ["CN", "US", nil] {
            let preference = UpdateFeedPreference(countryCode: countryCode)
            for automaticEnabled in [false, true] {
                let gate = LookupGate()
                let model = AppModel(gate: gate)
                let controller = model.sparkleUpdateController!
                model.checkForUpdates(manual: true)
                await gate.waitUntilStarted()
                model.settingsStore.settings.updateChannel = .preview
                model.settingsStore.settings.updateChecksEnabled = automaticEnabled
                model.settingsStore.settings.automaticDownloadEnabled = true
                model.applySettings()

                await controller.waitForManualCheck { gate.release(preference) }

                require(controller.events.count == 2, "settings configuration and manual check must both run")
                require(controller.events.map(\.manual) == [false, true], "settings must not replace the manual request")
                require(controller.events.allSatisfy { $0.channel == .preview }, "waiting checks must use the current channel")
                require(controller.events.allSatisfy { $0.checksEnabled == automaticEnabled && $0.automaticDownloadEnabled }, "waiting checks must use current settings")
                require(controller.events.last?.preference == preference, "manual check must receive the resolved preference")
                if automaticEnabled {
                    require(controller.events.first?.preference == preference, "automatic check must receive the same preference")
                }

                model.settingsStore.settings.updateChannel = .release
                model.checkForUpdates(manual: true)
                require(controller.events.count == 3 && controller.events.last?.channel == .release, "cached checks must use current settings immediately")
                require(gate.requests == 1, "manual and automatic checks must share one lookup")
                AppModel.sharedModel = model
                let menu = UpdateMenuProbe()
                model.updateState = .available
                for phase in UpdateHistoryStore.Phase.allCases {
                    model.updateHistory.downloadPhase = phase
                    model.updateHistory.downloadUpdate = phase == .idle ? {} : nil
                    let eventCount = controller.events.count
                    menu.checkUpdates()
                    require(menu.actions.last == .section(.updates, nil), "menu checks must reveal the existing Feedback & Updates page")
                    require(model.updateState == .available, "repeated checks must not leave an active update stuck checking")
                    require(controller.events.count == eventCount, "repeated checks must preserve the pending update cycle")
                    require(model.updateHistory.downloadPhase == phase, "menu checks must retain active progress")
                    model.checkForUpdates(manual: false)
                    require(controller.events.count == eventCount + (automaticEnabled ? 1 : 0), "active update controls must not block applying automatic update settings")
                    require(model.updateHistory.downloadPhase == phase, "automatic settings must retain active progress")
                }
                model.updateHistory.downloadPhase = .idle
                model.updateHistory.downloadUpdate = nil
                let eventCount = controller.events.count
                menu.checkUpdates()
                require(model.updateState == .checking && controller.events.count == eventCount + 1, "menu checks must start a fresh cycle when no update is active")
                AppModel.sharedModel = nil
                model.updateFeedResolver.cancel()
            }
        }
        print("PASS: 6 production AppModel scheduling scenarios and 24 active-update menu checks")
    }
    static func require(_ condition: Bool, _ message: String) {
        if !condition { print("FAIL: \(message)"); exit(1) }
    }
}
SWIFT

menu = "@MainActor final class UpdateMenuProbe {\nvar actions: [CommandPaletteAction] = []\nfunc performCommandPaletteAction(_ action: CommandPaletteAction, model: AppModel) { actions.append(action) }\n#{menu_check}}\n"
File.write(File.join(temporary_root, 'UpdateSchedulingProbe.swift'), "import Foundation\n" + configuration + support + check + polling + "}\n" + resolver + menu + probe)
RUBY

xcrun swiftc -swift-version 6 -parse-as-library \
  -module-cache-path "$TEST_ROOT/ModuleCache" \
  "$ROOT/Sources/ZislaCore/UpdateCore.swift" \
  "$TEST_ROOT/UpdateSchedulingProbe.swift" -o "$TEST_ROOT/UpdateSchedulingProbe"
"$TEST_ROOT/UpdateSchedulingProbe"
