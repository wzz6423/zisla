import AppKit
import Carbon.HIToolbox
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
        subrole == kAXStandardWindowSubrole && !modal && !hasSheet
    }

    static func initialWindow(focused: AXUIElement?, main: AXUIElement?, available: [AXUIElement]) -> AXUIElement? {
        if let focused, let main, !CFEqual(focused, main) { return nil }
        return focused ?? main ?? (available.count == 1 ? available.first : nil)
    }

    static func resolve(pid: pid_t, windowID: CGWindowID? = nil) throws -> (window: Self, element: AXUIElement) {
        guard pid > 0, pid != getpid() else { throw GlideError.changed }
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.06)
        let focused = GlideAccessibility.elementAttribute(kAXFocusedWindowAttribute, of: app)
        let main = GlideAccessibility.elementAttribute(kAXMainWindowAttribute, of: app)
        let available = ([focused, main].compactMap { $0 }
            + (GlideInput.attribute(kAXWindowsAttribute, of: app) as? [AXUIElement] ?? []))
            .reduce(into: [AXUIElement]()) { result, candidate in
                if !result.contains(where: { CFEqual($0, candidate) }) { result.append(candidate) }
            }
        let element: AXUIElement?
        if let windowID {
            element = available.first {
                WindowPreviewAccessibleWindow(element: $0, frame: nil).id == windowID
            }
        } else {
            element = initialWindow(focused: focused, main: main, available: available)
        }
        guard let element,
              GlideInput.attribute(kAXRoleAttribute, of: element) as? String == kAXWindowRole,
              GlideInput.attribute(kAXMinimizedAttribute, of: element) as? Bool != true,
              let children = GlideInput.attribute(kAXChildrenAttribute, of: element) as? [AXUIElement],
              accepts(
                  subrole: GlideInput.attribute(kAXSubroleAttribute, of: element) as? String,
                  modal: GlideInput.attribute(kAXModalAttribute, of: element) as? Bool == true,
                  hasSheet: children.contains { GlideInput.attribute(kAXRoleAttribute, of: $0) as? String == kAXSheetRole }
              ),
              let frame = GlideAccessibility.frame(of: element), !frame.isEmpty,
              let id = WindowPreviewAccessibleWindow(element: element, frame: nil).id, id > 0
        else { throw GlideError.changed }
        return (Self(pid: pid, id: id, bounds: frame), element)
    }

    func validate() throws -> AXUIElement {
        let current = try Self.resolve(pid: pid, windowID: id)
        guard current.window == self else { throw GlideError.changed }
        return current.element
    }

    func contains(_ element: AXUIElement) -> Bool {
        var owner: pid_t = 0
        guard AXUIElementGetPid(element, &owner) == .success, owner == pid else { return false }
        let roots = [
            GlideAccessibility.elementAttribute(kAXTopLevelUIElementAttribute, of: element),
            GlideAccessibility.elementAttribute(kAXWindowAttribute, of: element),
            element,
        ].compactMap { $0 }
        return roots.contains {
            GlideInput.attribute(kAXRoleAttribute, of: $0) as? String == kAXWindowRole
                && WindowPreviewAccessibleWindow(element: $0, frame: nil).id == id
        }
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
    static let tag: Int64 = 0x5A474C494445

    nonisolated fileprivate static func attribute(_ name: String, of element: AXUIElement) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
        return value
    }

    static func checkSecureInput(in window: GlideWindow? = nil) throws {
        guard !IsSecureEventInputEnabled() else { throw GlideError.secure }
        let root = window.map { AXUIElementCreateApplication($0.pid) } ?? AXUIElementCreateSystemWide()
        if let focus = GlideAccessibility.elementAttribute(kAXFocusedUIElementAttribute, of: root) {
            guard attribute(kAXSubroleAttribute, of: focus) as? String != kAXSecureTextFieldSubrole,
                  attribute(kAXRoleAttribute, of: focus) as? String != "AXSecureTextField" else { throw GlideError.secure }
            if let window, !window.contains(focus) { throw GlideError.changed }
        }
    }

    static func requiresReview(bundleIdentifier: String?) -> Bool {
        ["com.apple.Terminal", "com.googlecode.iterm2", "com.apple.systempreferences",
         "com.apple.ScriptEditor2", "com.apple.Passwords"].contains(bundleIdentifier ?? "")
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

    static func target(_ action: GlideStep.Action, in window: GlideWindow) throws -> GlideTarget {
        let bounds = window.bounds
        let element: AXUIElement
        if let point = action.start {
            let location = GlideStep.location(point, in: bounds)
            var hit: AXUIElement?
            guard AXUIElementCopyElementAtPosition(AXUIElementCreateApplication(window.pid), Float(location.x), Float(location.y), &hit) == .success,
                  let hit else { throw GlideError.changed }
            element = hit
        } else if let focus = window.focusedElement {
            element = focus
        } else if case .key = action {
            element = try window.validate()
        } else {
            throw GlideError.changed
        }
        guard window.contains(element),
              let app = NSRunningApplication(processIdentifier: window.pid),
              let role = attribute(kAXRoleAttribute, of: element) as? String else { throw GlideError.changed }
        if action.start == nil {
            guard let position = attribute(kAXPositionAttribute, of: element),
                  CFGetTypeID(position) == AXValueGetTypeID() else { throw GlideError.changed }
            var point = CGPoint.zero
            guard AXValueGetValue(unsafeDowncast(position, to: AXValue.self), .cgPoint, &point) else { throw GlideError.changed }
            var rectSize: CGSize?
            if let sizeValue = attribute(kAXSizeAttribute, of: element), CFGetTypeID(sizeValue) == AXValueGetTypeID() {
                var size = CGSize.zero
                if AXValueGetValue(unsafeDowncast(sizeValue, to: AXValue.self), .cgSize, &size) {
                    rectSize = size
                }
            }
            guard intersectsDisplay(origin: point, size: rectSize, bounds: bounds) else { throw GlideError.changed }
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
        let sensitiveApp = requiresReview(bundleIdentifier: app.bundleIdentifier)
        let review: Bool
        switch action {
        case .click:
            review = label.isEmpty && !inputRoles.contains(role)
        case .type:
            review = !inputRoles.contains(role)
        default: review = false
        }
        return GlideTarget(pid: window.pid, label: label, requiresReview: sensitiveApp || review, identity: CFHash(element))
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

    static func events(for action: GlideStep.Action, in bounds: CGRect) throws -> [CGEvent] {
        let source = CGEventSource(stateID: .privateState)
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
            events = try (1...count).flatMap { n in
                [try mouse(.leftMouseDown, p, count: Int64(n)), try mouse(.leftMouseUp, p, count: Int64(n))]
            }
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

    static func post(
        _ action: GlideStep.Action, in window: GlideWindow,
        hasAccess: () -> Bool = CGPreflightPostEventAccess,
        windowInfo: (CGWindowID) -> [[String: Any]]? = {
            CGWindowListCopyWindowInfo(.optionIncludingWindow, $0) as? [[String: Any]]
        },
        deliver: (CGEvent, pid_t) -> Void = { $0.postToPid($1) }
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
                    try await Task.sleep(for: .milliseconds(12))
                    try send(event)
                    last = event.location
                }
            } catch {
                up.location = last
                try? send(up)
                throw error
            }
            try send(up)
        } else {
            for event in events { try send(event) }
        }
    }
}

private extension GlideStep.Key {
    var code: CGKeyCode {
        switch self {
        case .tab: 48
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
