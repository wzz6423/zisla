import AppKit
import ApplicationServices
import Foundation
import ZislaKit

/// On-demand, strictly bounded Accessibility snapshot and direct AX executor.
/// Architecture informed by Freefall (MIT, walidboulanouar/freefall): bounded single-window walk,
/// short per-app messaging timeout, zero background polling, and local password-field rect masking.
@MainActor
final class GlideAccessibility {
    struct ElementInfo: Equatable, Sendable {
        let index: Int
        let role: String
        let title: String
        let center: CGPoint
        let isSecure: Bool
        let pid: pid_t
        var axRole = ""

        var summaryLine: String {
            let safeTitle = title.replacingOccurrences(of: "\"", with: "'")
            return "#\(index) \(role) \"\(safeTitle)\" (\(Int(center.x)),\(Int(center.y)))"
        }
    }

    // AX references are immutable handles. Only publish them after the worker completes its walk.
    struct Snapshot: @unchecked Sendable {
        let appName: String
        let pid: pid_t
        let elements: [ElementInfo]
        let secureRects: [CGRect]
        fileprivate let refs: [Int: AXUIElement]

        var promptSummary: String {
            GlideAccessibility.promptSummary(appName: appName, elements: elements)
        }

        func element(id: Int) -> (info: ElementInfo, ref: AXUIElement)? {
            guard let info = elements.first(where: { $0.index == id }), let ref = refs[id] else { return nil }
            return (info, ref)
        }
    }

    nonisolated static func promptSummary(appName: String, elements: [ElementInfo]) -> String {
        guard !elements.isEmpty else {
            return "No AX IDs are available for this window. Use coordinates from the image for pointer actions. Do not use press or fill."
        }
        let header = "Target app: \(appName). Interactive elements (use press #id or fill #id \"text\"):"
        let rows = elements.map(\.summaryLine).joined(separator: "\n")
        return header + "\n" + rows
    }

    nonisolated private static let interactiveRoles: Set<String> = [
        kAXButtonRole, kAXRadioButtonRole, kAXCheckBoxRole, kAXPopUpButtonRole,
        kAXMenuButtonRole, kAXMenuItemRole, kAXTextFieldRole, kAXTextAreaRole,
        kAXComboBoxRole, kAXSliderRole, kAXIncrementorRole, kAXTabGroupRole,
        "AXLink", "AXTab", "AXSwitch", "AXSearchField", "AXDisclosureTriangle",
        "AXRow", "AXCell", "AXOutlineRow",
    ]

    nonisolated private static let maxVisitedNodes = 400
    nonisolated private static let maxElements = 56
    nonisolated private static let maxDepth = 13

    private(set) var latest: Snapshot?

    func capture(in window: GlideWindow, name: String) async throws -> Snapshot {
        let snapshot = try await Self.scan(window: window, name: name)
        try Task.checkCancellation()
        latest = snapshot
        return snapshot
    }

    nonisolated private static func scan(window: GlideWindow, name: String) async throws -> Snapshot {
        let displayBounds = window.bounds
        let pid = window.pid
        var roots = [try window.validate()]
        if let focused = window.focusedElement, window.contains(focused) {
            roots.append(focused)
        }

        var elements: [ElementInfo] = []
        var refs: [Int: AXUIElement] = [:]
        var secureRects: [CGRect] = []
        var visited = 0
        var seenHashes = Set<CFHashCode>()
        var queue: [(element: AXUIElement, depth: Int)] = roots.map { ($0, 0) }
        var head = 0

        while head < queue.count, visited < Self.maxVisitedNodes, elements.count < Self.maxElements {
            try Task.checkCancellation()
            let (node, depth) = queue[head]
            head += 1
            let hash = CFHash(node)
            guard seenHashes.insert(hash).inserted else { continue }
            visited += 1

            let role = stringAttribute(kAXRoleAttribute, of: node) ?? ""
            let subrole = stringAttribute(kAXSubroleAttribute, of: node) ?? ""
            let isSecure = subrole == kAXSecureTextFieldSubrole || role == "AXSecureTextField"

            if isSecure || Self.interactiveRoles.contains(role),
               let rect = frame(of: node), rect.width >= 4, rect.height >= 4 {
                if isSecure {
                    secureRects.append(rect)
                } else if displayBounds.intersects(rect) {
                    let visible = rect.intersection(displayBounds)
                    if visible.width >= 4, visible.height >= 4 {
                        let title = Self.displayTitle(of: node, role: role)
                        if !title.isEmpty || role == kAXTextFieldRole || role == kAXTextAreaRole || role == kAXComboBoxRole {
                            let idx = elements.count + 1
                            let cx = ((visible.midX - displayBounds.minX) / displayBounds.width * 999)
                                .clampedToUnitThousand()
                            let cy = ((visible.midY - displayBounds.minY) / displayBounds.height * 999)
                                .clampedToUnitThousand()
                            let info = ElementInfo(
                                index: idx,
                                role: Self.shortRole(role),
                                title: String(title.prefix(48)),
                                center: CGPoint(x: cx, y: cy),
                                isSecure: false,
                                pid: pid,
                                axRole: role
                            )
                            elements.append(info)
                            refs[idx] = node
                        }
                    }
                }
            }

            if depth < Self.maxDepth, !isSecure, let children = children(of: node) {
                for child in children.prefix(32) {
                    queue.append((child, depth + 1))
                }
            }
        }

        return Snapshot(
            appName: name,
            pid: pid,
            elements: elements,
            secureRects: secureRects,
            refs: refs
        )
    }

    func target(for id: Int, in window: GlideWindow) throws -> GlideTarget {
        guard let entry = latest?.element(id: id), entry.info.pid == window.pid, window.contains(entry.ref),
              let role = Self.stringAttribute(kAXRoleAttribute, of: entry.ref) else { throw GlideError.changed }
        let subrole = Self.stringAttribute(kAXSubroleAttribute, of: entry.ref)
        guard !entry.info.isSecure, role != "AXSecureTextField", subrole != kAXSecureTextFieldSubrole else { throw GlideError.secure }
        let app = NSRunningApplication(processIdentifier: entry.info.pid)
        let sensitiveApp = GlideInput.requiresReview(bundleIdentifier: app?.bundleIdentifier)
        return GlideTarget(
            pid: entry.info.pid,
            label: entry.info.title,
            requiresReview: sensitiveApp,
            identity: CFHash(entry.ref)
        )
    }

    func press(id: Int, in window: GlideWindow) async throws {
        guard let entry = latest?.element(id: id) else { throw GlideError.changed }
        let result = AXUIElementPerformAction(entry.ref, kAXPressAction as CFString)
        if result == .success { return }
        let click = GlideStep.Action.click(entry.info.center, count: 1)
        guard result == .actionUnsupported, try GlideInput.target(click, in: window).identity == CFHash(entry.ref)
        else { throw GlideError.changed }
        try await GlideInput.post(click, in: window)
    }

    func fill(id: Int, text: String, in window: GlideWindow) async throws {
        guard let entry = latest?.element(id: id), entry.info.role == "field" else { throw GlideError.changed }
        var settable = DarwinBoolean(false)
        if AXUIElementIsAttributeSettable(entry.ref, kAXValueAttribute as CFString, &settable) == .success,
           settable.boolValue,
           AXUIElementSetAttributeValue(entry.ref, kAXValueAttribute as CFString, text as CFTypeRef) == .success {
            return
        }
        // Never focus another app to type. Only an existing target-app field can receive this fallback.
        let action = try Self.checkedFillAction(text, field: entry.ref, focused: window.focusedElement)
        try await GlideInput.post(action, in: window)
    }

    nonisolated static func checkedFillAction(_ text: String, field: AXUIElement, focused: AXUIElement?) throws -> GlideStep.Action {
        guard let focused, CFEqual(field, focused) else { throw GlideError.changed }
        return .type(text)
    }

    func clear() {
        latest = nil
    }

    nonisolated private static func displayTitle(of element: AXUIElement, role: String = "") -> String {
        var keys = [kAXTitleAttribute, kAXDescriptionAttribute, "AXPlaceholderValue", kAXHelpAttribute]
        if ![kAXTextFieldRole, kAXTextAreaRole, kAXComboBoxRole, "AXSearchField"].contains(role) {
            keys.append(kAXValueAttribute)
        }
        for key in keys {
            if let value = stringAttribute(key, of: element)?.trimmingCharacters(in: .whitespacesAndNewlines),
               !value.isEmpty {
                return value
            }
        }
        return ""
    }

    nonisolated private static func shortRole(_ role: String) -> String {
        switch role {
        case kAXButtonRole, kAXMenuButtonRole, kAXPopUpButtonRole: "btn"
        case kAXTextFieldRole, kAXTextAreaRole, kAXComboBoxRole, "AXSearchField": "field"
        case kAXCheckBoxRole, "AXSwitch": "toggle"
        case kAXMenuItemRole: "menu"
        case "AXLink": "link"
        case "AXTab": "tab"
        default: role.hasPrefix("AX") ? String(role.dropFirst(2)).lowercased() : role.lowercased()
        }
    }

    nonisolated private static func stringAttribute(_ name: String, of element: AXUIElement) -> String? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
        return value as? String
    }

    nonisolated static func elementAttribute(_ name: String, of element: AXUIElement) -> AXUIElement? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success,
              let value, CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return unsafeDowncast(value, to: AXUIElement.self)
    }

    nonisolated private static func children(of element: AXUIElement) -> [AXUIElement]? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXChildrenAttribute as CFString, &value) == .success,
              let list = value as? [AXUIElement] else { return nil }
        return list
    }

    nonisolated static func frame(of element: AXUIElement) -> CGRect? {
        var posRef: CFTypeRef?
        var sizeRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXPositionAttribute as CFString, &posRef) == .success,
              AXUIElementCopyAttributeValue(element, kAXSizeAttribute as CFString, &sizeRef) == .success,
              let posValue = posRef, CFGetTypeID(posValue) == AXValueGetTypeID(),
              let sizeValue = sizeRef, CFGetTypeID(sizeValue) == AXValueGetTypeID() else { return nil }
        var origin = CGPoint.zero
        var size = CGSize.zero
        guard AXValueGetValue(unsafeDowncast(posValue, to: AXValue.self), .cgPoint, &origin),
              AXValueGetValue(unsafeDowncast(sizeValue, to: AXValue.self), .cgSize, &size),
              origin.x.isFinite, origin.y.isFinite, size.width.isFinite, size.height.isFinite else { return nil }
        return CGRect(origin: origin, size: size)
    }
}

private extension CGFloat {
    func clampedToUnitThousand() -> CGFloat {
        Swift.min(Swift.max(self, 0), 999)
    }
}
