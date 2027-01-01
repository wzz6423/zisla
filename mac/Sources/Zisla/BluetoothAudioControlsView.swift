import AppKit
import SwiftUI
import ZislaCore
import ZislaKit

struct BluetoothAudioControlsView: View {
    let device: NetworkBatteryDevice
    @ObservedObject var controls: BluetoothAudioControlService
    @Environment(\.locale) private var locale

    var body: some View {
        if let state = controls.state(for: device) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    connectionButton(state)
                    if state.isConnected, !state.availableListeningModes.isEmpty {
                        listeningModeMenu(state)
                    }
                    if state.isBusy {
                        ProgressView()
                            .controlSize(.mini)
                    }
                }
                if let error = state.error {
                    HStack(spacing: 6) {
                        Text(AppLocalization.string(error.messageKey, locale: locale))
                            .font(.system(size: 8.5, weight: .medium))
                            .foregroundStyle(Color.zislaWarning)
                            .lineLimit(1)
                        if error == .permissionRequired {
                            Button {
                                NSWorkspace.shared.open(OnboardingPermissionID.bluetooth.settingsURL)
                            } label: {
                                Text(AppLocalization.string("打开系统设置", locale: locale))
                                    .font(.system(size: 8.5, weight: .semibold))
                                    .foregroundStyle(Color.accentColor)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .onAppear {
                controls.refreshDevice(device)
            }
            .onChange(of: device) { _, updated in
                controls.refreshDevice(updated)
            }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                controls.refreshDevice(device)
            }
            .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didWakeNotification)) { _ in
                controls.refreshDevice(device)
            }
            .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.sessionDidBecomeActiveNotification)) { _ in
                controls.refreshDevice(device)
            }
        }
    }

    static func connectionButtonTitleKey(for state: BluetoothDeviceControlState) -> String {
        switch state.activeOperation {
        case .connecting:
            "连接中"
        case .disconnecting:
            "断开中"
        case .changingListeningMode, nil:
            state.isConnected ? "断开" : "连接"
        }
    }

    private func connectionButton(_ state: BluetoothDeviceControlState) -> some View {
        let titleKey = Self.connectionButtonTitleKey(for: state)
        return Button {
            Task { await controls.toggleConnection(for: device) }
        } label: {
            Text(AppLocalization.string(titleKey, locale: locale))
                .font(.system(size: 9, weight: .semibold))
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(
                    Capsule(style: .continuous)
                        .fill(state.isConnected ? Color.primary.opacity(0.09) : Color.accentColor.opacity(0.18))
                )
        }
        .buttonStyle(.plain)
        .disabled(state.isBusy)
        .accessibilityLabel("\(device.name) \(AppLocalization.string(titleKey, locale: locale))")
    }

    private func listeningModeMenu(_ state: BluetoothDeviceControlState) -> some View {
        let currentMode = state.listeningMode ?? state.availableListeningModes[0]
        return Menu {
            ForEach(state.availableListeningModes, id: \.self) { mode in
                Button {
                    Task { await controls.setListeningMode(mode, for: device) }
                } label: {
                    Label(
                        AppLocalization.string(mode.titleKey, locale: locale),
                        systemImage: state.listeningMode == mode ? "checkmark" : mode.symbolName
                    )
                }
            }
        } label: {
            HStack(spacing: 3) {
                Image(systemName: currentMode.symbolName)
                    .font(.system(size: 8.5, weight: .semibold))
                Text(AppLocalization.string(currentMode.titleKey, locale: locale))
                    .font(.system(size: 9, weight: .medium))
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Capsule(style: .continuous).fill(Color.primary.opacity(0.09)))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .disabled(state.isBusy)
        .help(AppLocalization.string("聆听模式", locale: locale))
    }
}
