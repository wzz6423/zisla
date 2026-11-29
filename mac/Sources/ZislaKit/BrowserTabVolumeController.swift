import Foundation

public enum BrowserTabVolumeStatus: Equatable, Sendable {
    case disabled
    case connecting
    case connected([BrowserTabVolumeTab])
    case automationDenied
    case javascriptUnavailable
    case unavailable
}

public struct BrowserTabVolumeTab: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let title: String
    public let volume: Double
}

enum BrowserTabVolumeConnectionFailure: Error, Sendable {
    case automationDenied
    case javascriptUnavailable
    case unavailable
}

struct BrowserTabVolumeChange: Equatable, Sendable {
    let id: UUID
    let volume: Double
}

struct BrowserTabVolumeSnapshot {
    private var readings: [BrowserTabVolumeLocatedReading] = []
    private var pending: [UUID: Double] = [:]

    var tabs: [BrowserTabVolumeTab] {
        readings.compactMap { reading in
            let tab = reading.tab
            guard let title = tab.title else { return nil }
            return BrowserTabVolumeTab(id: tab.id, title: title, volume: pending[tab.id] ?? tab.volume)
        }
    }

    var changes: [BrowserTabVolumePosition: BrowserTabVolumeChange] {
        Dictionary(uniqueKeysWithValues: readings.compactMap { reading in
            pending[reading.tab.id].map { (reading.position, BrowserTabVolumeChange(id: reading.tab.id, volume: $0)) }
        })
    }

    var hasAttenuation: Bool { !pending.isEmpty || readings.contains { $0.tab.volume != 1 } }

    mutating func setVolume(_ value: Double, for id: UUID) {
        guard value.isFinite, readings.contains(where: { $0.tab.id == id && $0.tab.title != nil }) else { return }
        pending[id] = min(1, max(0, value))
    }

    mutating func update(_ scan: BrowserTabVolumeScan) {
        var ids = Set<UUID>()
        let completed = scan.readings.filter { (0...1).contains($0.tab.volume) && ids.insert($0.tab.id).inserted }
        let deferred = readings.filter { scan.timedOutPositions.contains($0.position) && ids.insert($0.tab.id).inserted }
        readings = (completed + deferred).sorted {
            ($0.position.window, $0.position.tab) < ($1.position.window, $1.position.tab)
        }
        pending = Dictionary(uniqueKeysWithValues: readings.compactMap { reading in
            let tab = reading.tab
            guard let desired = pending[tab.id], desired != tab.volume else { return nil }
            return (tab.id, desired)
        })
    }
}

@MainActor
final class BrowserTabVolumeController {
    typealias Scan = @Sendable (
        BrowserTabVolumeBrowser, pid_t, UUID, Bool, [BrowserTabVolumePosition: BrowserTabVolumeChange], Bool
    ) async -> Result<BrowserTabVolumeScan, BrowserTabVolumeConnectionFailure>

    private struct Connection {
        let pid: pid_t
        let id = UUID()
        var snapshot = BrowserTabVolumeSnapshot()
        var status = BrowserTabVolumeStatus.connecting
        var task: Task<Void, Never>?
    }

    var onChange: (@MainActor () -> Void)?
    private let scan: Scan
    private let runningPID: @MainActor (BrowserTabVolumeBrowser) -> pid_t?
    private var connections: [BrowserTabVolumeBrowser: Connection] = [:]

    init(
        scan: @escaping Scan = BrowserTabVolumeAppleEvents.scan,
        runningPID: @escaping @MainActor (BrowserTabVolumeBrowser) -> pid_t? = { $0.runningApplication?.processIdentifier }
    ) {
        self.scan = scan
        self.runningPID = runningPID
    }

    func status(for browser: BrowserTabVolumeBrowser) -> BrowserTabVolumeStatus {
        connections[browser]?.status ?? .disabled
    }

    func connect(_ browser: BrowserTabVolumeBrowser) {
        guard connections[browser]?.task == nil, let pid = runningPID(browser) else { return }
        let connection = Connection(pid: pid)
        connections[browser] = connection
        let session = connection.id
        let scan = self.scan
        connections[browser]?.task = Task { [weak self] in
            var askPermission = true
            while let changes = self?.connections[browser]?.snapshot.changes, !Task.isCancelled {
                let result = await scan(browser, pid, session, askPermission, changes, false)
                guard !Task.isCancelled, self?.receive(result, for: browser, session: session) == true else { return }
                askPermission = false
                do { try await Task.sleep(for: .milliseconds(700)) } catch { return }
            }
        }
        onChange?()
    }

    func disconnect(_ browser: BrowserTabVolumeBrowser) {
        guard let connection = connections.removeValue(forKey: browser) else { return }
        connection.task?.cancel()
        if connection.snapshot.hasAttenuation {
            let scan = self.scan
            Task { _ = await scan(browser, connection.pid, connection.id, false, [:], true) }
        }
        onChange?()
    }

    func stop() {
        for browser in Array(connections.keys) { disconnect(browser) }
    }

    func setVolume(_ volume: Double, for id: UUID, in browser: BrowserTabVolumeBrowser) {
        guard var connection = connections[browser], case .connected = connection.status else { return }
        connection.snapshot.setVolume(volume, for: id)
        connection.status = .connected(connection.snapshot.tabs)
        connections[browser] = connection
        onChange?()
    }

    private func receive(
        _ result: Result<BrowserTabVolumeScan, BrowserTabVolumeConnectionFailure>,
        for browser: BrowserTabVolumeBrowser, session: UUID
    ) -> Bool {
        guard var connection = connections[browser], connection.id == session else { return false }
        switch result {
        case let .success(scan):
            connection.snapshot.update(scan)
            connection.status = .connected(connection.snapshot.tabs)
        case let .failure(failure):
            connection.task = nil
            connection.status = switch failure {
            case .automationDenied: .automationDenied
            case .javascriptUnavailable: .javascriptUnavailable
            case .unavailable: .unavailable
            }
        }
        connections[browser] = connection
        onChange?()
        return connection.task != nil
    }
}
