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
        var isSelected = false
        var isFocused = false
        var frame: CGRect? = nil

        func matches(role: String, subrole: String, title: String) -> Bool {
            guard let current = GlideAccessibility.snapshotRole(role, subrole: subrole, title: title) else { return false }
            return current.ax == axRole && current.title == self.title
        }

        var summaryLine: String {
            let safeTitle = title.replacingOccurrences(of: "\"", with: "'")
            var tags = ""
            if isSelected { tags += " [selected]" }
            if isFocused { tags += " [focused]" }
            return "#\(index) \(role) \"\(safeTitle)\"\(tags) (\(Int(center.x)),\(Int(center.y)))"
        }
    }

    // AX references are immutable handles. Only publish them after the worker completes its walk.
    struct Snapshot: @unchecked Sendable {
        let appName: String
        let pid: pid_t
        fileprivate(set) var elements: [ElementInfo]
        let secureRects: [CGRect]
        fileprivate var refs: [Int: AXUIElement]

        init(appName: String, pid: pid_t, elements: [ElementInfo], secureRects: [CGRect], refs: [Int: AXUIElement]) {
            self.appName = appName
            self.pid = pid
            self.elements = elements
            self.secureRects = secureRects
            self.refs = refs
        }

        var promptSummary: String {
            GlideAccessibility.promptSummary(appName: appName, elements: elements)
        }

        func element(id: Int) -> (info: ElementInfo, ref: AXUIElement)? {
            guard let info = elements.first(where: { $0.index == id }), let ref = refs[id] else { return nil }
            return (info, ref)
        }
    }

    nonisolated private static let maxPromptElements = 64

    nonisolated static func promptSummary(appName: String, elements: [ElementInfo]) -> String {
        guard !elements.isEmpty else {
            return "No AX IDs are available for this window. Use coordinates from the image for pointer actions. Do not use press or fill."
        }
        let nonSecure = elements.filter { !$0.isSecure }
        let protocolElements = nonSecure.map { item in
            GlideInferenceRequest.Element(
                id: item.index,
                role: item.axRole,
                label: item.title,
                x: Int(item.center.x),
                y: Int(item.center.y),
                inputFrame: item.inputFrame,
                isSelected: item.isSelected ? true : nil,
                isFocused: item.isFocused ? true : nil,
                frame: item.frame
            )
        }
        let mediaState = GlideMediaPlaybackState.detect(in: protocolElements)
        let selected = nonSecure.filter(\.isSelected)

        var header = "Target app: \(appName). Interactive elements (use press #id or fill #id \"text\"):"
        if !selected.isEmpty {
            header += "\nSelected: " + selected.prefix(2).map(\.summaryLine).joined(separator: "; ")
        }
        switch mediaState {
        case .paused(let id, let label):
            header += "\nMedia state: paused (Play button: #\(id) \"\(label)\")"
        case .playing(let id, let label):
            header += "\nMedia state: playing (Pause button: #\(id) \"\(label)\")"
        case .unknown:
            break
        }

        // Prioritize selected, focused, search, media transport, and navigation controls before filling tree order.
        let mediaControlID: Int? = switch mediaState {
        case .paused(let id, _), .playing(let id, _): id
        case .unknown: nil
        }
        var keptIndices = Set<Int>()
        for (offset, item) in nonSecure.enumerated() {
            let isPriority = item.isSelected
                || item.isFocused
                || item.index == mediaControlID
                || GlideInferenceRequest.isSearchField(role: item.axRole, label: item.title)
                || GlideInferenceRequest.isSearchButton(role: item.axRole, label: item.title)
                || GlideInferenceRequest.isNavigationRecoveryControl(role: item.axRole, label: item.title)
            if isPriority {
                keptIndices.insert(offset)
            }
        }
        if keptIndices.count < maxPromptElements {
            for offset in nonSecure.indices where !keptIndices.contains(offset) {
                keptIndices.insert(offset)
                if keptIndices.count >= maxPromptElements { break }
            }
        }
        let rows = nonSecure.enumerated()
            .filter { keptIndices.contains($0.offset) }
            .prefix(maxPromptElements)
            .map { $0.element.summaryLine }
            .joined(separator: "\n")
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
    nonisolated private static let scanTimeBudget: Duration = .milliseconds(350)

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

    nonisolated static func wakeElectronIfNeeded(pid: pid_t) {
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

    nonisolated static func inferredWindowButton(role: String, title: String) -> GlideWindowButton? {
        guard role == "AXUnknown" else { return nil }
        let normalized = title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if ["最小化", "minimize"].contains(normalized) {
            return .minimize
        }
        return nil
    }

    nonisolated static func shouldIncludeUnknownControl(
        role: String,
        visibleRect: CGRect,
        windowBounds: CGRect,
        title: String
    ) -> Bool {
        guard role == "AXUnknown", !title.isEmpty else { return false }
        let ignoredChrome: Set<String> = ["标题栏", "关闭", "全屏"]
        guard !ignoredChrome.contains(title) else { return false }
        return visibleRect.width >= 10
            && visibleRect.width <= windowBounds.width * 0.55
            && visibleRect.height >= 10
            && visibleRect.height <= 90
    }

    nonisolated static func shouldIncludePressable(
        role: String,
        visibleRect: CGRect,
        windowBounds: CGRect,
        title: String,
        supportsPress: Bool
    ) -> Bool {
        if role == "AXUnknown" {
            return shouldIncludeUnknownControl(
                role: role,
                visibleRect: visibleRect,
                windowBounds: windowBounds,
                title: title
            )
        }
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
        var seen = Set<String>()
        var result: [String] = []
        for raw in labels {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, seen.insert(trimmed.lowercased()).inserted else { continue }
            result.append(trimmed)
            if result.count >= 3 { break }
        }
        return result.joined(separator: " ")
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

    nonisolated private static let scanAttributeNames: [String] = [
        kAXRoleAttribute,
        kAXSubroleAttribute,
        kAXPositionAttribute,
        kAXSizeAttribute,
        kAXTitleAttribute,
        kAXDescriptionAttribute,
        "AXPlaceholderValue",
        kAXHelpAttribute,
        kAXSelectedAttribute,
    ]

    nonisolated private static func batchAttributes(of element: AXUIElement) -> [String: Any] {
        var values: CFArray?
        // Never request kAXValueAttribute here because the node may be a secure text field.
        guard AXUIElementCopyMultipleAttributeValues(
            element,
            scanAttributeNames as CFArray,
            [],
            &values
        ) == .success, let list = values as? [AnyObject], list.count == scanAttributeNames.count else {
            return [:]
        }
        var result: [String: Any] = [:]
        for (name, raw) in zip(scanAttributeNames, list) {
            if CFGetTypeID(raw) == AXValueGetTypeID(),
               AXValueGetType(unsafeDowncast(raw, to: AXValue.self)) == .axError {
                continue
            }
            if !(raw is NSNull) {
                result[name] = raw
            }
        }
        return result
    }

    nonisolated private static func frame(from attrs: [String: Any]) -> CGRect? {
        guard let posAny = attrs[kAXPositionAttribute],
              let sizeAny = attrs[kAXSizeAttribute] else { return nil }
        let posRef = posAny as AnyObject
        let sizeRef = sizeAny as AnyObject
        guard CFGetTypeID(posRef) == AXValueGetTypeID(),
              CFGetTypeID(sizeRef) == AXValueGetTypeID() else { return nil }
        var origin = CGPoint.zero
        var size = CGSize.zero
        guard AXValueGetValue(unsafeDowncast(posRef, to: AXValue.self), .cgPoint, &origin),
              AXValueGetValue(unsafeDowncast(sizeRef, to: AXValue.self), .cgSize, &size),
              origin.x.isFinite, origin.y.isFinite, size.width.isFinite, size.height.isFinite else { return nil }
        return CGRect(origin: origin, size: size)
    }

    nonisolated static func findMinimizeControl(
        in window: GlideWindow,
        appName: String
    ) async throws -> (ref: AXUIElement, center: CGPoint, role: String)? {
        let snapshot = try await scan(window: window, name: appName)
        let match = snapshot.elements.first { elem in
            elem.axRole == GlideWindowButton.minimize.rawValue
        } ?? snapshot.elements.first { elem in
            let label = elem.title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            return ["最小化", "minimize"].contains(label)
                && ["AXButton", "AXUnknown"].contains(elem.axRole)
        }
        guard let match, let ref = snapshot.refs[match.index] else { return nil }
        return (ref, match.center, match.axRole)
    }

    nonisolated static func scan(window: GlideWindow, name: String) async throws -> Snapshot {
        try scanSync(window: window, name: name) { try Task.checkCancellation() }
    }

    nonisolated private static func scanSync(
        window: GlideWindow,
        name: String,
        checkCancellation: () throws -> Void
    ) throws -> Snapshot {
        let displayBounds = window.bounds
        let pid = window.pid
        wakeElectronIfNeeded(pid: pid)
        let focusedElement = window.focusedElement
        let focusedHash = focusedElement.map { CFHash($0) }
        let windowElement = try window.validate()
        var roots = [windowElement]
        for attrName in [kAXCloseButtonAttribute, kAXMinimizeButtonAttribute] {
            if let button = elementAttribute(attrName, of: windowElement) {
                roots.append(button)
            }
        }
        if let focusedElement, window.contains(focusedElement) {
            roots.append(focusedElement)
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
            try checkCancellation()
            let (node, depth) = queue[head]
            head += 1
            let hash = CFHash(node)
            guard seenHashes.insert(hash).inserted else { continue }
            visited += 1

            let attrs = batchAttributes(of: node)
            let role = attrs[kAXRoleAttribute] as? String ?? ""
            let subrole = attrs[kAXSubroleAttribute] as? String ?? ""
            let isSecure = subrole == kAXSecureTextFieldSubrole || role == "AXSecureTextField"
            let isInteractive = Self.interactiveRoles.contains(role)
            let isPressableCandidate = role == kAXGroupRole || role == kAXStaticTextRole || role == "AXUnknown"
            var nodeFrame: CGRect?

            if isSecure || isInteractive || isPressableCandidate,
               let rect = frame(from: attrs), rect.width >= 4, rect.height >= 4 {
                nodeFrame = rect
                if isSecure {
                    secureRects.append(rect)
                } else if displayBounds.intersects(rect) {
                    let visible = rect.intersection(displayBounds)
                    if visible.width >= 4, visible.height >= 4 {
                        let include: Bool
                        let title: String
                        if isInteractive {
                            title = Self.displayTitle(of: node, role: role, attrs: attrs)
                            include = true
                        } else if role == kAXGroupRole,
                                  visible.width >= displayBounds.width * 0.92,
                                  visible.height >= displayBounds.height * 0.92 {
                            title = ""
                            include = false
                        } else {
                            title = Self.displayTitle(of: node, role: role, attrs: attrs)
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
                            let normalizedFrame = CGRect(
                                x: (visible.minX - displayBounds.minX) / displayBounds.width * 999,
                                y: (visible.minY - displayBounds.minY) / displayBounds.height * 999,
                                width: visible.width / displayBounds.width * 999,
                                height: visible.height / displayBounds.height * 999
                            )
                            let info = ElementInfo(
                                index: idx,
                                role: roles.short,
                                title: roles.title,
                                center: CGPoint(x: cx, y: cy),
                                isSecure: false,
                                pid: pid,
                                axRole: roles.ax,
                                inputFrame: roles.short == "field" ? CGRect(
                                    x: (visible.minX - displayBounds.minX) / displayBounds.width * 1000,
                                    y: (visible.minY - displayBounds.minY) / displayBounds.height * 1000,
                                    width: visible.width / displayBounds.width * 1000,
                                    height: visible.height / displayBounds.height * 1000
                                ) : nil,
                                isSelected: (attrs[kAXSelectedAttribute] as? Bool) == true,
                                isFocused: focusedHash == hash,
                                frame: normalizedFrame
                            )
                            elements.append(info)
                            refs[idx] = node
                        }
                    }
                }
            }

            if role == kAXMenuRole {
                let rect = nodeFrame ?? frame(from: attrs)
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

    nonisolated static func isWindowEdited(windowElement: AXUIElement?, closeButton: AXUIElement? = nil) -> Bool {
        func boolAttr(_ name: String, of element: AXUIElement) -> Bool {
            var value: CFTypeRef?
            guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return false }
            return value as? Bool == true
        }
        if let closeButton, boolAttr(kAXEditedAttribute, of: closeButton) || boolAttr("AXDocumentEdited", of: closeButton) {
            return true
        }
        guard let windowElement else { return false }
        if boolAttr(kAXEditedAttribute, of: windowElement) || boolAttr("AXDocumentEdited", of: windowElement) {
            return true
        }
        if let title = stringAttribute(kAXTitleAttribute, of: windowElement), GlideStep.isEditedWindowTitle(title) {
            return true
        }
        if let directChildren = children(of: windowElement) {
            for child in directChildren.prefix(24) {
                guard stringAttribute(kAXRoleAttribute, of: child) == kAXMenuButtonRole,
                      let status = stringAttribute(kAXTitleAttribute, of: child),
                      GlideStep.isEditedStatusLabel(status) else { continue }
                return true
            }
        }
        return false
    }

    nonisolated static func matchingUniqueElement(
        previous: ElementInfo,
        in elements: [ElementInfo],
        maxDistance: CGFloat = 40
    ) -> ElementInfo? {
        guard !previous.isSecure, !previous.title.isEmpty, !previous.axRole.isEmpty else { return nil }
        let matches = elements.filter { candidate in
            !candidate.isSecure
                && candidate.pid == previous.pid
                && candidate.axRole == previous.axRole
                && candidate.title == previous.title
                && hypot(candidate.center.x - previous.center.x, candidate.center.y - previous.center.y) <= maxDistance
        }
        return matches.count == 1 ? matches[0] : nil
    }

    func target(for id: Int, in window: GlideWindow) throws -> GlideTarget {
        guard let entry = latest?.element(id: id), entry.info.pid == window.pid, window.contains(entry.ref),
              let role = Self.stringAttribute(kAXRoleAttribute, of: entry.ref) else { throw GlideError.changed }
        let subrole = Self.stringAttribute(kAXSubroleAttribute, of: entry.ref)
        guard !entry.info.isSecure, role != "AXSecureTextField", subrole != kAXSecureTextFieldSubrole else { throw GlideError.secure }
        // An app can reuse the same AX object for a different button between clicks.
        if entry.info.role != "field" {
            guard entry.info.matches(role: role, subrole: subrole ?? "", title: Self.displayTitle(of: entry.ref, role: role))
            else { throw GlideError.changed }
        }
        let app = NSRunningApplication(processIdentifier: entry.info.pid)
        let bundleID = app?.bundleIdentifier ?? ""
        let sensitiveApp = GlideInput.requiresReview(bundleIdentifier: bundleID)
        let button = subrole.flatMap(GlideWindowButton.init(rawValue:))
            ?? Self.inferredWindowButton(role: role, title: entry.info.title)
        let edited: Bool = if button == .close {
            Self.isWindowEdited(
                windowElement: try? window.validate(),
                closeButton: entry.ref
            )
        } else {
            false
        }
        return GlideTarget(
            pid: entry.info.pid,
            label: entry.info.title,
            requiresReview: sensitiveApp || button == .close,
            identity: CFHash(entry.ref),
            windowButton: button,
            role: role,
            bundleID: bundleID,
            hasUnsavedChanges: edited
        )
    }

    func setLatestForTesting(_ snapshot: Snapshot?) {
        latest = snapshot
    }

    /// Re-resolves a non-secure, non-review element once after a benign redraw when a unique match exists at roughly the same position.
    func reResolve(
        id: Int,
        in window: GlideWindow,
        appName: String,
        scan: @escaping @Sendable (GlideWindow, String) async throws -> Snapshot = {
            try await GlideAccessibility.scan(window: $0, name: $1)
        },
        validateCandidate: (AXUIElement, GlideWindow) -> (role: String, subrole: String?)? = { ref, window in
            guard window.contains(ref),
                  let role = GlideAccessibility.stringAttribute(kAXRoleAttribute, of: ref) else { return nil }
            return (role, GlideAccessibility.stringAttribute(kAXSubroleAttribute, of: ref))
        }
    ) async throws -> GlideTarget {
        guard let entry = latest?.element(id: id), entry.info.pid == window.pid, !entry.info.isSecure else {
            throw GlideError.changed
        }
        let app = NSRunningApplication(processIdentifier: entry.info.pid)
        let bundleID = app?.bundleIdentifier ?? ""
        // snapshotRole stores AXCloseButton/AXMinimizeButton subroles in axRole.
        let prevButton = GlideWindowButton(rawValue: entry.info.axRole)
            ?? Self.inferredWindowButton(role: entry.info.axRole, title: entry.info.title)
        guard !GlideInput.requiresReview(bundleIdentifier: bundleID), prevButton != .close else {
            throw GlideError.changed
        }
        let fresh = try await scan(window, appName)
        try Task.checkCancellation()
        guard let matched = Self.matchingUniqueElement(previous: entry.info, in: fresh.elements),
              let ref = fresh.refs[matched.index],
              let attributes = validateCandidate(ref, window) else {
            throw GlideError.changed
        }
        let role = attributes.role
        let subrole = attributes.subrole
        guard role != "AXSecureTextField", subrole != kAXSecureTextFieldSubrole else {
            throw GlideError.secure
        }
        let button = subrole.flatMap(GlideWindowButton.init(rawValue:))
            ?? Self.inferredWindowButton(role: role, title: matched.title)
        guard button != .close else { throw GlideError.changed }
        latest?.refs[id] = ref
        if let elemOffset = latest?.elements.firstIndex(where: { $0.index == id }) {
            let refreshedInfo = ElementInfo(
                index: id,
                role: matched.role,
                title: matched.title,
                center: matched.center,
                isSecure: matched.isSecure,
                pid: matched.pid,
                axRole: matched.axRole,
                inputFrame: matched.inputFrame,
                isSelected: matched.isSelected,
                isFocused: matched.isFocused,
                frame: matched.frame
            )
            latest?.elements[elemOffset] = refreshedInfo
        }
        return GlideTarget(
            pid: matched.pid,
            label: matched.title,
            requiresReview: false,
            identity: CFHash(ref),
            windowButton: button,
            role: role,
            bundleID: bundleID,
            hasUnsavedChanges: false
        )
    }

    struct ControlState: Equatable, Sendable {
        let title: String
        let value: String?
        let isSelected: Bool?

        static func hasMeaningfulChange(from before: ControlState?, to after: ControlState?, role: String) -> Bool {
            guard let before, let after else { return false }
            if before.title.trimmingCharacters(in: .whitespacesAndNewlines)
                != after.title.trimmingCharacters(in: .whitespacesAndNewlines) {
                return true
            }
            let normBefore = before.value?.trimmingCharacters(in: .whitespacesAndNewlines)
            let normAfter = after.value?.trimmingCharacters(in: .whitespacesAndNewlines)
            let cleanBefore = (normBefore?.isEmpty == false) ? normBefore : nil
            let cleanAfter = (normAfter?.isEmpty == false) ? normAfter : nil
            if cleanBefore != cleanAfter { return true }
            if role != "AXUnknown", (before.isSelected ?? false) != (after.isSelected ?? false), after.isSelected == true {
                return true
            }
            return false
        }
    }

    func controlState(for id: Int) -> ControlState? {
        guard let entry = latest?.element(id: id),
              let role = Self.stringAttribute(kAXRoleAttribute, of: entry.ref) else { return nil }
        let subrole = Self.stringAttribute(kAXSubroleAttribute, of: entry.ref)
        let isTextOrSecure = role == "AXSecureTextField"
            || subrole == kAXSecureTextFieldSubrole
            || role == kAXTextFieldRole
            || role == kAXTextAreaRole
            || role == kAXComboBoxRole
            || role == "AXSearchField"
        let value: String?
        if isTextOrSecure {
            value = nil
        } else {
            var rawValue: CFTypeRef?
            if AXUIElementCopyAttributeValue(entry.ref, kAXValueAttribute as CFString, &rawValue) == .success {
                if let text = rawValue as? String {
                    value = text
                } else if let number = rawValue as? NSNumber {
                    value = number.stringValue
                } else {
                    value = nil
                }
            } else {
                value = nil
            }
        }
        var rawSelected: CFTypeRef?
        let isSelected: Bool? = AXUIElementCopyAttributeValue(
            entry.ref,
            kAXSelectedAttribute as CFString,
            &rawSelected
        ) == .success ? (rawSelected as? Bool) : nil
        return ControlState(
            title: Self.displayTitle(of: entry.ref, role: role),
            value: value,
            isSelected: isSelected
        )
    }

    @discardableResult
    func press(id: Int, in window: GlideWindow, allowBackgroundClickFallback: Bool = true) async throws -> Bool {
        guard let entry = latest?.element(id: id) else { throw GlideError.changed }
        let result = AXUIElementPerformAction(entry.ref, kAXPressAction as CFString)
        if result == .success { return true }
        let click = GlideStep.Action.click(entry.info.center, count: 1)
        // Custom Qt/Electron controls (such as AXUnknown) may report failure or cannotComplete instead of actionUnsupported.
        guard result == .actionUnsupported || result == .cannotComplete || result == .failure else {
            throw GlideError.changed
        }
        // Keep GlideInput's window containment and secure-field checks before matching ancestor rows or groups.
        _ = try GlideInput.target(click, in: window)
        // Custom Qt/Electron AXUnknown widgets often expose different hit sub-nodes than the scanned node.
        if entry.info.axRole != "AXUnknown" {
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
        }
        guard allowBackgroundClickFallback else { return false }
        try await GlideInput.post(click, in: window)
        return false
    }

    nonisolated static func expectsLiveResults(role: String, label: String) -> Bool {
        GlideInferenceRequest.isSearchField(role: role, label: label)
            || (role == kAXTextAreaRole && GlideInferenceRequest.isSearchField(role: kAXTextFieldRole, label: label))
    }

    func liveResultsFrame(id: Int) -> CGRect? {
        guard let entry = latest?.element(id: id),
              entry.info.role == "field",
              Self.expectsLiveResults(role: entry.info.axRole, label: entry.info.title)
        else { return nil }
        return entry.info.inputFrame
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

    /// Re-enters text with key events so apps that ignore programmatic AX values still receive input.
    static func retype(
        _ text: String,
        focusMatches: () -> Bool,
        clear: () -> Bool,
        deliver: (GlideStep.Action) async throws -> Void,
        value: () -> String?,
        restore: () -> Void,
        sleep: (Duration) async throws -> Void
    ) async throws -> Bool {
        guard focusMatches(), clear() else { return false }
        do {
            try await deliver(.type(text))
        } catch {
            restore()
            throw error
        }
        for _ in 0..<8 {
            if value() == text { return true }
            try await sleep(.milliseconds(40))
        }
        restore()
        return false
    }

    func retype(
        id: Int,
        text: String,
        in window: GlideWindow,
        foreground: Bool,
        windowElement: AXUIElement?
    ) async throws -> Bool {
        guard let entry = latest?.element(id: id), entry.info.role == "field" else { throw GlideError.changed }
        let field = entry.ref
        var focusSettable = DarwinBoolean(false)
        if AXUIElementIsAttributeSettable(field, kAXFocusedAttribute as CFString, &focusSettable) == .success,
           focusSettable.boolValue {
            _ = AXUIElementSetAttributeValue(field, kAXFocusedAttribute as CFString, kCFBooleanTrue)
        }
        func focusMatches() -> Bool {
            guard let focused = window.focusedElement else { return false }
            return CFEqual(field, focused)
        }
        return try await Self.retype(
            text,
            focusMatches: focusMatches,
            clear: { AXUIElementSetAttributeValue(field, kAXValueAttribute as CFString, "" as CFTypeRef) == .success },
            deliver: { action in
                if foreground {
                    try await GlideInput.postForegroundFallback(
                        action,
                        in: window,
                        windowElement: windowElement,
                        beforeDelivery: {
                            guard focusMatches() else { throw GlideError.changed }
                        }
                    )
                } else {
                    try GlideInput.checkSecureInput(in: window)
                    try await GlideInput.post(action, in: window)
                }
            },
            value: { Self.stringAttribute(kAXValueAttribute, of: field) },
            restore: { _ = AXUIElementSetAttributeValue(field, kAXValueAttribute as CFString, text as CFTypeRef) },
            sleep: { try await Task.sleep(for: $0) }
        )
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

    nonisolated private static func displayTitle(of element: AXUIElement, role: String = "", attrs: [String: Any]? = nil) -> String {
        let keys = [kAXTitleAttribute, kAXDescriptionAttribute, "AXPlaceholderValue", kAXHelpAttribute]
        for key in keys {
            let raw: String? = attrs != nil ? (attrs?[key] as? String) : stringAttribute(key, of: element)
            if let value = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty {
                return value
            }
        }
        if ![kAXTextFieldRole, kAXTextAreaRole, kAXComboBoxRole, "AXSearchField"].contains(role),
           let value = stringAttribute(kAXValueAttribute, of: element)?.trimmingCharacters(in: .whitespacesAndNewlines),
           !value.isEmpty {
            return value
        }
        guard descendantLabelRoles.contains(role) else { return "" }
        return descendantText(of: element)
    }

    nonisolated static func descendantText(of element: AXUIElement) -> String {
        guard let initialChildren = children(of: element) else { return "" }
        // AppKit rows and custom pressable groups often hold their text in child AXStaticText nodes.
        var queue = Array(initialChildren.prefix(16))
        var head = 0
        var visited = 0
        var labels: [String] = []
        while head < queue.count, visited < 16, labels.count < 3 {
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
                for item in nested.prefix(16 - visited) {
                    queue.append(item)
                }
            }
        }
        return composeDescendantLabels(labels)
    }

    nonisolated static func snapshotRole(_ role: String, subrole: String, title: String) -> (short: String, ax: String, title: String)? {
        if role == "AXUnknown", !title.isEmpty {
            return ("button", "AXUnknown", String(title.prefix(48)))
        }
        let short = switch role {
        case kAXButtonRole, kAXMenuButtonRole, kAXPopUpButtonRole: "btn"
        case kAXTextFieldRole, kAXTextAreaRole, kAXComboBoxRole, "AXSearchField": "field"
        case kAXCheckBoxRole, "AXSwitch": "toggle"
        case kAXMenuItemRole: "menu"
        case "AXLink": "link"
        case "AXTab": "tab"
        default: role.hasPrefix("AX") ? String(role.dropFirst(2)).lowercased() : role.lowercased()
        }
        let label = String(title.prefix(48))
        if role == kAXButtonRole && (subrole == "AXCloseButton" || subrole == "AXMinimizeButton") {
            return ("btn", subrole, label.isEmpty ? (subrole == "AXCloseButton" ? "关闭" : "最小化") : label)
        }
        guard short == "field" || !title.isEmpty else { return nil }
        let isSearch = role == kAXTextFieldRole && subrole == kAXSearchFieldSubrole
        return (short, isSearch ? subrole : role, label)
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
