import AppKit
@preconcurrency import ApplicationServices
import Carbon.HIToolbox
import ZislaCore

struct TextSnippetTrigger {
    private(set) var prefix: String?

    mutating func consume(_ byte: UInt8?, snippets: [TextSnippet]) -> TextSnippet? {
        guard let byte else {
            prefix = nil
            return nil
        }
        if byte == 59 {
            prefix = ""
            return nil
        }
        guard let previous = prefix else { return nil }
        prefix = nil
        if byte == 32 {
            return snippets.first { $0.shortCode == previous }
        }
        guard TextSnippetSettings.isCodeByte(byte), previous.utf8.count < TextSnippetSettings.maximumCodeLength else {
            return nil
        }
        let candidate = previous + String(decoding: [byte], as: UTF8.self).lowercased()
        if snippets.contains(where: { $0.shortCode.hasPrefix(candidate) }) { prefix = candidate }
        return nil
    }
}

@MainActor
public final class TextSnippetExpansionMonitor {
    private var settings = TextSnippetSettings()
    private var paused = false
    private var trigger = TextSnippetTrigger()
    private var target: TextSnippetInputTarget?
    private var delivery: Task<Void, Never>?
    private var focusObserver: AXObserver?
    private var workspaceObservers: [NSObjectProtocol] = []
    private var accessTimer: Timer?
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var lastKeyAt = ContinuousClock.now

    public init() {}

    public func update(settings: TextSnippetSettings) {
        guard self.settings != settings else { return }
        self.settings = settings
        reset()
        reconcile()
    }

    public func setPaused(_ paused: Bool) {
        guard self.paused != paused else { return }
        self.paused = paused
        reset()
        reconcile()
    }

    static func isAuthorized(
        settings: TextSnippetSettings, isPaused: Bool, hasInputMonitoring: Bool, isTrusted: Bool
    ) -> Bool {
        settings.isEnabled && settings.automaticallyExpands && !settings.snippets.isEmpty
            && !isPaused && hasInputMonitoring && isTrusted
    }

    private var authorized: Bool {
        Self.isAuthorized(
            settings: settings,
            isPaused: paused,
            hasInputMonitoring: GlobalHotkeyManager.hasInputMonitoringAccess,
            isTrusted: AccessibilityPermission.isTrusted
        )
    }

    private func reconcile() {
        guard settings.isEnabled, settings.automaticallyExpands, !settings.snippets.isEmpty, !paused else {
            accessTimer?.invalidate()
            accessTimer = nil
            stopTap()
            return
        }
        if accessTimer == nil {
            let timer = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.refreshAccess() }
            }
            accessTimer = timer
            RunLoop.main.add(timer, forMode: .common)
        }
        refreshAccess()
    }

    private func refreshAccess() {
        guard authorized else {
            reset()
            stopTap()
            return
        }
        let secureInput = IsSecureEventInputEnabled()
        if secureInput || lastKeyAt.duration(to: .now) > .seconds(5) { reset() }
        guard !secureInput else { return }
        if let tap {
            if !CGEvent.tapIsEnabled(tap: tap) { CGEvent.tapEnable(tap: tap, enable: true) }
        } else {
            startTap()
        }
    }

    private func startTap() {
        let types: [CGEventType] = [.keyDown, .leftMouseDown, .rightMouseDown, .otherMouseDown]
        let mask = types.reduce(CGEventMask(0)) { $0 | (CGEventMask(1) << $1.rawValue) }
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .tailAppendEventTap, options: .listenOnly,
            eventsOfInterest: mask, callback: Self.eventCallback,
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ), let source = CFMachPortCreateRunLoopSource(nil, tap, 0) else { return }

        self.tap = tap
        self.source = source
        let center = NSWorkspace.shared.notificationCenter
        workspaceObservers = [
            NSWorkspace.didActivateApplicationNotification,
            NSWorkspace.sessionDidResignActiveNotification,
            NSWorkspace.screensDidSleepNotification,
        ].map { name in
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.reset() }
            }
        }
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
    }

    private func stopTap() {
        if let tap { CFMachPortInvalidate(tap) }
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        tap = nil
        source = nil
        workspaceObservers.forEach(NSWorkspace.shared.notificationCenter.removeObserver)
        workspaceObservers = []
    }

    private static let eventCallback: CGEventTapCallBack = { _, type, event, context in
        if let context {
            let monitor = Unmanaged<TextSnippetExpansionMonitor>.fromOpaque(context).takeUnretainedValue()
            // This callback runs synchronously on the main run loop and never stores the CGEvent.
            nonisolated(unsafe) let synchronousEvent = event
            MainActor.assumeIsolated { monitor.receive(type: type, event: synchronousEvent) }
        }
        return Unmanaged.passUnretained(event)
    }

    private func receive(type: CGEventType, event: CGEvent) {
        if delivery != nil { reset() }
        guard type == .keyDown, authorized, !IsSecureEventInputEnabled(),
              let frontmost = NSWorkspace.shared.frontmostApplication,
              VoiceTranscriptDelivery.isExternalProcess(frontmost.processIdentifier),
              settings.permitsApplication(bundleIdentifier: frontmost.bundleIdentifier),
              let byte = Self.physicalASCIIKey(event) else {
            reset()
            return
        }
        let now = ContinuousClock.now
        if lastKeyAt.duration(to: now) > .seconds(5) { reset() }

        if byte == 59 {
            reset()
            guard let target = TextSnippetInputTarget.capture(settings: settings), observeFocus(target) else { return }
            self.target = target
        }
        guard let target, frontmost.processIdentifier == target.processIdentifier else {
            reset()
            return
        }
        lastKeyAt = now
        let snippet = trigger.consume(byte, snippets: settings.snippets)
        if let snippet {
            delivery = Task { [weak self] in
                // Wait until the space has reached the app. Any intervening input cancels the edit.
                try? await Task.sleep(for: .milliseconds(35))
                guard let self, !Task.isCancelled else { return }
                defer { reset() }
                _ = target.expand(snippet) { self.authorized }
            }
        } else if trigger.prefix == nil {
            reset()
        }
    }

    static func physicalASCIIKey(_ event: CGEvent) -> UInt8? {
        guard event.getIntegerValueField(.eventSourceUnixProcessID) == 0,
              event.getIntegerValueField(.keyboardEventAutorepeat) == 0,
              event.flags.intersection([.maskCommand, .maskControl, .maskAlternate]).isEmpty else { return nil }
        return withUnsafeTemporaryAllocation(of: UniChar.self, capacity: 2) { buffer in
            var length = 0
            event.keyboardGetUnicodeString(
                maxStringLength: buffer.count, actualStringLength: &length, unicodeString: buffer.baseAddress
            )
            guard length == 1, buffer[0] < 128,
                  buffer[0] != 32 || event.getIntegerValueField(.keyboardEventKeycode) == kVK_Space else { return nil }
            return UInt8(buffer[0])
        }
    }

    private func observeFocus(_ target: TextSnippetInputTarget) -> Bool {
        var observer: AXObserver?
        guard AXObserverCreate(target.processIdentifier, Self.focusCallback, &observer) == .success,
              let observer,
              AXObserverAddNotification(
                  observer, target.application, kAXFocusedUIElementChangedNotification as CFString,
                  Unmanaged.passUnretained(self).toOpaque()
              ) == .success else { return false }
        focusObserver = observer
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
        return true
    }

    private static let focusCallback: AXObserverCallback = { _, _, _, context in
        guard let context else { return }
        let monitor = Unmanaged<TextSnippetExpansionMonitor>.fromOpaque(context).takeUnretainedValue()
        MainActor.assumeIsolated { monitor.reset() }
    }

    private func reset() {
        _ = trigger.consume(nil, snippets: [])
        target = nil
        delivery?.cancel()
        delivery = nil
        if let focusObserver {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(focusObserver), .commonModes)
            self.focusObserver = nil
        }
    }

    isolated deinit {
        reset()
        stopTap()
        accessTimer?.invalidate()
    }
}
