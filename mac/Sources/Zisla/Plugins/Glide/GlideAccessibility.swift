import AppKit
import ApplicationServices
import Foundation
import os.lock
import ZislaKit

/// On-demand, strictly bounded Accessibility snapshot and direct AX executor.
/// Architecture informed by Freefall (MIT, walidboulanouar/freefall): bounded single-window walk,
/// short per-app messaging timeout, zero background polling, and local password-field rect masking.
@MainActor
final class GlideAccessibility {
    private struct ElectronLaunch: Hashable, Sendable {
        let pid: pid_t
        let launchDate: Date?
    }

    nonisolated private static let wokenElectronApps = OSAllocatedUnfairLock(initialState: Set<ElectronLaunch>())

    struct ElementInfo: Equatable, Sendable {
        let index: Int
        let role: String
        let title: String
        let center: CGPoint
        let isSecure: Bool
        let pid: pid_t
        var axRole = ""
        var inputFrame: CGRect?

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
        let rows = elements.prefix(80).map(\.summaryLine).joined(separator: "\n")
        return header + "\n" + rows
    }

    nonisolated private static let interactiveRoles: Set<String> = [
        kAXButtonRole, kAXRadioButtonRole, kAXCheckBoxRole, kAXPopUpButtonRole,
        kAXMenuButtonRole, kAXMenuItemRole, kAXTextFieldRole, kAXTextAreaRole,
        kAXComboBoxRole, kAXSliderRole, kAXIncrementorRole, kAXTabGroupRole,
        "AXLink", "AXTab", "AXSwitch", "AXSearchField", "AXDisclosureTriangle",
        "AXRow", "AXCell", "AXOutlineRow",
    ]

    nonisolated private static let descendantLabelRoles: Set<String> = [
        "AXRow", "AXOutlineRow", "AXCell", kAXGroupRole,
    ]

    nonisolated private static let maxVisitedNodes = 1200
    nonisolated private static let maxElements = 120
    nonisolated private static let maxDepth = 24
    nonisolated private static let maxChildrenPerNode = 48
    nonisolated private static let scanTimeBudget: Duration = .milliseconds(300)

    private(set) var latest: Snapshot?

    func capture(in window: GlideWindow, name: String) async throws -> Snapshot {
        let snapshot = try await Self.scan(window: window, name: name)
        try Task.checkCancellation()
        latest = snapshot
        return snapshot
    }

    nonisolated static func isElectronBundle(at bundleURL: URL?) -> Bool {
        guard let bundleURL else { return false }
        let framework = bundleURL.appendingPathComponent("Contents/Frameworks/Electron Framework.framework")
        return FileManager.default.fileExists(atPath: framework.path)
    }

    nonisolated private static func wakeElectronIfNeeded(pid: pid_t) {
        guard let app = NSRunningApplication(processIdentifier: pid),
              isElectronBundle(at: app.bundleURL) else { return }
        let launch = ElectronLaunch(pid: pid, launchDate: app.launchDate)
        let shouldAttempt = wokenElectronApps.withLock { $0.insert(launch).inserted }
        guard shouldAttempt else { return }
        let element = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(element, 0.06)
        var existing: CFTypeRef?
        if AXUIElementCopyAttributeValue(element, "AXManualAccessibility" as CFString, &existing) == .success,
           existing as? Bool == true {
            return
        }
        // Electron exposes its rendered DOM tree only after AXManualAccessibility is enabled.
        _ = AXUIElementSetAttributeValue(element, "AXManualAccessibility" as CFString, kCFBooleanTrue)
    }

    nonisolated static func shouldIncludePressable(
        role: String,
        visibleRect: CGRect,
        windowBounds: CGRect,
        title: String,
        supportsPress: Bool
    ) -> Bool {
        guard role == kAXGroupRole || role == kAXStaticTextRole,
              supportsPress,
              !title.isEmpty else { return false }
        if role == kAXGroupRole {
            return visibleRect.width < windowBounds.width * 0.92
                || visibleRect.height < windowBounds.height * 0.92
        }
        return true
    }

    nonisolated static func composeDescendantLabels(_ labels: [String]) -> String {
        labels
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .prefix(2)
            .joined(separator: " ")
    }

    nonisolated static func hitMatchesTarget<Node>(
        hit: Node,
        target: Node,
        maxHops: Int = 6,
        equals: (Node, Node) -> Bool,
        parentOf: (Node) -> Node?
    ) -> Bool {
        var current: Node? = hit
        for _ in 0...maxHops {
            guard let node = current else { return false }
            if equals(node, target) { return true }
            current = parentOf(node)
        }
        return false
    }

    nonisolated private static func scan(window: GlideWindow, name: String) async throws -> Snapshot {
        let displayBounds = window.bounds
        let pid = window.pid
        wakeElectronIfNeeded(pid: pid)
        var roots = [try window.validate()]
        if let focused = window.focusedElement, window.contains(focused) {
            roots.append(focused)
        }

        let deadline = ContinuousClock.now + Self.scanTimeBudget
        var elements: [ElementInfo] = []
        var refs: [Int: AXUIElement] = [:]
        var secureRects: [CGRect] = []
        var visited = 0
        var seenHashes = Set<CFHashCode>()
        var queue: [(element: AXUIElement, depth: Int)] = roots.map { ($0, 0) }
        var head = 0

        while head < queue.count,
              visited < Self.maxVisitedNodes,
              elements.count < Self.maxElements,
              ContinuousClock.now < deadline {
            try Task.checkCancellation()
            let (node, depth) = queue[head]
            head += 1
            let hash = CFHash(node)
            guard seenHashes.insert(hash).inserted else { continue }
            visited += 1

            let role = stringAttribute(kAXRoleAttribute, of: node) ?? ""
            let subrole = stringAttribute(kAXSubroleAttribute, of: node) ?? ""
            let isSecure = subrole == kAXSecureTextFieldSubrole || role == "AXSecureTextField"
            let isInteractive = Self.interactiveRoles.contains(role)
            let isPressableCandidate = role == kAXGroupRole || role == kAXStaticTextRole
            var nodeFrame: CGRect?

            if isSecure || isInteractive || isPressableCandidate,
               let rect = frame(of: node), rect.width >= 4, rect.height >= 4 {
                nodeFrame = rect
                if isSecure {
                    secureRects.append(rect)
                } else if displayBounds.intersects(rect) {
                    let visible = rect.intersection(displayBounds)
                    if visible.width >= 4, visible.height >= 4 {
                        let include: Bool
                        let title: String
                        if isInteractive {
                            let rawTitle = Self.displayTitle(of: node, role: role)
                            if rawTitle.isEmpty, role == kAXButtonRole, subrole == "AXCloseButton" || subrole == "AXMinimizeButton" {
                                title = subrole == "AXCloseButton" ? "关闭" : "最小化"
                            } else {
                                title = rawTitle
                            }
                            include = true
                        } else if role == kAXGroupRole,
                                  visible.width >= displayBounds.width * 0.92,
                                  visible.height >= displayBounds.height * 0.92 {
                            title = ""
                            include = false
                        } else {
                            title = Self.displayTitle(of: node, role: role)
                            include = shouldIncludePressable(
                                role: role,
                                visibleRect: visible,
                                windowBounds: displayBounds,
                                title: title,
                                supportsPress: !title.isEmpty && supportsPress(node)
                            )
                        }
                        if include, let roles = Self.snapshotRole(role, subrole: subrole, title: title) {
                            let idx = elements.count + 1
                            let cx = ((visible.midX - displayBounds.minX) / displayBounds.width * 999)
                                .clampedToUnitThousand()
                            let cy = ((visible.midY - displayBounds.minY) / displayBounds.height * 999)
                                .clampedToUnitThousand()
                            let info = ElementInfo(
                                index: idx,
                                role: roles.short,
                                title: String(title.prefix(48)),
                                center: CGPoint(x: cx, y: cy),
                                isSecure: false,
                                pid: pid,
                                axRole: roles.ax,
                                inputFrame: roles.short == "field" ? CGRect(
                                    x: (visible.minX - displayBounds.minX) / displayBounds.width * 1000,
                                    y: (visible.minY - displayBounds.minY) / displayBounds.height * 1000,
                                    width: visible.width / displayBounds.width * 1000,
                                    height: visible.height / displayBounds.height * 1000
                                ) : nil
                            )
                            elements.append(info)
                            refs[idx] = node
                        }
                    }
                }
            }

            if role == kAXMenuRole {
                let rect = nodeFrame ?? frame(of: node)
                if rect == nil || rect!.width <= 0 || rect!.height <= 0 { continue }
            }

            if depth < Self.maxDepth, !isSecure {
                let nextChildren: [AXUIElement]?
                if role == kAXTableRole || role == kAXOutlineRole,
                   let visibleRows = elementArrayAttribute("AXVisibleRows", of: node),
                   !visibleRows.isEmpty {
                    nextChildren = visibleRows
                } else {
                    nextChildren = children(of: node)
                }
                if let nextChildren {
                    for child in nextChildren.prefix(Self.maxChildrenPerNode) {
                        queue.append((child, depth + 1))
                    }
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
        // An app can reuse the same AX object for a different button between clicks.
        if entry.info.role != "field" {
            guard role == entry.info.axRole, Self.displayTitle(of: entry.ref, role: role).prefix(48) == entry.info.title
            else { throw GlideError.changed }
        }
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
        guard result == .actionUnsupported else { throw GlideError.changed }
        // Keep GlideInput's window containment and secure-field checks before matching ancestor rows or groups.
        _ = try GlideInput.target(click, in: window)
        let location = GlideStep.location(entry.info.center, in: window.bounds)
        var hit: AXUIElement?
        guard AXUIElementCopyElementAtPosition(AXUIElementCreateApplication(window.pid), Float(location.x), Float(location.y), &hit) == .success,
              let hit,
              Self.hitMatchesTarget(
                  hit: hit,
                  target: entry.ref,
                  equals: { CFEqual($0, $1) },
                  parentOf: { Self.elementAttribute(kAXParentAttribute, of: $0) }
              )
        else { throw GlideError.changed }
        try await GlideInput.post(click, in: window)
    }

    func fill(id: Int, text: String, in window: GlideWindow) async throws {
        guard let entry = latest?.element(id: id), entry.info.role == "field" else { throw GlideError.changed }
        var settable = DarwinBoolean(false)
        if AXUIElementIsAttributeSettable(entry.ref, kAXValueAttribute as CFString, &settable) == .success,
           settable.boolValue {
            var focusSettable = DarwinBoolean(false)
            if AXUIElementIsAttributeSettable(entry.ref, kAXFocusedAttribute as CFString, &focusSettable) == .success,
               focusSettable.boolValue {
                _ = AXUIElementSetAttributeValue(entry.ref, kAXFocusedAttribute as CFString, kCFBooleanTrue)
            }
            if AXUIElementSetAttributeValue(entry.ref, kAXValueAttribute as CFString, text as CFTypeRef) == .success {
                return
            }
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

    nonisolated private static func supportsPress(_ element: AXUIElement) -> Bool {
        var names: CFArray?
        guard AXUIElementCopyActionNames(element, &names) == .success,
              let actions = names as? [String] else { return false }
        return actions.contains(kAXPressAction)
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
        guard descendantLabelRoles.contains(role) else { return "" }
        return descendantText(of: element)
    }

    nonisolated static func descendantText(of element: AXUIElement) -> String {
        guard let initialChildren = children(of: element) else { return "" }
        // AppKit rows and custom pressable groups often hold their text in child AXStaticText nodes.
        var queue = Array(initialChildren.prefix(10))
        var head = 0
        var visited = 0
        var labels: [String] = []
        while head < queue.count, visited < 10, labels.count < 2 {
            let child = queue[head]
            head += 1
            visited += 1
            let childRole = stringAttribute(kAXRoleAttribute, of: child) ?? ""
            let childSubrole = stringAttribute(kAXSubroleAttribute, of: child) ?? ""
            if childRole == "AXSecureTextField" || childSubrole == kAXSecureTextFieldSubrole { continue }
            if childRole == kAXStaticTextRole {
                for key in [kAXValueAttribute, kAXTitleAttribute, kAXDescriptionAttribute] {
                    if let text = stringAttribute(key, of: child)?.trimmingCharacters(in: .whitespacesAndNewlines),
                       !text.isEmpty {
                        labels.append(text)
                        break
                    }
                }
            } else if let nested = children(of: child) {
                for item in nested.prefix(10 - visited) {
                    queue.append(item)
                }
            }
        }
        return composeDescendantLabels(labels)
    }

    nonisolated static func snapshotRole(_ role: String, subrole: String, title: String) -> (short: String, ax: String)? {
        let short = switch role {
        case kAXButtonRole, kAXMenuButtonRole, kAXPopUpButtonRole: "btn"
        case kAXTextFieldRole, kAXTextAreaRole, kAXComboBoxRole, "AXSearchField": "field"
        case kAXCheckBoxRole, "AXSwitch": "toggle"
        case kAXMenuItemRole: "menu"
        case "AXLink": "link"
        case "AXTab": "tab"
        default: role.hasPrefix("AX") ? String(role.dropFirst(2)).lowercased() : role.lowercased()
        }
        if role == kAXButtonRole && (subrole == "AXCloseButton" || subrole == "AXMinimizeButton") {
            return ("btn", subrole)
        }
        guard short == "field" || !title.isEmpty else { return nil }
        let isSearch = role == kAXTextFieldRole && subrole == kAXSearchFieldSubrole
        return (short, isSearch ? subrole : role)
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

    nonisolated private static func elementArrayAttribute(_ name: String, of element: AXUIElement) -> [AXUIElement]? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success,
              let list = value as? [AXUIElement] else { return nil }
        return list
    }

    nonisolated private static func children(of element: AXUIElement) -> [AXUIElement]? {
        elementArrayAttribute(kAXChildrenAttribute, of: element)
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
