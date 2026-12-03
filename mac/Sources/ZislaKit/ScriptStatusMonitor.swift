import Combine
import Foundation
import ZislaCore

@MainActor
public final class ScriptStatusMonitor: ObservableObject {
    @Published public private(set) var cards: [ScriptStatusCard] = []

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
            return
        }
        guard refreshTask == nil else { return }
        refreshTask = Task.detached(priority: .utility) { [weak self, repository, now, waitForRefresh] in
            var storageToken: AIStateStorageChangeToken?
            var snapshot: [ScriptStatusCard] = []
            while !Task.isCancelled {
                let newToken = repository.storageChangeToken()
                if storageToken != newToken {
                    do {
                        snapshot = try repository.loadScriptStatusCards(at: now())
                        storageToken = newToken
                    } catch {
                        snapshot = []
                        storageToken = nil
                    }
                }
                let date = now()
                guard await self?.publish(snapshot.filter { !$0.isExpired(at: date) }) == true else { return }
                do {
                    try await waitForRefresh()
                } catch {
                    return
                }
            }
        }
    }

    public func isCurrent(_ card: ScriptStatusCard) async -> Bool {
        guard cards.contains(card) else { return false }
        let current = await Task.detached(priority: .utility) { [repository, now] in
            (try? repository.loadScriptStatusCards(at: now()).contains(card)) == true
        }.value
        return current && !Task.isCancelled && cards.contains(card) && !card.isExpired(at: now())
    }

    private func publish(_ snapshot: [ScriptStatusCard]) -> Bool {
        guard !Task.isCancelled else { return false }
        if cards != snapshot { cards = snapshot }
        return true
    }
}
