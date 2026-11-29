import EventKit
import Foundation
import ZislaCore

public struct CalendarItemReference: Codable, Equatable, Sendable {
    let kind: CalendarItemKind
    let identifier: String
    let identity: CalendarEventIdentity?
    let startDate: Date
    let isProjectedOccurrence: Bool

    public init?(_ item: CalendarEventSnapshot) {
        guard let identifier = item.sourceIdentifier, !identifier.isEmpty else { return nil }
        kind = item.kind
        self.identifier = identifier
        identity = item.eventIdentity
        startDate = item.startDate
        isProjectedOccurrence = item.isProjectedOccurrence
    }

    public func refersToSameItem(as other: Self) -> Bool {
        guard kind == other.kind, isProjectedOccurrence == other.isProjectedOccurrence else { return false }
        if isProjectedOccurrence { return identifier == other.identifier && startDate == other.startDate }
        if let identity, let otherIdentity = other.identity { return identifier == other.identifier && identity == otherIdentity }
        return identifier == other.identifier && (kind == .reminder || startDate == other.startDate)
    }

    func identifies(_ item: CalendarEventSnapshot) -> Bool {
        guard let reference = Self(item) else { return false }
        return refersToSameItem(as: reference)
    }

    func resolve(in store: EKEventStore, findMovedOccurrence: Bool = false) -> EKCalendarItem? {
        switch kind {
        case .reminder:
            return store.calendarItem(withIdentifier: identifier) as? EKReminder
        case .event:
            if let event = store.event(withIdentifier: identifier), matches(event) {
                return event
            }
            if let identity,
               let event = match(in: store.calendarItems(withExternalIdentifier: identity.eventIdentifier).compactMap { $0 as? EKEvent }) {
                return event
            }
            // An event identifier can resolve to the first occurrence of a recurring series.
            let calendar = identity.flatMap { store.calendar(withIdentifier: $0.calendarIdentifier) }
            let predicate = store.predicateForEvents(withStart: startDate.addingTimeInterval(-1),
                                                     end: startDate.addingTimeInterval(1), calendars: calendar.map { [$0] })
            if let original = match(in: store.events(matching: predicate)) { return original }
            guard findMovedOccurrence, identity?.occurrenceDate != nil, let calendar else { return nil }
            let year: TimeInterval = 366 * 24 * 60 * 60
            let moved = store.predicateForEvents(withStart: startDate.addingTimeInterval(-year),
                                                 end: startDate.addingTimeInterval(year), calendars: [calendar])
            return match(in: store.events(matching: moved))
        }
    }

    func read(in store: EKEventStore) -> CalendarEventSnapshot? {
        guard let item = resolve(in: store, findMovedOccurrence: true) else { return nil }
        if isProjectedOccurrence, let reminder = item as? EKReminder {
            let interval = DateInterval(start: startDate, duration: 1)
            return CalendarService.makeReminderSnapshots(from: [reminder], calendar: .current, dueWithin: interval)
                .first(where: identifies)
        }
        return CalendarService.snapshot(item)
    }

    private func matches(_ event: EKEvent) -> Bool {
        if let identity { return CalendarService.identity(for: event) == identity }
        return event.eventIdentifier == identifier && event.startDate == startDate
    }

    private func match(in events: [EKEvent]) -> EKEvent? {
        let candidates = events.filter(matches)
        let exact = candidates.filter { ($0.eventIdentifier ?? $0.calendarItemIdentifier) == identifier }
        if exact.count == 1 { return exact[0] }
        return candidates.count == 1 ? candidates[0] : nil
    }
}
