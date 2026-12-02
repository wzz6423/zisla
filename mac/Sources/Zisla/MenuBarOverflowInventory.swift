import AppKit
import ApplicationServices
import ZislaCore
import ZislaKit

struct MenuBarOverflowApplication: Equatable, Sendable {
    let pid: pid_t
    let bundleIdentifier: String
    let name: String
    let launchDate: Date?
}

struct MenuBarOverflowItem: Identifiable, Equatable, Sendable {
    let id: MenuBarOverflowItemID
    let name: String
    let pid: pid_t
    let token: UUID
}

enum MenuBarOverflowActionResult: Equatable, Sendable {
    case sent
    case permissionRequired
    case unavailable
    case unconfirmed
}

// Keep blocking AX calls and their element references off the main actor.
actor MenuBarOverflowInventory<Element> {
    struct Candidate {
        let id: MenuBarOverflowItemID
        let name: String
        let element: Element
        let canPress: Bool
    }

    let isTrusted: @Sendable () -> Bool
    let read: @Sendable (MenuBarOverflowApplication) -> [Candidate]
    let isSameElement: @Sendable (Element, Element) -> Bool
    let press: @Sendable (Element) -> Bool

    private struct Target {
        let application: MenuBarOverflowApplication
        let element: Element
        let item: MenuBarOverflowItem
    }

    private var targets: [MenuBarOverflowItemID: Target] = [:]

    init(
        isTrusted: @escaping @Sendable () -> Bool,
        read: @escaping @Sendable (MenuBarOverflowApplication) -> [Candidate],
        isSameElement: @escaping @Sendable (Element, Element) -> Bool,
        press: @escaping @Sendable (Element) -> Bool
    ) {
        self.isTrusted = isTrusted
        self.read = read
        self.isSameElement = isSameElement
        self.press = press
    }

    func refresh(_ applications: [MenuBarOverflowApplication]) -> [MenuBarOverflowItem] {
        var refreshed: [MenuBarOverflowItemID: Target] = [:]
        for apps in Dictionary(grouping: applications, by: \.bundleIdentifier).values where apps.count == 1 {
            guard !Task.isCancelled, isTrusted() else {
                targets.removeAll()
                return []
            }
            let app = apps[0]
            for candidates in Dictionary(grouping: read(app), by: \.id).values where candidates.count == 1 {
                let candidate = candidates[0]
                guard candidate.canPress else { continue }
                let existing = targets[candidate.id]
                let token = if let existing, existing.application == app,
                               isSameElement(existing.element, candidate.element) {
                    existing.item.token
                } else {
                    UUID()
                }
                let item = MenuBarOverflowItem(id: candidate.id, name: candidate.name, pid: app.pid, token: token)
                refreshed[item.id] = Target(application: app, element: candidate.element, item: item)
            }
        }
        guard !Task.isCancelled, isTrusted() else {
            targets.removeAll()
            return []
        }
        targets = refreshed
        return targets.values.map(\.item).sorted { lhs, rhs in
            let order = lhs.name.localizedStandardCompare(rhs.name)
            if order != .orderedSame { return order == .orderedAscending }
            if lhs.id.bundleIdentifier != rhs.id.bundleIdentifier {
                return lhs.id.bundleIdentifier < rhs.id.bundleIdentifier
            }
            return (lhs.id.source.rawValue, lhs.id.value) < (rhs.id.source.rawValue, rhs.id.value)
        }
    }

    func activate(_ item: MenuBarOverflowItem) -> MenuBarOverflowActionResult {
        guard isTrusted() else { return .permissionRequired }
        guard !Task.isCancelled, let target = targets[item.id], target.item.token == item.token else {
            return .unavailable
        }
        // The app may have replaced or disabled the selected element since we rendered it.
        let matches = read(target.application).filter { $0.id == item.id }
        guard !Task.isCancelled else { return .unavailable }
        guard isTrusted() else { return .permissionRequired }
        guard matches.count == 1, let candidate = matches.first,
              candidate.canPress, isSameElement(candidate.element, target.element)
        else { return .unavailable }
        return press(candidate.element) ? .sent : .unconfirmed
    }
}

extension MenuBarOverflowInventory where Element == AXUIElement {
    static func system() -> MenuBarOverflowInventory {
        MenuBarOverflowInventory(
            isTrusted: { AccessibilityPermission.isTrusted },
            read: readStatusItems,
            isSameElement: { CFEqual($0, $1) },
            press: { AXUIElementPerformAction($0, kAXPressAction as CFString) == .success }
        )
    }

    private static func readStatusItems(_ application: MenuBarOverflowApplication) -> [Candidate] {
        guard let runningApp = NSRunningApplication(processIdentifier: application.pid),
              !runningApp.isTerminated,
              runningApp.bundleIdentifier == application.bundleIdentifier,
              runningApp.launchDate == application.launchDate
        else { return [] }

        let app = AXUIElementCreateApplication(application.pid)
        AXUIElementSetMessagingTimeout(app, 0.15)
        guard let extras = attribute(kAXExtrasMenuBarAttribute, of: app),
              CFGetTypeID(extras) == AXUIElementGetTypeID()
        else { return [] }

        let extrasElement = extras as! AXUIElement
        AXUIElementSetMessagingTimeout(extrasElement, 0.15)
        guard let items = attribute(kAXChildrenAttribute, of: extrasElement) as? [AXUIElement] else { return [] }

        return items.compactMap { element in
            var pid: pid_t = 0
            guard AXUIElementGetPid(element, &pid) == .success, pid == application.pid else { return nil }
            AXUIElementSetMessagingTimeout(element, 0.15)

            let id = label(kAXIdentifierAttribute, of: element)
            let title = label(kAXTitleAttribute, of: element)
            let description = label(kAXDescriptionAttribute, of: element)
            let source: MenuBarOverflowItemID.Source
            let value: String
            if let id {
                (source, value) = (.identifier, id)
            } else if items.count == 1 {
                (source, value) = (.soleItem, "")
            } else if let title {
                (source, value) = (.title, title)
            } else if let description {
                (source, value) = (.description, description)
            } else {
                return nil
            }

            let name = title ?? description ?? application.name
            var actions: CFArray?
            let canPress = AXUIElementCopyActionNames(element, &actions) == .success
                && (actions as? [String])?.contains(kAXPressAction) == true
                && (attribute(kAXEnabledAttribute, of: element) as? Bool) != false
            return Candidate(
                id: MenuBarOverflowItemID(
                    bundleIdentifier: application.bundleIdentifier, source: source, value: value
                ),
                name: name == application.name ? name : "\(application.name) – \(name)",
                element: element,
                canPress: canPress
            )
        }
    }

    private static func attribute(_ name: String, of element: AXUIElement) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
        return value
    }

    private static func label(_ name: String, of element: AXUIElement) -> String? {
        guard let value = attribute(name, of: element) as? String else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
