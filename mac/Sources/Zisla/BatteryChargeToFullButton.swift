import SwiftUI
import ZislaCore
import ZislaKit

struct BatteryChargeToFullButton: View {
    @ObservedObject var batteryMonitor: BatteryMonitor
    let onTransientMessage: (String) -> Void
    @StateObject private var controller: BatteryChargingController
    @Environment(\.locale) private var locale
    private let debugShowsButton: Bool

    init(
        batteryMonitor: BatteryMonitor,
        onTransientMessage: @escaping (String) -> Void,
        environment: [String: String] = ProcessInfo.processInfo.environment,
        isDebugBuild: Bool = LegacyAppDataMigration.isDebugBuild,
        controller: BatteryChargingController? = nil
    ) {
        self.batteryMonitor = batteryMonitor
        self.onTransientMessage = onTransientMessage
        _controller = StateObject(wrappedValue: controller ?? BatteryChargingController())
        debugShowsButton = isDebugBuild && environment["ZISLA_DEBUG_SHOW_CHARGE_TO_FULL"] == "1"
    }

    var body: some View {
        HStack(spacing: 0) {
            if debugShowsButton || controller.canChargeToFull || controller.canRetry || controller.isRequesting {
                Self.chargeButton(isRequesting: controller.isRequesting, locale: locale) {
                    Task {
                        await controller.chargeToFull(recheckEligibility: debugShowsButton) { batteryMonitor.snapshot }
                        if controller.requestFailed {
                            onTransientMessage(BatteryLocalization.string("无法立即充至100%，请重试。", locale: locale))
                        }
                        batteryMonitor.refresh()
                    }
                }
            }
        }
        .task(id: batteryMonitor.snapshot) {
            await controller.refresh(for: batteryMonitor.snapshot)
        }
    }

    static func chargeButton(
        isRequesting: Bool,
        locale: Locale,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Text(BatteryLocalization.string("立即充至100%", locale: locale))
                .font(.system(size: 10, weight: .medium))
                .fitsSingleLine()
                .foregroundStyle(Color.white)
                .padding(.horizontal, 8)
                .padding(.vertical, 2)
                .background {
                    ControlGlassBackground(cornerRadius: 5, selected: true)
                }
        }
        .buttonStyle(.plain)
        .keepsIntrinsicWidth()
        .disabled(isRequesting)
    }
}
