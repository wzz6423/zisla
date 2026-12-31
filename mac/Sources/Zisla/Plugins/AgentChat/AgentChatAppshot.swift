import AppKit
import ApplicationServices
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers
import ZislaCore
import ZislaKit

struct AgentChatAppshotDoubleTap: Equatable, Sendable {
    static let maximumHold: TimeInterval = 0.35
    static let maximumGap: TimeInterval = 0.40

    enum Event: Equatable, Sendable {
        case modifierDown(TimeInterval)
        case modifierUp(TimeInterval)
        case interrupt
    }

    private enum State: Equatable {
        case idle
        case firstDown(TimeInterval)
        case firstUp(TimeInterval)
        case secondDown(TimeInterval)
    }

    private var state: State = .idle

    mutating func reset() {
        state = .idle
    }

    mutating func handle(_ event: Event) -> Bool {
        switch event {
        case .interrupt:
            state = .idle
            return false
        case let .modifierDown(time):
            if case let .firstUp(upTime) = state,
               time >= upTime,
               time - upTime <= Self.maximumGap {
                state = .secondDown(time)
            } else {
                state = .firstDown(time)
            }
            return false
        case let .modifierUp(time):
            switch state {
            case let .firstDown(downTime) where time >= downTime && time - downTime <= Self.maximumHold:
                state = .firstUp(time)
                return false
            case let .secondDown(downTime) where time >= downTime && time - downTime <= Self.maximumHold:
                state = .idle
                return true
            default:
                state = .idle
                return false
            }
        }
    }

    static func modifierFlag(for carbonModifiers: UInt32) -> CGEventFlags? {
        switch carbonModifiers {
        case 0x0100: .maskCommand
        case 0x0200: .maskShift
        case 0x0800: .maskAlternate
        case 0x1000: .maskControl
        default: nil
        }
    }

    static func event(
        for type: CGEventType,
        keyCode: UInt32,
        flags: CGEventFlags,
        timestamp: TimeInterval,
        targetKeyCode: UInt32,
        targetFlag: CGEventFlags
    ) -> Event? {
        switch type {
        case .flagsChanged:
            guard keyCode == targetKeyCode else { return .interrupt }
            let trackedModifiers: CGEventFlags = [
                .maskCommand, .maskShift, .maskAlternate, .maskControl, .maskSecondaryFn,
            ]
            let otherModifiers = trackedModifiers.subtracting(targetFlag)
            if !flags.intersection(otherModifiers).isEmpty {
                return .interrupt
            }
            return flags.contains(targetFlag) ? .modifierDown(timestamp) : .modifierUp(timestamp)
        case .keyDown, .leftMouseDown, .rightMouseDown:
            return .interrupt
        default:
            return nil
        }
    }
}

struct AgentChatAppshotTripleTap: Equatable, Sendable {
    static let maximumGap: TimeInterval = 0.40

    enum Event: Equatable, Sendable {
        case keyDown(TimeInterval)
        case interrupt
    }

    private var count = 0
    private var lastTime: TimeInterval = 0

    mutating func reset() {
        count = 0
        lastTime = 0
    }

    mutating func handle(_ event: Event) -> Bool {
        switch event {
        case .interrupt:
            reset()
            return false
        case let .keyDown(time):
            if count > 0, time >= lastTime, time - lastTime <= Self.maximumGap {
                count += 1
            } else {
                count = 1
            }
            lastTime = time
            if count == 3 {
                reset()
                return true
            }
            return false
        }
    }

    static func event(
        for type: CGEventType,
        keyCode: UInt32,
        flags: CGEventFlags,
        isAutorepeat: Bool,
        isOwnAppFrontmost: Bool,
        timestamp: TimeInterval,
        targetKeyCode: UInt32
    ) -> Event? {
        switch type {
        case .keyDown:
            let trackedModifiers: CGEventFlags = [
                .maskCommand, .maskControl, .maskAlternate, .maskShift, .maskSecondaryFn,
            ]
            guard keyCode == targetKeyCode,
                  flags.intersection(trackedModifiers).isEmpty,
                  !isAutorepeat,
                  !isOwnAppFrontmost else {
                return .interrupt
            }
            return .keyDown(timestamp)
        case .flagsChanged, .leftMouseDown, .rightMouseDown:
            return .interrupt
        default:
            return nil
        }
    }
}

@MainActor
final class AgentChatAppshotTriggerMonitor {
    private enum TapMode {
        case modifierDoubleTap(CGEventFlags)
        case keyTripleTap
    }

    private let hasInputMonitoringAccess: () -> Bool
    private let isSystemShortcut: (VoiceInputHotkeyPreset) -> Bool
    private let isOwnAppFrontmost: () -> Bool
    private let registerHotkey: (VoiceInputHotkeyPreset, @escaping () -> Void)
        -> (GlobalHotkeyRegistrationResult, () -> Void)
    private let setEventTapEnabled: (CFMachPort, Bool) -> Void
    private var unregisterHotkey: (() -> Void)?
    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var targetKeyCode: UInt32?
    private var tapMode: TapMode?
    private var doubleTap = AgentChatAppshotDoubleTap()
    private var tripleTap = AgentChatAppshotTripleTap()
    private var onTrigger: (() -> Void)?

    init(
        hasInputMonitoringAccess: @escaping () -> Bool = { GlobalHotkeyManager.hasInputMonitoringAccess },
        isSystemShortcut: @escaping (VoiceInputHotkeyPreset) -> Bool = { GlobalHotkeyManager.isSystemShortcut($0) },
        isOwnAppFrontmost: @escaping () -> Bool = {
            NSWorkspace.shared.frontmostApplication?.processIdentifier == getpid()
        },
        registerHotkey: @escaping (VoiceInputHotkeyPreset, @escaping () -> Void)
            -> (GlobalHotkeyRegistrationResult, () -> Void) = { hotkey, fire in
                let manager = GlobalHotkeyManager()
                let result = manager.register(hotkey: hotkey, onKeyDown: fire, onKeyUp: {})
                return (result, { manager.unregister() })
            },
        setEventTapEnabled: @escaping (CFMachPort, Bool) -> Void = {
            CGEvent.tapEnable(tap: $0, enable: $1)
        }
    ) {
        self.hasInputMonitoringAccess = hasInputMonitoringAccess
        self.isSystemShortcut = isSystemShortcut
        self.isOwnAppFrontmost = isOwnAppFrontmost
        self.registerHotkey = registerHotkey
        self.setEventTapEnabled = setEventTapEnabled
    }

    isolated deinit { stop() }

    @discardableResult
    func start(hotkey: VoiceInputHotkeyPreset, onTrigger: @escaping () -> Void) -> GlobalHotkeyRegistrationResult {
        stop()
        if hotkey.isModifierOnly {
            guard hasInputMonitoringAccess() else {
                return .inputMonitoringPermissionRequired
            }
            guard let flag = AgentChatAppshotDoubleTap.modifierFlag(for: hotkey.carbonModifiers) else {
                return .registrationFailed
            }
            targetKeyCode = hotkey.keyCode
            tapMode = .modifierDoubleTap(flag)
            self.onTrigger = onTrigger
            guard installEventTap() else {
                stop()
                return .registrationFailed
            }
            return .registered
        }

        if AgentChatAppshot.isTripleTapHotkey(hotkey) {
            guard hasInputMonitoringAccess() else {
                return .inputMonitoringPermissionRequired
            }
            targetKeyCode = hotkey.keyCode
            tapMode = .keyTripleTap
            self.onTrigger = onTrigger
            guard installEventTap() else {
                stop()
                return .registrationFailed
            }
            return .registered
        }

        guard !isSystemShortcut(hotkey) else {
            return .registrationFailed
        }
        self.onTrigger = onTrigger
        let (result, unregister) = registerHotkey(hotkey, onTrigger)
        unregisterHotkey = unregister
        if result != .registered {
            stop()
        }
        return result
    }

    func stop() {
        unregisterHotkey?()
        unregisterHotkey = nil
        if let runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), runLoopSource, .commonModes)
        }
        if let eventTap {
            setEventTapEnabled(eventTap, false)
            CFMachPortInvalidate(eventTap)
        }
        eventTap = nil
        runLoopSource = nil
        targetKeyCode = nil
        tapMode = nil
        doubleTap.reset()
        tripleTap.reset()
        onTrigger = nil
    }

    private func installEventTap() -> Bool {
        let mask = (CGEventMask(1) << CGEventType.flagsChanged.rawValue)
            | (CGEventMask(1) << CGEventType.keyDown.rawValue)
            | (CGEventMask(1) << CGEventType.leftMouseDown.rawValue)
            | (CGEventMask(1) << CGEventType.rightMouseDown.rawValue)
        return installEventTap {
            CGEvent.tapCreate(
                tap: .cgSessionEventTap,
                place: .headInsertEventTap,
                options: .listenOnly,
                eventsOfInterest: mask,
                callback: { _, type, event, userInfo in
                    guard let userInfo else { return Unmanaged.passUnretained(event) }
                    let monitor = Unmanaged<AgentChatAppshotTriggerMonitor>
                        .fromOpaque(userInfo).takeUnretainedValue()
                    MainActor.assumeIsolated {
                        monitor.handle(type: type, event: event)
                    }
                    return Unmanaged.passUnretained(event)
                },
                userInfo: Unmanaged.passUnretained(self).toOpaque()
            )
        }
    }

    @discardableResult
    func installEventTap(
        makeTap: () -> CFMachPort?,
        makeRunLoopSource: (CFMachPort) -> CFRunLoopSource? = {
            CFMachPortCreateRunLoopSource(kCFAllocatorDefault, $0, 0)
        }
    ) -> Bool {
        guard let tap = makeTap() else { return false }
        guard let source = makeRunLoopSource(tap) else {
            setEventTapEnabled(tap, false)
            CFMachPortInvalidate(tap)
            return false
        }
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        setEventTapEnabled(tap, true)
        eventTap = tap
        runLoopSource = source
        return true
    }

    private func handle(type: CGEventType, event: CGEvent) {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let eventTap {
                CGEvent.tapEnable(tap: eventTap, enable: true)
            }
            return
        }
        guard !GlobalHotkeyManager.isRecordingHotkeys else {
            doubleTap.reset()
            tripleTap.reset()
            return
        }
        guard let targetKeyCode, let tapMode else { return }
        let keyCode = UInt32(event.getIntegerValueField(.keyboardEventKeycode))
        let timestamp = Double(event.timestamp) / 1_000_000_000
        switch tapMode {
        case let .modifierDoubleTap(targetFlag):
            guard let mapped = AgentChatAppshotDoubleTap.event(
                for: type,
                keyCode: keyCode,
                flags: event.flags,
                timestamp: timestamp,
                targetKeyCode: targetKeyCode,
                targetFlag: targetFlag
            ) else { return }
            if doubleTap.handle(mapped) {
                onTrigger?()
            }
        case .keyTripleTap:
            let isAutorepeat = event.getIntegerValueField(.keyboardEventAutorepeat) != 0
            guard let mapped = AgentChatAppshotTripleTap.event(
                for: type,
                keyCode: keyCode,
                flags: event.flags,
                isAutorepeat: isAutorepeat,
                isOwnAppFrontmost: isOwnAppFrontmost(),
                timestamp: timestamp,
                targetKeyCode: targetKeyCode
            ) else { return }
            if tripleTap.handle(mapped) {
                onTrigger?()
            }
        }
    }
}

struct AgentChatAppshotTarget: Equatable, Sendable {
    let displayID: CGDirectDisplayID
    let window: GlideWindow?
    let rect: CGRect
    let appName: String
    let windowTitle: String
    let selectionLabel: String?
}

enum AgentChatAppshot {
    static let maxLongEdge: CGFloat = 2048
    static let maxTextCharacters = 16_000
    static let maxLineCharacters = 2_000
    static let maxAttachmentNameLength = 80
    static let jpegQuality: CGFloat = 0.85

    static func isTripleTapHotkey(_ hotkey: VoiceInputHotkeyPreset) -> Bool {
        !hotkey.isModifierOnly && hotkey.carbonModifiers == 0 && hotkey.additionalKeyCode == nil
    }

    struct AXTextNodeInfo: Equatable, Sendable {
        var role: String
        var subrole: String
        var text: String?
        var frame: CGRect?
    }

    struct AXTextLimits: Equatable, Sendable {
        var maxNodes: Int = 4000
        var maxDepth: Int = 48
        var maxLines: Int = 600
        var maxCharacters: Int = AgentChatAppshot.maxTextCharacters
        var deadline: TimeInterval
    }

    private static let textRoles: Set<String> = [
        kAXStaticTextRole,
        kAXTextAreaRole,
        kAXTextFieldRole,
        "AXSearchField",
        kAXComboBoxRole,
        "AXHeading",
        "AXLink",
    ]

    static func frontWindow(
        in list: [[String: Any]],
        pid: pid_t,
        ownPID: pid_t
    ) -> (id: CGWindowID, bounds: CGRect, title: String)? {
        guard pid != ownPID else { return nil }
        for info in list {
            guard let ownerPID = info[kCGWindowOwnerPID as String] as? pid_t,
                  ownerPID == pid,
                  let layer = info[kCGWindowLayer as String] as? Int, layer == 0,
                  let alpha = info[kCGWindowAlpha as String] as? Double, alpha > 0.01,
                  let rawBounds = info[kCGWindowBounds as String] as? [String: Any],
                  let bounds = CGRect(dictionaryRepresentation: rawBounds as CFDictionary),
                  bounds.width >= 40, bounds.height >= 30,
                  let number = info[kCGWindowNumber as String] as? NSNumber else { continue }
            let title = (info[kCGWindowName as String] as? String)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return (CGWindowID(number.uint32Value), bounds, title)
        }
        return nil
    }

    static func quartzRect(normalized: CGRect, displayBounds: CGRect) -> CGRect {
        guard displayBounds.width > 0, displayBounds.height > 0 else { return .zero }
        return CGRect(
            x: displayBounds.minX + normalized.minX / 999 * displayBounds.width,
            y: displayBounds.minY + normalized.minY / 999 * displayBounds.height,
            width: normalized.width / 999 * displayBounds.width,
            height: normalized.height / 999 * displayBounds.height
        )
    }

    static func attachmentName(appName: String, windowTitle: String) -> String {
        let cleanApp = sanitizeFilenameComponent(appName)
        let cleanTitle = sanitizeFilenameComponent(windowTitle)
        let base: String
        if cleanApp.isEmpty {
            base = cleanTitle.isEmpty ? sanitizeFilenameComponent(AppLocalization.text("应用快照")) : cleanTitle
        } else if cleanTitle.isEmpty {
            base = cleanApp
        } else {
            base = "\(cleanApp) — \(cleanTitle)"
        }
        return "\(String(base.prefix(maxAttachmentNameLength))).jpg"
    }

    private static func sanitizeFilenameComponent(_ value: String) -> String {
        value
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func contextText(target: AgentChatAppshotTarget, lines: [String]) -> String {
        var parts: [String] = []
        let app = target.appName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !app.isEmpty {
            parts.append("App: \(app)")
        }
        let title = target.windowTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        if !title.isEmpty {
            parts.append("Window: \(title)")
        }
        if let label = target.selectionLabel?.trimmingCharacters(in: .whitespacesAndNewlines), !label.isEmpty {
            parts.append("Selection: \"\(label)\"")
        }
        if !lines.isEmpty {
            parts.append("Visible text:\n" + lines.joined(separator: "\n"))
        }
        let text = parts.joined(separator: "\n")
        if text.count <= maxTextCharacters {
            return text
        }
        return String(text.prefix(maxTextCharacters - 1)) + "…"
    }

    static func scaledPixelSize(_ size: CGSize, maxLongEdge: CGFloat = maxLongEdge) -> CGSize {
        let width = max(1, size.width)
        let height = max(1, size.height)
        let longEdge = max(width, height)
        guard longEdge > maxLongEdge, maxLongEdge > 0 else {
            return CGSize(width: width.rounded(), height: height.rounded())
        }
        let scale = maxLongEdge / longEdge
        return CGSize(
            width: max(1, (width * scale).rounded()),
            height: max(1, (height * scale).rounded())
        )
    }

    static func jpegData(
        from image: CGImage,
        maxLongEdge: CGFloat = maxLongEdge,
        quality: CGFloat = jpegQuality
    ) -> Data? {
        let targetSize = scaledPixelSize(
            CGSize(width: image.width, height: image.height),
            maxLongEdge: maxLongEdge
        )
        let targetWidth = Int(targetSize.width)
        let targetHeight = Int(targetSize.height)
        let outputImage: CGImage
        if targetWidth == image.width && targetHeight == image.height {
            outputImage = image
        } else {
            guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
                  let context = CGContext(
                      data: nil,
                      width: targetWidth,
                      height: targetHeight,
                      bitsPerComponent: 8,
                      bytesPerRow: 0,
                      space: colorSpace,
                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
                  ) else { return nil }
            context.interpolationQuality = .high
            context.draw(image, in: CGRect(x: 0, y: 0, width: targetWidth, height: targetHeight))
            guard let scaled = context.makeImage() else { return nil }
            outputImage = scaled
        }
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
            data,
            UTType.jpeg.identifier as CFString,
            1,
            nil
        ) else { return nil }
        CGImageDestinationAddImage(
            destination,
            outputImage,
            [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary
        )
        guard CGImageDestinationFinalize(destination) else { return nil }
        return data as Data
    }

    static func collectText<Node>(
        root: Node,
        clip: CGRect?,
        limits: AXTextLimits,
        now: () -> TimeInterval,
        info: (Node) -> AXTextNodeInfo,
        children: (Node) -> [Node]
    ) -> [String] {
        var queue: [(node: Node, depth: Int)] = [(root, 0)]
        var head = 0
        var visited = 0
        var charCount = 0
        var lines: [String] = []

        while head < queue.count,
              visited < limits.maxNodes,
              lines.count < limits.maxLines,
              charCount < limits.maxCharacters,
              now() < limits.deadline {
            let current = queue[head]
            head += 1
            visited += 1

            let nodeInfo = info(current.node)
            if nodeInfo.role == "AXSecureTextField" || nodeInfo.subrole == kAXSecureTextFieldSubrole {
                continue
            }
            if let clip,
               let frame = nodeInfo.frame,
               !frame.isNull,
               !frame.isEmpty,
               !frame.intersects(clip) {
                continue
            }
            if textRoles.contains(nodeInfo.role),
               let trimmed = nodeInfo.text?.trimmingCharacters(in: .whitespacesAndNewlines),
               !trimmed.isEmpty {
                let bounded = String(trimmed.prefix(maxLineCharacters))
                if lines.last != bounded {
                    let separator = lines.isEmpty ? 0 : 1
                    let remaining = limits.maxCharacters - charCount - separator
                    if remaining <= 0 { break }
                    let fitted = bounded.count <= remaining ? bounded : String(bounded.prefix(remaining))
                    lines.append(fitted)
                    charCount += separator + fitted.count
                }
            }
            if current.depth < limits.maxDepth {
                for child in children(current.node) {
                    queue.append((child, current.depth + 1))
                }
            }
        }
        return lines
    }

    nonisolated static func accessibilityLines(window: GlideWindow, clip: CGRect?) -> [String] {
        let app = AXUIElementCreateApplication(window.pid)
        AXUIElementSetMessagingTimeout(app, 0.25)
        let targetCenter = CGPoint(x: window.bounds.midX, y: window.bounds.midY)
        let rootWindow: AXUIElement?
        if let windows = axElementArray(kAXWindowsAttribute, of: app), !windows.isEmpty {
            rootWindow = windows.min { lhs, rhs in
                let leftDistance = GlideAccessibility.frame(of: lhs).map {
                    hypot($0.midX - targetCenter.x, $0.midY - targetCenter.y)
                } ?? .greatestFiniteMagnitude
                let rightDistance = GlideAccessibility.frame(of: rhs).map {
                    hypot($0.midX - targetCenter.x, $0.midY - targetCenter.y)
                } ?? .greatestFiniteMagnitude
                return leftDistance < rightDistance
            }
        } else {
            rootWindow = GlideAccessibility.elementAttribute(kAXFocusedWindowAttribute, of: app)
        }
        guard let rootWindow else { return [] }

        let limits = AXTextLimits(deadline: ProcessInfo.processInfo.systemUptime + 0.6)
        return collectText(
            root: rootWindow,
            clip: clip,
            limits: limits,
            now: { ProcessInfo.processInfo.systemUptime },
            info: { element in
                let role = axString(kAXRoleAttribute, of: element) ?? ""
                let subrole = axString(kAXSubroleAttribute, of: element) ?? ""
                let text = [kAXValueAttribute, kAXTitleAttribute, kAXDescriptionAttribute]
                    .compactMap { axString($0, of: element) }
                    .first { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
                let frame = clip == nil ? nil : GlideAccessibility.frame(of: element)
                return AXTextNodeInfo(role: role, subrole: subrole, text: text, frame: frame)
            },
            children: { element in
                axElementArray(kAXChildrenAttribute, of: element) ?? []
            }
        )
    }

    nonisolated private static func axString(_ name: String, of element: AXUIElement) -> String? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
        return value as? String
    }

    nonisolated private static func axElementArray(_ name: String, of element: AXUIElement) -> [AXUIElement]? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success,
              let list = value as? [AXUIElement] else { return nil }
        return list
    }

    @MainActor
    static func frontmostTarget(pid: pid_t) -> AgentChatAppshotTarget? {
        guard let list = CGWindowListCopyWindowInfo(
                  [.optionOnScreenOnly, .excludeDesktopElements],
                  kCGNullWindowID
              ) as? [[String: Any]],
              let match = frontWindow(in: list, pid: pid, ownPID: getpid()) else {
            return nil
        }
        let window = GlideWindow(pid: pid, id: match.id, bounds: match.bounds)
        let displayID = window.displayID ?? CGMainDisplayID()
        let appName = NSRunningApplication(processIdentifier: pid)?.localizedName?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return AgentChatAppshotTarget(
            displayID: displayID,
            window: window,
            rect: match.bounds,
            appName: appName,
            windowTitle: match.title,
            selectionLabel: nil
        )
    }

    @MainActor
    static func target(for selection: GlideSelection) -> AgentChatAppshotTarget {
        let displayBounds = CGDisplayBounds(selection.display)
        let rect = quartzRect(normalized: selection.normalizedRect, displayBounds: displayBounds)
        let window = selection.targetWindow
        var appName = ""
        var windowTitle = ""
        if let window {
            appName = NSRunningApplication(processIdentifier: window.pid)?.localizedName?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if let list = CGWindowListCopyWindowInfo([.optionIncludingWindow], window.id) as? [[String: Any]],
               let info = list.first {
                windowTitle = (info[kCGWindowName as String] as? String)?
                    .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            }
        }
        return AgentChatAppshotTarget(
            displayID: selection.display,
            window: window,
            rect: rect,
            appName: appName,
            windowTitle: windowTitle,
            selectionLabel: selection.label
        )
    }

    @MainActor
    static func capture(_ target: AgentChatAppshotTarget) async throws -> OrbitAttachment {
        guard let screen = NSScreen.screens.first(where: {
            ScreenshotCaptureService.displayID(for: $0) == target.displayID
        }) else {
            throw ScreenshotCaptureError.screenUnavailable
        }
        let captured = try await ScreenshotCaptureService.capture(
            screen: screen,
            excludingApplicationWithProcessIdentifier: getpid()
        )
        let displayBounds = CGDisplayBounds(target.displayID)
        let localRect = target.rect.offsetBy(dx: -displayBounds.minX, dy: -displayBounds.minY)
        guard let cropped = ScreenshotCaptureService.image(
                  from: captured.cgImage,
                  cropInScreenPoints: localRect,
                  screenSize: displayBounds.size
              ),
              let croppedCG = cropped.cgImage(forProposedRect: nil, context: nil, hints: nil),
              let jpeg = jpegData(from: croppedCG) else {
            throw ScreenshotCaptureError.windowUnavailable
        }
        let lines: [String]
        if let window = target.window {
            let clip = target.selectionLabel == nil ? nil : target.rect
            lines = await Task.detached(priority: .userInitiated) {
                Self.accessibilityLines(window: window, clip: clip)
            }.value
        } else {
            lines = []
        }
        return OrbitAttachment(
            name: attachmentName(appName: target.appName, windowTitle: target.windowTitle),
            text: contextText(target: target, lines: lines),
            jpeg: jpeg
        )
    }
}
