import AppKit
@preconcurrency import ApplicationServices
import Combine
import Foundation
import QuartzCore

public enum KeyboardCleaningStartResult: Equatable, Sendable {
    case started
    case alreadyActive
    case accessibilityPermissionRequired
    case registrationFailed
}

/// Screen cleaning uses a full-screen black overlay; keyboard cleaning swallows key events via a global event tap after accessibility authorization.
@MainActor
public final class ScreenCleaningController: ObservableObject {
    @Published public private(set) var isScreenCleaning = false
    @Published public private(set) var isKeyboardCleaning = false

    public var onCleaningDidEnd: (() -> Void)?

    private var overlayWindows: [NSWindow] = []
    private var dismissingWindows: [NSWindow] = []
    private var lastRevealOrigin: CGPoint?
    private var dismissGeneration = 0
    private var keyboardEventTap: CFMachPort?
    private var keyboardEventTapRunLoopSource: CFRunLoopSource?
    private var screenChangeObserver: NSObjectProtocol?
    private var savedPresentationOptions: NSApplication.PresentationOptions?

    public init() {}

    public static var hasAccessibilityAccess: Bool {
        AXIsProcessTrusted()
    }

    @discardableResult
    public static func requestAccessibilityAccess() -> Bool {
        let authorizationHost = WindowPlacement.authorizationPromptHost()
        defer {
            authorizationHost?.orderOut(nil)
            authorizationHost?.close()
        }
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        return AXIsProcessTrustedWithOptions(options)
    }

    private static let systemDefinedEventTypeRawValue: UInt32 =
        UInt32(NSEvent.EventType.systemDefined.rawValue)
    private nonisolated static let auxiliaryControlSubtypeRawValue: Int16 = 8

    static let keyboardCleaningEventMask: CGEventMask = [
        CGEventType.keyDown.rawValue,
        CGEventType.keyUp.rawValue,
        CGEventType.flagsChanged.rawValue,
        // CoreGraphics omits the system-defined case from its Swift API, although event taps
        // still deliver it for hardware function/media keys.
        systemDefinedEventTypeRawValue,
    ].reduce(CGEventMask(0)) {
        $0 | (CGEventMask(1) << $1)
    }

    isolated deinit {
        for window in overlayWindows + dismissingWindows {
            (window.contentView as? CleaningOverlayRootView)?.finishReveal()
            window.orderOut(nil)
        }
        removeKeyboardEventTap()
        if let screenChangeObserver {
            NotificationCenter.default.removeObserver(screenChangeObserver)
        }
    }

    public func startScreenCleaning(from point: CGPoint? = nil) {
        guard !isScreenCleaning else { return }
        tearDownDismissingOverlays()
        endKeyboardCleaning(notify: false)
        lastRevealOrigin = point
        presentBlackOverlays(from: point)
        isScreenCleaning = true
    }

    public func endScreenCleaning(from point: CGPoint? = nil) {
        endScreenCleaning(from: point, notify: true)
    }

    private func endScreenCleaning(from point: CGPoint? = nil, notify: Bool) {
        guard isScreenCleaning else { return }
        let dismissOrigin = point ?? lastRevealOrigin
        lastRevealOrigin = nil
        isScreenCleaning = false
        if let dismissOrigin, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion, !overlayWindows.isEmpty {
            animateDismissOverlays(to: dismissOrigin)
        } else {
            tearDownOverlays()
        }
        if notify { onCleaningDidEnd?() }
    }

    @discardableResult
    public func startKeyboardCleaning() -> KeyboardCleaningStartResult {
        guard !isKeyboardCleaning else { return .alreadyActive }
        endScreenCleaning(notify: false)
        let result = Self.keyboardCleaningStartResult(
            eventTapInstalled: installKeyboardEventTap(),
            hasAccessibilityAccess: Self.hasAccessibilityAccess
        )
        guard result == .started else { return result }
        isKeyboardCleaning = true
        return .started
    }

    static func keyboardCleaningStartResult(
        eventTapInstalled: Bool,
        hasAccessibilityAccess: @autoclosure () -> Bool
    ) -> KeyboardCleaningStartResult {
        guard eventTapInstalled else {
            return hasAccessibilityAccess() ? .registrationFailed : .accessibilityPermissionRequired
        }
        return .started
    }

    static func overlayWindowIndicesToUpdate(
        existingCount: Int,
        screenCount: Int
    ) -> Range<Int> {
        0..<min(existingCount, screenCount)
    }

    public func endKeyboardCleaning() {
        endKeyboardCleaning(notify: true)
    }

    private func endKeyboardCleaning(notify: Bool) {
        guard isKeyboardCleaning else { return }
        removeKeyboardEventTap()
        isKeyboardCleaning = false
        if notify { onCleaningDidEnd?() }
    }

    public func stopAll() {
        endScreenCleaning()
        endKeyboardCleaning()
    }

    private func presentBlackOverlays(from point: CGPoint?) {
        if savedPresentationOptions == nil {
            // Hide the Dock so it doesn't float above the overlay when the cursor moves to the bottom.
            savedPresentationOptions = NSApp.presentationOptions
            NSApp.presentationOptions.insert(.hideDock)
        }

        updateOverlayWindows(for: NSScreen.screens, revealFrom: point)
        overlayWindows.first?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        startObservingScreenChanges()
    }

    private func startObservingScreenChanges() {
        if screenChangeObserver == nil {
            screenChangeObserver = NotificationCenter.default.addObserver(
                forName: NSApplication.didChangeScreenParametersNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.handleScreenChange()
                }
            }
        }
    }

    private func handleScreenChange() {
        guard isScreenCleaning else { return }
        updateOverlayWindows(for: NSScreen.screens)
    }

    private func updateOverlayWindows(for screens: [NSScreen], revealFrom point: CGPoint? = nil) {
        for index in Self.overlayWindowIndicesToUpdate(
            existingCount: overlayWindows.count,
            screenCount: screens.count
        ) {
            let window = overlayWindows[index]
            (window.contentView as? CleaningOverlayRootView)?.finishReveal()
            window.setFrame(screens[index].frame, display: true)
            window.orderFrontRegardless()
        }

        while overlayWindows.count > screens.count {
            let window = overlayWindows.removeLast()
            (window.contentView as? CleaningOverlayRootView)?.finishReveal()
            window.orderOut(nil)
            window.contentView = nil
        }

        while overlayWindows.count < screens.count {
            let index = overlayWindows.count
            let window = makeOverlayWindow(for: screens[index], revealFrom: point)
            overlayWindows.append(window)
            window.orderFrontRegardless()
        }
    }

    private func makeOverlayWindow(for screen: NSScreen, revealFrom point: CGPoint?) -> NSWindow {
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let animatesReveal = point != nil && !reduceMotion
        let window = CleaningOverlayWindow(
            contentRect: screen.frame,
            styleMask: .borderless,
            backing: .buffered,
            defer: false,
            screen: screen
        )
        window.isReleasedWhenClosed = false
        window.level = .screenSaver
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        // A nonzero backing alpha keeps unrevealed pixels in the window server's hit region.
        window.backgroundColor = animatesReveal ? NSColor.black.withAlphaComponent(0.01) : .black
        window.isOpaque = !animatesReveal
        window.hasShadow = false
        window.ignoresMouseEvents = false
        window.acceptsMouseMovedEvents = false

        let root = CleaningOverlayRootView(
            showsEndControl: true,
            onClickToDismiss: { [weak self] in
                self?.endScreenCleaning(from: NSEvent.mouseLocation)
            }
        )
        window.contentView = root
        window.setFrame(screen.frame, display: true)
        root.startReveal(
            from: point.map { ScreenCleaningRevealGeometry.localOrigin(from: $0, screenFrame: screen.frame) },
            reduceMotion: reduceMotion
        )
        return window
    }

    private func animateDismissOverlays(to point: CGPoint) {
        tearDownDismissingOverlays()
        dismissGeneration += 1
        let generation = dismissGeneration
        let windows = overlayWindows
        overlayWindows.removeAll()
        dismissingWindows = windows
        removeScreenChangeObserver()
        restorePresentationOptions()

        var remaining = windows.count
        for window in windows {
            window.ignoresMouseEvents = true
            window.isOpaque = false
            window.backgroundColor = .clear
            let localPoint = ScreenCleaningRevealGeometry.localOrigin(from: point, screenFrame: window.frame)
            if let root = window.contentView as? CleaningOverlayRootView {
                root.startDismiss(to: localPoint, reduceMotion: false) { [weak self] in
                    guard let self, self.dismissGeneration == generation else { return }
                    remaining -= 1
                    if remaining <= 0 {
                        self.tearDownDismissingOverlays()
                    }
                }
            } else {
                remaining -= 1
            }
        }
        if remaining <= 0 {
            tearDownDismissingOverlays()
        }
    }

    private func tearDownDismissingOverlays() {
        dismissGeneration += 1
        for window in dismissingWindows {
            (window.contentView as? CleaningOverlayRootView)?.finishReveal()
            window.orderOut(nil)
            window.contentView = nil
        }
        dismissingWindows.removeAll()
    }

    private func tearDownOverlays() {
        tearDownDismissingOverlays()
        for window in overlayWindows {
            (window.contentView as? CleaningOverlayRootView)?.finishReveal()
            window.orderOut(nil)
            window.contentView = nil
        }
        overlayWindows.removeAll()
        removeScreenChangeObserver()
        restorePresentationOptions()
    }

    private func restorePresentationOptions() {
        if let savedPresentationOptions {
            NSApp.presentationOptions = savedPresentationOptions
            self.savedPresentationOptions = nil
        }
    }

    private func removeScreenChangeObserver() {
        if let screenChangeObserver {
            NotificationCenter.default.removeObserver(screenChangeObserver)
            self.screenChangeObserver = nil
        }
    }

    private func installKeyboardEventTap() -> Bool {
        removeKeyboardEventTap()
        let selfPointer = Unmanaged.passUnretained(self).toOpaque()
        guard let eventTap = CGEvent.tapCreate(
            tap: .cghidEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: Self.keyboardCleaningEventMask,
            callback: keyboardCleaningEventTapCallback,
            userInfo: selfPointer
        ) else {
            return false
        }

        let runLoopSource = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, eventTap, 0)
        keyboardEventTap = eventTap
        keyboardEventTapRunLoopSource = runLoopSource
        CFRunLoopAddSource(CFRunLoopGetMain(), runLoopSource, .commonModes)
        CGEvent.tapEnable(tap: eventTap, enable: true)
        return true
    }

    private func removeKeyboardEventTap() {
        if let keyboardEventTapRunLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), keyboardEventTapRunLoopSource, .commonModes)
            self.keyboardEventTapRunLoopSource = nil
        }
        keyboardEventTap = nil
    }

    nonisolated static func shouldBlockSystemDefinedEvent(_ event: NSEvent) -> Bool {
        event.type == .systemDefined
            && event.subtype.rawValue == auxiliaryControlSubtypeRawValue
    }

    fileprivate func shouldPassKeyboardEventTap(
        type: CGEventType,
        blocksAuxiliaryControl: Bool
    ) -> Bool {
        let rawEventType = type.rawValue
        if rawEventType == CGEventType.tapDisabledByTimeout.rawValue
            || rawEventType == CGEventType.tapDisabledByUserInput.rawValue {
            if let keyboardEventTap {
                CGEvent.tapEnable(tap: keyboardEventTap, enable: true)
            }
            return true
        }

        if rawEventType == Self.systemDefinedEventTypeRawValue {
            return !blocksAuxiliaryControl
        }

        return false
    }
}

/// Borderless black overlay window that must become the key window to receive click-to-dismiss.
private final class CleaningOverlayWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

enum ScreenCleaningRevealGeometry {
    static func localOrigin(from point: CGPoint, screenFrame: CGRect) -> CGPoint {
        CGPoint(
            x: min(max(point.x - screenFrame.minX, 0), screenFrame.width),
            y: min(max(point.y - screenFrame.minY, 0), screenFrame.height)
        )
    }

    static func coveringRadius(from origin: CGPoint, size: CGSize) -> CGFloat {
        hypot(max(origin.x, size.width - origin.x), max(origin.y, size.height - origin.y)) + 1
    }
}

@MainActor
final class CleaningOverlayRootView: NSView {
    static let revealDuration: CFTimeInterval = 0.45
    static let dismissDuration: CFTimeInterval = 0.36
    let backdropView = CleaningBackdropView()
    private var exitControl: CleaningExitControl?
    private let onClickToDismiss: () -> Void
    private var animationToken = 0

    init(
        showsEndControl: Bool,
        onClickToDismiss: @escaping () -> Void
    ) {
        self.onClickToDismiss = onClickToDismiss
        super.init(frame: .zero)
        wantsLayer = true
        backdropView.wantsLayer = true
        backdropView.layer?.backgroundColor = NSColor.black.cgColor
        addSubview(backdropView)

        if showsEndControl {
            let button = CleaningExitControl(
                title: "退出清洁屏幕",
                onClick: onClickToDismiss
            )
            button.wantsLayer = true
            button.autoresizingMask = [
                .minXMargin,
                .maxXMargin,
                .minYMargin,
                .maxYMargin,
            ]
            button.frame = exitButtonFrame(in: bounds)
            exitControl = button
            addSubview(button)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layout() {
        super.layout()
        if backdropView.frame != bounds {
            finishReveal()
            backdropView.frame = bounds
        }
        for case let button as CleaningExitControl in subviews {
            button.frame = exitButtonFrame(in: bounds)
        }
    }

    func startReveal(from origin: CGPoint?, reduceMotion: Bool) {
        layout()
        finishReveal()
        exitControl?.layer?.opacity = 1
        guard let origin, !reduceMotion, let backdropLayer = backdropView.layer else { return }
        let radius = ScreenCleaningRevealGeometry.coveringRadius(from: origin, size: bounds.size)
        let mask = CAShapeLayer()
        mask.frame = backdropLayer.bounds
        mask.contentsScale = backdropLayer.contentsScale
        let finalPath = CGPath(ellipseIn: CGRect(x: origin.x - radius, y: origin.y - radius,
                                                 width: radius * 2, height: radius * 2), transform: nil)
        mask.path = finalPath
        backdropLayer.mask = mask
        let animation = CABasicAnimation(keyPath: "path")
        animation.fromValue = CGPath(ellipseIn: CGRect(x: origin.x - 0.01, y: origin.y - 0.01,
                                                       width: 0.02, height: 0.02), transform: nil)
        animation.toValue = finalPath
        animation.duration = Self.revealDuration
        animation.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        mask.add(animation, forKey: "screenCleaningReveal")
        if let exitLayer = exitControl?.layer {
            let fade = CABasicAnimation(keyPath: "opacity")
            fade.fromValue = Float(0)
            fade.toValue = Float(1)
            fade.duration = Self.revealDuration
            fade.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            exitLayer.add(fade, forKey: "screenCleaningExitFade")
        }
    }

    func startDismiss(to origin: CGPoint?, reduceMotion: Bool, completion: @escaping @MainActor () -> Void) {
        layout()
        animationToken += 1
        let token = animationToken
        guard let origin, !reduceMotion, let backdropLayer = backdropView.layer else {
            finishReveal()
            completion()
            return
        }
        let radius = ScreenCleaningRevealGeometry.coveringRadius(from: origin, size: bounds.size)
        let currentPresentationPath = (backdropLayer.mask as? CAShapeLayer)?.presentation()?.path
        let startPath = currentPresentationPath
            ?? CGPath(ellipseIn: CGRect(x: origin.x - radius, y: origin.y - radius,
                                        width: radius * 2, height: radius * 2), transform: nil)
        let collapsedPath = CGPath(ellipseIn: CGRect(x: origin.x - 0.01, y: origin.y - 0.01,
                                                     width: 0.02, height: 0.02), transform: nil)
        let currentExitOpacity = exitControl?.layer?.presentation()?.opacity ?? exitControl?.layer?.opacity ?? 1
        backdropLayer.mask?.removeAllAnimations()
        exitControl?.layer?.removeAnimation(forKey: "screenCleaningExitFade")
        exitControl?.layer?.removeAnimation(forKey: "screenCleaningExitDismissFade")

        let mask = CAShapeLayer()
        mask.frame = backdropLayer.bounds
        mask.contentsScale = backdropLayer.contentsScale
        mask.path = collapsedPath
        backdropLayer.mask = mask

        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self] in
            Task { @MainActor [weak self] in
                guard let self, self.animationToken == token else { return }
                completion()
            }
        }
        let shrink = CABasicAnimation(keyPath: "path")
        shrink.fromValue = startPath
        shrink.toValue = collapsedPath
        shrink.duration = Self.dismissDuration
        shrink.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        mask.add(shrink, forKey: "screenCleaningDismiss")

        if let exitLayer = exitControl?.layer {
            exitLayer.opacity = 0
            let fadeOut = CABasicAnimation(keyPath: "opacity")
            fadeOut.fromValue = currentExitOpacity
            fadeOut.toValue = Float(0)
            fadeOut.duration = min(Self.dismissDuration, 0.22)
            fadeOut.timingFunction = CAMediaTimingFunction(name: .easeOut)
            exitLayer.add(fadeOut, forKey: "screenCleaningExitDismissFade")
        }
        CATransaction.commit()
    }

    func finishReveal() {
        animationToken += 1
        backdropView.layer?.mask?.removeAllAnimations()
        backdropView.layer?.mask = nil
        exitControl?.layer?.removeAnimation(forKey: "screenCleaningExitFade")
        exitControl?.layer?.removeAnimation(forKey: "screenCleaningExitDismissFade")
    }

    private func exitButtonFrame(in bounds: CGRect) -> CGRect {
        let size = CGSize(width: 184, height: 52)
        return CGRect(
            x: floor(bounds.midX - size.width / 2),
            y: floor(bounds.midY - size.height / 2),
            width: size.width,
            height: size.height
        )
    }

    override func mouseDown(with event: NSEvent) {
        onClickToDismiss()
    }

    override var acceptsFirstResponder: Bool { true }
}

@MainActor
final class CleaningBackdropView: NSView {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

@MainActor
private final class CleaningExitControl: NSView {
    private let title: String
    private let onClick: () -> Void

    init(title: String, onClick: @escaping () -> Void) {
        self.title = title
        self.onClick = onClick
        super.init(frame: .zero)
        toolTip = title
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor(white: 0.28, alpha: 1).setFill()
        NSBezierPath(roundedRect: bounds, xRadius: 12, yRadius: 12).fill()

        let style = NSMutableParagraphStyle()
        style.alignment = .center
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 16, weight: .semibold),
            .foregroundColor: NSColor.white,
            .paragraphStyle: style,
        ]
        let textHeight = (title as NSString).size(withAttributes: attributes).height
        (title as NSString).draw(
            in: CGRect(x: 0, y: floor((bounds.height - textHeight) / 2), width: bounds.width, height: textHeight),
            withAttributes: attributes
        )
    }

    override func mouseDown(with event: NSEvent) {
        onClick()
    }
}

private func keyboardCleaningEventTapCallback(
    _ proxy: CGEventTapProxy,
    _ type: CGEventType,
    _ event: CGEvent,
    _ userData: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
    guard let userData else { return Unmanaged.passUnretained(event) }
    let controller = Unmanaged<ScreenCleaningController>.fromOpaque(userData).takeUnretainedValue()
    let blocksAuxiliaryControl = type.rawValue == UInt32(NSEvent.EventType.systemDefined.rawValue)
        && (NSEvent(cgEvent: event).map(ScreenCleaningController.shouldBlockSystemDefinedEvent) ?? false)
    let shouldPass = MainActor.assumeIsolated {
        controller.shouldPassKeyboardEventTap(
            type: type,
            blocksAuxiliaryControl: blocksAuxiliaryControl
        )
    }
    return shouldPass ? Unmanaged.passUnretained(event) : nil
}
