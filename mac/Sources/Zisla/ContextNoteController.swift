import AppKit
import Combine
import SwiftUI
import ZislaCore
import ZislaKit

struct ContextNoteVisitTracker {
    private var location: ContextNoteLocation?
    private var reminded = false

    mutating func candidate(for observation: ContextNoteObservation, items: [FileShelfItem]) -> FileShelfItem? {
        switch observation {
        case .ignored, .unavailable:
            return nil
        case .location(let current):
            if location?.matches(current) != true {
                location = current
                reminded = false
            }
            guard !reminded else { return nil }
            return items.filter { $0.noteLocation?.matches(current) == true }.max { $0.addedAt < $1.addedAt }
        }
    }

    mutating func didPresent() { reminded = true }

    mutating func didSave(at location: ContextNoteLocation) {
        self.location = location
        reminded = true
    }
}

@MainActor
struct ContextNoteScreenshot {
    let png: Data
    let image: NSImage

    init(png: Data) throws {
        _ = try FileShelfStore.screenshotDimensions(png)
        self.png = png
        self.image = NSImage(data: png)!
    }
}

@MainActor
final class ContextNoteDraft: ObservableObject {
    private enum ScreenshotState {
        case none
        case capturing
        case captured(ContextNoteScreenshot)
        case failed(Error)
    }

    let location: ContextNoteLocation
    let createdAt: Date
    let meetingID: CalendarEventIdentity?
    @Published var text = ""
    @Published var reminderInterval: ContextNoteReminderInterval = .off
    @Published var error: String?
    @Published private var screenshotState = ScreenshotState.none
    private(set) var screenshotTask: Task<Void, Never>?

    var screenshot: ContextNoteScreenshot? {
        if case .captured(let screenshot) = screenshotState { return screenshot }
        return nil
    }

    var screenshotError: String? {
        if case .failed(let error) = screenshotState { return Self.screenshotFailure(error) }
        return nil
    }

    var isCapturingScreenshot: Bool {
        if case .capturing = screenshotState { return true }
        return false
    }

    init(location: ContextNoteLocation, createdAt: Date = Date(), meetingID: CalendarEventIdentity? = nil) {
        self.location = location
        self.createdAt = createdAt
        self.meetingID = meetingID
    }

    func captureScreenshot(from source: Result<ContextNoteScreenshotSource, Error>,
                           using capture: @escaping @MainActor (ContextNoteScreenshotSource) async throws -> Data) {
        switch source {
        case .failure(let error):
            screenshotState = .failed(error)
        case .success(let source):
            screenshotState = .capturing
            screenshotTask = Task { [weak self] in
                do {
                    try Task.checkCancellation()
                    let png = try await capture(source)
                    try Task.checkCancellation()
                    self?.screenshotState = .captured(try ContextNoteScreenshot(png: png))
                } catch {
                    guard !Task.isCancelled else { return }
                    self?.screenshotState = .failed(error)
                }
                self?.screenshotTask = nil
            }
        }
    }

    func loadScreenshot(at url: URL) {
        do { screenshotState = .captured(try ContextNoteScreenshot(png: Data(contentsOf: url))) }
        catch { screenshotState = .failed(error) }
    }

    func cancelScreenshotCapture() {
        guard let screenshotTask else { return }
        screenshotTask.cancel()
        self.screenshotTask = nil
        screenshotState = .failed(CocoaError(.userCancelled))
    }

    private static func screenshotFailure(_ error: Error) -> String {
        let detail = (error as? ScreenshotCaptureError)?.errorDescription.map { AppLocalization.text($0) }
            ?? error.localizedDescription
        return AppLocalization.text("截图失败：%@", detail)
    }

    isolated deinit { screenshotTask?.cancel() }
}

enum ContextNoteLayout {
    static func frame(near point: CGPoint, in visibleFrame: CGRect) -> CGRect {
        let bounds = visibleFrame.insetBy(dx: 8, dy: 8)
        let size = CGSize(width: min(360, bounds.width), height: min(44, bounds.height))
        let x = point.x + 18 + size.width <= bounds.maxX ? point.x + 18 : point.x - 18 - size.width
        return CGRect(x: min(max(x, bounds.minX), bounds.maxX - size.width),
                      y: min(max(point.y - size.height / 2, bounds.minY), bounds.maxY - size.height),
                      width: size.width, height: size.height)
    }
}

@MainActor
final class ContextNoteFieldEditor: NSTextView, NSWindowDelegate {
    override func firstRect(forCharacterRange range: NSRange, actualRange: NSRangePointer?) -> NSRect {
        var rect = super.firstRect(forCharacterRange: range, actualRange: actualRange)
        if let window {
            // Candidate windows must clear the whole note surface, not just its text line.
            rect.origin.y = window.frame.minY
            rect.size.height = window.frame.height
        }
        return rect
    }

    func windowWillReturnFieldEditor(_ sender: NSWindow, to client: Any?) -> Any? {
        isFieldEditor = true
        return self
    }
}

enum ContextNoteHoldShortcut {
    static func isPressed(_ hotkey: VoiceInputHotkeyPreset, modifiers: NSEvent.ModifierFlags,
                          keyIsPressed: (CGKeyCode) -> Bool) -> Bool {
        guard GlobalHotkeyManager.carbonModifiers(from: modifiers) == hotkey.carbonModifiers else { return false }
        if let requiredSides = hotkey.modifierSides {
            let pressedSides = Set(VoiceInputModifier.allCases.filter { keyIsPressed(CGKeyCode($0.keyCode)) })
            guard pressedSides == requiredSides else { return false }
        }
        if let modifier = VoiceInputModifier(keyCode: hotkey.keyCode) {
            return hotkey.carbonModifiers == modifier.carbonModifier
        }
        guard let keyCode = CGKeyCode(exactly: hotkey.keyCode) else { return false }
        return keyIsPressed(keyCode)
    }
}

@MainActor
final class ContextNoteController {
    typealias LocationCapture = @MainActor (CGPoint, ((pid_t, CGRect?, String) -> Void)?) -> ContextNoteObservation

    private enum Capture {
        case prepared(CGPoint, LocationCapture)
        case location(ContextNoteLocation, Result<ContextNoteScreenshotSource, Error>)
        case ignored
        case unavailable
    }

    private let settingsStore: FeatureSettingsStore
    private let languageStore: AppLanguageStore
    private let shelf: FileShelfStore
    private let captureLocation: LocationCapture
    private let frontmostReader: @MainActor () -> LocationCapture
    private let screenshotSource: (ContextNoteLocation, ContextNoteScreenshotCapture.WindowReference?) throws -> ContextNoteScreenshotSource
    private let captureScreenshot: @MainActor (ContextNoteScreenshotSource) async throws -> Data
    private let canInteract: () -> Bool
    private let onReminder: (FileShelfItem, CGPoint) -> Bool
    private let onCaptureFailure: (CGPoint) -> Void
    private let onSaved: (FileShelfItem, CGPoint, String?) -> Void
    private let pressedMouseButtons: () -> Int
    private let modifierFlags: () -> NSEvent.ModifierFlags
    private let keyIsPressed: (CGKeyCode) -> Bool
    private let windowPresenter: (ContextNoteController, CGPoint, Bool) -> Void
    private var subscription: AnyCancellable?
    private var pointerMonitor: PointerEdgeMonitor?
    private var timer: Timer?
    private var observers: [NSObjectProtocol] = []
    private var detector = ContextNoteShakeDetector()
    private var holdHotkey: VoiceInputHotkeyPreset
    private var visits = ContextNoteVisitTracker()
    // A shown reminder must not repeat every tick when its new deadline cannot be saved.
    private var failedReminderSchedules: [UUID: (scheduledAt: Date, nextReminderAt: Date)] = [:]
    private var shelfCapture = Capture.unavailable
    private weak var shelfDraft: ContextNoteDraft?
    private var window: IslandPanel?
    private let fieldEditor = ContextNoteFieldEditor()
    private var cancelMonitor: Any?
    private var sourceApplication: NSRunningApplication?
    private var anchor = CGPoint.zero
    private var enabled: Bool
    private var screenLocked = false
    private var screenshotActive = false
    private var systemScreenshotActive = false
    private var sleeping = false
    private var isStarted = false
    private(set) var draft: ContextNoteDraft?

    private var isSuspended: Bool { screenLocked || screenshotActive || systemScreenshotActive || sleeping }

    init(settingsStore: FeatureSettingsStore, languageStore: AppLanguageStore, shelf: FileShelfStore,
         captureLocation: @escaping LocationCapture = ContextNoteLocationReader.capture,
         frontmostReader: @escaping @MainActor () -> LocationCapture = ContextNoteLocationReader.frontmostReader,
         screenshotSource: @escaping (ContextNoteLocation, ContextNoteScreenshotCapture.WindowReference?) throws -> ContextNoteScreenshotSource = {
             try ContextNoteScreenshotCapture.source(for: $0, window: $1)
         },
         captureScreenshot: @escaping @MainActor (ContextNoteScreenshotSource) async throws -> Data = {
             try await ContextNoteScreenshotCapture.capture($0)
         },
         canInteract: @escaping () -> Bool,
         onReminder: @escaping (FileShelfItem, CGPoint) -> Bool,
         onCaptureFailure: @escaping (CGPoint) -> Void,
         onSaved: @escaping (FileShelfItem, CGPoint, String?) -> Void,
         pressedMouseButtons: @escaping () -> Int = { NSEvent.pressedMouseButtons },
         modifierFlags: @escaping () -> NSEvent.ModifierFlags = { NSEvent.modifierFlags },
         keyIsPressed: @escaping (CGKeyCode) -> Bool = { CGEventSource.keyState(.combinedSessionState, key: $0) },
         windowPresenter: @escaping (ContextNoteController, CGPoint, Bool) -> Void = { $0.presentWindow(at: $1, focus: $2) }) {
        self.settingsStore = settingsStore
        self.languageStore = languageStore
        self.shelf = shelf
        self.captureLocation = captureLocation
        self.frontmostReader = frontmostReader
        self.screenshotSource = screenshotSource
        self.captureScreenshot = captureScreenshot
        self.canInteract = canInteract
        self.onReminder = onReminder
        self.onCaptureFailure = onCaptureFailure
        self.onSaved = onSaved
        self.pressedMouseButtons = pressedMouseButtons
        self.modifierFlags = modifierFlags
        self.keyIsPressed = keyIsPressed
        holdHotkey = settingsStore.settings.contextNoteHoldHotkey
        self.windowPresenter = windowPresenter
        enabled = settingsStore.settings.clipboardAssistantEnabled && settingsStore.settings.contextNotesEnabled
    }

    func start() {
        guard !isStarted else { return }
        isStarted = true
        subscription = settingsStore.$settings
            .map { $0.clipboardAssistantEnabled && $0.contextNotesEnabled }
            .removeDuplicates()
            .sink { [weak self] enabled in
                self?.enabled = enabled
                self?.updateMonitoring()
            }
        for (name, sleeping) in [(NSWorkspace.willSleepNotification, true), (NSWorkspace.didWakeNotification, false)] {
            observers.append(NSWorkspace.shared.notificationCenter.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.sleeping = sleeping
                    self?.updateMonitoring()
                }
            })
        }
    }

    func setScreenLocked(_ value: Bool) { screenLocked = value; updateMonitoring() }
    func setScreenshotActive(_ value: Bool) { screenshotActive = value; updateMonitoring() }
    func setSystemScreenshotActive(_ value: Bool) { systemScreenshotActive = value; updateMonitoring() }

    func stop() {
        enabled = false
        isStarted = false
        shelfCapture = .unavailable
        subscription = nil
        pointerMonitor?.stop()
        pointerMonitor = nil
        timer?.invalidate()
        timer = nil
        failedReminderSchedules.removeAll()
        observers.forEach { NSWorkspace.shared.notificationCenter.removeObserver($0) }
        observers.removeAll()
        shelfDraft?.cancelScreenshotCapture()
        discard()
    }

    isolated deinit {
        pointerMonitor?.stop()
        timer?.invalidate()
        observers.forEach { NSWorkspace.shared.notificationCenter.removeObserver($0) }
        if let cancelMonitor { NSEvent.removeMonitor(cancelMonitor) }
        window?.close()
    }

    private func updateMonitoring() {
        detector.reset()
        guard enabled, !isSuspended else {
            if isSuspended {
                shelfCapture = .unavailable
                draft?.cancelScreenshotCapture()
                shelfDraft?.cancelScreenshotCapture()
            }
            pointerMonitor?.stop()
            pointerMonitor = nil
            timer?.invalidate()
            timer = nil
            window?.orderOut(nil)
            return
        }
        guard isStarted, pointerMonitor == nil else { return }
        let monitor = PointerEdgeMonitor(onKeyboardEvent: { [weak self] type, isRepeat in
            self?.handleKeyboardEvent(type: type, isRepeat: isRepeat)
        }) { [weak self] point, interaction in
            self?.handlePointer(at: point, interaction: interaction)
        }
        pointerMonitor = monitor
        monitor.start()
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkForReturn(at: NSEvent.mouseLocation) }
        }
        timer.tolerance = 0.2
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        if draft != nil { windowPresenter(self, anchor, false) }
    }

    func handlePointer(at point: CGPoint, interaction: PointerEdgeMonitor.Interaction,
                       timestamp: TimeInterval = ProcessInfo.processInfo.systemUptime) {
        guard enabled, !isSuspended, draft == nil, canInteract() else { detector.reset(); return }
        guard interaction == .moved, pressedMouseButtons() == 0 else { detector.reset(); return }
        let configuredHotkey = settingsStore.settings.contextNoteHoldHotkey
        if holdHotkey != configuredHotkey {
            holdHotkey = configuredHotkey
            detector.reset()
        }
        guard ContextNoteHoldShortcut.isPressed(holdHotkey, modifiers: modifierFlags(), keyIsPressed: keyIsPressed) else {
            detector.reset()
            return
        }
        guard detector.record(point, at: timestamp) else { return }
        detector.reset()
        let context = captureContext(at: point, using: captureLocation)
        if case .unavailable = context { onCaptureFailure(point) }
        guard case .location(let location, let screenshotSource) = context else { return }
        anchor = point
        let draft = ContextNoteDraft(location: location)
        draft.captureScreenshot(from: screenshotSource, using: captureScreenshot)
        self.draft = draft
        windowPresenter(self, point, true)
    }

    func handleKeyboardEvent(type: NSEvent.EventType, isRepeat: Bool) {
        // A release and repress without mouse movement must not join two separate gestures.
        if type == .keyDown && isRepeat { return }
        detector.reset()
    }

    func save(at date: Date = Date()) {
        guard let draft, !draft.isCapturingScreenshot,
              !draft.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        guard let item = shelf.addContextNote(draft.text, location: draft.location, addedAt: date, screenshot: draft.screenshot?.png) else {
            draft.error = shelf.errorDescription
            return
        }
        didSaveNote(item)
        discard()
        onSaved(item, anchor, draft.screenshotError)
    }

    func discard() {
        draft?.cancelScreenshotCapture()
        draft = nil
        detector.reset()
        if let cancelMonitor { NSEvent.removeMonitor(cancelMonitor) }
        cancelMonitor = nil
        window?.close()
        window = nil
        if NSApp?.isActive == true { sourceApplication?.activate(options: []) }
        sourceApplication = nil
    }

    func checkForReturn(at point: CGPoint, now date: Date = Date()) {
        guard enabled, !isSuspended, draft == nil, canInteract(), shelf.items.contains(where: { $0.noteLocation != nil }) else { return }
        let retainedIDs = Set(shelf.items.map(\.id))
        failedReminderSchedules = failedReminderSchedules.filter { retainedIDs.contains($0.key) }
        let due = shelf.items.filter { item in
            guard item.noteLocation != nil, item.noteReminderInterval != .off,
                  let deadline = item.nextNoteReminderAt, date >= deadline else { return false }
            if let failed = failedReminderSchedules[item.id], failed.scheduledAt == deadline {
                return date >= failed.nextReminderAt
            }
            return true
        }.min { $0.nextNoteReminderAt! < $1.nextNoteReminderAt! }
        if let item = due, onReminder(item, point) {
            didSaveNote(item)
            if shelf.rescheduleContextNoteReminder(id: item.id, at: date) {
                failedReminderSchedules.removeValue(forKey: item.id)
            } else {
                failedReminderSchedules[item.id] = (item.nextNoteReminderAt!, date.addingTimeInterval(item.noteReminderInterval.duration))
            }
            return
        }
        let observation = frontmostReader()(point, nil)
        if let item = visits.candidate(for: observation, items: shelf.items), onReminder(item, point) {
            visits.didPresent()
        }
    }

    func prepareShelfCapture(at point: CGPoint) {
        guard !isSuspended else { shelfCapture = .unavailable; return }
        // AX traversal and screenshot permission checks must not block the island's first frame.
        shelfCapture = .prepared(point, frontmostReader())
    }

    func makeShelfDraft(at point: CGPoint, createdAt: Date = Date()) -> ContextNoteDraft? {
        guard !isSuspended else { return nil }
        let context = captureContext(at: point, using: frontmostReader())
        if case .ignored = context {
            if case .prepared(let origin, let read) = shelfCapture {
                shelfCapture = captureContext(at: origin, using: read)
            }
        } else {
            shelfCapture = context
        }
        guard case .location(let location, let screenshotSource) = shelfCapture else { return nil }
        let draft = ContextNoteDraft(location: location, createdAt: createdAt)
        draft.captureScreenshot(from: screenshotSource, using: captureScreenshot)
        shelfDraft = draft
        return draft
    }

    private func captureContext(at point: CGPoint, using read: LocationCapture) -> Capture {
        var window: ContextNoteScreenshotCapture.WindowReference?
        let observation = read(point) { window = .init(processIdentifier: $0, frame: $1, title: $2) }
        switch observation {
        case .location(let location): return .location(location, Result { try screenshotSource(location, window) })
        case .ignored: return .ignored
        case .unavailable: return .unavailable
        }
    }

    func didSaveNote(_ item: FileShelfItem) {
        guard let location = item.noteLocation else { return }
        visits.didSave(at: location)
    }

    static func makeWindow(contentView: NSView, frame: CGRect, fieldEditor: ContextNoteFieldEditor) -> IslandPanel {
        let panel = ClipboardAssistantController.makeWindow(contentView: contentView, frame: frame)
        panel.isDynamicIsland = false
        panel.allowsKeyWindow = true
        panel.avoidsAppActivation = false
        panel.delegate = fieldEditor
        return panel
    }

    private func presentWindow(at point: CGPoint, focus: Bool) {
        guard let draft, let screen = WindowPlacement.screenUnderMouse(point: point) else { return }
        if let window {
            window.setFrame(ContextNoteLayout.frame(near: point, in: screen.visibleFrame), display: true)
            window.orderFrontRegardless()
            return
        }
        sourceApplication = NSWorkspace.shared.frontmostApplication
        let content = ContextNoteInputView(draft: draft, settingsStore: settingsStore,
                                           onSave: { [weak self] in self?.save() },
                                           onDiscard: { [weak self] in self?.discard() })
        let hosting = NSHostingView(rootView: AppLanguageEnvironment(languageStore: languageStore, content: content))
        hosting.sizingOptions = []
        let panel = Self.makeWindow(contentView: hosting,
                                    frame: ContextNoteLayout.frame(near: point, in: screen.visibleFrame),
                                    fieldEditor: fieldEditor)
        window = panel
        cancelMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self, weak panel] event in
            guard let panel, event.window === panel, ContextNoteInputCommand.isDiscard(event) else { return event }
            self?.discard()
            return nil
        }
        panel.orderFrontRegardless()
        if focus { panel.takeKeyboardFocus() }
    }
}

@MainActor
enum ContextNoteReminderPresenter {
    static func present(_ item: FileShelfItem, at point: CGPoint, on controller: ClipboardAssistantController, settings: FeatureSettings) -> Bool {
        guard settings.clipboardAssistantEnabled, settings.contextNotesEnabled, let text = item.text,
              let location = item.noteLocation, controller.presentation.detection == nil else { return false }
        let preview = text.components(separatedBy: .newlines).filter { !$0.isEmpty }.joined(separator: " ")
        let detection = ClipboardAssistantDetection(kind: .text, title: preview,
                                                    detail: .path(ContextNoteDetailView.locationDescription(location)),
                                                    actions: [.showContextNote(item.id), .copyContextNote(item.id), .deleteContextNote(item.id)], fullContent: text,
                                                    contextNoteAddedAt: item.addedAt)
        controller.displayDuration = settings.clipboardAssistantDisplayDuration
        controller.isLightweightMode = settings.clipboardAssistantLightweightMode
        controller.presentation.progressGlowEnabled = settings.collapsedProgressGlowEnabled
        controller.presentation.notchBackground = settings.islandNotchBackground
        controller.presentation.appearanceMode = settings.appearanceMode
        return controller.present(detection, visualStyle: settings.islandVisualStyle, at: point) != nil
    }
}
