import Darwin
import Foundation
import ZislaCore

// MARK: - Snapshots

public struct CPUMetrics: Equatable, Sendable {
    /// Overall usage in 0...1 (user + system) / total
    public var usage: Double
    public var userFraction: Double
    public var systemFraction: Double
    public var idleFraction: Double
    public var niceFraction: Double
    public var temperature: TemperatureMetric

    public init(
        usage: Double,
        userFraction: Double,
        systemFraction: Double,
        idleFraction: Double,
        niceFraction: Double,
        temperature: TemperatureMetric = .unavailableByPublicAPI
    ) {
        self.usage = usage
        self.userFraction = userFraction
        self.systemFraction = systemFraction
        self.idleFraction = idleFraction
        self.niceFraction = niceFraction
        self.temperature = temperature
    }

    public static let zero = CPUMetrics(
        usage: 0,
        userFraction: 0,
        systemFraction: 0,
        idleFraction: 1,
        niceFraction: 0
    )
}

/// Temperature is displayed only when the system provides a clear, verifiable sensor reading; thermal state is not mapped to Celsius.
public enum TemperatureMetric: Equatable, Sendable {
    case unavailable(reason: String)
    case celsius(Double)

    public static let unavailableByPublicAPI = TemperatureMetric.unavailable(
        reason: AppLocalization.text("此 Mac 未提供公开温度传感器接口")
    )
}

public struct MemoryMetrics: Equatable, Sendable {
    public var totalBytes: UInt64
    public var usedBytes: UInt64
    public var freeBytes: UInt64
    public var activeBytes: UInt64
    public var inactiveBytes: UInt64
    public var wiredBytes: UInt64
    public var compressedBytes: UInt64
    /// 0...1
    public var pressureRatio: Double

    public init(
        totalBytes: UInt64,
        usedBytes: UInt64,
        freeBytes: UInt64,
        activeBytes: UInt64,
        inactiveBytes: UInt64,
        wiredBytes: UInt64,
        compressedBytes: UInt64,
        pressureRatio: Double
    ) {
        self.totalBytes = totalBytes
        self.usedBytes = usedBytes
        self.freeBytes = freeBytes
        self.activeBytes = activeBytes
        self.inactiveBytes = inactiveBytes
        self.wiredBytes = wiredBytes
        self.compressedBytes = compressedBytes
        self.pressureRatio = pressureRatio
    }
}

public struct DiskMetrics: Equatable, Sendable {
    public var totalBytes: UInt64
    public var freeBytes: UInt64
    public var usedBytes: UInt64
    public var volumeURL: URL
    public var volumeName: String?
    public var readBytesPerSecond: Double?
    public var writeBytesPerSecond: Double?
    public var temperature: TemperatureMetric

    public init(
        totalBytes: UInt64,
        freeBytes: UInt64,
        usedBytes: UInt64,
        volumeURL: URL,
        volumeName: String? = nil,
        readBytesPerSecond: Double? = nil,
        writeBytesPerSecond: Double? = nil,
        temperature: TemperatureMetric = .unavailableByPublicAPI
    ) {
        self.totalBytes = totalBytes
        self.freeBytes = freeBytes
        self.usedBytes = usedBytes
        self.volumeURL = volumeURL
        self.volumeName = volumeName
        self.readBytesPerSecond = readBytesPerSecond
        self.writeBytesPerSecond = writeBytesPerSecond
        self.temperature = temperature
    }
}

public struct NetworkMetrics: Equatable, Sendable {
    /// Cumulative bytes since boot
    public var bytesReceived: UInt64
    public var bytesSent: UInt64
    /// Rate relative to the previous sample (B/s); 0 on the first sample
    public var receiveBytesPerSecond: Double
    public var sendBytesPerSecond: Double

    public init(
        bytesReceived: UInt64,
        bytesSent: UInt64,
        receiveBytesPerSecond: Double,
        sendBytesPerSecond: Double
    ) {
        self.bytesReceived = bytesReceived
        self.bytesSent = bytesSent
        self.receiveBytesPerSecond = receiveBytesPerSecond
        self.sendBytesPerSecond = sendBytesPerSecond
    }

    public static let zero = NetworkMetrics(
        bytesReceived: 0,
        bytesSent: 0,
        receiveBytesPerSecond: 0,
        sendBytesPerSecond: 0
    )
}

public struct NetworkIdentity: Equatable, Sendable {
    public var privateIPv4Address: String?
    public var publicIPAddress: String?
    public var publicIPv6Address: String?

    public init(
        privateIPv4Address: String? = nil,
        publicIPAddress: String? = nil,
        publicIPv6Address: String? = nil
    ) {
        self.privateIPv4Address = privateIPv4Address
        self.publicIPAddress = publicIPAddress
        self.publicIPv6Address = publicIPv6Address
    }
}

/// Hardware names are read once at startup to avoid placing fixed info in the per-second sampling path.
public struct SystemHardwareInfo: Equatable, Sendable {
    public var cpuName: String?
    public var gpuName: String?
    public var gpuCoreCount: Int?
    /// Total physical core count from system_profiler JSON; nil if unavailable
    public var cpuCoreCount: Int?
    /// Apple Silicon performance cores (hw.perflevel0.physicalcpu); nil if unavailable
    public var cpuPerformanceCoreCount: Int?
    /// Apple Silicon efficiency cores (hw.perflevel1.physicalcpu); nil if unavailable
    public var cpuEfficiencyCoreCount: Int?

    public init(
        cpuName: String? = nil,
        gpuName: String? = nil,
        gpuCoreCount: Int? = nil,
        cpuCoreCount: Int? = nil,
        cpuPerformanceCoreCount: Int? = nil,
        cpuEfficiencyCoreCount: Int? = nil
    ) {
        self.cpuName = cpuName
        self.gpuName = gpuName
        self.gpuCoreCount = gpuCoreCount
        self.cpuCoreCount = cpuCoreCount
        self.cpuPerformanceCoreCount = cpuPerformanceCoreCount
        self.cpuEfficiencyCoreCount = cpuEfficiencyCoreCount
    }

    public static let unavailable = SystemHardwareInfo()
}

public struct SystemMetricHistory: Equatable, Sendable {
    public private(set) var cpuUsage: [Double] = []
    public private(set) var cpuUser: [Double] = []
    public private(set) var cpuSystem: [Double] = []
    public private(set) var cpuIdle: [Double] = []
    public private(set) var gpuUsage: [Double] = []
    public private(set) var gpuRenderer: [Double] = []
    public private(set) var gpuTiler: [Double] = []
    public private(set) var networkDownload: [Double] = []
    public private(set) var networkUpload: [Double] = []

    public init() {}

    public mutating func append(
        cpu: CPUMetrics,
        gpu: GPUMetrics,
        network: NetworkMetrics,
        limit: Int = 60
    ) {
        appendCPU(cpu, limit: limit)
        appendGPU(gpu, limit: limit)
        networkDownload = appending(
            networkDownload,
            value: nonnegativeFinite(network.receiveBytesPerSecond),
            limit: limit
        )
        networkUpload = appending(
            networkUpload,
            value: nonnegativeFinite(network.sendBytesPerSecond),
            limit: limit
        )
    }

    private mutating func appendCPU(_ cpu: CPUMetrics, limit: Int) {
        let user = clamped(cpu.userFraction + cpu.niceFraction)
        let system = clamped(cpu.systemFraction)
        let idle = clamped(cpu.idleFraction)
        cpuUsage = appending(cpuUsage, value: clamped(cpu.usage), limit: limit)
        cpuUser = appending(cpuUser, value: user, limit: limit)
        cpuSystem = appending(cpuSystem, value: system, limit: limit)
        cpuIdle = appending(cpuIdle, value: idle, limit: limit)
    }

    private mutating func appendGPU(_ gpu: GPUMetrics, limit: Int) {
        guard case let .available(metrics) = gpu else { return }
        gpuUsage = appending(gpuUsage, value: clamped(metrics.usage), limit: limit)
        gpuRenderer = appending(gpuRenderer, value: clamped(metrics.rendererUsage ?? 0), limit: limit)
        gpuTiler = appending(gpuTiler, value: clamped(metrics.tilerUsage ?? 0), limit: limit)
    }

    private func appending(_ values: [Double], value: Double, limit: Int) -> [Double] {
        var result = values
        result.append(value)
        let resolvedLimit = max(1, limit)
        if result.count > resolvedLimit {
            result.removeFirst(result.count - resolvedLimit)
        }
        return result
    }

    private func clamped(_ value: Double) -> Double {
        guard value.isFinite else { return 0 }
        return min(1, max(0, value))
    }

    private func nonnegativeFinite(_ value: Double) -> Double {
        value.isFinite ? max(0, value) : 0
    }
}

/// Distinguishes a finished lookup from a transport or payload failure so a timeout cannot clear a known address.
public enum PublicIPLookupResult: Equatable, Sendable {
    case address(String)
    case absent
    case failed
}

public protocol PublicIPProviding: Sendable {
    func publicIPAddress() async -> PublicIPLookupResult
    func publicIPv6Address() async -> PublicIPLookupResult
}

struct DefaultPublicIPProvider: PublicIPProviding {
    var session: URLSession = .shared
    var hasRoutableAddress: @Sendable (Int32) -> Bool = { family in
        SystemSampler.hasRoutableAddress(family: family)
    }

    private struct Response: Decodable {
        let ip: String
    }

    func publicIPAddress() async -> PublicIPLookupResult {
        await address(from: URL(string: "https://api.ipify.org?format=json")!, family: AF_INET)
    }

    func publicIPv6Address() async -> PublicIPLookupResult {
        await address(from: URL(string: "https://api6.ipify.org?format=json")!, family: AF_INET6)
    }

    private func address(from url: URL, family: Int32) async -> PublicIPLookupResult {
        var request = URLRequest(url: url)
        request.timeoutInterval = 5
        do {
            let (data, response) = try await session.data(for: request)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else {
                return unsuccessful(family: family)
            }
            let address = try JSONDecoder().decode(Response.self, from: data).ip
            var parsed = in6_addr()
            guard !address.utf8.contains(0), inet_pton(family, address, &parsed) == 1 else {
                return unsuccessful(family: family)
            }
            return .address(address)
        } catch {
            return unsuccessful(family: family)
        }
    }

    /// A timeout or a bad response is not proof the family is gone. Clear only when this
    /// machine has no routable address of that family, which is what makes the lookup unable to succeed.
    private func unsuccessful(family: Int32) -> PublicIPLookupResult {
        hasRoutableAddress(family) ? .failed : .absent
    }
}

/// GPU historical readings. `IORegistry` keys have no stable public contract; callers must mark usage as experimental.
public struct GPUUsageMetrics: Equatable, Sendable {
    public var usage: Double
    public var rendererUsage: Double?
    public var tilerUsage: Double?
    public var detail: String?
    public var temperature: TemperatureMetric

    public init(
        usage: Double,
        rendererUsage: Double? = nil,
        tilerUsage: Double? = nil,
        detail: String? = nil,
        temperature: TemperatureMetric = .unavailableByPublicAPI
    ) {
        self.usage = usage
        self.rendererUsage = rendererUsage
        self.tilerUsage = tilerUsage
        self.detail = detail
        self.temperature = temperature
    }
}

/// Explicitly unavailable when there is no stable public GPU API; fabricating values is prohibited.
public enum GPUMetrics: Equatable, Sendable {
    case unavailable(reason: String)
    case available(GPUUsageMetrics)
}

/// Explicitly unavailable when there is no stable public fan API; fabricating values is prohibited.
public enum FanMetrics: Equatable, Sendable {
    case unavailable(reason: String)
    case available(rpm: [Double], detail: String?)
}

public struct SystemMetricsSnapshot: Equatable, Sendable {
    public var sampledAt: Date
    public var hardware: SystemHardwareInfo
    public var cpu: CPUMetrics
    public var memory: MemoryMetrics
    public var disk: DiskMetrics
    public var network: NetworkMetrics
    public var networkIdentity: NetworkIdentity
    public var gpu: GPUMetrics
    public var fan: FanMetrics
    public var battery: BatterySnapshot?

    public init(
        sampledAt: Date,
        hardware: SystemHardwareInfo = .unavailable,
        cpu: CPUMetrics,
        memory: MemoryMetrics,
        disk: DiskMetrics,
        network: NetworkMetrics,
        networkIdentity: NetworkIdentity = NetworkIdentity(),
        gpu: GPUMetrics,
        fan: FanMetrics,
        battery: BatterySnapshot? = nil
    ) {
        self.sampledAt = sampledAt
        self.hardware = hardware
        self.cpu = cpu
        self.memory = memory
        self.disk = disk
        self.network = network
        self.networkIdentity = networkIdentity
        self.gpu = gpu
        self.fan = fan
        self.battery = battery
    }
}
