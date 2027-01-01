import Foundation
import ZislaCore
import ZislaKit

struct LockScreenPomodoroSummary: Equatable, Sendable {
    let mode: PomodoroMode
    let phase: PomodoroPhase
    let clockText: String
    let progress: Double

    static func make(
        enabled: Bool,
        engine: PomodoroEngine,
        at date: Date = Date()
    ) -> Self? {
        guard enabled, engine.phase != .idle else { return nil }
        return Self(
            mode: engine.mode,
            phase: engine.phase,
            clockText: PomodoroEngine.formatMMSS(at: date, engine: engine),
            progress: min(max(engine.progress(at: date), 0), 1)
        )
    }

    var symbolName: String {
        if phase == .paused { return "pause.circle.fill" }
        return mode == .focus ? "timer" : "cup.and.saucer.fill"
    }

    func accessibilityText(locale: Locale) -> String {
        let modeText = AppLocalization.string(mode.title, locale: locale)
        let phaseText = AppLocalization.string(phase == .paused ? "已暂停" : "进行中", locale: locale)
        return "\(modeText) · \(phaseText) · \(clockText)"
    }
}

/// Intentionally excludes task title, detail, failure reason, session URL, prompts, and answer bodies
/// so nothing sensitive can appear on the lock screen.
struct LockScreenAIStatusSummary: Equatable, Sendable {
    let provider: AIProvider
    let status: AIProgressStatus
    let count: Int

    static func make(
        enabled: Bool,
        aiProgressEnabled: Bool,
        tasks: [AIProgressTask]
    ) -> Self? {
        guard enabled, aiProgressEnabled else { return nil }
        let active = tasks.filter(\.status.isActive)
        guard let primary = active.sorted(by: { lhs, rhs in
            let leftRank = priority(lhs.status)
            let rightRank = priority(rhs.status)
            if leftRank != rightRank { return leftRank > rightRank }
            return lhs.updatedAt > rhs.updatedAt
        }).first else {
            return nil
        }
        return Self(
            provider: primary.provider,
            status: primary.status,
            count: active.count
        )
    }

    var statusTitleKey: String {
        switch status {
        case .queued: "等待运行"
        case .running: "正在运行"
        case .blocked: "等待操作"
        case .error: "遇到错误"
        case .succeeded: "已完成"
        case .failed: "执行失败"
        }
    }

    func labelText(locale: Locale) -> String {
        let statusText = AppLocalization.string(statusTitleKey, locale: locale)
        return AppLocalization.format("%@ · %ld", locale: locale, [statusText, count])
    }

    private static func priority(_ status: AIProgressStatus) -> Int {
        switch status {
        case .error: 4
        case .blocked: 3
        case .running: 2
        case .queued: 1
        case .succeeded, .failed: 0
        }
    }
}

struct LockScreenBluetoothBatteryBadge: Identifiable, Equatable, Sendable {
    static let maximumCount = 4

    let id: String
    let name: String
    let deviceType: NetworkBatteryDevice.DeviceType
    let symbolName: String
    let batteryPercentInt: Int
    let isCharging: Bool

    static func make(
        enabled: Bool,
        devices: [NetworkBatteryDevice],
        controlStatesByAddress: [String: BluetoothDeviceControlState] = [:],
        limit: Int = maximumCount
    ) -> [Self] {
        guard enabled, limit > 0 else { return [] }
        return devices
            .filter { device in
                guard device.source == .bluetooth else { return false }
                if let address = BluetoothAudioControlService.bluetoothAddress(fromIdentifier: device.identifier),
                   let controlState = controlStatesByAddress[address] {
                    return controlState.isConnected
                }
                return device.isConnected
            }
            .sorted {
                let nameOrder = $0.name.localizedStandardCompare($1.name)
                if nameOrder != .orderedSame { return nameOrder == .orderedAscending }
                return $0.identifier < $1.identifier
            }
            .prefix(limit)
            .map { device in
                Self(
                    id: device.identifier,
                    name: device.name,
                    deviceType: device.deviceType,
                    symbolName: device.deviceType.symbolName,
                    batteryPercentInt: device.batteryPercentInt,
                    isCharging: device.isCharging
                )
            }
    }
}

struct LockScreenBorderlessShadow: Equatable, Sendable {
    let opacity: Double
    let radius: CGFloat
    let yOffset: CGFloat

    static func style(reduceTransparency: Bool) -> Self {
        Self(
            opacity: reduceTransparency ? 0.72 : 0.45,
            radius: reduceTransparency ? 3.5 : 2.5,
            yOffset: 1
        )
    }
}

enum LockScreenOverlayMetrics {
    static let baseStatusHeight: CGFloat = 46
    static let bluetoothRowHeight: CGFloat = 26
    static let activityRowHeight: CGFloat = 40

    static func statusOverlayHeight(
        hasBluetoothBadges: Bool,
        hasPomodoroCard: Bool,
        hasAIStatusPill: Bool
    ) -> CGFloat {
        var height = baseStatusHeight
        if hasBluetoothBadges {
            height += bluetoothRowHeight
        }
        if hasPomodoroCard || hasAIStatusPill {
            height += activityRowHeight
        }
        return height
    }
}
