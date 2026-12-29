import Foundation
import ZislaCore

struct AgentChatAutomation: Identifiable, Codable, Equatable, Sendable {
    static let maxCount = 30
    static let maxNameLength = 80
    static let maxPromptLength = 8_000
    static let minIntervalMinutes = 5
    static let maxIntervalMinutes = 10_080

    enum Schedule: Codable, Equatable, Sendable {
        case once(Date)
        case intervalMinutes(Int)
        case daily(hour: Int, minute: Int)
        case weekly(weekdays: [Int], hour: Int, minute: Int)
    }

    var id: UUID
    var name: String
    var prompt: String
    var schedule: Schedule
    var isEnabled: Bool
    var model: AIModelConfigurationReference?
    var permissionMode: AgentPermissionMode
    var sessionID: UUID?
    var nextRunAt: Date?
    var lastRunAt: Date?

    init(
        id: UUID = UUID(),
        name: String,
        prompt: String,
        schedule: Schedule,
        isEnabled: Bool = true,
        model: AIModelConfigurationReference? = nil,
        permissionMode: AgentPermissionMode = .askEveryTime,
        sessionID: UUID? = nil,
        nextRunAt: Date? = nil,
        lastRunAt: Date? = nil
    ) {
        self.id = id
        self.name = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(Self.maxNameLength))
        self.prompt = String(prompt.trimmingCharacters(in: .whitespacesAndNewlines).prefix(Self.maxPromptLength))
        self.schedule = schedule
        self.isEnabled = isEnabled
        self.model = model
        self.permissionMode = permissionMode
        self.sessionID = sessionID
        self.nextRunAt = nextRunAt
        self.lastRunAt = lastRunAt
    }

    func nextDate(after now: Date, calendar: Calendar = .current) -> Date? {
        switch schedule {
        case .once(let date):
            return date > now ? date : nil
        case .intervalMinutes(let minutes):
            let clamped = min(Self.maxIntervalMinutes, max(Self.minIntervalMinutes, minutes))
            return now.addingTimeInterval(Double(clamped) * 60)
        case .daily(let hour, let minute):
            let components = DateComponents(
                hour: min(23, max(0, hour)),
                minute: min(59, max(0, minute)),
                second: 0
            )
            return calendar.nextDate(after: now, matching: components, matchingPolicy: .nextTime)
        case .weekly(let weekdays, let hour, let minute):
            let validDays = Set(weekdays.filter { (1...7).contains($0) })
            let days = validDays.isEmpty ? [2] : Array(validDays).sorted()
            let clampedHour = min(23, max(0, hour))
            let clampedMinute = min(59, max(0, minute))
            return days.compactMap { weekday in
                calendar.nextDate(
                    after: now,
                    matching: DateComponents(hour: clampedHour, minute: clampedMinute, second: 0, weekday: weekday),
                    matchingPolicy: .nextTime
                )
            }.min()
        }
    }

    func scheduleSummary(locale: Locale, calendar: Calendar = .current) -> String {
        switch schedule {
        case .once(let date):
            let formatted = date.formatted(date: .abbreviated, time: .shortened)
            return AppLocalization.format("单次 · %@", locale: locale, [formatted])
        case .intervalMinutes(let minutes):
            let clamped = min(Self.maxIntervalMinutes, max(Self.minIntervalMinutes, minutes))
            return AppLocalization.format("每 %ld 分钟", locale: locale, [clamped])
        case .daily(let hour, let minute):
            let time = String(format: "%02d:%02d", min(23, max(0, hour)), min(59, max(0, minute)))
            return AppLocalization.format("每天 %@", locale: locale, [time])
        case .weekly(let weekdays, let hour, let minute):
            let symbols = calendar.shortWeekdaySymbols
            let validDays = Set(weekdays.filter { (1...7).contains($0) }).sorted()
            let list = (validDays.isEmpty ? [2] : validDays).compactMap { day -> String? in
                guard symbols.indices.contains(day - 1) else { return nil }
                return symbols[day - 1]
            }.joined(separator: ", ")
            let time = String(format: "%02d:%02d", min(23, max(0, hour)), min(59, max(0, minute)))
            return AppLocalization.format("每周 %@ %@", locale: locale, [list, time])
        }
    }
}
