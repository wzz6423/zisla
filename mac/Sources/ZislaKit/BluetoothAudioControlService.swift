import CoreBluetooth
import Darwin
import Foundation

public enum AirPodsListeningMode: String, CaseIterable, Equatable, Sendable {
    case off
    case transparency
    case noiseCancellation
    case adaptive

    public var titleKey: String {
        switch self {
        case .off: "关闭"
        case .transparency: "通透模式"
        case .noiseCancellation: "降噪"
        case .adaptive: "自适应"
        }
    }

    public var symbolName: String {
        switch self {
        case .off: "ear"
        case .transparency: "waveform"
        case .noiseCancellation: "ear.badge.waveform"
        case .adaptive: "sparkles"
        }
    }

    init?(ioBluetoothRawValue value: UInt32) {
        switch value {
        case 1: self = .off
        case 2: self = .noiseCancellation
        case 3: self = .transparency
        case 4: self = .adaptive
        default: return nil
        }
    }

    var ioBluetoothRawValue: UInt32 {
        switch self {
        case .off: 1
        case .noiseCancellation: 2
        case .transparency: 3
        case .adaptive: 4
        }
    }
}

public enum BluetoothPermissionState: Equatable, Sendable {
    case authorized
    case denied
    case restricted
    case notDetermined

    public static func current() -> Self {
        switch CBManager.authorization {
        case .allowedAlways: .authorized
        case .denied: .denied
        case .restricted: .restricted
        case .notDetermined: .notDetermined
        @unknown default: .denied
        }
    }
}

public enum BluetoothControlError: Error, Equatable, Sendable {
    case permissionRequired
    case unavailable
    case timedOut
    case connectionFailed
    case disconnectFailed
    case listeningModeUnavailable
    case listeningModeSwitchFailed

    public var messageKey: String {
        switch self {
        case .permissionRequired: "需要蓝牙权限"
        case .unavailable: "无法访问蓝牙设备"
        case .timedOut: "蓝牙操作超时"
        case .connectionFailed: "连接失败"
        case .disconnectFailed: "断开失败"
        case .listeningModeUnavailable: "当前设备不支持聆听模式"
        case .listeningModeSwitchFailed: "切换聆听模式失败"
        }
    }
}

public enum BluetoothControlOperation: Equatable, Sendable {
    case connecting
    case disconnecting
    case changingListeningMode
}

public struct BluetoothDeviceControlState: Equatable, Sendable {
    public var isConnected: Bool
    public var activeOperation: BluetoothControlOperation?
    public var listeningMode: AirPodsListeningMode?
    public var availableListeningModes: [AirPodsListeningMode]
    public var error: BluetoothControlError?

    public var isBusy: Bool {
        activeOperation != nil
    }

    public init(
        isConnected: Bool,
        activeOperation: BluetoothControlOperation? = nil,
        listeningMode: AirPodsListeningMode? = nil,
        availableListeningModes: [AirPodsListeningMode] = [],
        error: BluetoothControlError? = nil
    ) {
        self.isConnected = isConnected
        self.activeOperation = activeOperation
        self.listeningMode = listeningMode
        self.availableListeningModes = availableListeningModes
        self.error = error
    }
}

public protocol BluetoothAudioTransport: Sendable {
    func isConnected(address: String) -> Bool?
    func connect(address: String) async -> Result<Void, BluetoothControlError>
    func disconnect(address: String) async -> Result<Void, BluetoothControlError>
    func listeningMode(address: String) -> AirPodsListeningMode?
    func availableListeningModes(address: String) -> [AirPodsListeningMode]
    func setListeningMode(_ mode: AirPodsListeningMode, address: String) async -> Result<Void, BluetoothControlError>
}

/// Loads `IOBluetoothDevice` and optional AirPods selectors dynamically at runtime
/// so builds remain clean on macOS 14+ and across Xcode 26.6 / 27.x SDKs.
public final class SystemBluetoothAudioTransport: BluetoothAudioTransport, @unchecked Sendable {
    private static let ioBluetoothPath = "/System/Library/Frameworks/IOBluetooth.framework/IOBluetooth"

    public init() {}

    public func isConnected(address: String) -> Bool? {
        guard let device = lookupDevice(address: address) else { return nil }
        let selector = NSSelectorFromString("isConnected")
        guard device.responds(to: selector) else { return nil }
        typealias Getter = @convention(c) (AnyObject, Selector) -> ObjCBool
        let implementation = device.method(for: selector)
        return unsafeBitCast(implementation, to: Getter.self)(device, selector).boolValue
    }

    public func connect(address: String) async -> Result<Void, BluetoothControlError> {
        await performConnectionSelector(address: address, selectorName: "openConnection", failure: .connectionFailed)
    }

    public func disconnect(address: String) async -> Result<Void, BluetoothControlError> {
        await performConnectionSelector(address: address, selectorName: "closeConnection", failure: .disconnectFailed)
    }

    public func listeningMode(address: String) -> AirPodsListeningMode? {
        guard let device = lookupDevice(address: address) else { return nil }
        let selector = NSSelectorFromString("listeningMode")
        guard device.responds(to: selector) else { return nil }
        typealias Getter = @convention(c) (AnyObject, Selector) -> UInt32
        let implementation = device.method(for: selector)
        let raw = unsafeBitCast(implementation, to: Getter.self)(device, selector)
        return AirPodsListeningMode(ioBluetoothRawValue: raw)
    }

    public func availableListeningModes(address: String) -> [AirPodsListeningMode] {
        guard let device = lookupDevice(address: address),
              device.responds(to: NSSelectorFromString("listeningMode")),
              device.responds(to: NSSelectorFromString("setListeningMode:"))
        else {
            return []
        }
        let current = listeningMode(address: address)
        var modes: [AirPodsListeningMode] = [.noiseCancellation, .transparency, .off]
        let configsSelector = NSSelectorFromString("listeningModeConfigs")
        if device.responds(to: configsSelector) {
            typealias Getter = @convention(c) (AnyObject, Selector) -> UInt32
            let implementation = device.method(for: configsSelector)
            let mask = unsafeBitCast(implementation, to: Getter.self)(device, configsSelector)
            if (mask & (1 << 3)) != 0 || current == .adaptive {
                modes.insert(.adaptive, at: 1)
            }
        } else if current == .adaptive {
            modes.insert(.adaptive, at: 1)
        }
        return modes
    }

    public func setListeningMode(
        _ mode: AirPodsListeningMode,
        address: String
    ) async -> Result<Void, BluetoothControlError> {
        await Task.detached(priority: .userInitiated) { [weak self] in
            guard let self, let device = self.lookupDevice(address: address) else {
                return .failure(.listeningModeUnavailable)
            }
            let selector = NSSelectorFromString("setListeningMode:")
            guard device.responds(to: selector) else {
                return .failure(.listeningModeUnavailable)
            }
            typealias Setter = @convention(c) (AnyObject, Selector, UInt32) -> Void
            let implementation = device.method(for: selector)
            unsafeBitCast(implementation, to: Setter.self)(device, selector, mode.ioBluetoothRawValue)
            return .success(())
        }.value
    }

    private func performConnectionSelector(
        address: String,
        selectorName: String,
        failure: BluetoothControlError
    ) async -> Result<Void, BluetoothControlError> {
        await Task.detached(priority: .userInitiated) { [weak self] in
            guard let self, let device = self.lookupDevice(address: address) else {
                return .failure(.unavailable)
            }
            let selector = NSSelectorFromString(selectorName)
            guard device.responds(to: selector) else {
                return .failure(.unavailable)
            }
            typealias Action = @convention(c) (AnyObject, Selector) -> Int32
            let implementation = device.method(for: selector)
            let status = unsafeBitCast(implementation, to: Action.self)(device, selector)
            return status == 0 ? .success(()) : .failure(failure)
        }.value
    }

    private func lookupDevice(address: String) -> NSObject? {
        guard dlopen(Self.ioBluetoothPath, RTLD_LAZY | RTLD_LOCAL) != nil,
              let deviceClass = NSClassFromString("IOBluetoothDevice") as? NSObject.Type
        else {
            return nil
        }
        let selector = NSSelectorFromString("deviceWithAddressString:")
        guard deviceClass.responds(to: selector) else { return nil }
        typealias Factory = @convention(c) (AnyClass, Selector, NSString) -> Unmanaged<NSObject>?
        let implementation = deviceClass.method(for: selector)
        let factory = unsafeBitCast(implementation, to: Factory.self)
        return factory(deviceClass, selector, address as NSString)?.takeUnretainedValue()
    }
}

/// On-demand connect/disconnect and AirPods listening-mode controller.
/// Never starts background polling and never requests Bluetooth permission automatically.
@MainActor
public final class BluetoothAudioControlService: ObservableObject {
    @Published public private(set) var statesByAddress: [String: BluetoothDeviceControlState] = [:]

    private let transport: BluetoothAudioTransport
    private let authorizationStatus: () -> BluetoothPermissionState
    private let operationTimeout: Duration
    private var operationGenerations: [String: UInt64] = [:]

    public init(
        transport: BluetoothAudioTransport = SystemBluetoothAudioTransport(),
        authorizationStatus: @escaping () -> BluetoothPermissionState = BluetoothPermissionState.current,
        operationTimeout: Duration = .seconds(10)
    ) {
        self.transport = transport
        self.authorizationStatus = authorizationStatus
        self.operationTimeout = operationTimeout
    }

    public nonisolated static func isAudioDevice(_ device: NetworkBatteryDevice) -> Bool {
        device.source == .bluetooth && (device.deviceType == .airPods || device.deviceType == .headphones)
    }

    public nonisolated static func bluetoothAddress(fromIdentifier identifier: String) -> String? {
        let prefixes = ["bluetooth:", "ble:", "apple-headphone:"]
        guard let prefix = prefixes.first(where: { identifier.hasPrefix($0) }) else { return nil }
        let hex = identifier.dropFirst(prefix.count).lowercased()
        guard hex.count == 12, hex.allSatisfy(\.isHexDigit) else { return nil }
        let chars = Array(hex)
        return stride(from: 0, to: 12, by: 2)
            .map { String(chars[$0..<($0 + 2)]) }
            .joined(separator: "-")
    }

    public func state(for device: NetworkBatteryDevice) -> BluetoothDeviceControlState? {
        guard Self.isAudioDevice(device),
              let address = Self.bluetoothAddress(fromIdentifier: device.identifier)
        else {
            return nil
        }
        return statesByAddress[address] ?? BluetoothDeviceControlState(isConnected: device.isConnected)
    }

    /// Reads connection and listening-mode state only when Bluetooth permission is already granted.
    public func refreshDevice(_ device: NetworkBatteryDevice) {
        guard Self.isAudioDevice(device),
              let address = Self.bluetoothAddress(fromIdentifier: device.identifier),
              authorizationStatus() == .authorized
        else {
            return
        }
        var current = statesByAddress[address] ?? BluetoothDeviceControlState(isConnected: device.isConnected)
        if current.error == .permissionRequired {
            current.error = nil
        }
        if let connected = transport.isConnected(address: address) {
            current.isConnected = connected
        }
        if current.isConnected {
            current.availableListeningModes = transport.availableListeningModes(address: address)
            current.listeningMode = current.availableListeningModes.isEmpty
                ? nil
                : transport.listeningMode(address: address)
        } else {
            current.availableListeningModes = []
            current.listeningMode = nil
        }
        statesByAddress[address] = current
    }

    public func refreshDevices(_ devices: [NetworkBatteryDevice]) {
        for device in devices {
            refreshDevice(device)
        }
    }

    public func toggleConnection(for device: NetworkBatteryDevice) async {
        guard Self.isAudioDevice(device),
              let address = Self.bluetoothAddress(fromIdentifier: device.identifier)
        else {
            return
        }
        guard authorizationStatus() == .authorized else {
            recordPermissionRequired(for: address, defaultConnected: device.isConnected)
            return
        }
        let connected = transport.isConnected(address: address)
            ?? statesByAddress[address]?.isConnected
            ?? device.isConnected
        if var existing = statesByAddress[address], existing.isConnected != connected {
            applyConnectionState(connected, address: address, to: &existing)
            statesByAddress[address] = existing
        }
        if connected {
            await disconnect(address: address)
        } else {
            await connect(address: address)
        }
    }

    public func connect(address: String) async {
        await runConnectionOperation(address: address, targetConnected: true)
    }

    public func disconnect(address: String) async {
        await runConnectionOperation(address: address, targetConnected: false)
    }

    public func setListeningMode(_ mode: AirPodsListeningMode, for device: NetworkBatteryDevice) async {
        guard Self.isAudioDevice(device),
              let address = Self.bluetoothAddress(fromIdentifier: device.identifier)
        else {
            return
        }
        await setListeningMode(mode, address: address)
    }

    public func setListeningMode(_ mode: AirPodsListeningMode, address: String) async {
        guard authorizationStatus() == .authorized else {
            recordPermissionRequired(for: address, defaultConnected: false)
            return
        }
        var current = statesByAddress[address] ?? BluetoothDeviceControlState(isConnected: false)
        guard current.isConnected, current.availableListeningModes.contains(mode) else {
            current.error = .listeningModeUnavailable
            statesByAddress[address] = current
            return
        }
        let generation = beginOperation(for: address, operation: .changingListeningMode, state: &current)
        let result = await runWithTimeout(
            { [transport] in
                await transport.setListeningMode(mode, address: address)
            },
            onLateCompletion: { [weak self] lateResult in
                self?.reconcileLateListeningModeCompletion(
                    address: address,
                    generation: generation,
                    targetMode: mode,
                    result: lateResult
                )
            }
        )
        guard operationGenerations[address] == generation else { return }
        var updated = statesByAddress[address] ?? current
        updated.activeOperation = nil
        switch result {
        case .success:
            updated.listeningMode = mode
            updated.error = nil
        case .failure(let error):
            updated.error = error == .timedOut ? .timedOut : .listeningModeSwitchFailed
        }
        statesByAddress[address] = updated
    }

    private func runConnectionOperation(address: String, targetConnected: Bool) async {
        guard authorizationStatus() == .authorized else {
            recordPermissionRequired(for: address, defaultConnected: !targetConnected)
            return
        }
        var current = statesByAddress[address] ?? BluetoothDeviceControlState(isConnected: !targetConnected)
        let generation = beginOperation(
            for: address,
            operation: targetConnected ? .connecting : .disconnecting,
            state: &current
        )
        let result = await runWithTimeout(
            { [transport] in
                targetConnected
                    ? await transport.connect(address: address)
                    : await transport.disconnect(address: address)
            },
            onLateCompletion: { [weak self] lateResult in
                self?.reconcileLateConnectionCompletion(
                    address: address,
                    generation: generation,
                    targetConnected: targetConnected,
                    result: lateResult
                )
            }
        )
        guard operationGenerations[address] == generation else { return }
        var updated = statesByAddress[address] ?? current
        updated.activeOperation = nil
        switch result {
        case .success:
            applyConnectionState(
                transport.isConnected(address: address) ?? targetConnected,
                address: address,
                to: &updated
            )
            updated.error = nil
        case .failure(let error):
            updated.error = error
        }
        statesByAddress[address] = updated
    }

    private func reconcileLateListeningModeCompletion(
        address: String,
        generation: UInt64,
        targetMode: AirPodsListeningMode,
        result: Result<Void, BluetoothControlError>
    ) {
        guard operationGenerations[address] == generation else { return }
        var updated = statesByAddress[address] ?? BluetoothDeviceControlState(isConnected: true)
        updated.activeOperation = nil
        let modes = transport.availableListeningModes(address: address)
        updated.availableListeningModes = modes
        switch result {
        case .success:
            updated.listeningMode = modes.isEmpty
                ? nil
                : (transport.listeningMode(address: address) ?? targetMode)
            if updated.error == .timedOut {
                updated.error = nil
            }
        case .failure:
            updated.listeningMode = modes.isEmpty ? nil : transport.listeningMode(address: address)
        }
        statesByAddress[address] = updated
    }

    private func reconcileLateConnectionCompletion(
        address: String,
        generation: UInt64,
        targetConnected: Bool,
        result: Result<Void, BluetoothControlError>
    ) {
        guard operationGenerations[address] == generation else {
            if statesByAddress[address]?.isBusy != true,
               let physicalConnected = transport.isConnected(address: address) {
                var updated = statesByAddress[address] ?? BluetoothDeviceControlState(isConnected: physicalConnected)
                applyConnectionState(physicalConnected, address: address, to: &updated)
                statesByAddress[address] = updated
            }
            return
        }
        var updated = statesByAddress[address] ?? BluetoothDeviceControlState(isConnected: !targetConnected)
        updated.activeOperation = nil
        switch result {
        case .success:
            applyConnectionState(
                transport.isConnected(address: address) ?? targetConnected,
                address: address,
                to: &updated
            )
            updated.error = nil
        case .failure:
            if let physicalConnected = transport.isConnected(address: address) {
                applyConnectionState(physicalConnected, address: address, to: &updated)
            }
        }
        statesByAddress[address] = updated
    }

    private func applyConnectionState(
        _ connected: Bool,
        address: String,
        to state: inout BluetoothDeviceControlState
    ) {
        state.isConnected = connected
        if connected {
            state.availableListeningModes = transport.availableListeningModes(address: address)
            state.listeningMode = state.availableListeningModes.isEmpty
                ? nil
                : transport.listeningMode(address: address)
        } else {
            state.availableListeningModes = []
            state.listeningMode = nil
        }
    }

    private func recordPermissionRequired(for address: String, defaultConnected: Bool) {
        var current = statesByAddress[address] ?? BluetoothDeviceControlState(isConnected: defaultConnected)
        current.activeOperation = nil
        current.error = .permissionRequired
        statesByAddress[address] = current
    }

    private func beginOperation(
        for address: String,
        operation: BluetoothControlOperation,
        state: inout BluetoothDeviceControlState
    ) -> UInt64 {
        let next = (operationGenerations[address] ?? 0) &+ 1
        operationGenerations[address] = next
        state.activeOperation = operation
        state.error = nil
        statesByAddress[address] = state
        return next
    }

    private func runWithTimeout(
        _ operation: @escaping @Sendable () async -> Result<Void, BluetoothControlError>,
        onLateCompletion: (@MainActor @Sendable (Result<Void, BluetoothControlError>) -> Void)? = nil
    ) async -> Result<Void, BluetoothControlError> {
        let timeout = operationTimeout
        return await withCheckedContinuation { continuation in
            let gate = TimeoutResumeGate(continuation: continuation)
            let timeoutTask = Task {
                do {
                    try await Task.sleep(for: timeout)
                    gate.resume(.failure(.timedOut))
                } catch {
                    // Operation completed and cancelled the timeout task.
                }
            }
            Task {
                let result = await operation()
                timeoutTask.cancel()
                if !gate.resume(result), let onLateCompletion {
                    await MainActor.run {
                        onLateCompletion(result)
                    }
                }
            }
        }
    }
}

private final class TimeoutResumeGate: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<Result<Void, BluetoothControlError>, Never>?

    init(continuation: CheckedContinuation<Result<Void, BluetoothControlError>, Never>) {
        self.continuation = continuation
    }

    @discardableResult
    func resume(_ value: Result<Void, BluetoothControlError>) -> Bool {
        lock.lock()
        let pending = continuation
        continuation = nil
        lock.unlock()
        guard let pending else { return false }
        pending.resume(returning: value)
        return true
    }
}
