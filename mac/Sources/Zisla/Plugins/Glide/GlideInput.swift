import AppKit
import Carbon.HIToolbox
import OSLog
import os.lock
import ZislaKit

struct GlideWindow: Equatable, Sendable {
    let pid: pid_t
    let id: CGWindowID
    let bounds: CGRect

    var displayID: CGDirectDisplayID? {
        var identifiers = [CGDirectDisplayID](repeating: 0, count: 8)
        var count: UInt32 = 0
        let result = identifiers.withUnsafeMutableBufferPointer {
            CGGetDisplaysWithRect(bounds, UInt32($0.count), $0.baseAddress, &count)
        }
        guard result == .success else { return nil }
        return identifiers.prefix(Int(count)).max { lhs, rhs in
            let left = bounds.intersection(CGDisplayBounds(lhs)).area
            let right = bounds.intersection(CGDisplayBounds(rhs)).area
            return left < right
        }
    }

    func matches(pid: pid_t?, id: CGWindowID, layer: Int, frame: CGRect) -> Bool {
        self.pid == pid && self.id == id && layer == 0 && bounds == frame
    }

    static func accepts(subrole: String?, modal: Bool, hasSheet: Bool) -> Bool {
        let allowedSubrole = subrole == kAXStandardWindowSubrole || subrole == nil || subrole == ""
        return allowedSubrole && !modal && !hasSheet
    }

    static func initialWindow(focused: AXUIElement?, main: AXUIElement?, available: [AXUIElement]) -> AXUIElement? {
        focused ?? main ?? available.first
    }

    static func queryWindowsWakingIfEmpty<T>(query: () -> [T], wake: () -> Void) -> [T] {
        let initial = query()
        if !initial.isEmpty { return initial }
        wake()
        return query()
    }

    static func resolve(pid: pid_t, windowID: CGWindowID? = nil) throws -> (window: Self, element: AXUIElement) {
        guard pid > 0, pid != getpid() else { throw GlideError.changed }
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.25)
        var focused: AXUIElement?
        var main: AXUIElement?
        let available = queryWindowsWakingIfEmpty(
            query: {
                let f = GlideAccessibility.elementAttribute(kAXFocusedWindowAttribute, of: app)
                let m = GlideAccessibility.elementAttribute(kAXMainWindowAttribute, of: app)
                focused = f
                main = m
                return ([f, m].compactMap { $0 }
                    + (GlideInput.attribute(kAXWindowsAttribute, of: app) as? [AXUIElement] ?? []))
                    .reduce(into: [AXUIElement]()) { result, candidate in
                        if !result.contains(where: { CFEqual($0, candidate) }) { result.append(candidate) }
                    }
            },
            wake: { GlideAccessibility.wakeElectronIfNeeded(pid: pid) }
        )
        let candidates: [AXUIElement]
        if let windowID {
            candidates = available.filter {
                WindowPreviewAccessibleWindow(element: $0, frame: nil).id == windowID
            }
        } else {
            candidates = ([initialWindow(focused: focused, main: main, available: available)].compactMap { $0 } + available)
                .reduce(into: [AXUIElement]()) { result, candidate in
                    if !result.contains(where: { CFEqual($0, candidate) }) { result.append(candidate) }
                }
        }
        for element in candidates {
            guard GlideInput.attribute(kAXRoleAttribute, of: element) as? String == kAXWindowRole,
                  GlideInput.attribute(kAXMinimizedAttribute, of: element) as? Bool != true
            else { continue }
            let children = GlideInput.attribute(kAXChildrenAttribute, of: element) as? [AXUIElement] ?? []
            guard accepts(
                      subrole: GlideInput.attribute(kAXSubroleAttribute, of: element) as? String,
                      modal: GlideInput.attribute(kAXModalAttribute, of: element) as? Bool == true,
                      hasSheet: children.contains { GlideInput.attribute(kAXRoleAttribute, of: $0) as? String == kAXSheetRole }
                  ),
                  let frame = GlideAccessibility.frame(of: element), !frame.isEmpty,
                  let id = WindowPreviewAccessibleWindow(element: element, frame: nil).id, id > 0
            else { continue }
            return (Self(pid: pid, id: id, bounds: frame), element)
        }
        throw GlideError.changed
    }

    func validate() throws -> AXUIElement {
        let current = try Self.resolve(pid: pid, windowID: id)
        guard current.window.pid == pid, current.window.id == id else { throw GlideError.changed }
        return current.element
    }

    static func containsWindowNode<Node>(
        _ element: Node,
        maxParentHops: Int = 24,
        directRoots: (Node) -> [Node],
        parentOf: (Node) -> Node?,
        matchesWindow: (Node) -> Bool
    ) -> Bool {
        if directRoots(element).contains(where: matchesWindow) {
            return true
        }
        var current = parentOf(element)
        for _ in 0..<maxParentHops {
            guard let node = current else { break }
            if matchesWindow(node) { return true }
            current = parentOf(node)
        }
        return false
    }

    func contains(_ element: AXUIElement) -> Bool {
        var owner: pid_t = 0
        guard AXUIElementGetPid(element, &owner) == .success, owner == pid else { return false }
        return Self.containsWindowNode(
            element,
            directRoots: { node in
                [
                    GlideAccessibility.elementAttribute(kAXTopLevelUIElementAttribute, of: node),
                    GlideAccessibility.elementAttribute(kAXWindowAttribute, of: node),
                    node,
                ].compactMap { $0 }
            },
            parentOf: { GlideAccessibility.elementAttribute(kAXParentAttribute, of: $0) },
            matchesWindow: { node in
                GlideInput.attribute(kAXRoleAttribute, of: node) as? String == kAXWindowRole
                    && WindowPreviewAccessibleWindow(element: node, frame: nil).id == id
            }
        )
    }

    var focusedElement: AXUIElement? {
        GlideAccessibility.elementAttribute(kAXFocusedUIElementAttribute, of: AXUIElementCreateApplication(pid))
    }
}

private extension CGRect {
    var area: CGFloat { width * height }
}

@MainActor
enum GlideInput {
    private static let logger = Logger(subsystem: "dev.wzz.zisla", category: "Glide")
    static let tag: Int64 = 0x5A474C494445
    nonisolated private static let mouseEventCounter = OSAllocatedUnfairLock<Int64>(initialState: 1)

    nonisolated private static func nextMouseEventNumber() -> Int64 {
        mouseEventCounter.withLock { current in
            let assigned = current
            current = current >= Int64(Int32.max) ? 1 : current + 1
            return assigned
        }
    }

    nonisolated fileprivate static func attribute(_ name: String, of element: AXUIElement) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
        return value
    }

    nonisolated static func focusedElementSecurityError(role: String?, subrole: String?) -> GlideError? {
        if role == "AXSecureTextField" || subrole == kAXSecureTextFieldSubrole {
            return .secure
        }
        return nil
    }

    static func checkSecureInput(in window: GlideWindow? = nil) throws {
        guard !IsSecureEventInputEnabled() else { throw GlideError.secure }
        let root = window.map { AXUIElementCreateApplication($0.pid) } ?? AXUIElementCreateSystemWide()
        if let focus = GlideAccessibility.elementAttribute(kAXFocusedUIElementAttribute, of: root),
           let error = focusedElementSecurityError(
               role: attribute(kAXRoleAttribute, of: focus) as? String,
               subrole: attribute(kAXSubroleAttribute, of: focus) as? String
           ) {
            throw error
        }
    }

    nonisolated static func requiresReview(bundleIdentifier: String?) -> Bool {
        let normalized = (bundleIdentifier ?? "").lowercased()
        return ["com.apple.terminal", "com.googlecode.iterm2", "com.apple.systempreferences",
                "com.apple.scripteditor2", "com.apple.passwords"].contains(normalized)
    }

    nonisolated static func ancestorLabel<Node>(
        of element: Node,
        maxHops: Int = 3,
        parentOf: (Node) -> Node?,
        labelOf: (Node) -> String
    ) -> String {
        var current = parentOf(element)
        for _ in 0..<maxHops {
            guard let node = current else { break }
            let text = labelOf(node).trimmingCharacters(in: .whitespacesAndNewlines)
            if !text.isEmpty { return text }
            current = parentOf(node)
        }
        return ""
    }

    static func intersectsDisplay(origin: CGPoint, size: CGSize?, bounds: CGRect) -> Bool {
        guard let size, size.width.isFinite, size.height.isFinite, size.width > 0, size.height > 0 else {
            return bounds.contains(origin)
        }
        return CGRect(origin: origin, size: size).intersects(bounds)
    }

    nonisolated static func pointHitElement<Node>(
        succeeded: Bool,
        hit: Node?,
        validate: () throws -> Node
    ) rethrows -> Node {
        if succeeded, let hit {
            return hit
        }
        // Electron and canvas surfaces can fail AX hit-testing even while the bound window remains valid.
        return try validate()
    }

    static func target(_ action: GlideStep.Action, in window: GlideWindow) throws -> GlideTarget {
        let bounds = window.bounds
        let isNonDestructiveKey: Bool = if case .key(let key) = action {
            !GlideStep.destructiveKeys.contains(key)
        } else {
            false
        }
        let element: AXUIElement
        if let point = action.start {
            let location = GlideStep.location(point, in: bounds)
            var hit: AXUIElement?
            let rc = AXUIElementCopyElementAtPosition(AXUIElementCreateApplication(window.pid), Float(location.x), Float(location.y), &hit)
            element = try pointHitElement(succeeded: rc == .success, hit: hit, validate: { try window.validate() })
        } else if let focus = window.focusedElement {
            element = focus
        } else if case .key = action {
            element = try window.validate()
        } else {
            Self.logger.notice("targetChanged stage=\(action.logName, privacy: .public) reason=noFocus pid=\(window.pid)")
            throw GlideError.changed
        }
        guard window.contains(element) else {
            Self.logger.notice("targetChanged stage=\(action.logName, privacy: .public) reason=contains pid=\(window.pid)")
            throw GlideError.changed
        }
        guard let app = NSRunningApplication(processIdentifier: window.pid) else {
            Self.logger.notice("targetChanged stage=\(action.logName, privacy: .public) reason=noApp pid=\(window.pid)")
            throw GlideError.changed
        }
        let rawRole = attribute(kAXRoleAttribute, of: element) as? String
        let role: String
        if let rawRole {
            role = rawRole
        } else if isNonDestructiveKey {
            _ = try window.validate()
            role = kAXWindowRole
        } else {
            Self.logger.notice("targetChanged stage=\(action.logName, privacy: .public) reason=noRole pid=\(window.pid)")
            throw GlideError.changed
        }
        if action.start == nil {
            if let position = attribute(kAXPositionAttribute, of: element),
               CFGetTypeID(position) == AXValueGetTypeID() {
                var point = CGPoint.zero
                if !AXValueGetValue(unsafeDowncast(position, to: AXValue.self), .cgPoint, &point) {
                    if isNonDestructiveKey {
                        _ = try window.validate()
                    } else {
                        Self.logger.notice("targetChanged stage=\(action.logName, privacy: .public) reason=position pid=\(window.pid)")
                        throw GlideError.changed
                    }
                    point = bounds.origin
                }
                var rectSize: CGSize?
                if let sizeValue = attribute(kAXSizeAttribute, of: element), CFGetTypeID(sizeValue) == AXValueGetTypeID() {
                    var size = CGSize.zero
                    if AXValueGetValue(unsafeDowncast(sizeValue, to: AXValue.self), .cgSize, &size) {
                        rectSize = size
                    }
                }
                if !intersectsDisplay(origin: point, size: rectSize, bounds: bounds) {
                    if isNonDestructiveKey {
                        _ = try window.validate()
                    } else {
                        Self.logger.notice("targetChanged stage=\(action.logName, privacy: .public) reason=offBounds pid=\(window.pid)")
                        throw GlideError.changed
                    }
                }
            } else if isNonDestructiveKey {
                _ = try window.validate()
            } else {
                Self.logger.notice("targetChanged stage=\(action.logName, privacy: .public) reason=noPosition pid=\(window.pid)")
                throw GlideError.changed
            }
        }
        let subrole = attribute(kAXSubroleAttribute, of: element) as? String
        guard role != "AXSecureTextField", subrole != kAXSecureTextFieldSubrole else { throw GlideError.secure }
        let inputRoles = [kAXTextAreaRole, kAXTextFieldRole, kAXComboBoxRole, "AXSearchField"]
        var label = [kAXTitleAttribute, kAXDescriptionAttribute, kAXIdentifierAttribute]
            .compactMap { attribute($0, of: element) as? String }
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        if label.isEmpty {
            var extras = [kAXHelpAttribute]
            if !inputRoles.contains(role) { extras.append(kAXValueAttribute) }
            label = extras
                .compactMap { attribute($0, of: element) as? String }
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
                .joined(separator: " ")
        }
        if label.isEmpty, !inputRoles.contains(role) {
            label = GlideAccessibility.descendantText(of: element)
        }
        if label.isEmpty {
            label = Self.ancestorLabel(
                of: element,
                maxHops: 3,
                parentOf: { GlideAccessibility.elementAttribute(kAXParentAttribute, of: $0) },
                labelOf: { node in
                    [kAXTitleAttribute, kAXDescriptionAttribute]
                        .compactMap { attribute($0, of: node) as? String }
                        .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                        .filter { !$0.isEmpty }
                        .joined(separator: " ")
                }
            )
        }
        let bundleID = app.bundleIdentifier ?? ""
        let sensitiveApp = requiresReview(bundleIdentifier: bundleID)
        let button = subrole.flatMap(GlideWindowButton.init(rawValue:))
            ?? GlideAccessibility.inferredWindowButton(role: role, title: label)
        let isClose = button == .close || action == .key(.close)
        let edited = isClose ? GlideAccessibility.isWindowEdited(
            windowElement: try? window.validate(),
            closeButton: button == .close ? element : nil
        ) : false
        return GlideTarget(pid: window.pid, label: label, requiresReview: sensitiveApp || button == .close,
                           identity: CFHash(element), windowButton: button, role: role,
                           bundleID: bundleID, hasUnsavedChanges: edited)
    }

    static func replaceSearch(_ previous: GlideSearchEntry, with text: String, target: GlideTarget,
                              in window: GlideWindow) async throws {
        guard let field = window.focusedElement, window.contains(field), CFHash(field) == target.identity,
              let role = attribute(kAXRoleAttribute, of: field) as? String,
              [kAXTextFieldRole, kAXComboBoxRole, "AXSearchField"].contains(role),
              previous.matches(target, value: attribute(kAXValueAttribute, of: field) as? String)
        else { throw GlideError.changed }
        // Select only our own query in this field. A global select-all could affect another document.
        var range = CFRange(location: 0, length: previous.text.utf16.count)
        if let selection = AXValueCreate(.cfRange, &range),
           AXUIElementSetAttributeValue(field, kAXSelectedTextRangeAttribute as CFString, selection) == .success {
            try checkSecureInput(in: window)
            guard let focused = window.focusedElement, CFEqual(field, focused),
                  previous.matches(target, value: attribute(kAXValueAttribute, of: field) as? String)
            else { throw GlideError.changed }
            try await post(.type(text), in: window)
        } else if AXUIElementSetAttributeValue(field, kAXValueAttribute as CFString, text as CFTypeRef) != .success {
            throw GlideError.changed
        }
    }

    static func events(
        for action: GlideStep.Action,
        in bounds: CGRect,
        sourceState: CGEventSourceStateID = .privateState
    ) throws -> [CGEvent] {
        let source = CGEventSource(stateID: sourceState)
        func mouse(_ type: CGEventType, _ point: CGPoint, count: Int64 = 1) throws -> CGEvent {
            guard let event = CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: point, mouseButton: .left)
            else { throw GlideError.control }
            event.flags = []
            event.setIntegerValueField(.mouseEventClickState, value: count)
            return event
        }
        func keyboard(_ code: CGKeyCode, flags: CGEventFlags = [], text: [UniChar] = []) throws -> [CGEvent] {
            try [true, false].map { down in
                guard let event = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: down)
                else { throw GlideError.control }
                event.flags = flags
                if !text.isEmpty { event.keyboardSetUnicodeString(stringLength: text.count, unicodeString: text) }
                return event
            }
        }
        let events: [CGEvent]
        switch action {
        case let .click(point, count):
            let p = GlideStep.location(point, in: bounds)
            // Send a hover event before clicking so hover-revealed controls (for example music row Play buttons) react.
            let hover = try mouse(.mouseMoved, p, count: 0)
            let clicks = try (1...count).flatMap { n -> [CGEvent] in
                let eventNumber = nextMouseEventNumber()
                let down = try mouse(.leftMouseDown, p, count: Int64(n))
                let up = try mouse(.leftMouseUp, p, count: Int64(n))
                down.setIntegerValueField(.mouseEventNumber, value: eventNumber)
                up.setIntegerValueField(.mouseEventNumber, value: eventNumber)
                return [down, up]
            }
            events = [hover] + clicks
        case let .drag(from, to):
            let a = GlideStep.location(from, in: bounds)
            let b = GlideStep.location(to, in: bounds)
            let path = try (1...16).map { i in
                let t = CGFloat(i) / 16
                return try mouse(.leftMouseDragged, CGPoint(x: a.x + t * (b.x - a.x), y: a.y + t * (b.y - a.y)))
            }
            events = [try mouse(.leftMouseDown, a)] + path + [try mouse(.leftMouseUp, b)]
        case let .scroll(point, lines):
            guard let wheel = CGEvent(scrollWheelEvent2Source: source, units: .line, wheelCount: 1,
                                      wheel1: Int32(lines), wheel2: 0, wheel3: 0) else { throw GlideError.control }
            wheel.flags = []
            wheel.location = GlideStep.location(point, in: bounds)
            events = [wheel]
        case let .key(key):
            events = try keyboard(key.code, flags: key.rawValue.hasPrefix("cmd+") ? .maskCommand : [])
        case let .type(text):
            // Quartz limits Unicode key payloads. Split on grapheme boundaries, never inside a surrogate pair.
            var chunks: [[UniChar]] = [[]]
            for character in text {
                let units = String(character).utf16
                guard units.count <= 20 else { throw GlideError.invalidStep }
                if chunks[chunks.count - 1].count + units.count > 20 { chunks.append([]) }
                chunks[chunks.count - 1].append(contentsOf: units)
            }
            events = try chunks.flatMap { try keyboard(0, text: $0) }
        default: return []
        }
        for event in events { event.setIntegerValueField(.eventSourceUserData, value: tag) }
        return events
    }

    static func perform(_ action: GlideStep.Action, in app: NSRunningApplication) async throws {
        guard !app.isTerminated, AccessibilityPermission.isTrusted else { throw GlideError.changed }
        let window = try GlideWindow.resolve(pid: app.processIdentifier).window
        try checkSecureInput(in: window)
        guard try !target(action, in: window).requiresReview else { throw GlideError.control }
        try await post(action, in: window)
    }

    static func tryAccessibilityPress(at point: CGPoint, in window: GlideWindow) -> Bool {
        let location = GlideStep.location(point, in: window.bounds)
        var hit: AXUIElement?
        guard AXUIElementCopyElementAtPosition(AXUIElementCreateApplication(window.pid), Float(location.x), Float(location.y), &hit) == .success,
              let start = hit,
              window.contains(start) else { return false }
        var current: AXUIElement? = start
        for _ in 0...2 {
            guard let node = current, window.contains(node) else { break }
            let role = attribute(kAXRoleAttribute, of: node) as? String
            let subrole = attribute(kAXSubroleAttribute, of: node) as? String
            if role == "AXSecureTextField" || subrole == kAXSecureTextFieldSubrole || subrole == kAXCloseButtonSubrole {
                return false
            }
            var actionNames: CFArray?
            if AXUIElementCopyActionNames(node, &actionNames) == .success,
               let actions = actionNames as? [String],
               actions.contains(kAXPressAction),
               AXUIElementPerformAction(node, kAXPressAction as CFString) == .success {
                return true
            }
            current = GlideAccessibility.elementAttribute(kAXParentAttribute, of: node)
        }
        return false
    }

    static func post(
        _ action: GlideStep.Action, in window: GlideWindow,
        hasAccess: () -> Bool = CGPreflightPostEventAccess,
        windowInfo: (CGWindowID) -> [[String: Any]]? = {
            CGWindowListCopyWindowInfo(.optionIncludingWindow, $0) as? [[String: Any]]
        },
        deliver: (CGEvent, pid_t) -> Void = { $0.postToPid($1) },
        sleep: (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
    ) async throws {
        try Task.checkCancellation()
        guard hasAccess(), window.pid > 0, window.pid != getpid(), window.id > 0 else { throw GlideError.control }
        let events = try events(for: action, in: window.bounds)
        guard let point = action.start else {
            let center = CGPoint(x: window.bounds.midX, y: window.bounds.midY)
            let windows = windowInfo(window.id)
            guard let target = ScreenshotLongCaptureAutoScroll.targetWindow(
                at: center, processIdentifier: window.pid, windows: windows
            ), target.number == Int64(window.id), target.bounds == window.bounds else {
                throw GlideError.changed
            }
            for event in events {
                event.location = center
                guard ScreenshotLongCaptureAutoScroll.post(
                    event, to: window.pid, hasAccess: hasAccess, windowInfo: { windows }, postEvent: deliver
                ) else { throw GlideError.control }
            }
            return
        }
        let windows = windowInfo(window.id)
        guard let target = ScreenshotLongCaptureAutoScroll.targetWindow(
            at: GlideStep.location(point, in: window.bounds), processIdentifier: window.pid, windows: windows
        ), target.number == Int64(window.id), target.bounds == window.bounds else { throw GlideError.changed }

        // AppKit needs both the window number and coordinates relative to that window for direct PID delivery.
        func send(_ event: CGEvent) throws {
            guard ScreenshotLongCaptureAutoScroll.post(
                event, to: window.pid, hasAccess: hasAccess, windowInfo: { windows }, postEvent: deliver
            ) else { throw GlideError.control }
        }
        if case .drag = action, let down = events.first, let up = events.last {
            try send(down)
            var last = down.location
            do {
                for event in events.dropFirst().dropLast() {
                    try await sleep(.milliseconds(12))
                    try send(event)
                    last = event.location
                }
            } catch {
                up.location = last
                try? send(up)
                throw error
            }
            try send(up)
        } else if case .click = action {
            for (index, event) in events.enumerated() {
                try send(event)
                if index + 1 < events.count {
                    let delay: Duration = switch event.type {
                    case .mouseMoved: .milliseconds(12)
                    case .leftMouseDown: .milliseconds(25)
                    default: .milliseconds(45)
                    }
                    try await sleep(delay)
                }
            }
        } else {
            for event in events { try send(event) }
        }
    }

    /// Raises the verified target window briefly to deliver HID events when background PID delivery is ignored,
    /// waits for activation and post-release processing, then restores the user's pointer position.
    static func postForegroundFallback(
        _ action: GlideStep.Action,
        in window: GlideWindow,
        windowElement: AXUIElement?,
        hasAccess: () -> Bool = CGPreflightPostEventAccess,
        validateWindow: (GlideWindow) throws -> AXUIElement = { try $0.validate() },
        currentCursor: () -> CGPoint? = { CGEvent(source: nil)?.location },
        warpCursor: (CGPoint) -> Void = { _ = CGWarpMouseCursorPosition($0) },
        activate: (pid_t, AXUIElement) -> Bool = { pid, element in
            var active = false
            if let app = NSRunningApplication(processIdentifier: pid), !app.isTerminated {
                NSApp.yieldActivation(to: app)
                _ = app.activate()
                active = app.isActive
            }
            _ = AXUIElementPerformAction(element, kAXRaiseAction as CFString)
            return active
        },
        isAppActive: (pid_t) -> Bool = { NSRunningApplication(processIdentifier: $0)?.isActive == true },
        windowInfo: (CGWindowID) -> [[String: Any]]? = {
            CGWindowListCopyWindowInfo(.optionIncludingWindow, $0) as? [[String: Any]]
        },
        deliver: (CGEvent) -> Void = { $0.post(tap: .cghidEventTap) },
        beforeDelivery: () throws -> Void = {},
        sleep: (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
    ) async throws {
        try Task.checkCancellation()
        guard hasAccess() else { throw GlideError.control }
        try checkSecureInput(in: window)
        let verifiedElement = try validateWindow(window)
        let savedCursor = currentCursor()
        defer {
            if let savedCursor {
                warpCursor(savedCursor)
            }
        }
        var active = activate(window.pid, windowElement ?? verifiedElement)
        var waited = 0
        while !active, waited < 150 {
            try await sleep(.milliseconds(15))
            waited += 15
            try Task.checkCancellation()
            active = isAppActive(window.pid)
        }
        guard active else { throw GlideError.changed }
        try Task.checkCancellation()
        try checkSecureInput(in: window)
        try beforeDelivery()
        let checkPoint = action.start.map { GlideStep.location($0, in: window.bounds) }
            ?? CGPoint(x: window.bounds.midX, y: window.bounds.midY)
        let windows = windowInfo(window.id)
        guard let target = ScreenshotLongCaptureAutoScroll.targetWindow(
            at: checkPoint, processIdentifier: window.pid, windows: windows
        ), target.number == Int64(window.id), target.bounds == window.bounds else {
            throw GlideError.changed
        }
        if action.start != nil {
            warpCursor(checkPoint)
            try await sleep(.milliseconds(15))
        }
        let events = try events(for: action, in: window.bounds, sourceState: .hidSystemState)
        var pendingMouseUp: CGEvent?
        do {
            for (index, event) in events.enumerated() {
                deliver(event)
                if event.type == .leftMouseDown {
                    pendingMouseUp = events[(index + 1)...].first { $0.type == .leftMouseUp }
                } else if event.type == .leftMouseUp {
                    pendingMouseUp = nil
                }
                if case .click = action, index + 1 < events.count {
                    let delay: Duration = switch event.type {
                    case .mouseMoved: .milliseconds(12)
                    case .leftMouseDown: .milliseconds(25)
                    default: .milliseconds(45)
                    }
                    try await sleep(delay)
                }
            }
        } catch {
            if let pendingMouseUp {
                deliver(pendingMouseUp)
            }
            throw error
        }
        // Keep the cursor over the target briefly after mouseUp so Qt/AppKit finish click dispatch before restore.
        try? await sleep(.milliseconds(60))
    }
}

private extension GlideStep.Key {
    var code: CGKeyCode {
        switch self {
        case .tab: 48
        case .space: 49
        case .left: 123
        case .right: 124
        case .up: 126
        case .down: 125
        case .enter: 36
        case .delete: 51
        case .escape: 53
        case .find: 3
        case .address: 37
        case .newTab: 17
        case .selectAll: 0
        case .undo: 6
        case .save: 1
        case .minimize: 46
        case .close: 13
        }
    }
}
