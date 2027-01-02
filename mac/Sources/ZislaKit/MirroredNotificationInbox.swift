import Combine
import Foundation
import ZislaCore

/// Retains mirrored system notifications for the expanded Home dashboard with source grouping,
/// stack expand/collapse state, bounded capacity, and single-timer automatic expiration.
@MainActor
public final class MirroredNotificationInbox: ObservableObject {
    public nonisolated static let defaultRetentionSeconds: TimeInterval = 30 * 60
    public nonisolated static let defaultMaxPerSource = 10
    public nonisolated static let defaultMaxTotal = 30

    public struct SourceGroup: Identifiable, Equatable, Sendable {
        public let id: String
        public let notices: [IslandNotice]

        public var latest: IslandNotice { notices[0] }
        public var count: Int { notices.count }
    }

    public enum DisplayedCard: Identifiable, Equatable, Sendable {
        case single(IslandNotice)
        case stack(SourceGroup)
        case expandedItem(notice: IslandNotice, sourceKey: String, isGroupHeader: Bool, groupCount: Int)

        public var id: String {
            switch self {
            case .single(let notice):
                notice.id
            case .stack(let group):
                "stack:\(group.id)"
            case .expandedItem(let notice, _, _, _):
                notice.id
            }
        }
    }

    private struct Entry: Equatable {
        let notice: IslandNotice
        let sourceKey: String
        let expiresAt: Date
    }

    @Published private var entries: [Entry] = []
    @Published public private(set) var expandedSourceKeys: Set<String> = []

    private let retentionSeconds: TimeInterval
    private let maxPerSource: Int
    private let maxTotal: Int
    private let now: () -> Date
    private let sleeper: @Sendable (Duration) async throws -> Void
    private var isExpiryPaused = false
    private var expiryTask: Task<Void, Never>?

    public convenience init(
        retentionSeconds: TimeInterval = MirroredNotificationInbox.defaultRetentionSeconds,
        maxPerSource: Int = MirroredNotificationInbox.defaultMaxPerSource,
        maxTotal: Int = MirroredNotificationInbox.defaultMaxTotal
    ) {
        self.init(
            retentionSeconds: retentionSeconds,
            maxPerSource: maxPerSource,
            maxTotal: maxTotal,
            now: Date.init,
            sleeper: { try await Task.sleep(for: $0) }
        )
    }

    init(
        retentionSeconds: TimeInterval,
        maxPerSource: Int,
        maxTotal: Int,
        now: @escaping () -> Date,
        sleeper: @escaping @Sendable (Duration) async throws -> Void
    ) {
        self.retentionSeconds = max(1, retentionSeconds)
        self.maxPerSource = max(1, maxPerSource)
        self.maxTotal = max(1, maxTotal)
        self.now = now
        self.sleeper = sleeper
    }

    isolated deinit {
        expiryTask?.cancel()
    }

    public var isEmpty: Bool { entries.isEmpty }
    public var notifications: [IslandNotice] { entries.map(\.notice) }

    public var groups: [SourceGroup] {
        var order: [String] = []
        var grouped: [String: [IslandNotice]] = [:]
        for entry in entries {
            if grouped[entry.sourceKey] == nil {
                order.append(entry.sourceKey)
            }
            grouped[entry.sourceKey, default: []].append(entry.notice)
        }
        return order.compactMap { key in
            guard let notices = grouped[key], !notices.isEmpty else { return nil }
            return SourceGroup(id: key, notices: notices)
        }
    }

    public var displayedCards: [DisplayedCard] {
        groups.flatMap { group -> [DisplayedCard] in
            if group.notices.count <= 1 {
                return [.single(group.notices[0])]
            }
            if expandedSourceKeys.contains(group.id) {
                return group.notices.enumerated().map { index, notice in
                    .expandedItem(
                        notice: notice,
                        sourceKey: group.id,
                        isGroupHeader: index == 0,
                        groupCount: group.notices.count
                    )
                }
            }
            return [.stack(group)]
        }
    }

    public var displayedCardCount: Int {
        displayedCards.count
    }

    public nonisolated static func sourceKey(for notice: IslandNotice) -> String {
        if let bundleID = notice.appBundleIdentifier?.trimmingCharacters(in: .whitespacesAndNewlines),
           !bundleID.isEmpty {
            return "bundle:\(bundleID.lowercased())"
        }
        if let appName = notice.appName?.trimmingCharacters(in: .whitespacesAndNewlines),
           !appName.isEmpty {
            return "app:\(appName.lowercased())"
        }
        return "notice:\(notice.id)"
    }

    public func append(_ notice: IslandNotice) {
        let key = Self.sourceKey(for: notice)
        let expiry = now().addingTimeInterval(retentionSeconds)
        entries.removeAll { $0.notice.id == notice.id }
        entries.insert(Entry(notice: notice, sourceKey: key, expiresAt: expiry), at: 0)
        trimToCapacity(forSourceKey: key)
        pruneExpandedKeys()
        rescheduleExpiry()
    }

    public func remove(id: String) {
        let before = entries.count
        entries.removeAll { $0.notice.id == id }
        guard entries.count != before else { return }
        pruneExpandedKeys()
        rescheduleExpiry()
    }

    @discardableResult
    public func removeGroup(sourceKey: String) -> [String] {
        let removedIDs = entries.filter { $0.sourceKey == sourceKey }.map(\.notice.id)
        guard !removedIDs.isEmpty else { return [] }
        entries.removeAll { $0.sourceKey == sourceKey }
        expandedSourceKeys.remove(sourceKey)
        rescheduleExpiry()
        return removedIDs
    }

    @discardableResult
    public func removeAll() -> [String] {
        let removedIDs = entries.map(\.notice.id)
        expiryTask?.cancel()
        expiryTask = nil
        if !entries.isEmpty { entries.removeAll() }
        if !expandedSourceKeys.isEmpty { expandedSourceKeys.removeAll() }
        return removedIDs
    }

    public func setExpanded(_ expanded: Bool, forSourceKey sourceKey: String) {
        let count = entries.reduce(into: 0) { count, entry in
            if entry.sourceKey == sourceKey { count += 1 }
        }
        guard expanded, count > 1 else {
            expandedSourceKeys.remove(sourceKey)
            return
        }
        expandedSourceKeys.insert(sourceKey)
    }

    public func toggleExpanded(forSourceKey sourceKey: String) {
        setExpanded(!expandedSourceKeys.contains(sourceKey), forSourceKey: sourceKey)
    }

    public func setExpiryPaused(_ paused: Bool) {
        guard isExpiryPaused != paused else { return }
        isExpiryPaused = paused
        if paused {
            expiryTask?.cancel()
            expiryTask = nil
        } else {
            pruneExpired()
        }
    }

    func pruneExpired() {
        guard !isExpiryPaused else { return }
        let current = now()
        entries.removeAll { $0.expiresAt <= current }
        pruneExpandedKeys()
        rescheduleExpiry()
    }

    private func trimToCapacity(forSourceKey key: String) {
        var seenForSource = 0
        entries.removeAll { entry in
            guard entry.sourceKey == key else { return false }
            seenForSource += 1
            return seenForSource > maxPerSource
        }
        if entries.count > maxTotal {
            entries.removeLast(entries.count - maxTotal)
        }
    }

    private func pruneExpandedKeys() {
        guard !expandedSourceKeys.isEmpty else { return }
        var counts: [String: Int] = [:]
        for entry in entries { counts[entry.sourceKey, default: 0] += 1 }
        expandedSourceKeys = expandedSourceKeys.filter { (counts[$0] ?? 0) > 1 }
    }

    private func rescheduleExpiry() {
        expiryTask?.cancel()
        expiryTask = nil
        guard !isExpiryPaused, let earliest = entries.map(\.expiresAt).min() else { return }
        let delay = max(0, earliest.timeIntervalSince(now()))
        let sleeper = self.sleeper
        expiryTask = Task { [weak self, sleeper] in
            do {
                try await sleeper(.seconds(delay))
            } catch {
                return
            }
            guard !Task.isCancelled else { return }
            self?.pruneExpired()
        }
    }
}
