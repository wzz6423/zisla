import Combine
import Foundation
import ZislaCore

@MainActor
public final class ScriptStatusMonitor: ObservableObject {
    @Published public private(set) var cards: [ScriptStatusCard] = []
    @Published public private(set) var liveActivities: [LiveActivityRecord] = []

    private let repository: AIStateRepository
    private let now: @Sendable () -> Date
    private let waitForRefresh: @Sendable () async throws -> Void
    private var refreshTask: Task<Void, Never>?

    public convenience init() {
        self.init(repository: AIStateRepository(directoryURL: AppPaths.applicationSupport))
    }

    init(
        repository: AIStateRepository,
        now: @escaping @Sendable () -> Date = Date.init,
        waitForRefresh: @escaping @Sendable () async throws -> Void = { try await Task.sleep(for: .seconds(1)) }
    ) {
        self.repository = repository
        self.now = now
        self.waitForRefresh = waitForRefresh
    }

    isolated deinit {
        refreshTask?.cancel()
    }

    public func setEnabled(_ enabled: Bool) {
        if !enabled {
            refreshTask?.cancel()
            refreshTask = nil
            if !cards.isEmpty { cards = [] }
            if !liveActivities.isEmpty { liveActivities = [] }
            return
        }
        guard refreshTask == nil else { return }
        refreshTask = Task.detached(priority: .utility) { [weak self, repository, now, waitForRefresh] in
            var storageToken: AIStateStorageChangeToken?
            var snapshot: [ScriptStatusCard] = []
            var activitySnapshot: [LiveActivityRecord] = []
            while !Task.isCancelled {
                let newToken = repository.storageChangeToken()
                if storageToken != newToken {
                    do {
                        let currentDate = now()
                        snapshot = try repository.loadScriptStatusCards(at: currentDate)
                        activitySnapshot = try repository.loadLiveActivities(at: currentDate)
                        storageToken = newToken
                    } catch {
                        snapshot = []
                        activitySnapshot = []
                        storageToken = nil
                    }
                }
                let date = now()
                let activeCards = snapshot.filter { !$0.isExpired(at: date) }
                let activeActivities = LiveActivityRecord.sorted(activitySnapshot.filter { !$0.isExpired(at: date) })
                guard await self?.publish(cards: activeCards, activities: activeActivities) == true else { return }
                do {
                    try await waitForRefresh()
                } catch {
                    return
                }
            }
        }
    }

    public func applyLiveActivities(_ records: [LiveActivityRecord]) {
        let date = now()
        let active = LiveActivityRecord.sorted(records.filter { !$0.isExpired(at: date) })
        if liveActivities != active { liveActivities = active }
    }

    public func isCurrent(_ record: LiveActivityRecord) async -> Bool {
        guard liveActivities.contains(record), !record.isExpired(at: now()) else { return false }
        let current = await Task.detached(priority: .utility) { [repository, now] in
            (try? repository.loadLiveActivities(at: now()).contains(record)) == true
        }.value
        return current && !Task.isCancelled && liveActivities.contains(record) && !record.isExpired(at: now())
    }

    public func isCurrent(_ card: ScriptStatusCard) async -> Bool {
        guard cards.contains(card) else { return false }
        let current = await Task.detached(priority: .utility) { [repository, now] in
            (try? repository.loadScriptStatusCards(at: now()).contains(card)) == true
        }.value
        return current && !Task.isCancelled && cards.contains(card) && !card.isExpired(at: now())
    }

    private func publish(cards snapshot: [ScriptStatusCard], activities: [LiveActivityRecord]) -> Bool {
        guard !Task.isCancelled else { return false }
        if cards != snapshot { cards = snapshot }
        if liveActivities != activities { liveActivities = activities }
        return true
    }
}
