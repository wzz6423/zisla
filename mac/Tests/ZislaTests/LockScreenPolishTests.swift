import Foundation
import Testing
import ZislaCore
import ZislaKit

@testable import Zisla

struct LockScreenPolishTests {
    @Test
    func pomodoroSummaryGatesOnToggleAndPhaseWithoutLeakingName() throws {
        let now = Date(timeIntervalSince1970: 1_000)
        var engine = PomodoroEngine(focusDuration: 1_500)

        #expect(LockScreenPomodoroSummary.make(enabled: true, engine: engine, at: now) == nil)

        engine.start(at: now)
        #expect(LockScreenPomodoroSummary.make(enabled: false, engine: engine, at: now) == nil)

        let running = try #require(LockScreenPomodoroSummary.make(enabled: true, engine: engine, at: now))
        #expect(running.mode == .focus)
        #expect(running.phase == .running)
        #expect(running.clockText == "25:00")
        #expect(running.accessibilityText(locale: Locale(identifier: "en")) == "Focus · In progress · 25:00")
    }

    @Test
    func aiStatusSummaryExposesOnlyProviderStatusAndCount() throws {
        let secretPrompt = "SECRET_PROMPT_DO_NOT_LEAK"
        let secretTitle = "SECRET_TITLE_DO_NOT_LEAK"
        let secretDetail = "SECRET_ANSWER_BODY_DO_NOT_LEAK"
        let secretFailure = "SECRET_STACKTRACE_DO_NOT_LEAK"
        let secretURL = URL(string: "https://example.invalid/private-session-token")!

        let tasks = [
            AIProgressTask(
                id: "1",
                provider: .codex,
                title: secretTitle,
                detail: secretDetail,
                progress: 0.4,
                status: .running,
                updatedAt: Date(timeIntervalSince1970: 10),
                sessionURL: secretURL
            ),
            AIProgressTask(
                id: "2",
                provider: .claude,
                title: secretPrompt,
                detail: secretDetail,
                progress: nil,
                status: .blocked,
                updatedAt: Date(timeIntervalSince1970: 20),
                failureReason: secretFailure
            ),
            AIProgressTask(
                id: "3",
                provider: .gemini,
                title: "Done",
                progress: 1.0,
                status: .succeeded,
                updatedAt: Date(timeIntervalSince1970: 30)
            ),
        ]

        #expect(LockScreenAIStatusSummary.make(enabled: false, aiProgressEnabled: true, tasks: tasks) == nil)
        #expect(LockScreenAIStatusSummary.make(enabled: true, aiProgressEnabled: false, tasks: tasks) == nil)

        let summary = try #require(
            LockScreenAIStatusSummary.make(enabled: true, aiProgressEnabled: true, tasks: tasks)
        )
        #expect(summary.provider == .claude)
        #expect(summary.status == .blocked)
        #expect(summary.count == 2)

        let rendered = summary.labelText(locale: Locale(identifier: "en"))
        for secret in [secretPrompt, secretTitle, secretDetail, secretFailure, secretURL.absoluteString] {
            #expect(!rendered.contains(secret))
        }
        #expect(rendered.contains("2"))
    }

    @Test
    func bluetoothBadgesFilterToConnectedBluetoothAndCapCount() {
        let mixedBelowCap = [
            NetworkBatteryDevice(
                identifier: "idevice:1234",
                name: "A Phone",
                deviceType: .iPhone,
                batteryLevel: 0.9,
                isCharging: false,
                source: .iDevice,
                isConnected: true
            ),
            NetworkBatteryDevice(
                identifier: "bluetooth:ffffffffffff",
                name: "Disconnected Buds",
                deviceType: .airPods,
                batteryLevel: 0.4,
                isCharging: false,
                source: .bluetooth,
                isConnected: false
            ),
            NetworkBatteryDevice(
                identifier: "bluetooth:000000000001",
                name: "Z Keyboard",
                deviceType: .keyboard,
                batteryLevel: 0.7,
                isCharging: false,
                source: .bluetooth,
                isConnected: true
            ),
        ]

        #expect(LockScreenBluetoothBatteryBadge.make(enabled: false, devices: mixedBelowCap).isEmpty)
        let filtered = LockScreenBluetoothBatteryBadge.make(enabled: true, devices: mixedBelowCap)
        #expect(filtered.map(\.id) == ["bluetooth:000000000001"])

        let overCap = (0..<6).map { index in
            NetworkBatteryDevice(
                identifier: "bluetooth:00000000000\(index)",
                name: "Accessory \(index)",
                deviceType: .headphones,
                batteryLevel: 0.5,
                isCharging: false,
                source: .bluetooth,
                isConnected: true
            )
        }
        let capped = LockScreenBluetoothBatteryBadge.make(enabled: true, devices: overCap)
        #expect(capped.count == LockScreenBluetoothBatteryBadge.maximumCount)
        #expect(capped.allSatisfy { $0.id.hasPrefix("bluetooth:") })
    }

    @Test
    func overlayMetricsExpandHeightOnlyForVisibleSections() {
        #expect(LockScreenOverlayMetrics.bluetoothRowHeight == 26)
        #expect(LockScreenOverlayMetrics.activityRowHeight == 40)

        #expect(LockScreenOverlayMetrics.statusOverlayHeight(
            hasBluetoothBadges: false,
            hasPomodoroCard: false,
            hasAIStatusPill: false
        ) == LockScreenOverlayMetrics.baseStatusHeight)

        #expect(LockScreenOverlayMetrics.statusOverlayHeight(
            hasBluetoothBadges: true,
            hasPomodoroCard: false,
            hasAIStatusPill: false
        ) == 72)

        #expect(LockScreenOverlayMetrics.statusOverlayHeight(
            hasBluetoothBadges: false,
            hasPomodoroCard: true,
            hasAIStatusPill: false
        ) == 86)

        #expect(LockScreenOverlayMetrics.statusOverlayHeight(
            hasBluetoothBadges: true,
            hasPomodoroCard: true,
            hasAIStatusPill: true
        ) == 112)
    }

    @Test
    func settingsSearchRegistersNewLockScreenTogglesOnlyWhenEnabled() {
        let titles = ["锁屏番茄钟卡片", "锁屏 AI 任务状态", "锁屏蓝牙设备电量"]
        let disabled = FeatureSettings(lockScreenInfoEnabled: false)
        for title in titles {
            #expect(!SettingsSearchIndex.items(settings: disabled, displayCount: 1).contains { $0.title == title })
        }

        let enabled = FeatureSettings(lockScreenInfoEnabled: true)
        for title in titles {
            let match = SettingsSearchIndex.items(settings: enabled, displayCount: 1).first {
                $0.title == title && $0.section == .notifications
            }
            #expect(match != nil, "Missing search entry for \(title)")
            #expect(match?.anchor == .row(title))
        }
    }
}
