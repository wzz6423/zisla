import AppKit
import Combine

@MainActor
public final class ClipboardPasteQueue: ObservableObject {
    public enum State: Equatable {
        case idle
        case collecting(Int)
        case ready(Int)
        case pasting(Int)
    }

    public enum CollectionEvent: Equatable, Sendable {
        case started
        case added(Int)
        case stopped(Int)
    }

    public enum Feedback: Equatable, Sendable {
        case permissionRequired
        case targetUnavailable
        case targetChanged
        case clipboardUnavailable
        case clipboardChanged
        case pasteFailed
        case restoreFailed
        case submitted
    }

    struct Target {
        let isStillFocused: () -> Bool
        let canPaste: () -> Bool
        let submit: () -> Bool
    }

    @Published public private(set) var state: State = .idle
    @Published public private(set) var feedback: Feedback?
    public var onCollectionEvent: (@MainActor (CollectionEvent) -> Void)?

    public var isCollecting: Bool {
        if case .collecting = state { return true }
        return false
    }

    private let monitor: ClipboardHistoryMonitor
    private let hasPermission: () -> Bool
    private let captureTarget: (Set<String>) -> Target?
    private let wait: (Duration) async -> Void
    private var isEnabled = false
    private var entries: [ClipboardHistoryContent] = []
    private var pasteTask: Task<Void, Never>?
    private var restoreClipboard: (() -> Void)?
    private var hasSubmitted = false
    private var ownChangeCount: Int?
    private var lastCollectionChangeCount: Int?

    public convenience init(monitor: ClipboardHistoryMonitor) {
        self.init(monitor: monitor,
                  hasPermission: VoiceTranscriptDelivery.hasPastePermission,
                  captureTarget: VoiceTranscriptDelivery.capturePasteTarget,
                  wait: { try? await Task.sleep(for: $0) })
    }

    init(
        monitor: ClipboardHistoryMonitor,
        hasPermission: @escaping () -> Bool,
        captureTarget: @escaping (Set<String>) -> Target?,
        wait: @escaping (Duration) async -> Void
    ) {
        self.monitor = monitor
        self.hasPermission = hasPermission
        self.captureTarget = captureTarget
        self.wait = wait
        monitor.shouldIgnoreChange = { [weak self] in self?.ownsChange($0) == true }
    }

    public func ownsChange(_ changeCount: Int) -> Bool {
        ownChangeCount == changeCount
    }

    public func suppressesQuickActions(for changeCount: Int) -> Bool {
        isCollecting || lastCollectionChangeCount == changeCount
    }

    public func setEnabled(_ enabled: Bool) {
        guard isEnabled != enabled else { return }
        isEnabled = enabled
        if !enabled { cancel() }
    }

    public func toggleCollection() {
        switch state {
        case .idle: start()
        case .collecting: finish()
        case .ready, .pasting: break
        }
    }

    public func start() {
        guard isEnabled, state == .idle else { return }
        monitor.pollNow()
        feedback = nil
        state = .collecting(0)
        monitor.setCollecting(true)
        onCollectionEvent?(.started)
    }

    public func finish() {
        guard isCollecting else { return }
        monitor.pollNow()
        stopMonitoringCollection()
        state = entries.isEmpty ? .idle : .ready(entries.count)
        onCollectionEvent?(.stopped(entries.count))
    }

    public func collect(_ content: ClipboardHistoryContent, from sourceApp: ClipboardSourceApp?, excluding bundleIdentifiers: Set<String>) {
        guard isCollecting,
              sourceApp.map({ bundleIdentifiers.contains($0.bundleIdentifier) }) != true else { return }
        entries.append(content)
        state = .collecting(entries.count)
        onCollectionEvent?(.added(entries.count))
    }

    public func cancel() {
        feedback = nil
        stopMonitoringCollection()
        entries.removeAll()
        // A paste already sent to the target still needs time to read the staged pasteboard.
        if !hasSubmitted {
            pasteTask?.cancel()
            pasteTask = nil
            restoreClipboard?()
            restoreClipboard = nil
        }
        state = .idle
    }

    public func stop() {
        hasSubmitted = false
        isEnabled = false
        cancel()
    }

    @discardableResult
    public func pasteNext(excluding bundleIdentifiers: Set<String>) -> Task<Void, Never>? {
        guard case .ready = state, pasteTask == nil, let entry = entries.first else { return nil }
        guard hasPermission() else {
            feedback = .permissionRequired
            return nil
        }
        guard let target = captureTarget(bundleIdentifiers) else {
            feedback = .targetUnavailable
            return nil
        }
        guard target.isStillFocused() else {
            feedback = .targetChanged
            return nil
        }

        // Commit the target before snapshotting or changing the clipboard.
        let pasteboard = monitor.pasteboard
        guard let snapshot = ClipboardHistoryPasteboard.snapshot(for: pasteboard),
              let stage = ClipboardHistoryPasteboard.stage(entry, to: pasteboard, replacing: snapshot.changeCount) else {
            feedback = .clipboardUnavailable
            return nil
        }

        ownChangeCount = stage.changeCount
        restoreClipboard = { [weak self] in
            guard let self,
                  let result = snapshot.restore(to: pasteboard, replacing: stage.changeCount) else { return }
            self.ownChangeCount = result.changeCount
            if !result.succeeded { self.feedback = .restoreFailed }
        }
        guard stage.succeeded else {
            feedback = .clipboardUnavailable
            restoreClipboard?()
            restoreClipboard = nil
            return nil
        }

        feedback = nil
        state = .pasting(entries.count)
        let task = Task { @MainActor [weak self, wait] in
            // Give the pasteboard server time to publish the write before the destination looks it up.
            await wait(.milliseconds(80))
            guard !Task.isCancelled, let self else { return }
            let result = self.submit(to: target, using: stage.changeCount)
            if result == .submitted {
                self.hasSubmitted = true
                self.entries.removeFirst()
                self.feedback = result
                await wait(.milliseconds(250))
                guard !Task.isCancelled else { return }
            } else {
                self.feedback = result
            }

            self.restoreClipboard?()
            self.restoreClipboard = nil
            self.pasteTask = nil
            self.hasSubmitted = false
            if case .pasting = self.state {
                self.state = self.entries.isEmpty ? .idle : .ready(self.entries.count)
            }
        }
        pasteTask = task
        return task
    }

    private func stopMonitoringCollection() {
        guard isCollecting else { return }
        // The slower link monitor may first see this copy after collection ends.
        lastCollectionChangeCount = monitor.pasteboard.changeCount
        monitor.setCollecting(false)
    }

    private func submit(to target: Target, using changeCount: Int) -> Feedback {
        guard hasPermission() else { return .permissionRequired }
        let canPaste = target.canPaste()
        guard target.isStillFocused() else { return .targetChanged }
        guard monitor.pasteboard.changeCount == changeCount else { return .clipboardChanged }
        guard canPaste else { return .targetUnavailable }
        return target.submit() ? .submitted : .pasteFailed
    }
}
