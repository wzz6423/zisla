import AppKit
import QuartzCore
import ZislaCore

enum ScreenRecordingRegionGeometry {
    static func selection(from start: CGPoint, to end: CGPoint, size: CGSize) -> RecordingRect? {
        guard [start.x, start.y, end.x, end.y, size.width, size.height].allSatisfy(\.isFinite),
              size.width > 0, size.height > 0 else { return nil }
        let rect = CGRect(x: min(start.x, end.x), y: min(start.y, end.y),
                          width: abs(end.x - start.x), height: abs(end.y - start.y))
            .intersection(CGRect(origin: .zero, size: size))
        guard rect.width >= 2, rect.height >= 2 else { return nil }
        return .init(x: rect.minX, y: rect.minY, width: rect.width, height: rect.height)
    }
}

@MainActor
final class ScreenRecordingRegionSelector {
    var onFinish: ((RecordingRect?) -> Void)?
    private let panel: RegionPanel
    private let selectionView: RegionView

    init(screen: NSScreen) {
        panel = RegionPanel(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
        panel.level = .screenSaver
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.setAccessibilityIdentifier("screenRecording.regionSelector")
        selectionView = RegionView(frame: NSRect(origin: .zero, size: screen.frame.size))
        selectionView.setAccessibilityIdentifier("screenRecording.regionCanvas")
        selectionView.setAccessibilityElement(true)
        selectionView.setAccessibilityRole(.group)
        selectionView.setAccessibilityLabel(AppLocalization.text("拖动选择录制区域，按 Esc 取消"))
        panel.contentView = selectionView
        selectionView.finish = { [weak self] value in self?.finish(value) }
    }

    func present() {
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(selectionView)
    }

    func cancel() { finish(nil) }

    private func finish(_ value: RecordingRect?) {
        selectionView.stopBeamAnimation()
        panel.orderOut(nil)
        let completion = onFinish
        onFinish = nil
        completion?(value)
    }
}

private final class RegionPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

private final class RegionView: NSView {
    var finish: ((RecordingRect?) -> Void)?
    private var start: CGPoint?
    private var current: CGPoint?
    private var displayLink: CADisplayLink?
    private var beamPhase: Double = 0
    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }

    override func resetCursorRects() { addCursorRect(bounds, cursor: .crosshair) }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        super.viewWillMove(toWindow: newWindow)
        if newWindow == nil { stopBeamAnimation() }
    }

    private func startBeamAnimationIfNeeded() {
        guard displayLink == nil,
              !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion,
              let window else { return }
        let link = window.displayLink(target: self, selector: #selector(stepBeam(_:)))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)
        link.add(to: .main, forMode: .common)
        displayLink = link
    }

    func stopBeamAnimation() {
        displayLink?.invalidate()
        displayLink = nil
    }

    @objc private func stepBeam(_ link: CADisplayLink) {
        beamPhase = BorderBeamGeometry.phase(at: link.timestamp, duration: 2.0)
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        let mask = NSBezierPath(rect: bounds)
        if let start, let current, let region = ScreenRecordingRegionGeometry.selection(from: start, to: current, size: bounds.size) {
            let rect = CGRect(x: region.x, y: region.y, width: region.width, height: region.height)
            mask.appendRect(rect)
            mask.windingRule = .evenOdd
            NSColor.black.withAlphaComponent(0.35).setFill()
            mask.fill()

            let contrast = NSBezierPath(rect: rect)
            NSColor.black.withAlphaComponent(0.45).setStroke()
            contrast.lineWidth = 3.2
            contrast.stroke()

            let border = NSBezierPath(rect: rect)
            NSColor.systemRed.withAlphaComponent(0.88).setStroke()
            border.lineWidth = 1.6
            let dash: [CGFloat] = BoundingBoxResizeGeometry.outlineDashPattern
            border.setLineDash(dash, count: dash.count, phase: 0)
            border.stroke()

            drawBeamHighlight(around: rect)
            drawCornerBrackets(around: rect)

            let dimensions = String(format: "%.0f × %.0f", rect.width, rect.height) as NSString
            let attributes: [NSAttributedString.Key: Any] = [.font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .semibold),
                                                             .foregroundColor: NSColor.white]
            let size = dimensions.size(withAttributes: attributes)
            let badgeHeight = size.height + 8
            let badge = CGRect(x: min(rect.minX, bounds.maxX - size.width - 20),
                               y: min(rect.maxY + 8, bounds.maxY - badgeHeight - 8), width: size.width + 18, height: badgeHeight)
            NSColor.black.withAlphaComponent(0.82).setFill()
            NSBezierPath(roundedRect: badge, xRadius: badgeHeight / 2, yRadius: badgeHeight / 2).fill()
            NSColor.white.withAlphaComponent(0.22).setStroke()
            let badgeBorder = NSBezierPath(roundedRect: badge, xRadius: badgeHeight / 2, yRadius: badgeHeight / 2)
            badgeBorder.lineWidth = 0.75
            badgeBorder.stroke()
            dimensions.draw(at: CGPoint(x: badge.minX + 9, y: badge.minY + 4), withAttributes: attributes)
        } else {
            NSColor.black.withAlphaComponent(0.35).setFill()
            mask.fill()
        }
        let instruction = AppLocalization.text("拖动选择录制区域，按 Esc 取消") as NSString
        instruction.draw(at: CGPoint(x: 24, y: 24), withAttributes: [.foregroundColor: NSColor.white,
                                                                     .font: NSFont.systemFont(ofSize: 16, weight: .medium)])
    }

    private func drawBeamHighlight(around rect: CGRect) {
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        let layers: [(offset: Double, fraction: Double, width: CGFloat, color: NSColor)] = [
            (0, 0.26, 3.0, NSColor.systemRed.withAlphaComponent(0.45)),
            (0.09, 0.17, 2.2, NSColor(calibratedRed: 1, green: 0.45, blue: 0.34, alpha: 0.88)),
            (0.19, 0.07, 2.0, NSColor.white.withAlphaComponent(0.92)),
        ]
        for layer in layers {
            let points = BorderBeamGeometry.perimeterPolyline(
                in: rect,
                phase: beamPhase + layer.offset,
                arcFraction: layer.fraction,
                steps: 18
            )
            guard let first = points.first else { continue }
            let path = NSBezierPath()
            path.move(to: first)
            for point in points.dropFirst() { path.line(to: point) }
            layer.color.setStroke()
            path.lineWidth = layer.width
            path.lineCapStyle = .round
            path.lineJoinStyle = .round
            path.stroke()
        }
    }

    private func drawCornerBrackets(around rect: CGRect) {
        let arm = min(12, min(rect.width, rect.height) * 0.28)
        guard arm >= 3 else { return }
        let brackets = NSBezierPath()
        brackets.move(to: CGPoint(x: rect.minX, y: rect.minY + arm))
        brackets.line(to: CGPoint(x: rect.minX, y: rect.minY))
        brackets.line(to: CGPoint(x: rect.minX + arm, y: rect.minY))
        brackets.move(to: CGPoint(x: rect.maxX - arm, y: rect.minY))
        brackets.line(to: CGPoint(x: rect.maxX, y: rect.minY))
        brackets.line(to: CGPoint(x: rect.maxX, y: rect.minY + arm))
        brackets.move(to: CGPoint(x: rect.maxX, y: rect.maxY - arm))
        brackets.line(to: CGPoint(x: rect.maxX, y: rect.maxY))
        brackets.line(to: CGPoint(x: rect.maxX - arm, y: rect.maxY))
        brackets.move(to: CGPoint(x: rect.minX + arm, y: rect.maxY))
        brackets.line(to: CGPoint(x: rect.minX, y: rect.maxY))
        brackets.line(to: CGPoint(x: rect.minX, y: rect.maxY - arm))
        NSColor.white.withAlphaComponent(0.92).setStroke()
        brackets.lineWidth = 2
        brackets.lineCapStyle = .square
        brackets.stroke()
    }

    override func mouseDown(with event: NSEvent) {
        start = convert(event.locationInWindow, from: nil)
        current = start
        startBeamAnimationIfNeeded()
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        current = convert(event.locationInWindow, from: nil)
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        stopBeamAnimation()
        guard let start else { return }
        let end = convert(event.locationInWindow, from: nil)
        if let selection = ScreenRecordingRegionGeometry.selection(from: start, to: end, size: bounds.size) { finish?(selection) }
        else { self.start = nil; current = nil; needsDisplay = true }
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 {
            stopBeamAnimation()
            finish?(nil)
        } else {
            super.keyDown(with: event)
        }
    }
}
