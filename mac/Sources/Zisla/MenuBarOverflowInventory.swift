import AppKit
import ApplicationServices
import ZislaCore
import ZislaKit

struct MenuBarOverflowApplication: Equatable, Sendable {
    static let menuBarAgentID = "com.apple.MenuBarAgent"

    let pid: pid_t
    let bundleIdentifier: String
    let name: String
    let launchDate: Date?

    var isMenuBarAgent: Bool { bundleIdentifier == Self.menuBarAgentID }
}

struct MenuBarOverflowItem: Identifiable, Equatable, Sendable {
    let id: MenuBarOverflowItemID
    let name: String
    let pid: pid_t
    let token: UUID
    let bounds: CGRect?
    let action: MenuBarOverflowAXAction?
    var hasSystemSlot: Bool
}

enum MenuBarOverflowAXAction: Equatable, Sendable {
    case press
    case showMenu
}

struct MenuBarOverflowInventoryScope: Sendable {
    var menuBarFrame: CGRect = .zero
    var visibleRegions: [CGRect] = []
    var excludedStatusItems: [CGRect] = []

    func contains(_ bounds: CGRect) -> Bool {
        !bounds.isEmpty && visibleRegions.contains { $0.contains(bounds) }
    }

    static func matches(_ lhs: CGRect, _ rhs: CGRect) -> Bool {
        abs(lhs.minX - rhs.minX) <= 1 && abs(lhs.maxX - rhs.maxX) <= 1
            && abs(lhs.minY - rhs.minY) <= 1 && abs(lhs.maxY - rhs.maxY) <= 1
    }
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
        let action: MenuBarOverflowAXAction?
        var bounds: CGRect? = nil
    }

    let isTrusted: @Sendable () -> Bool
    let read: @Sendable (MenuBarOverflowApplication, MenuBarOverflowInventoryScope) -> [Candidate]
    let isSameElement: @Sendable (Element, Element) -> Bool
    let press: @Sendable (Element, MenuBarOverflowAXAction) -> Bool

    private struct Target {
        let application: MenuBarOverflowApplication
        let element: Element
        var item: MenuBarOverflowItem
        var matchingHost: HostSlot?
    }

    private struct HostSlot {
        let application: MenuBarOverflowApplication
        let element: Element
        let item: MenuBarOverflowItem
    }

    private var targets: [MenuBarOverflowItemID: Target] = [:]
    private var scope = MenuBarOverflowInventoryScope()

    init(
        isTrusted: @escaping @Sendable () -> Bool,
        read: @escaping @Sendable (MenuBarOverflowApplication, MenuBarOverflowInventoryScope) -> [Candidate],
        isSameElement: @escaping @Sendable (Element, Element) -> Bool,
        press: @escaping @Sendable (Element, MenuBarOverflowAXAction) -> Bool
    ) {
        self.isTrusted = isTrusted
        self.read = read
        self.isSameElement = isSameElement
        self.press = press
    }

    func refresh(
        _ applications: [MenuBarOverflowApplication], scope: MenuBarOverflowInventoryScope = MenuBarOverflowInventoryScope()
    ) -> [MenuBarOverflowItem] {
        var refreshed: [MenuBarOverflowItemID: Target] = [:]
        for apps in Dictionary(grouping: applications, by: \.bundleIdentifier).values where apps.count == 1 {
            guard !Task.isCancelled, isTrusted() else {
                targets.removeAll()
                return []
            }
            let app = apps[0]
            for candidates in Dictionary(grouping: read(app, scope), by: \.id).values where candidates.count == 1 {
                let candidate = candidates[0]
                let existing = targets[candidate.id]
                let token = if let existing, existing.application == app,
                               isSameElement(existing.element, candidate.element) {
                    existing.item.token
                } else {
                    UUID()
                }
                let item = MenuBarOverflowItem(
                    id: candidate.id, name: candidate.name, pid: app.pid, token: token,
                    bounds: candidate.bounds, action: candidate.action, hasSystemSlot: app.isMenuBarAgent
                )
                refreshed[item.id] = Target(application: app, element: candidate.element, item: item)
            }
        }
        guard !Task.isCancelled, isTrusted() else {
            targets.removeAll()
            return []
        }
        self.scope = scope
        let hostedItems = refreshed.values.filter { $0.application.isMenuBarAgent }.map(\.item)
        let appItems = refreshed.values.filter { !$0.application.isMenuBarAgent }.map(\.item)
        for hosted in hostedItems {
            guard let bounds = hosted.bounds else { continue }
            let matching = appItems.filter { item in
                item.bounds.map { MenuBarOverflowInventoryScope.matches(bounds, $0) } == true
            }
            guard matching.count == 1, let app = matching.first else { continue }
            if app.action != nil || hosted.action == nil {
                guard let host = refreshed[hosted.id] else { continue }
                refreshed[app.id]?.item.hasSystemSlot = true
                refreshed[app.id]?.matchingHost = HostSlot(application: host.application, element: host.element, item: host.item)
                refreshed.removeValue(forKey: hosted.id)
            } else {
                refreshed.removeValue(forKey: app.id)
            }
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
        guard !Task.isCancelled, let action = item.action,
              let target = targets[item.id], target.item.token == item.token, target.item.action == action
        else {
            return .unavailable
        }
        // The app may have replaced or disabled the selected element since we rendered it.
        let matches = read(target.application, scope).filter { $0.id == item.id }
        guard !Task.isCancelled else { return .unavailable }
        guard isTrusted() else { return .permissionRequired }
        guard matches.count == 1, let candidate = matches.first,
              candidate.action == action, isSameElement(candidate.element, target.element)
        else { return .unavailable }
        return press(candidate.element, action) ? .sent : .unconfirmed
    }

    func stillOccupiesMenuSlot(_ item: MenuBarOverflowItem) -> Bool {
        guard isTrusted(), !Task.isCancelled, let bounds = item.bounds,
              let target = targets[item.id], target.item == item
        else { return false }
        guard matchesMenuSlot(application: target.application, element: target.element, id: item.id, bounds: bounds)
        else { return false }
        if let host = target.matchingHost {
            guard matchesMenuSlot(application: host.application, element: host.element, id: host.item.id, bounds: host.item.bounds)
            else { return false }
        }
        return !Task.isCancelled && isTrusted()
    }

    private func matchesMenuSlot(
        application: MenuBarOverflowApplication, element: Element, id: MenuBarOverflowItemID, bounds: CGRect?
    ) -> Bool {
        let matches = read(application, scope).filter { $0.id == id }
        return matches.count == 1 && matches.first.map {
            isSameElement($0.element, element) && $0.bounds == bounds
        } == true
    }
}

extension MenuBarOverflowInventory where Element == AXUIElement {
    static func system() -> MenuBarOverflowInventory {
        MenuBarOverflowInventory(
            isTrusted: { AccessibilityPermission.isTrusted },
            read: readStatusItems,
            isSameElement: { CFEqual($0, $1) },
            press: { element, action in
                let name = action == .press ? kAXPressAction : kAXShowMenuAction
                return AXUIElementPerformAction(element, name as CFString) == .success
            }
        )
    }

    private static func readStatusItems(
        _ application: MenuBarOverflowApplication, _ scope: MenuBarOverflowInventoryScope
    ) -> [Candidate] {
        guard let runningApp = NSRunningApplication(processIdentifier: application.pid),
              !runningApp.isTerminated,
              runningApp.bundleIdentifier == application.bundleIdentifier,
              runningApp.launchDate == application.launchDate
        else { return [] }

        let app = AXUIElementCreateApplication(application.pid)
        AXUIElementSetMessagingTimeout(app, 0.15)
        if application.isMenuBarAgent {
            guard #available(macOS 27.0, *),
                  runningApp.bundleURL?.path == "/System/Library/CoreServices/MenuBarAgent.app"
            else { return [] }
            return readHostedItems(in: app, application: application, scope: scope)
        }
        guard let extras = attribute(kAXExtrasMenuBarAttribute, of: app),
              CFGetTypeID(extras) == AXUIElementGetTypeID()
        else { return [] }

        let extrasElement = extras as! AXUIElement
        AXUIElementSetMessagingTimeout(extrasElement, 0.15)
        let items = children(of: extrasElement).flatMap { element in
            let role = label(kAXRoleAttribute, of: element)
            if role == kAXGroupRole || role == kAXMenuBarRole {
                let nested = children(of: element)
                if !nested.isEmpty { return nested }
            }
            return [element]
        }
        return items.compactMap {
            candidate(for: $0, application: application, isSoleItem: items.count == 1)
        }
    }

    private static func readHostedItems(
        in app: AXUIElement, application: MenuBarOverflowApplication, scope: MenuBarOverflowInventoryScope
    ) -> [Candidate] {
        guard !scope.menuBarFrame.isEmpty else { return [] }
        let windows = attribute(kAXWindowsAttribute, of: app) as? [AXUIElement] ?? []
        return windows.flatMap { window -> [Candidate] in
            AXUIElementSetMessagingTimeout(window, 0.15)
            if let frame = bounds(of: window),
               (!frame.intersects(scope.menuBarFrame) || frame.height > scope.menuBarFrame.height + 4) {
                return []
            }
            return children(of: window).flatMap { hostedItems(in: $0, application: application, scope: scope, depth: 2) }
        }
    }

    private static func hostedItems(
        in element: AXUIElement, application: MenuBarOverflowApplication, scope: MenuBarOverflowInventoryScope, depth: Int
    ) -> [Candidate] {
        AXUIElementSetMessagingTimeout(element, 0.15)
        let role = label(kAXRoleAttribute, of: element)
        var item: Candidate?
        if role == kAXMenuBarItemRole || role == kAXButtonRole || role == "AXMenuExtra" || role == kAXGroupRole {
            if let candidate = candidate(for: element, application: application, isSoleItem: false),
               let frame = candidate.bounds, frame.width <= 480, scope.contains(frame),
               !scope.excludedStatusItems.contains(where: { MenuBarOverflowInventoryScope.matches($0, frame) }) {
                if candidate.action != nil { return [candidate] }
                item = candidate
            }
        }
        if depth > 0, role == kAXGroupRole || role == kAXMenuBarRole {
            let nested = children(of: element).flatMap {
                hostedItems(in: $0, application: application, scope: scope, depth: depth - 1)
            }
            if !nested.isEmpty { return nested }
        }
        return item.map { [$0] } ?? []
    }

    private static func candidate(
        for element: AXUIElement, application: MenuBarOverflowApplication, isSoleItem: Bool
    ) -> Candidate? {
        var pid: pid_t = 0
        guard AXUIElementGetPid(element, &pid) == .success, pid == application.pid else { return nil }
        AXUIElementSetMessagingTimeout(element, 0.15)
        let id = label(kAXIdentifierAttribute, of: element)
        let title = label(kAXTitleAttribute, of: element)
        let description = label(kAXDescriptionAttribute, of: element) ?? label(kAXHelpAttribute, of: element)
        let identity: (source: MenuBarOverflowItemID.Source, value: String)
        if let id {
            identity = (.identifier, id)
        } else if isSoleItem {
            identity = (.soleItem, "")
        } else if let title {
            identity = (.title, title)
        } else if let description {
            identity = (.description, description)
        } else {
            return nil
        }
        let label = title ?? description ?? application.name
        let name = application.isMenuBarAgent || label == application.name ? label : "\(application.name) – \(label)"
        var values: CFArray?
        let action: MenuBarOverflowAXAction?
        if AXUIElementCopyActionNames(element, &values) == .success,
           attribute(kAXEnabledAttribute, of: element) as? Bool != false,
           let actions = values as? [String] {
            if actions.contains(kAXPressAction) { action = .press }
            else if actions.contains(kAXShowMenuAction) { action = .showMenu }
            else { action = nil }
        } else { action = nil }
        return Candidate(
            id: MenuBarOverflowItemID(
                bundleIdentifier: application.bundleIdentifier, source: identity.source, value: identity.value
            ),
            name: name,
            element: element,
            action: action,
            bounds: bounds(of: element)
        )
    }

    private static func children(of element: AXUIElement) -> [AXUIElement] {
        AXUIElementSetMessagingTimeout(element, 0.15)
        return attribute(kAXChildrenAttribute, of: element) as? [AXUIElement] ?? []
    }

    private static func bounds(of element: AXUIElement) -> CGRect? {
        guard let position = attribute(kAXPositionAttribute, of: element), CFGetTypeID(position) == AXValueGetTypeID(),
              let size = attribute(kAXSizeAttribute, of: element), CFGetTypeID(size) == AXValueGetTypeID()
        else { return nil }
        var point = CGPoint.zero
        var dimensions = CGSize.zero
        guard AXValueGetValue(position as! AXValue, .cgPoint, &point),
              AXValueGetValue(size as! AXValue, .cgSize, &dimensions),
              point.x.isFinite, point.y.isFinite, dimensions.width.isFinite, dimensions.height.isFinite,
              dimensions.width > 0, dimensions.height > 0
        else { return nil }
        return CGRect(origin: point, size: dimensions)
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
