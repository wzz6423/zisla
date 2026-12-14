import CoreAudio
import Foundation
import ZislaCore

public struct AudioOutputDevice: Identifiable, Equatable, Sendable {
    public let id: UInt32
    public let name: String
    public let isBluetoothAudio: Bool

    public init(id: UInt32, name: String, isBluetoothAudio: Bool = false) {
        self.id = id
        self.name = name
        self.isBluetoothAudio = isBluetoothAudio
    }

    public var symbolName: String {
        if isHeadphones {
            return "headphones"
        }
        let normalized = name.lowercased()
        if normalized.contains("speaker") || normalized.contains("扬声器") {
            return "speaker.wave.2"
        }
        return "hifispeaker.2"
    }

    public var isHeadphones: Bool {
        let normalized = name.lowercased()
        return ["headphone", "earphone", "earbud", "airpod", "airpods", "buds", "beats", "耳机"]
            .contains { normalized.contains($0) }
    }

    public var isAirPodsMax: Bool {
        name.lowercased()
            .components(separatedBy: .whitespacesAndNewlines)
            .joined()
            .contains("airpodsmax")
    }
}

public struct HeadphoneBatterySnapshot: Equatable, Sendable {
    public var leftLevel: Int?
    public var rightLevel: Int?
    public var caseLevel: Int?
    public var mainLevel: Int?

    public init(leftLevel: Int?, rightLevel: Int?, caseLevel: Int?, mainLevel: Int? = nil) {
        self.leftLevel = Self.normalized(leftLevel)
        self.rightLevel = Self.normalized(rightLevel)
        self.caseLevel = Self.normalized(caseLevel)
        self.mainLevel = Self.normalized(mainLevel)
    }

    public var noticeLevels: [NoticeBatteryLevel] {
        if mainLevel != nil {
            return [NoticeBatteryLevel(label: "耳机", level: mainLevel)]
        }
        return [
            NoticeBatteryLevel(label: "左", level: leftLevel),
            NoticeBatteryLevel(label: "右", level: rightLevel),
            NoticeBatteryLevel(label: "盒", level: caseLevel),
        ]
    }

    static func fromNetworkBatteryDevice(_ device: NetworkBatteryDevice) -> HeadphoneBatterySnapshot? {
        let isAirPodsMax = device.deviceType == .headphones
            && Self.normalizedName(device.name).contains("airpodsmax")
        let snapshot = HeadphoneBatterySnapshot(
            leftLevel: device.components.first { $0.kind == .left }?.percentInt,
            rightLevel: device.components.first { $0.kind == .right }?.percentInt,
            caseLevel: device.components.first { $0.kind == .caseBattery }?.percentInt,
            mainLevel: isAirPodsMax ? device.batteryPercentInt : nil
        )
        return snapshot.leftLevel != nil
            || snapshot.rightLevel != nil
            || snapshot.caseLevel != nil
            || snapshot.mainLevel != nil
            ? snapshot
            : nil
    }

    static func fromBluetoothProfile(_ data: Data, deviceName: String) -> HeadphoneBatterySnapshot? {
        HeadphoneBluetoothProfile.fromBluetoothProfile(data, deviceName: deviceName)?.battery
    }

    fileprivate static func percentage(_ value: Any?) -> Int? {
        if let number = value as? NSNumber { return normalized(number.intValue) }
        guard let text = value as? String else { return nil }
        return normalized(Int(text.filter(\.isNumber)))
    }

    private static func normalized(_ value: Int?) -> Int? {
        value.map { min(max($0, 0), 100) }
    }

    fileprivate static func normalizedName(_ value: String) -> String {
        value.lowercased().components(separatedBy: .whitespacesAndNewlines).joined()
    }
}

struct HeadphoneBluetoothProfile: Equatable, Sendable {
    let battery: HeadphoneBatterySnapshot?
    let productID: UInt32?

    static func fromBluetoothProfile(
        _ data: Data,
        deviceName: String,
        allowsSingleHeadphoneFallback: Bool = true
    ) -> HeadphoneBluetoothProfile? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let reports = root["SPBluetoothDataType"] as? [[String: Any]]
        else {
            return nil
        }
        var connectedDevices: [(name: String, details: [String: Any])] = []
        for report in reports {
            for entry in report["device_connected"] as? [[String: Any]] ?? [] {
                for (name, value) in entry {
                    guard let details = value as? [String: Any] else { continue }
                    connectedDevices.append((name, details))
                }
            }
        }
        let normalizedName = HeadphoneBatterySnapshot.normalizedName(deviceName)
        let namedDevice = connectedDevices.first { name, _ in
            let candidate = HeadphoneBatterySnapshot.normalizedName(name)
            return candidate.contains(normalizedName) || normalizedName.contains(candidate)
        }
        let connectedHeadphones = connectedDevices.filter { _, details in
            details["device_minorType"] as? String == "Headphones"
        }
        let matchedDevice = namedDevice
            ?? (allowsSingleHeadphoneFallback && connectedHeadphones.count == 1 ? connectedHeadphones.first : nil)
        guard let (_, details) = matchedDevice else { return nil }

        let snapshot = HeadphoneBatterySnapshot(
            leftLevel: HeadphoneBatterySnapshot.percentage(details["device_batteryLevelLeft"]),
            rightLevel: HeadphoneBatterySnapshot.percentage(details["device_batteryLevelRight"]),
            caseLevel: HeadphoneBatterySnapshot.percentage(details["device_batteryLevelCase"]),
            mainLevel: HeadphoneBatterySnapshot.percentage(details["device_batteryLevelMain"])
        )
        let battery = snapshot.leftLevel != nil
            || snapshot.rightLevel != nil
            || snapshot.caseLevel != nil
            || snapshot.mainLevel != nil
            ? snapshot : nil
        return HeadphoneBluetoothProfile(
            battery: battery,
            productID: Self.productID(details["device_productID"])
        )
    }

    private static func productID(_ value: Any?) -> UInt32? {
        if let number = value as? NSNumber { return number.uint32Value }
        guard let text = value as? String else { return nil }
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.lowercased().hasPrefix("0x") {
            return UInt32(value.dropFirst(2), radix: 16)
        }
        return UInt32(value)
    }
}

public struct HeadphoneConnection: Equatable, Sendable, Identifiable {
    public static let productIDMetadataKey = "headphoneProductID"

    public let id: UUID
    public let device: AudioOutputDevice
    public let battery: HeadphoneBatterySnapshot?
    public let productID: UInt32?

    public init(
        id: UUID = UUID(),
        device: AudioOutputDevice,
        battery: HeadphoneBatterySnapshot?,
        productID: UInt32? = nil
    ) {
        self.id = id
        self.device = device
        self.battery = battery
        self.productID = productID
    }
}

@MainActor
public final class AudioOutputDeviceService: ObservableObject {
    nonisolated static let batteryRefreshInterval: Duration = .seconds(180)
    @Published public private(set) var devices: [AudioOutputDevice] = []
    @Published public private(set) var selectedDeviceID: UInt32?
    @Published public private(set) var selectedDevice: AudioOutputDevice?
    @Published public private(set) var headphoneConnection: HeadphoneConnection?
    @Published public private(set) var headphoneStatuses: [HeadphoneConnection] = []

    private var isMonitoring = false
    private var defaultOutputListenerInstalled = false
    private var defaultOutputListener: AudioObjectPropertyListenerBlock?
    private var devicesListenerInstalled = false
    private var devicesListener: AudioObjectPropertyListenerBlock?
    private var knownHeadphoneDeviceIDs: Set<UInt32> = []
    private var batteryTask: Task<Void, Never>?
    private var batteryRefreshTask: Task<Void, Never>?
    private var headphoneBatteryMonitoringEnabled = false
    private var headphoneStatusesGeneration: UInt64 = 0
    private var connectionGeneration: UInt64 = 0
    private var headphoneStatusesReadRequested = false
    private var pendingConnectionDevice: AudioOutputDevice?
    private var hasActiveConnectionRead = false
    private var outputSnapshot: (() -> (devices: [AudioOutputDevice], selectedID: UInt32?))?
    private var bluetoothConnectionReader: @Sendable ([String]) async -> [String: HeadphoneBluetoothProfile] = {
        await AudioOutputDeviceService.readBluetoothConnection(for: $0)
    }
    private var batteryRefreshDelay: @Sendable () async throws -> Void = {
        try await Task.sleep(for: AudioOutputDeviceService.batteryRefreshInterval)
    }

    public init() {}

    init(
        outputSnapshot: @escaping () -> (devices: [AudioOutputDevice], selectedID: UInt32?),
        bluetoothConnectionReader: @escaping @Sendable ([String]) async -> [String: HeadphoneBluetoothProfile],
        batteryRefreshDelay: @escaping @Sendable () async throws -> Void = {
            try await Task.sleep(for: AudioOutputDeviceService.batteryRefreshInterval)
        }
    ) {
        self.outputSnapshot = outputSnapshot
        self.bluetoothConnectionReader = bluetoothConnectionReader
        self.batteryRefreshDelay = batteryRefreshDelay
    }

    public func setHeadphoneBatteryMonitoringEnabled(_ enabled: Bool) {
        guard headphoneBatteryMonitoringEnabled != enabled else { return }
        headphoneBatteryMonitoringEnabled = enabled
        if enabled, isMonitoring {
            startHeadphoneBatteryMonitoring()
        } else if !enabled {
            stopHeadphoneBatteryMonitoring()
        }
    }

    public func refresh() {
        refresh(onlyIfChanged: false)
    }

    public func start() {
        guard !isMonitoring else { return }
        refresh()
        if outputSnapshot != nil {
            isMonitoring = true
            if headphoneBatteryMonitoringEnabled { startHeadphoneBatteryMonitoring() }
            return
        }
        var address = Self.systemAddress(kAudioHardwarePropertyDefaultOutputDevice)
        let listener: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            Task { @MainActor in self?.refresh(onlyIfChanged: true) }
        }
        defaultOutputListenerInstalled = AudioObjectAddPropertyListenerBlock(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            DispatchQueue.main,
            listener
        ) == noErr
        if defaultOutputListenerInstalled {
            defaultOutputListener = listener
        }
        var devicesAddress = Self.systemAddress(kAudioHardwarePropertyDevices)
        let devicesListener: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            Task { @MainActor in self?.refresh(onlyIfChanged: true) }
        }
        devicesListenerInstalled = AudioObjectAddPropertyListenerBlock(
            AudioObjectID(kAudioObjectSystemObject),
            &devicesAddress,
            DispatchQueue.main,
            devicesListener
        ) == noErr
        if devicesListenerInstalled {
            self.devicesListener = devicesListener
        }
        isMonitoring = true
        if headphoneBatteryMonitoringEnabled { startHeadphoneBatteryMonitoring() }
    }

    public func stop() {
        guard isMonitoring || defaultOutputListenerInstalled || devicesListenerInstalled else { return }
        stopHeadphoneBatteryMonitoring()
        connectionGeneration &+= 1
        pendingConnectionDevice = nil
        batteryTask?.cancel()
        if defaultOutputListenerInstalled, let defaultOutputListener {
            var address = Self.systemAddress(kAudioHardwarePropertyDefaultOutputDevice)
            AudioObjectRemovePropertyListenerBlock(
                AudioObjectID(kAudioObjectSystemObject),
                &address,
                DispatchQueue.main,
                defaultOutputListener
            )
        }
        defaultOutputListener = nil
        defaultOutputListenerInstalled = false
        if devicesListenerInstalled, let devicesListener {
            var devicesAddress = Self.systemAddress(kAudioHardwarePropertyDevices)
            AudioObjectRemovePropertyListenerBlock(
                AudioObjectID(kAudioObjectSystemObject),
                &devicesAddress,
                DispatchQueue.main,
                devicesListener
            )
        }
        devicesListener = nil
        devicesListenerInstalled = false
        knownHeadphoneDeviceIDs.removeAll()
        isMonitoring = false
    }

    @discardableResult
    public func select(_ device: AudioOutputDevice) -> Bool {
        var deviceID = device.id
        var address = Self.systemAddress(kAudioHardwarePropertyDefaultOutputDevice)
        guard AudioObjectSetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            0,
            nil,
            UInt32(MemoryLayout<AudioDeviceID>.size),
            &deviceID
        ) == noErr else {
            return false
        }
        refresh()
        return true
    }

    func refresh(onlyIfChanged: Bool) {
        if onlyIfChanged, !isMonitoring { return }
        let previousDevice = selectedDevice
        let previousHeadphoneDeviceIDs = knownHeadphoneDeviceIDs
        let snapshot = outputSnapshot?() ?? Self.currentOutputSnapshot()
        let deviceID = snapshot.selectedID
        let updatedDevices = snapshot.devices
        let selectionChanged = selectedDeviceID != deviceID
        let devicesChanged = devices != updatedDevices
        // Input-only Core Audio changes must not queue another Bluetooth profile query.
        if onlyIfChanged, !selectionChanged, !devicesChanged { return }
        let currentDevice = updatedDevices.first { $0.id == deviceID }
        if selectionChanged { selectedDeviceID = deviceID }
        if devicesChanged { devices = updatedDevices }
        if selectedDevice != currentDevice { selectedDevice = currentDevice }
        knownHeadphoneDeviceIDs = Set(
            updatedDevices.lazy.filter(\.isHeadphones).map(\.id)
        )

        if isMonitoring,
           let connectionDevice = Self.connectionCandidate(
               previousDevice: previousDevice,
               currentDevice: currentDevice,
               previousHeadphoneDeviceIDs: previousHeadphoneDeviceIDs,
               updatedDevices: updatedDevices
           ) {
            connectionGeneration &+= 1
            pendingConnectionDevice = connectionDevice
        }
        requestHeadphoneStatusesRefresh()
        readPendingHeadphoneDetails()
    }

    nonisolated static func connectionCandidate(
        previousDevice: AudioOutputDevice?,
        currentDevice: AudioOutputDevice?,
        previousHeadphoneDeviceIDs: Set<UInt32>,
        updatedDevices: [AudioOutputDevice]
    ) -> AudioOutputDevice? {
        if let newlyConnectedHeadphone = updatedDevices.first(where: {
            $0.isHeadphones && !previousHeadphoneDeviceIDs.contains($0.id)
        }) {
            return newlyConnectedHeadphone
        }
        guard previousDevice?.id != currentDevice?.id,
              let currentDevice,
              currentDevice.isHeadphones
        else {
            return nil
        }
        return currentDevice
    }

    private func startHeadphoneBatteryMonitoring() {
        requestHeadphoneStatusesRefresh()
        guard batteryRefreshTask == nil else { return }
        let delay = batteryRefreshDelay
        batteryRefreshTask = Task { [weak self] in
            while !Task.isCancelled {
                do {
                    try await delay()
                } catch {
                    return
                }
                guard !Task.isCancelled, let self else { return }
                self.requestHeadphoneStatusesRefresh()
            }
        }
    }

    private func stopHeadphoneBatteryMonitoring() {
        batteryRefreshTask?.cancel()
        batteryRefreshTask = nil
        headphoneStatusesGeneration &+= 1
        headphoneStatusesReadRequested = false
        headphoneStatuses = []
        if !hasActiveConnectionRead { batteryTask?.cancel() }
    }

    private func requestHeadphoneStatusesRefresh() {
        guard isMonitoring, headphoneBatteryMonitoringEnabled else { return }
        let headphones = devices.filter(\.isHeadphones)
        if headphones.count != headphoneStatuses.count
            || headphones.contains(where: { device in
                !headphoneStatuses.contains(where: { $0.device == device })
            }) {
            headphoneStatusesGeneration &+= 1
        }
        let statuses = headphones.map { device in
            headphoneStatuses.first { $0.device == device }
                ?? HeadphoneConnection(device: device, battery: nil)
        }
        if headphoneStatuses != statuses { headphoneStatuses = statuses }
        headphoneStatusesReadRequested = headphones.contains(where: \.isBluetoothAudio)
        readPendingHeadphoneDetails()
    }

    private func readPendingHeadphoneDetails() {
        guard isMonitoring, batteryTask == nil,
              headphoneStatusesReadRequested || pendingConnectionDevice != nil
        else { return }
        let readsStatuses = headphoneStatusesReadRequested
        let statusesGeneration = headphoneStatusesGeneration
        let eventGeneration = connectionGeneration
        let connectionDevice = pendingConnectionDevice
        headphoneStatusesReadRequested = false
        pendingConnectionDevice = nil
        hasActiveConnectionRead = connectionDevice != nil
        var deviceNames = readsStatuses
            ? devices.filter { $0.isHeadphones && $0.isBluetoothAudio }.map(\.name)
            : []
        if let connectionDevice, !deviceNames.contains(connectionDevice.name) {
            deviceNames.append(connectionDevice.name)
        }
        let reader = bluetoothConnectionReader
        batteryTask = Task { [weak self] in
            let profiles = Task.isCancelled ? [:] : await reader(deviceNames)
            guard let self else { return }
            if !Task.isCancelled, self.isMonitoring {
                if readsStatuses, self.headphoneBatteryMonitoringEnabled,
                   self.headphoneStatusesGeneration == statusesGeneration {
                    let statuses = self.headphoneStatuses.map { status in
                        let profile = status.device.isBluetoothAudio ? profiles[status.device.name] : nil
                        return HeadphoneConnection(
                            id: status.id,
                            device: status.device,
                            battery: profile?.battery,
                            productID: profile?.productID
                        )
                    }
                    if self.headphoneStatuses != statuses { self.headphoneStatuses = statuses }
                }
                if let connectionDevice, self.connectionGeneration == eventGeneration,
                   self.devices.contains(connectionDevice) {
                    let profile = profiles[connectionDevice.name]
                    self.headphoneConnection = HeadphoneConnection(
                        device: connectionDevice,
                        battery: profile?.battery,
                        productID: profile?.productID
                    )
                }
            }
            self.hasActiveConnectionRead = false
            self.batteryTask = nil
            self.readPendingHeadphoneDetails()
        }
    }

    nonisolated private static func readBluetoothConnection(
        for deviceNames: [String]
    ) async -> [String: HeadphoneBluetoothProfile] {
        do {
            let output = try await AIAgentProcessRunner.run(
                executableURL: URL(fileURLWithPath: "/usr/sbin/system_profiler"),
                arguments: ["SPBluetoothDataType", "-json"],
                timeout: 15
            )
            guard output.status == 0, !output.didTimeout, !Task.isCancelled else { return [:] }
            var profiles: [String: HeadphoneBluetoothProfile] = [:]
            let discovery = NetworkBatteryMonitor.bluetoothDiscovery(from: output.standardOutput)
            for deviceName in deviceNames {
                guard !Task.isCancelled else { return [:] }
                let profile = HeadphoneBluetoothProfile.fromBluetoothProfile(
                    output.standardOutput,
                    deviceName: deviceName,
                    allowsSingleHeadphoneFallback: deviceNames.count == 1
                )
                if let profile, profile.battery != nil {
                    profiles[deviceName] = profile
                    continue
                }
                let normalizedDeviceName = Self.normalizedName(deviceName)
                let target = discovery.targets.first { target in
                    target.isConnected && Self.normalizedName(target.name) == normalizedDeviceName
                } ?? discovery.targets.first { target in
                    Self.normalizedName(target.name) == normalizedDeviceName
                }
                var battery: HeadphoneBatterySnapshot?
                if let target {
                    let scannedDevices = await BluetoothBatteryScanner.collectBatteryDevices(targets: [target])
                    battery = scannedDevices.first { Self.normalizedName($0.name) == normalizedDeviceName }
                        .flatMap(HeadphoneBatterySnapshot.fromNetworkBatteryDevice)
                }
                profiles[deviceName] = HeadphoneBluetoothProfile(battery: battery, productID: profile?.productID)
            }
            return profiles
        } catch {
            return [:]
        }
    }

    nonisolated private static func normalizedName(_ value: String) -> String {
        value.lowercased()
            .components(separatedBy: .whitespacesAndNewlines)
            .joined()
    }

    private static func outputDevices(defaultID: UInt32?) -> [AudioOutputDevice] {
        var address = systemAddress(kAudioHardwarePropertyDevices)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            0,
            nil,
            &size
        ) == noErr else {
            return []
        }
        let count = Int(size) / MemoryLayout<AudioDeviceID>.size
        guard count > 0 else { return [] }

        var deviceIDs = Array(repeating: AudioDeviceID(), count: count)
        guard AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            0,
            nil,
            &size,
            &deviceIDs
        ) == noErr else {
            return []
        }

        return deviceIDs.compactMap { id in
            guard hasOutputStream(id), let name = deviceName(id) else { return nil }
            return AudioOutputDevice(id: id, name: name, isBluetoothAudio: deviceIsBluetoothAudio(id))
        }
        .sorted {
            if $0.id == defaultID { return true }
            if $1.id == defaultID { return false }
            return $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
    }

    private static func currentOutputSnapshot() -> (devices: [AudioOutputDevice], selectedID: UInt32?) {
        let selectedID = defaultOutputDeviceID()
        return (outputDevices(defaultID: selectedID), selectedID)
    }

    nonisolated static func isBluetoothTransport(_ transportType: UInt32) -> Bool {
        transportType == kAudioDeviceTransportTypeBluetooth
            || transportType == kAudioDeviceTransportTypeBluetoothLE
    }

    private static func deviceIsBluetoothAudio(_ deviceID: AudioDeviceID) -> Bool {
        var address = systemAddress(kAudioDevicePropertyTransportType)
        var transportType: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        guard AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, &transportType) == noErr else {
            return false
        }
        return isBluetoothTransport(transportType)
    }

    private static func defaultOutputDeviceID() -> UInt32? {
        var address = systemAddress(kAudioHardwarePropertyDefaultOutputDevice)
        var deviceID = AudioDeviceID()
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            0,
            nil,
            &size,
            &deviceID
        ) == noErr else {
            return nil
        }
        return deviceID
    }

    private static func hasOutputStream(_ deviceID: AudioDeviceID) -> Bool {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyStreamConfiguration,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(deviceID, &address, 0, nil, &size) == noErr,
              size >= MemoryLayout<AudioBufferList>.size
        else {
            return false
        }

        let rawBuffer = UnsafeMutableRawPointer.allocate(
            byteCount: Int(size),
            alignment: MemoryLayout<AudioBufferList>.alignment
        )
        defer { rawBuffer.deallocate() }
        guard AudioObjectGetPropertyData(
            deviceID,
            &address,
            0,
            nil,
            &size,
            rawBuffer
        ) == noErr else {
            return false
        }
        return rawBuffer.assumingMemoryBound(to: AudioBufferList.self).pointee.mNumberBuffers > 0
    }

    private static func deviceName(_ deviceID: AudioDeviceID) -> String? {
        var address = systemAddress(kAudioObjectPropertyName)
        var name: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, &name) == noErr else {
            return nil
        }
        guard let name else { return nil }
        let value = name.takeUnretainedValue() as String
        return value.isEmpty ? nil : value
    }

    private static func systemAddress(
        _ selector: AudioObjectPropertySelector
    ) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(
            mSelector: selector,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
    }
}
