import Foundation
import Testing
@testable import ZislaKit

struct BluetoothAudioControlTests {
    @Test
    func extractsFormattedAddressOnlyFromBluetoothIdentifiers() {
        #expect(BluetoothAudioControlService.bluetoothAddress(fromIdentifier: "bluetooth:aabbccddeeff") == "aa-bb-cc-dd-ee-ff")
        #expect(BluetoothAudioControlService.bluetoothAddress(fromIdentifier: "ble:112233AABBCC") == "11-22-33-aa-bb-cc")
        #expect(BluetoothAudioControlService.bluetoothAddress(fromIdentifier: "apple-headphone:001122334455") == "00-11-22-33-44-55")
        #expect(BluetoothAudioControlService.bluetoothAddress(fromIdentifier: "idevice:aabbccddeeff") == nil)
        #expect(BluetoothAudioControlService.bluetoothAddress(fromIdentifier: "bluetooth:notanaddress") == nil)
        #expect(BluetoothAudioControlService.bluetoothAddress(fromIdentifier: "bluetooth:aabbcc") == nil)
    }

    @Test @MainActor
    func deniesOperationsWithoutCallingTransportWhenPermissionMissing() async {
        let transport = MockBluetoothAudioTransport()
        for permission in [BluetoothPermissionState.notDetermined, .denied, .restricted] {
            let service = BluetoothAudioControlService(
                transport: transport,
                authorizationStatus: { permission }
            )
            let device = Self.airPodsDevice()
            service.refreshDevice(device)
            await service.toggleConnection(for: device)
            await service.setListeningMode(.noiseCancellation, for: device)

            #expect(service.state(for: device)?.error == .permissionRequired)
            #expect(await transport.recordedActions.isEmpty)
        }
    }

    @Test @MainActor
    func connectsDisconnectsAndUpdatesListeningModeState() async {
        let transport = MockBluetoothAudioTransport(
            connected: true,
            currentListeningMode: .noiseCancellation,
            supportedModes: [.noiseCancellation, .adaptive, .transparency, .off]
        )
        let service = BluetoothAudioControlService(
            transport: transport,
            authorizationStatus: { .authorized }
        )
        let device = Self.airPodsDevice()

        service.refreshDevice(device)
        #expect(service.state(for: device)?.isConnected == true)
        #expect(service.state(for: device)?.listeningMode == .noiseCancellation)
        #expect(service.state(for: device)?.availableListeningModes.count == 4)

        await service.setListeningMode(.adaptive, for: device)
        #expect(service.state(for: device)?.listeningMode == .adaptive)
        #expect(service.state(for: device)?.error == nil)

        await service.toggleConnection(for: device)
        #expect(service.state(for: device)?.isConnected == false)
        #expect(service.state(for: device)?.listeningMode == nil)
        #expect(service.state(for: device)?.availableListeningModes.isEmpty == true)

        await service.toggleConnection(for: device)
        #expect(service.state(for: device)?.isConnected == true)
        #expect(service.state(for: device)?.error == nil)
    }

    @Test @MainActor
    func timesOutAndReconcilesStateWhenLateCompletionFinishes() async {
        let gate = BlockingBluetoothTransport(connected: true)
        let service = BluetoothAudioControlService(
            transport: gate,
            authorizationStatus: { .authorized },
            operationTimeout: .milliseconds(30)
        )
        let device = Self.airPodsDevice()

        await service.toggleConnection(for: device)
        #expect(service.state(for: device)?.error == .timedOut)
        #expect(service.state(for: device)?.isBusy == false)
        #expect(service.state(for: device)?.isConnected == true)

        gate.setConnected(false)
        await gate.releaseAll(with: .success(()))
        for _ in 0..<50 where service.state(for: device)?.isConnected == true {
            try? await Task.sleep(for: .milliseconds(10))
        }
        #expect(service.state(for: device)?.isConnected == false)
        #expect(service.state(for: device)?.error == nil)
        #expect(service.state(for: device)?.isBusy == false)
    }

    @Test @MainActor
    func toggleConnectionReadsLiveTransportStateBeforeChoosingAction() async {
        let transport = MockBluetoothAudioTransport(
            connected: true,
            currentListeningMode: .noiseCancellation,
            supportedModes: [.noiseCancellation, .off],
            connectResult: .failure(.connectionFailed)
        )
        let service = BluetoothAudioControlService(
            transport: transport,
            authorizationStatus: { .authorized }
        )
        let device = Self.airPodsDevice()

        // Cache connected state, then disconnect externally before tapping the button.
        service.refreshDevice(device)
        #expect(service.state(for: device)?.isConnected == true)
        #expect(service.state(for: device)?.availableListeningModes == [.noiseCancellation, .off])

        transport.connected = false
        await service.toggleConnection(for: device)
        #expect(await transport.recordedActions == ["connect:aa-bb-cc-dd-ee-ff"])
        #expect(service.state(for: device)?.isConnected == false)
        #expect(service.state(for: device)?.availableListeningModes.isEmpty == true)
        #expect(service.state(for: device)?.error == .connectionFailed)

        // When external reconnect occurs, refreshDevices picks up the live state without polling.
        transport.connected = true
        service.refreshDevices([device])
        #expect(service.state(for: device)?.isConnected == true)
    }

    @Test @MainActor
    func authorizedRefreshClearsPermissionRequiredWhilePreservingOperationFailures() async {
        var permission: BluetoothPermissionState = .denied
        let transport = MockBluetoothAudioTransport(
            connected: true,
            currentListeningMode: .off,
            supportedModes: [.noiseCancellation, .off],
            disconnectResult: .failure(.disconnectFailed)
        )
        let service = BluetoothAudioControlService(
            transport: transport,
            authorizationStatus: { permission }
        )
        let device = Self.airPodsDevice()

        await service.toggleConnection(for: device)
        #expect(service.state(for: device)?.error == .permissionRequired)

        permission = .authorized
        service.refreshDevice(device)
        #expect(service.state(for: device)?.error == nil)
        #expect(service.state(for: device)?.isConnected == true)

        await service.toggleConnection(for: device)
        #expect(service.state(for: device)?.error == .disconnectFailed)

        service.refreshDevice(device)
        #expect(service.state(for: device)?.error == .disconnectFailed)
    }

    @Test @MainActor
    func lateListeningModeCompletionReconcilesAfterTimeoutAndIgnoresSuperseded() async {
        let gate = BlockingBluetoothTransport(
            connected: true,
            listeningMode: .noiseCancellation,
            supportedModes: [.noiseCancellation, .adaptive, .transparency, .off]
        )
        let service = BluetoothAudioControlService(
            transport: gate,
            authorizationStatus: { .authorized },
            operationTimeout: .milliseconds(150)
        )
        let device = Self.airPodsDevice()
        service.refreshDevice(device)

        await service.setListeningMode(.adaptive, for: device)
        #expect(service.state(for: device)?.error == .timedOut)
        #expect(service.state(for: device)?.listeningMode == .noiseCancellation)
        #expect(service.state(for: device)?.isBusy == false)

        gate.setListeningMode(.adaptive)
        await gate.releaseFirst(with: .success(()))
        for _ in 0..<50 where service.state(for: device)?.listeningMode != .adaptive {
            try? await Task.sleep(for: .milliseconds(10))
        }
        #expect(service.state(for: device)?.listeningMode == .adaptive)
        #expect(service.state(for: device)?.error == nil)

        // Start a timed-out change to `.off`, supersede with `.transparency`, then finish the stale `.off` late.
        await service.setListeningMode(.off, for: device)
        #expect(service.state(for: device)?.error == .timedOut)

        let secondTask = Task { await service.setListeningMode(.transparency, for: device) }
        while await gate.pendingCount < 2 {
            await Task.yield()
        }
        #expect(service.state(for: device)?.activeOperation == .changingListeningMode)
        gate.setListeningMode(.transparency)
        await gate.releaseLast(with: .success(()))
        await secondTask.value
        #expect(service.state(for: device)?.listeningMode == .transparency)
        #expect(service.state(for: device)?.error == nil)

        gate.setListeningMode(.off)
        await gate.releaseFirst(with: .success(()))
        try? await Task.sleep(for: .milliseconds(30))
        #expect(service.state(for: device)?.listeningMode == .transparency)
        #expect(service.state(for: device)?.error == nil)

        // Late failure keeps `.timedOut` while reconciling to the live mode reported by transport.
        gate.setListeningMode(.transparency)
        await service.setListeningMode(.adaptive, for: device)
        #expect(service.state(for: device)?.error == .timedOut)
        gate.setListeningMode(.off)
        await gate.releaseFirst(with: .failure(.listeningModeSwitchFailed))
        for _ in 0..<50 where service.state(for: device)?.listeningMode != .off {
            try? await Task.sleep(for: .milliseconds(10))
        }
        #expect(service.state(for: device)?.listeningMode == .off)
        #expect(service.state(for: device)?.error == .timedOut)
    }

    @Test @MainActor
    func supersededLateDisconnectReconcilesPhysicalStateOnlyWhenNotBusy() async {
        let gate = BlockingBluetoothTransport(
            connected: true,
            listeningMode: .noiseCancellation,
            supportedModes: [.noiseCancellation, .off]
        )
        let service = BluetoothAudioControlService(
            transport: gate,
            authorizationStatus: { .authorized },
            operationTimeout: .milliseconds(150)
        )
        let device = Self.airPodsDevice()
        service.refreshDevice(device)

        // Op 1: disconnect times out.
        await service.toggleConnection(for: device)
        #expect(service.state(for: device)?.error == .timedOut)

        // Op 2: listening-mode change starts and fails (newer generation, now idle with an error).
        let modeTask = Task { await service.setListeningMode(.off, for: device) }
        while await gate.pendingCount < 2 {
            await Task.yield()
        }
        await gate.releaseLast(with: .failure(.listeningModeSwitchFailed))
        await modeTask.value
        #expect(service.state(for: device)?.isBusy == false)
        #expect(service.state(for: device)?.error == .listeningModeSwitchFailed)
        #expect(service.state(for: device)?.isConnected == true)

        // Op 1 finally disconnects the hardware late; state must reconcile connection while preserving Op 2's error.
        gate.setConnected(false)
        await gate.releaseFirst(with: .success(()))
        for _ in 0..<50 where service.state(for: device)?.isConnected == true {
            try? await Task.sleep(for: .milliseconds(10))
        }
        #expect(service.state(for: device)?.isConnected == false)
        #expect(service.state(for: device)?.availableListeningModes.isEmpty == true)
        #expect(service.state(for: device)?.listeningMode == nil)
        #expect(service.state(for: device)?.isBusy == false)
        #expect(service.state(for: device)?.error == .listeningModeSwitchFailed)

        // Second check: when a newer operation IS busy, a superseded late completion leaves state untouched.
        gate.setConnected(true)
        service.refreshDevice(device)
        await service.toggleConnection(for: device)
        #expect(service.state(for: device)?.error == .timedOut)

        let activeConnectTask = Task { await service.connect(address: "aa-bb-cc-dd-ee-ff") }
        while await gate.pendingCount < 2 {
            await Task.yield()
        }
        #expect(service.state(for: device)?.activeOperation == .connecting)

        gate.setConnected(false)
        await gate.releaseFirst(with: .success(()))
        try? await Task.sleep(for: .milliseconds(30))
        #expect(service.state(for: device)?.activeOperation == .connecting)
        #expect(service.state(for: device)?.isConnected == true)

        gate.setConnected(true)
        await gate.releaseLast(with: .success(()))
        await activeConnectTask.value
        #expect(service.state(for: device)?.isBusy == false)
        #expect(service.state(for: device)?.isConnected == true)
    }

    @Test @MainActor
    func tracksDistinctActiveOperationKindsWhileBusy() async {
        let gate = BlockingBluetoothTransport(
            connected: true,
            listeningMode: .noiseCancellation,
            supportedModes: [.noiseCancellation, .off]
        )
        let service = BluetoothAudioControlService(
            transport: gate,
            authorizationStatus: { .authorized },
            operationTimeout: .seconds(5)
        )
        let device = Self.airPodsDevice()
        service.refreshDevice(device)

        let modeTask = Task { await service.setListeningMode(.off, for: device) }
        while await gate.pendingCount < 1 {
            await Task.yield()
        }
        #expect(service.state(for: device)?.activeOperation == .changingListeningMode)
        #expect(service.state(for: device)?.isBusy == true)
        await gate.releaseAll(with: .success(()))
        await modeTask.value
        #expect(service.state(for: device)?.activeOperation == nil)

        let disconnectTask = Task { await service.disconnect(address: "aa-bb-cc-dd-ee-ff") }
        while await gate.pendingCount < 1 {
            await Task.yield()
        }
        #expect(service.state(for: device)?.activeOperation == .disconnecting)
        gate.setConnected(false)
        await gate.releaseAll(with: .success(()))
        await disconnectTask.value
        #expect(service.state(for: device)?.activeOperation == nil)

        let connectTask = Task { await service.connect(address: "aa-bb-cc-dd-ee-ff") }
        while await gate.pendingCount < 1 {
            await Task.yield()
        }
        #expect(service.state(for: device)?.activeOperation == .connecting)
        gate.setConnected(true)
        await gate.releaseAll(with: .success(()))
        await connectTask.value
        #expect(service.state(for: device)?.activeOperation == nil)
    }

    @Test @MainActor
    func omitsListeningModeWhenUnsupportedAndSurfacesSwitchFailure() async {
        let unavailableTransport = MockBluetoothAudioTransport(
            connected: true,
            currentListeningMode: nil,
            supportedModes: []
        )
        let service = BluetoothAudioControlService(
            transport: unavailableTransport,
            authorizationStatus: { .authorized }
        )
        let device = Self.airPodsDevice()
        service.refreshDevice(device)
        #expect(service.state(for: device)?.listeningMode == nil)
        #expect(service.state(for: device)?.availableListeningModes.isEmpty == true)

        let failingTransport = MockBluetoothAudioTransport(
            connected: true,
            currentListeningMode: .off,
            supportedModes: [.noiseCancellation, .off],
            setModeResult: .failure(.listeningModeSwitchFailed),
            disconnectResult: .failure(.disconnectFailed)
        )
        let failingService = BluetoothAudioControlService(
            transport: failingTransport,
            authorizationStatus: { .authorized }
        )
        failingService.refreshDevice(device)
        await failingService.setListeningMode(.noiseCancellation, for: device)
        #expect(failingService.state(for: device)?.error == .listeningModeSwitchFailed)
        #expect(failingService.state(for: device)?.listeningMode == .off)

        await failingService.toggleConnection(for: device)
        #expect(failingService.state(for: device)?.error == .disconnectFailed)
        #expect(failingService.state(for: device)?.isConnected == true)
    }

    @Test
    func batteryPollingCadenceRemainsThreeMinutes() {
        #expect(NetworkBatteryMonitor.refreshInterval == .seconds(180))
    }

    @Test @MainActor
    func disconnectedDeviceDefaultsToDisconnectedStateBeforeAndAfterRefresh() async {
        let transport = NilStatusBluetoothTransport()
        let service = BluetoothAudioControlService(
            transport: transport,
            authorizationStatus: { .authorized }
        )
        let disconnected = Self.airPodsDevice(isConnected: false)

        #expect(service.state(for: disconnected)?.isConnected == false)
        service.refreshDevice(disconnected)
        #expect(service.state(for: disconnected)?.isConnected == false)

        await service.setListeningMode(.noiseCancellation, for: disconnected)
        #expect(service.state(for: disconnected)?.isConnected == false)
        #expect(service.state(for: disconnected)?.error == .listeningModeUnavailable)

        let unauthorizedService = BluetoothAudioControlService(
            transport: transport,
            authorizationStatus: { .denied }
        )
        await unauthorizedService.toggleConnection(for: disconnected)
        #expect(unauthorizedService.state(for: disconnected)?.isConnected == false)
        #expect(unauthorizedService.state(for: disconnected)?.error == .permissionRequired)
    }

    private static func airPodsDevice(isConnected: Bool = true) -> NetworkBatteryDevice {
        NetworkBatteryDevice(
            identifier: "bluetooth:aabbccddeeff",
            name: "AirPods Pro",
            deviceType: .airPods,
            batteryLevel: 0.8,
            isCharging: false,
            source: .bluetooth,
            isConnected: isConnected
        )
    }
}

private struct NilStatusBluetoothTransport: BluetoothAudioTransport {
    func isConnected(address _: String) -> Bool? { nil }
    func connect(address _: String) async -> Result<Void, BluetoothControlError> { .failure(.unavailable) }
    func disconnect(address _: String) async -> Result<Void, BluetoothControlError> { .failure(.unavailable) }
    func listeningMode(address _: String) -> AirPodsListeningMode? { nil }
    func availableListeningModes(address _: String) -> [AirPodsListeningMode] { [] }
    func setListeningMode(_: AirPodsListeningMode, address _: String) async -> Result<Void, BluetoothControlError> {
        .failure(.listeningModeUnavailable)
    }
}

private actor MockBluetoothAudioTransport: BluetoothAudioTransport {
    nonisolated(unsafe) var connected: Bool
    nonisolated(unsafe) var currentListeningMode: AirPodsListeningMode?
    nonisolated let supportedModes: [AirPodsListeningMode]
    nonisolated let setModeResult: Result<Void, BluetoothControlError>
    nonisolated let connectResult: Result<Void, BluetoothControlError>
    nonisolated let disconnectResult: Result<Void, BluetoothControlError>
    var recordedActions: [String] = []

    init(
        connected: Bool = true,
        currentListeningMode: AirPodsListeningMode? = nil,
        supportedModes: [AirPodsListeningMode] = [],
        setModeResult: Result<Void, BluetoothControlError> = .success(()),
        connectResult: Result<Void, BluetoothControlError> = .success(()),
        disconnectResult: Result<Void, BluetoothControlError> = .success(())
    ) {
        self.connected = connected
        self.currentListeningMode = currentListeningMode
        self.supportedModes = supportedModes
        self.setModeResult = setModeResult
        self.connectResult = connectResult
        self.disconnectResult = disconnectResult
    }

    nonisolated func isConnected(address _: String) -> Bool? {
        connected
    }

    func connect(address: String) async -> Result<Void, BluetoothControlError> {
        recordedActions.append("connect:\(address)")
        if case .success = connectResult { connected = true }
        return connectResult
    }

    func disconnect(address: String) async -> Result<Void, BluetoothControlError> {
        recordedActions.append("disconnect:\(address)")
        if case .success = disconnectResult { connected = false }
        return disconnectResult
    }

    nonisolated func listeningMode(address _: String) -> AirPodsListeningMode? {
        currentListeningMode
    }

    nonisolated func availableListeningModes(address _: String) -> [AirPodsListeningMode] {
        supportedModes
    }

    func setListeningMode(_ mode: AirPodsListeningMode, address: String) async -> Result<Void, BluetoothControlError> {
        recordedActions.append("mode:\(mode.rawValue):\(address)")
        if case .success = setModeResult { currentListeningMode = mode }
        return setModeResult
    }
}

private actor BlockingBluetoothTransport: BluetoothAudioTransport {
    private var continuations: [CheckedContinuation<Result<Void, BluetoothControlError>, Never>] = []
    private nonisolated(unsafe) var connected: Bool
    private nonisolated(unsafe) var currentListeningMode: AirPodsListeningMode?
    private nonisolated let supportedModes: [AirPodsListeningMode]

    init(
        connected: Bool = true,
        listeningMode: AirPodsListeningMode? = nil,
        supportedModes: [AirPodsListeningMode] = []
    ) {
        self.connected = connected
        currentListeningMode = listeningMode
        self.supportedModes = supportedModes
    }

    nonisolated func setConnected(_ value: Bool) {
        connected = value
    }

    nonisolated func setListeningMode(_ value: AirPodsListeningMode?) {
        currentListeningMode = value
    }

    nonisolated func isConnected(address _: String) -> Bool? { connected }
    nonisolated func listeningMode(address _: String) -> AirPodsListeningMode? { currentListeningMode }
    nonisolated func availableListeningModes(address _: String) -> [AirPodsListeningMode] { supportedModes }

    func connect(address _: String) async -> Result<Void, BluetoothControlError> {
        await withCheckedContinuation { continuations.append($0) }
    }

    func disconnect(address _: String) async -> Result<Void, BluetoothControlError> {
        await withCheckedContinuation { continuations.append($0) }
    }

    func setListeningMode(_: AirPodsListeningMode, address _: String) async -> Result<Void, BluetoothControlError> {
        await withCheckedContinuation { continuations.append($0) }
    }

    var pendingCount: Int {
        continuations.count
    }

    func releaseFirst(with result: Result<Void, BluetoothControlError>) {
        guard !continuations.isEmpty else { return }
        continuations.removeFirst().resume(returning: result)
    }

    func releaseLast(with result: Result<Void, BluetoothControlError>) {
        guard !continuations.isEmpty else { return }
        continuations.removeLast().resume(returning: result)
    }

    func releaseAll(with result: Result<Void, BluetoothControlError>) {
        let pending = continuations
        continuations.removeAll()
        pending.forEach { $0.resume(returning: result) }
    }
}
