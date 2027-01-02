import AppKit
import SwiftUI
import ZislaCore
import ZislaKit

enum GlidePickerOverlayLayout {
    static let showsTargetBadge = false
    static let usesFlowingHighlight = true
    static let usesActiveGlassPanel = true
    static let usesClearLiquidGlassHint = true
    static let highlightPreset: LiquidMetalRimPreset = .emerald
    static let highlightFillOpacity: Double = 0.08
    static let highlightLineWidth: CGFloat = 1.4

    static func hintUsesDarkText(
        for visualStyle: IslandVisualStyle = .transparent,
        surfaceTone: IslandSurfaceTone
    ) -> Bool {
        visualStyle == .transparent && surfaceTone == .day
    }

    static func clampedHintOrigin(
        cursorTopLeft: CGPoint,
        pillSize: CGSize,
        viewportSize: CGSize,
        inset: CGFloat = 12,
        verticalOffset: CGFloat = 24
    ) -> CGPoint {
        let maxX = max(inset, viewportSize.width - pillSize.width - inset)
        let maxY = max(inset, viewportSize.height - pillSize.height - inset)
        let x = min(max(cursorTopLeft.x - pillSize.width / 2, inset), maxX)
        let y = min(max(cursorTopLeft.y + verticalOffset, inset), maxY)
        return CGPoint(x: x, y: y)
    }
}

struct GlideSelection: Equatable, Sendable {
    let display: CGDirectDisplayID
    let normalizedRect: CGRect
    let label: String
    let targetWindow: GlideWindow?
    let clickPoint: CGPoint?

    init(
        display: CGDirectDisplayID,
        normalizedRect: CGRect,
        label: String,
        targetWindow: GlideWindow? = nil,
        clickLocation: CGPoint? = nil
    ) {
        self.display = display
        self.normalizedRect = normalizedRect
        self.label = label
        self.targetWindow = targetWindow
        // AX can report the entire window for a canvas. Keep the actual pick, not the center of that window.
        if let bounds = targetWindow?.bounds, let clickLocation, bounds.contains(clickLocation) {
            clickPoint = CGPoint(
                x: min(999, (clickLocation.x - bounds.minX) / bounds.width * 1000),
                y: min(999, (clickLocation.y - bounds.minY) / bounds.height * 1000)
            )
        } else {
            clickPoint = nil
        }
    }

    var chipTitle: String {
        let trimmed = label.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? AppLocalization.text("屏幕区域") : trimmed
    }

    var targetRect: CGRect {
        promptRect
    }

    var promptContext: String {
        let rect = promptRect
        let minX = Int(rect.minX.rounded())
        let minY = Int(rect.minY.rounded())
        let maxX = Int(rect.maxX.rounded())
        let maxY = Int(rect.maxY.rounded())
        let trimmed = label.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            return "Selected screen region at normalized rect (\(minX),\(minY))-(\(maxX),\(maxY))."
        }
        return "Selected target \"\(trimmed.prefix(120))\" at normalized rect (\(minX),\(minY))-(\(maxX),\(maxY))."
    }

    private var promptRect: CGRect {
        guard let targetWindow else { return normalizedRect }
        return Self.normalizedTargetRect(
            normalizedRect, displayBounds: CGDisplayBounds(display), targetBounds: targetWindow.bounds
        )
    }

    static func normalizedTargetRect(
        _ selection: CGRect,
        displayBounds: CGRect,
        targetBounds: CGRect
    ) -> CGRect {
        guard displayBounds.width > 0, displayBounds.height > 0 else { return .zero }
        let screenRect = CGRect(
            x: displayBounds.minX + selection.minX / 999 * displayBounds.width,
            y: displayBounds.minY + selection.minY / 999 * displayBounds.height,
            width: selection.width / 999 * displayBounds.width,
            height: selection.height / 999 * displayBounds.height
        )
        return normalizedRect(from: screenRect, in: targetBounds)
    }

    static func normalizedRect(from quartzRect: CGRect, in displayBounds: CGRect) -> CGRect {
        guard displayBounds.width > 0, displayBounds.height > 0 else { return .zero }
        let clamped = quartzRect.intersection(displayBounds)
        guard !clamped.isNull, !clamped.isEmpty else { return .zero }
        let x = ((clamped.minX - displayBounds.minX) / displayBounds.width * 999).clamped(to: 0...999)
        let y = ((clamped.minY - displayBounds.minY) / displayBounds.height * 999).clamped(to: 0...999)
        let maxX = ((clamped.maxX - displayBounds.minX) / displayBounds.width * 999).clamped(to: x...999)
        let maxY = ((clamped.maxY - displayBounds.minY) / displayBounds.height * 999).clamped(to: y...999)
        return CGRect(x: x, y: y, width: max(1, maxX - x), height: max(1, maxY - y))
    }
}

private extension CGFloat {
    func clamped(to range: ClosedRange<CGFloat>) -> CGFloat {
        Swift.min(Swift.max(self, range.lowerBound), range.upperBound)
    }
}

struct GlidePickerHoverTarget: Sendable {
    let rect: CGRect
    let label: String
    let targetWindow: GlideWindow
}

final class GlidePickerHoverCoalescer<Target: Sendable>: @unchecked Sendable {
    private let queue: DispatchQueue
    private let lock = NSLock()
    private var pendingPoint: CGPoint?
    private var isDraining = false
    private var generation: UInt64 = 0
    private let resolve: @Sendable (CGPoint) -> Target?
    private let deliver: @Sendable (Target?, UInt64) -> Void

    init(
        queue: DispatchQueue = DispatchQueue(label: "\(GlidePlugin.id).picker.hover", qos: .userInteractive),
        resolve: @escaping @Sendable (CGPoint) -> Target?,
        deliver: @escaping @Sendable (Target?, UInt64) -> Void
    ) {
        self.queue = queue
        self.resolve = resolve
        self.deliver = deliver
    }

    func submit(_ point: CGPoint) {
        let shouldStart = lock.withLock {
            generation &+= 1
            pendingPoint = point
            guard !isDraining else { return false }
            isDraining = true
            return true
        }
        guard shouldStart else { return }
        queue.async { [weak self] in
            self?.drain()
        }
    }

    func cancel() {
        lock.withLock {
            generation &+= 1
            pendingPoint = nil
        }
    }

    func isCurrent(_ candidate: UInt64) -> Bool {
        lock.withLock { candidate == generation }
    }

    private func drain() {
        while true {
            let next: (point: CGPoint, generation: UInt64)? = lock.withLock {
                guard let point = pendingPoint else {
                    isDraining = false
                    return nil
                }
                pendingPoint = nil
                return (point, generation)
            }
            guard let next else { return }
            let result = resolve(next.point)
            guard isCurrent(next.generation) else { continue }
            deliver(result, next.generation)
        }
    }
}

@MainActor
final class GlidePicker {
    private var panels: [IslandPanel] = []
    private var keyMonitor: Any?
    private var globalKeyMonitor: Any?
    private var didPushCursor = false
    private var popCursor: () -> Void = { NSCursor.pop() }
    private var onComplete: ((GlideSelection?) -> Void)?

    var hasKeyMonitors: Bool { keyMonitor != nil || globalKeyMonitor != nil }

    nonisolated static func isCancelKeyCode(_ keyCode: UInt16) -> Bool {
        keyCode == 53
    }

    nonisolated static func directLabel(
        role: String?,
        subrole: String?,
        readAttribute: (String) -> String?
    ) -> String? {
        let attributes: [String]
        if role == "AXSecureTextField" || subrole == kAXSecureTextFieldSubrole {
            attributes = [kAXTitleAttribute, kAXDescriptionAttribute]
        } else if let role, [kAXTextFieldRole, kAXTextAreaRole, kAXComboBoxRole, "AXSearchField"].contains(role) {
            attributes = [kAXTitleAttribute, kAXDescriptionAttribute, "AXPlaceholderValue"]
        } else {
            attributes = [kAXTitleAttribute, kAXDescriptionAttribute, kAXValueAttribute]
        }
        for attribute in attributes {
            if let value = readAttribute(attribute),
               !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return value
            }
        }
        return nil
    }

    var isActive: Bool { !panels.isEmpty }

    func begin(
        visualStyle: IslandVisualStyle = .frosted,
        surfaceTone: IslandSurfaceTone = .night,
        screens: [NSScreen] = NSScreen.screens,
        displayID: (NSScreen) -> CGDirectDisplayID? = { ScreenshotCaptureService.displayID(for: $0) },
        pushCursor: () -> Void = { NSCursor.crosshair.push() },
        popCursor: @escaping () -> Void = { NSCursor.pop() },
        onComplete: @escaping (GlideSelection?) -> Void
    ) {
        cancel(notify: false)
        self.onComplete = onComplete
        let hint = AppLocalization.text("悬停在任意内容上，点击即可选择")
        for screen in screens {
            guard let display = displayID(screen) else { continue }
            let view = GlidePickerView(
                frame: CGRect(origin: .zero, size: screen.frame.size),
                screenFrame: screen.frame,
                display: display,
                hint: hint,
                visualStyle: visualStyle,
                surfaceTone: surfaceTone,
                onPick: { [weak self] selection in
                    self?.finish(selection)
                },
                onCancel: { [weak self] in
                    self?.cancel(notify: true)
                }
            )
            let panel = IslandPanel(contentView: view, frame: screen.frame)
            panel.allowsKeyWindow = false
            panel.isDynamicIsland = false
            panel.appearance = NSAppearance(named: (visualStyle == .transparent && surfaceTone == .day) ? .aqua : .darkAqua)
            panel.keepsNativeGlassActive = (visualStyle == .transparent)
            panel.level = .screenSaver
            panel.ignoresMouseEvents = false
            panel.acceptsMouseMovedEvents = true
            panel.hidesOnDeactivate = false
            panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .ignoresCycle]
            panel.setFrame(screen.frame, display: true)
            panel.orderFrontRegardless()
            panels.append(panel)
        }
        guard !panels.isEmpty else {
            self.onComplete = nil
            onComplete(nil)
            return
        }
        self.popCursor = popCursor
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if Self.isCancelKeyCode(event.keyCode) {
                self?.cancel(notify: true)
                return nil
            }
            return event
        }
        // The picker overlay is non-activating, so Escape can arrive while another app remains active.
        globalKeyMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if Self.isCancelKeyCode(event.keyCode) {
                Task { @MainActor [weak self] in
                    self?.cancel(notify: true)
                }
            }
        }
        pushCursor()
        didPushCursor = true
    }

    func cancel(notify: Bool = true) {
        let handler = notify ? onComplete : nil
        tearDown()
        handler?(nil)
    }

    private func finish(_ selection: GlideSelection) {
        let handler = onComplete
        tearDown()
        handler?(selection)
    }

    private func tearDown() {
        onComplete = nil
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
            self.keyMonitor = nil
        }
        if let globalKeyMonitor {
            NSEvent.removeMonitor(globalKeyMonitor)
            self.globalKeyMonitor = nil
        }
        if didPushCursor {
            didPushCursor = false
            popCursor()
        }
        for panel in panels {
            (panel.contentView as? GlidePickerView)?.cancelHover()
            panel.orderOut(nil)
            panel.close()
        }
        panels.removeAll()
    }

    private static var primaryScreenHeight: CGFloat {
        CGDisplayBounds(CGMainDisplayID()).height
    }

    fileprivate static func quartzPoint(from appKitPoint: CGPoint) -> CGPoint {
        CGPoint(x: appKitPoint.x, y: primaryScreenHeight - appKitPoint.y)
    }

    fileprivate static func appKitRect(from quartzRect: CGRect) -> CGRect {
        CGRect(
            x: quartzRect.minX,
            y: primaryScreenHeight - quartzRect.maxY,
            width: quartzRect.width,
            height: quartzRect.height
        )
    }

    fileprivate static func quartzRect(from appKitRect: CGRect) -> CGRect {
        CGRect(
            x: appKitRect.minX,
            y: primaryScreenHeight - appKitRect.maxY,
            width: appKitRect.width,
            height: appKitRect.height
        )
    }

    nonisolated static func resolveHoverLabel<Node>(
        element: Node,
        fallback: String,
        deadline: ContinuousClock.Instant,
        now: () -> ContinuousClock.Instant = { .now },
        directLabelOf: (Node) -> String?,
        descendantTextOf: (Node) -> String,
        parentOf: (Node) -> Node?,
        ownLabelOf: (Node) -> String?
    ) -> String {
        guard now() < deadline else { return fallback }
        if let direct = directLabelOf(element),
           !direct.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return direct
        }
        guard now() < deadline else { return fallback }
        let descendant = descendantTextOf(element).trimmingCharacters(in: .whitespacesAndNewlines)
        if !descendant.isEmpty {
            return descendant
        }
        var current: Node? = element
        for _ in 0..<3 {
            guard now() < deadline, let next = current.flatMap(parentOf) else { break }
            current = next
            guard now() < deadline else { break }
            if let own = ownLabelOf(next),
               !own.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return own
            }
        }
        return fallback
    }

    nonisolated fileprivate static func hitTarget(
        at quartzPoint: CGPoint,
        display: CGDirectDisplayID
    ) -> GlidePickerHoverTarget? {
        let ownPID = getpid()
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let list = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else {
            return nil
        }
        guard let window = list.first(where: { info in
                  guard let pid = info[kCGWindowOwnerPID as String] as? pid_t, pid != ownPID,
                        let layer = info[kCGWindowLayer as String] as? Int, layer == 0,
                        let alpha = info[kCGWindowAlpha as String] as? Double, alpha > 0,
                        let raw = info[kCGWindowBounds as String] as? [String: Any],
                        let bounds = CGRect(dictionaryRepresentation: raw as CFDictionary) else { return false }
                  return bounds.contains(quartzPoint)
              }),
              let pid = window[kCGWindowOwnerPID as String] as? pid_t,
              let windowNumber = (window[kCGWindowNumber as String] as? NSNumber).map({ CGWindowID($0.uint32Value) }),
              let rawBounds = window[kCGWindowBounds as String] as? [String: Any],
              let windowBounds = CGRect(dictionaryRepresentation: rawBounds as CFDictionary)
        else { return nil }
        let targetWindow = GlideWindow(pid: pid, id: windowNumber, bounds: windowBounds)

        let ownerName = (window[kCGWindowOwnerName as String] as? String) ?? ""
        let appElement = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(appElement, 0.08)
        var hit: AXUIElement?
        if AXUIElementCopyElementAtPosition(appElement, Float(quartzPoint.x), Float(quartzPoint.y), &hit) == .success,
           let element = hit {
            AXUIElementSetMessagingTimeout(element, 0.08)
            if let rect = elementRect(element),
               rect.width >= 6, rect.height >= 6 {
                let deadline = ContinuousClock.now + .milliseconds(80)
                let resolvedLabel = resolveHoverLabel(
                    element: element,
                    fallback: ownerName,
                    deadline: deadline,
                    directLabelOf: { node in
                        Self.directLabel(
                            role: stringAttribute(kAXRoleAttribute, of: node),
                            subrole: stringAttribute(kAXSubroleAttribute, of: node)
                        ) { stringAttribute($0, of: node) }
                    },
                    descendantTextOf: { GlideAccessibility.descendantText(of: $0) },
                    parentOf: { GlideAccessibility.elementAttribute(kAXParentAttribute, of: $0) },
                    ownLabelOf: { node in
                        [kAXTitleAttribute, kAXDescriptionAttribute]
                            .compactMap { stringAttribute($0, of: node) }
                            .first { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
                    }
                )
                return GlidePickerHoverTarget(rect: rect, label: resolvedLabel, targetWindow: targetWindow)
            }
        }
        return GlidePickerHoverTarget(rect: windowBounds, label: ownerName, targetWindow: targetWindow)
    }

    nonisolated private static func stringAttribute(_ name: String, of element: AXUIElement) -> String? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
        return value as? String
    }

    nonisolated private static func elementRect(_ element: AXUIElement) -> CGRect? {
        var posRef: CFTypeRef?
        var sizeRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXPositionAttribute as CFString, &posRef) == .success,
              AXUIElementCopyAttributeValue(element, kAXSizeAttribute as CFString, &sizeRef) == .success,
              let posValue = posRef, CFGetTypeID(posValue) == AXValueGetTypeID(),
              let sizeValue = sizeRef, CFGetTypeID(sizeValue) == AXValueGetTypeID()
        else { return nil }
        var origin = CGPoint.zero
        var size = CGSize.zero
        guard AXValueGetValue(unsafeDowncast(posValue, to: AXValue.self), .cgPoint, &origin),
              AXValueGetValue(unsafeDowncast(sizeValue, to: AXValue.self), .cgSize, &size)
        else { return nil }
        return CGRect(origin: origin, size: size)
    }
}

@MainActor
private final class GlidePickerOverlayState: ObservableObject {
    @Published var highlightRect: CGRect?
    @Published var cursorTopLeft: CGPoint?
    @Published var visualStyle: IslandVisualStyle
    @Published var surfaceTone: IslandSurfaceTone

    init(visualStyle: IslandVisualStyle, surfaceTone: IslandSurfaceTone) {
        self.visualStyle = visualStyle
        self.surfaceTone = surfaceTone
    }
}

private final class GlidePickerPassThroughHostingView<Content: View>: NSHostingView<Content> {
    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }
}

private struct GlidePickerOverlayView: View {
    @ObservedObject var state: GlidePickerOverlayState
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    let hint: String
    let hintSize: CGSize

    var body: some View {
        let darkText = !reduceTransparency && GlidePickerOverlayLayout.hintUsesDarkText(
            for: state.visualStyle,
            surfaceTone: state.surfaceTone
        )
        let highlightShape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        GeometryReader { proxy in
            ZStack(alignment: .topLeading) {
                Color.black.opacity(0.005)

                if let rect = state.highlightRect, !rect.isNull, !rect.isEmpty {
                    highlightShape
                        .fill(Color(red: 0.32, green: 0.90, blue: 0.72).opacity(GlidePickerOverlayLayout.highlightFillOpacity))
                        .overlay {
                            LiquidMetalPerimeterGlow(
                                shape: highlightShape,
                                preset: GlidePickerOverlayLayout.highlightPreset,
                                lineWidth: GlidePickerOverlayLayout.highlightLineWidth,
                                glowWidth: 2.6,
                                glowRadius: 1.8,
                                glowOpacity: 0.30,
                                ringOpacity: 0.84,
                                innerHighlight: false,
                                isAnimated: true
                            )
                        }
                        .frame(width: rect.width, height: rect.height)
                        .position(x: rect.midX, y: rect.midY)
                }

                if let cursor = state.cursorTopLeft {
                    let origin = GlidePickerOverlayLayout.clampedHintOrigin(
                        cursorTopLeft: cursor,
                        pillSize: hintSize,
                        viewportSize: proxy.size
                    )
                    Text(verbatim: hint)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(darkText ? Color.black.opacity(0.86) : Color.white.opacity(0.94))
                        .frame(width: hintSize.width, height: hintSize.height)
                        .background {
                            if !reduceTransparency, state.visualStyle == .transparent, #available(macOS 26.0, *) {
                                LiquidGlassPaneBackground(
                                    cornerRadius: hintSize.height / 2,
                                    appearance: state.surfaceTone == .day ? .aqua : .darkAqua
                                )
                            } else {
                                StandaloneExpandedIslandBackground(
                                    visualStyle: state.visualStyle,
                                    surfaceTone: state.surfaceTone,
                                    cornerRadius: hintSize.height / 2
                                )
                            }
                        }
                        .position(x: origin.x + hintSize.width / 2, y: origin.y + hintSize.height / 2)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .environment(\.colorScheme, state.surfaceTone == .day && state.visualStyle == .transparent ? .light : .dark)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private final class GlidePickerView: NSView {
    private let screenFrame: CGRect
    private let display: CGDirectDisplayID
    private let hint: String
    private let onPick: (GlideSelection) -> Void
    private let onCancel: () -> Void
    private let overlayState: GlidePickerOverlayState
    private let overlayHost: GlidePickerPassThroughHostingView<GlidePickerOverlayView>

    private var hovered: GlidePickerHoverTarget?
    private var cursorLocation: CGPoint?
    private var dragOrigin: CGPoint?
    private var dragCurrent: CGPoint?
    private var tracking: NSTrackingArea?
    private lazy var hoverCoalescer: GlidePickerHoverCoalescer<GlidePickerHoverTarget> = {
        let display = self.display
        return GlidePickerHoverCoalescer(
            resolve: { point in
                GlidePicker.hitTarget(at: point, display: display)
            },
            deliver: { [weak self] target, generation in
                DispatchQueue.main.async {
                    guard let self, self.hoverCoalescer.isCurrent(generation) else { return }
                    self.hovered = target
                    self.syncOverlay()
                }
            }
        )
    }()

    init(
        frame: CGRect,
        screenFrame: CGRect,
        display: CGDirectDisplayID,
        hint: String,
        visualStyle: IslandVisualStyle,
        surfaceTone: IslandSurfaceTone,
        onPick: @escaping (GlideSelection) -> Void,
        onCancel: @escaping () -> Void
    ) {
        self.screenFrame = screenFrame
        self.display = display
        self.hint = hint
        self.onPick = onPick
        self.onCancel = onCancel
        let state = GlidePickerOverlayState(visualStyle: visualStyle, surfaceTone: surfaceTone)
        self.overlayState = state
        let textSize = (hint as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: 12, weight: .semibold)])
        let pillSize = CGSize(width: ceil(textSize.width) + 22, height: ceil(textSize.height) + 10)
        let host = GlidePickerPassThroughHostingView(
            rootView: GlidePickerOverlayView(state: state, hint: hint, hintSize: pillSize)
        )
        host.sizingOptions = []
        host.frame = CGRect(origin: .zero, size: frame.size)
        host.autoresizingMask = [.width, .height]
        self.overlayHost = host
        super.init(frame: frame)
        wantsLayer = true
        addSubview(host)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.activeAlways, .mouseMoved, .mouseEnteredAndExited],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        tracking = area
    }

    private func syncOverlay() {
        var highlightRect: CGRect?
        if let start = dragOrigin, let current = dragCurrent, hypot(current.x - start.x, current.y - start.y) >= 8 {
            highlightRect = CGRect(x: start.x, y: start.y, width: current.x - start.x, height: current.y - start.y).standardized
        } else if let hovered {
            let appKit = GlidePicker.appKitRect(from: hovered.rect)
            highlightRect = appKit.offsetBy(dx: -screenFrame.minX, dy: -screenFrame.minY).intersection(bounds)
        }
        if let rect = highlightRect, !rect.isNull, !rect.isEmpty {
            overlayState.highlightRect = CGRect(
                x: rect.minX,
                y: bounds.height - rect.maxY,
                width: rect.width,
                height: rect.height
            )
        } else {
            overlayState.highlightRect = nil
        }
        overlayState.cursorTopLeft = cursorLocation.map { CGPoint(x: $0.x, y: bounds.height - $0.y) }
    }

    func cancelHover() {
        hoverCoalescer.cancel()
        cursorLocation = nil
        hovered = nil
        syncOverlay()
    }

    override func mouseMoved(with event: NSEvent) {
        let local = convert(event.locationInWindow, from: nil)
        cursorLocation = local
        let screenPoint = CGPoint(x: screenFrame.minX + local.x, y: screenFrame.minY + local.y)
        let quartz = GlidePicker.quartzPoint(from: screenPoint)
        syncOverlay()
        hoverCoalescer.submit(quartz)
    }

    override func mouseExited(with event: NSEvent) {
        hoverCoalescer.cancel()
        cursorLocation = nil
        if dragOrigin == nil { hovered = nil }
        syncOverlay()
    }

    override func mouseDown(with event: NSEvent) {
        let local = convert(event.locationInWindow, from: nil)
        dragOrigin = local
        dragCurrent = local
        cursorLocation = local
        syncOverlay()
    }

    override func mouseDragged(with event: NSEvent) {
        let local = convert(event.locationInWindow, from: nil)
        dragCurrent = local
        cursorLocation = local
        syncOverlay()
    }

    override func mouseUp(with event: NSEvent) {
        let end = convert(event.locationInWindow, from: nil)
        defer {
            dragOrigin = nil
            dragCurrent = nil
        }
        let displayBounds = CGDisplayBounds(display)
        if let start = dragOrigin, hypot(end.x - start.x, end.y - start.y) >= 8 {
            let localRect = CGRect(x: start.x, y: start.y, width: end.x - start.x, height: end.y - start.y).standardized
            let appKitRect = localRect.offsetBy(dx: screenFrame.minX, dy: screenFrame.minY)
            let quartzRect = GlidePicker.quartzRect(from: appKitRect)
            let normalized = GlideSelection.normalizedRect(from: quartzRect, in: displayBounds)
            guard !normalized.isEmpty else { onCancel(); return }
            let center = CGPoint(x: quartzRect.midX, y: quartzRect.midY)
            let targetWindow = GlidePicker.hitTarget(at: center, display: display)?.targetWindow
            let label: String
            if let window = targetWindow,
               let appName = NSRunningApplication(processIdentifier: window.pid)?.localizedName?
                   .trimmingCharacters(in: .whitespacesAndNewlines),
               !appName.isEmpty {
                label = "\(appName) · \(AppLocalization.text("屏幕区域"))"
            } else {
                label = ""
            }
            onPick(GlideSelection(display: display, normalizedRect: normalized, label: label, targetWindow: targetWindow, clickLocation: center))
            return
        }
        let screenPoint = CGPoint(x: screenFrame.minX + end.x, y: screenFrame.minY + end.y)
        let target = hovered ?? GlidePicker.hitTarget(at: GlidePicker.quartzPoint(from: screenPoint), display: display)
        guard let target else { onCancel(); return }
        let normalized = GlideSelection.normalizedRect(from: target.rect, in: displayBounds)
        guard !normalized.isEmpty else { onCancel(); return }
        onPick(GlideSelection(
            display: display, normalizedRect: normalized, label: target.label, targetWindow: target.targetWindow,
            clickLocation: GlidePicker.quartzPoint(from: screenPoint)
        ))
    }

    override func rightMouseDown(with event: NSEvent) {
        onCancel()
    }
}
