import ZislaCore

enum AIAttentionQueue {
    static func count(in tasks: [AIProgressTask], settings: FeatureSettings) -> Int {
        guard settings.aiProgressEnabled, settings.aiAttentionQueueEnabled else { return 0 }
        return tasks.count { $0.status == .blocked }
    }

    static func tasksForList(
        _ tasks: [AIProgressTask], prioritizesAttention: Bool
    ) -> (attention: [AIProgressTask], other: [AIProgressTask]) {
        let active = tasks.filter(\.status.isActive).sorted { $0.updatedAt > $1.updatedAt }
        guard prioritizesAttention else { return ([], active) }
        return (active.filter { $0.status == .blocked }, active.filter { $0.status != .blocked })
    }
}
