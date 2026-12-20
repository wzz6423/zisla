import AppKit
import Carbon.HIToolbox
import ZislaKit

@MainActor
enum GlideInput {
    static let tag: Int64 = 0x5A474C494445

    private static func attribute(_ name: String, of element: AXUIElement) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
        return value
    }

    private static func focusedElement() -> AXUIElement? {
        guard let value = attribute(kAXFocusedUIElementAttribute, of: AXUIElementCreateSystemWide()),
              CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return unsafeDowncast(value, to: AXUIElement.self)
    }

    static func focusedIdentity() -> CFHashCode? {
        focusedElement().map { CFHash($0) }
    }

    static func checkSecureInput() throws {
        guard !IsSecureEventInputEnabled() else { throw GlideError.secure }
        if let focus = focusedElement(), attribute(kAXSubroleAttribute, of: focus) as? String == kAXSecureTextFieldSubrole {
            throw GlideError.secure
        }
    }

    static func requiresReview(bundleIdentifier: String?) -> Bool {
        ["com.apple.Terminal", "com.googlecode.iterm2", "com.apple.systempreferences",
         "com.apple.ScriptEditor2", "com.apple.Passwords"].contains(bundleIdentifier ?? "")
    }

    static func intersectsDisplay(origin: CGPoint, size: CGSize?, bounds: CGRect) -> Bool {
        guard let size, size.width.isFinite, size.height.isFinite, size.width > 0, size.height > 0 else {
            return bounds.contains(origin)
        }
        return CGRect(origin: origin, size: size).intersects(bounds)
    }

    static func target(_ action: GlideStep.Action, in bounds: CGRect) throws -> GlideTarget {
        let element: AXUIElement
        if let point = action.start {
            let location = GlideStep.location(point, in: bounds)
            var hit: AXUIElement?
            guard AXUIElementCopyElementAtPosition(AXUIElementCreateSystemWide(), Float(location.x), Float(location.y), &hit) == .success,
                  let hit else { throw GlideError.changed }
            element = hit
        } else if let focus = focusedElement() {
            element = focus
        } else if case .key = action,
                  let front = NSWorkspace.shared.frontmostApplication,
                  front.processIdentifier != getpid(),
                  let window = (attribute(kAXFocusedWindowAttribute, of: AXUIElementCreateApplication(front.processIdentifier))
                      ?? attribute(kAXMainWindowAttribute, of: AXUIElementCreateApplication(front.processIdentifier))),
                  CFGetTypeID(window) == AXUIElementGetTypeID() {
            element = unsafeDowncast(window, to: AXUIElement.self)
        } else {
            throw GlideError.changed
        }
        var pid: pid_t = 0
        guard AXUIElementGetPid(element, &pid) == .success, pid > 0, pid != getpid(),
              let app = NSRunningApplication(processIdentifier: pid),
              let role = attribute(kAXRoleAttribute, of: element) as? String else { throw GlideError.changed }
        if action.start == nil {
            guard app.isActive, let position = attribute(kAXPositionAttribute, of: element),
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
        guard subrole != kAXSecureTextFieldSubrole else { throw GlideError.secure }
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
        if label.isEmpty,
           let parentRef = attribute(kAXParentAttribute, of: element),
           CFGetTypeID(parentRef) == AXUIElementGetTypeID() {
            let parent = unsafeDowncast(parentRef, to: AXUIElement.self)
            label = [kAXTitleAttribute, kAXDescriptionAttribute]
                .compactMap { attribute($0, of: parent) as? String }
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
                .joined(separator: " ")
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
        return GlideTarget(pid: pid, label: label, requiresReview: sensitiveApp || review, identity: CFHash(element))
    }

    static func events(for action: GlideStep.Action, in bounds: CGRect) throws -> [CGEvent] {
        let source = CGEventSource(stateID: .privateState)
        func mouse(_ type: CGEventType, _ point: CGPoint, count: Int64 = 1) throws -> CGEvent {
            guard let event = CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: point, mouseButton: .left)
            else { throw GlideError.control }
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

    static func perform(_ action: GlideStep.Action, in bounds: CGRect) async throws {
        let events = try events(for: action, in: bounds)
        if case .drag = action, let up = events.last {
            var last = events[0].location
            defer {
                up.location = last
                up.post(tap: .cghidEventTap)
            }
            for event in events.dropLast() {
                last = event.location
                event.post(tap: .cghidEventTap)
                try await Task.sleep(for: .milliseconds(12))
            }
        } else {
            for event in events { event.post(tap: .cghidEventTap) }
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
        case .close: 13
        }
    }
}
