import AppKit
import SwiftUI
import ZislaCore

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

@MainActor
final class GlidePicker {
    private var panels: [NSPanel] = []
    private var keyMonitor: Any?
    private var onComplete: ((GlideSelection?) -> Void)?

    var isActive: Bool { !panels.isEmpty }

    func begin(onComplete: @escaping (GlideSelection?) -> Void) {
        cancel(notify: false)
        self.onComplete = onComplete
        let hint = AppLocalization.text("悬停在任意内容上，点击即可选择")
        for screen in NSScreen.screens {
            guard let display = ScreenshotCaptureService.displayID(for: screen) else { continue }
            let panel = NSPanel(
                contentRect: screen.frame,
                styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered,
                defer: false
            )
            panel.isReleasedWhenClosed = false
            panel.backgroundColor = .clear
            panel.isOpaque = false
            panel.hasShadow = false
            panel.level = .screenSaver
            panel.ignoresMouseEvents = false
            panel.acceptsMouseMovedEvents = true
            panel.hidesOnDeactivate = false
            panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .ignoresCycle]
            let view = GlidePickerView(
                frame: CGRect(origin: .zero, size: screen.frame.size),
                screenFrame: screen.frame,
                display: display,
                hint: hint,
                onPick: { [weak self] selection in
                    self?.finish(selection)
                },
                onCancel: { [weak self] in
                    self?.cancel(notify: true)
                }
            )
            panel.contentView = view
            panel.setFrame(screen.frame, display: true)
            panel.orderFrontRegardless()
            panels.append(panel)
        }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if event.keyCode == 53 {
                self?.cancel(notify: true)
                return nil
            }
            return event
        }
        NSCursor.crosshair.push()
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
        if !panels.isEmpty {
            NSCursor.pop()
        }
        for panel in panels {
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

    fileprivate static func hitTarget(
        at quartzPoint: CGPoint,
        display: CGDirectDisplayID
    ) -> (rect: CGRect, label: String, targetWindow: GlideWindow)? {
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
        var hit: AXUIElement?
        if AXUIElementCopyElementAtPosition(appElement, Float(quartzPoint.x), Float(quartzPoint.y), &hit) == .success,
           let element = hit,
           let rect = elementRect(element),
           rect.width >= 6, rect.height >= 6 {
            let label = [kAXTitleAttribute, kAXDescriptionAttribute]
                .compactMap { stringAttribute($0, of: element) }
                .first { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
                ?? ownerName
            return (rect, label, targetWindow)
        }
        return (windowBounds, ownerName, targetWindow)
    }

    private static func stringAttribute(_ name: String, of element: AXUIElement) -> String? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
        return value as? String
    }

    private static func elementRect(_ element: AXUIElement) -> CGRect? {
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

private final class GlidePickerView: NSView {
    private let screenFrame: CGRect
    private let display: CGDirectDisplayID
    private let hint: String
    private let onPick: (GlideSelection) -> Void
    private let onCancel: () -> Void

    private var hovered: (rect: CGRect, label: String, targetWindow: GlideWindow)?
    private var cursorLocation: CGPoint?
    private var dragOrigin: CGPoint?
    private var dragCurrent: CGPoint?
    private var tracking: NSTrackingArea?

    init(
        frame: CGRect,
        screenFrame: CGRect,
        display: CGDirectDisplayID,
        hint: String,
        onPick: @escaping (GlideSelection) -> Void,
        onCancel: @escaping () -> Void
    ) {
        self.screenFrame = screenFrame
        self.display = display
        self.hint = hint
        self.onPick = onPick
        self.onCancel = onCancel
        super.init(frame: frame)
        wantsLayer = true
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

    override func mouseMoved(with event: NSEvent) {
        let local = convert(event.locationInWindow, from: nil)
        cursorLocation = local
        let screenPoint = CGPoint(x: screenFrame.minX + local.x, y: screenFrame.minY + local.y)
        let quartz = GlidePicker.quartzPoint(from: screenPoint)
        hovered = GlidePicker.hitTarget(at: quartz, display: display)
        needsDisplay = true
    }

    override func mouseExited(with event: NSEvent) {
        cursorLocation = nil
        if dragOrigin == nil { hovered = nil }
        needsDisplay = true
    }

    override func mouseDown(with event: NSEvent) {
        let local = convert(event.locationInWindow, from: nil)
        dragOrigin = local
        dragCurrent = local
        cursorLocation = local
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        let local = convert(event.locationInWindow, from: nil)
        dragCurrent = local
        cursorLocation = local
        needsDisplay = true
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
            onPick(GlideSelection(display: display, normalizedRect: normalized, label: "", targetWindow: targetWindow, clickLocation: center))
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

    override func draw(_ dirtyRect: NSRect) {
        NSColor.black.withAlphaComponent(0.06).setFill()
        bounds.fill()

        var highlightRect: CGRect?
        var badgeText: String?
        if let start = dragOrigin, let current = dragCurrent, hypot(current.x - start.x, current.y - start.y) >= 8 {
            highlightRect = CGRect(x: start.x, y: start.y, width: current.x - start.x, height: current.y - start.y).standardized
        } else if let hovered {
            let appKit = GlidePicker.appKitRect(from: hovered.rect)
            highlightRect = appKit.offsetBy(dx: -screenFrame.minX, dy: -screenFrame.minY).intersection(bounds)
            let trimmed = hovered.label.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { badgeText = String(trimmed.prefix(40)) }
        }

        if let rect = highlightRect, !rect.isNull, !rect.isEmpty {
            let path = NSBezierPath(roundedRect: rect, xRadius: 8, yRadius: 8)
            NSColor.white.withAlphaComponent(0.10).setFill()
            path.fill()
            NSColor.black.withAlphaComponent(0.55).setStroke()
            path.lineWidth = 4
            path.stroke()
            NSColor.white.withAlphaComponent(0.95).setStroke()
            path.lineWidth = 2
            path.stroke()
            if let badgeText {
                drawPill(badgeText, centeredAt: CGPoint(x: rect.midX, y: rect.maxY + 18))
            }
        }

        if let cursor = cursorLocation {
            drawPill(hint, centeredAt: CGPoint(x: cursor.x, y: cursor.y - 28))
        }
    }

    private func drawPill(_ text: String, centeredAt point: CGPoint) {
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 12, weight: .semibold),
            .foregroundColor: NSColor.white,
        ]
        let size = (text as NSString).size(withAttributes: attributes)
        let pillSize = CGSize(width: size.width + 20, height: size.height + 10)
        let x = min(max(point.x - pillSize.width / 2, 12), bounds.width - pillSize.width - 12)
        let y = min(max(point.y - pillSize.height / 2, 12), bounds.height - pillSize.height - 12)
        let rect = CGRect(origin: CGPoint(x: x, y: y), size: pillSize)
        let path = NSBezierPath(roundedRect: rect, xRadius: pillSize.height / 2, yRadius: pillSize.height / 2)
        NSColor.black.withAlphaComponent(0.88).setFill()
        path.fill()
        (text as NSString).draw(
            at: CGPoint(x: rect.minX + 10, y: rect.minY + 5),
            withAttributes: attributes
        )
    }
}
