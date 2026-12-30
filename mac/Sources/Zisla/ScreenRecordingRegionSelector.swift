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

    // GPU-composited beam layers driven by Core Animation strokeStart/strokeEnd with zero CPU redraws.
    private let beamHaloLayer = CAShapeLayer()
    private let beamBodyLayer = CAShapeLayer()
    private let beamHeadLayer = CAShapeLayer()
    private var beamAnimationsInstalled = false

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        for sublayer in [beamHaloLayer, beamBodyLayer, beamHeadLayer] {
            sublayer.fillColor = nil
            sublayer.lineCap = .round
            sublayer.lineJoin = .round
            layer?.addSublayer(sublayer)
        }
        beamHaloLayer.strokeColor = BorderBeamPalette.recordingRed.nsHalo.cgColor
        beamHaloLayer.lineWidth = 5.0
        beamBodyLayer.strokeColor = BorderBeamPalette.recordingRed.nsBody.cgColor
        beamBodyLayer.lineWidth = 2.4
        beamHeadLayer.strokeColor = BorderBeamPalette.recordingRed.nsHead.cgColor
        beamHeadLayer.lineWidth = 2.0
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func resetCursorRects() { addCursorRect(bounds, cursor: .crosshair) }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        super.viewWillMove(toWindow: newWindow)
        if newWindow == nil { stopBeamAnimation() }
    }

    private func updateBeamLayers(for rect: CGRect?) {
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        guard !reduceMotion, let rect, rect.width >= 2, rect.height >= 2 else {
            stopBeamAnimation()
            return
        }
        let reduceTransparency = NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
        let doubled = BorderBeamGeometry.doubledPerimeterPath(from: CGPath(rect: rect, transform: nil))
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        beamHaloLayer.frame = bounds
        beamBodyLayer.frame = bounds
        beamHeadLayer.frame = bounds
        beamHaloLayer.isHidden = reduceTransparency
        beamHaloLayer.path = reduceTransparency ? nil : doubled
        beamBodyLayer.path = doubled
        beamHeadLayer.path = doubled
        CATransaction.commit()

        if !beamAnimationsInstalled {
            if !reduceTransparency {
                BorderBeamGeometry.applyStrokeAnimation(
                    to: beamHaloLayer,
                    arcFraction: 0.28,
                    duration: 2.0,
                    key: "regionBeamHalo",
                    phaseOffsetFraction: 0
                )
            }
            BorderBeamGeometry.applyStrokeAnimation(
                to: beamBodyLayer,
                arcFraction: 0.20,
                duration: 2.0,
                key: "regionBeamBody",
                phaseOffsetFraction: 0.08
            )
            BorderBeamGeometry.applyStrokeAnimation(
                to: beamHeadLayer,
                arcFraction: 0.08,
                duration: 2.0,
                key: "regionBeamHead",
                phaseOffsetFraction: 0.20
            )
            beamAnimationsInstalled = true
        }
    }

    func stopBeamAnimation() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for sublayer in [beamHaloLayer, beamBodyLayer, beamHeadLayer] {
            sublayer.removeAllAnimations()
            sublayer.path = nil
        }
        CATransaction.commit()
        beamAnimationsInstalled = false
    }

    override func draw(_ dirtyRect: NSRect) {
        let mask = NSBezierPath(rect: bounds)
        if let start, let current, let region = ScreenRecordingRegionGeometry.selection(from: start, to: current, size: bounds.size) {
            let rect = CGRect(x: region.x, y: region.y, width: region.width, height: region.height)
            mask.appendRect(rect)
            mask.windingRule = .evenOdd
            NSColor.black.withAlphaComponent(0.35).setFill()
            mask.fill()

            let border = NSBezierPath(rect: rect)
            BorderBeamPalette.recordingRed.nsBase.withAlphaComponent(0.88).setStroke()
            border.lineWidth = 1.6
            border.stroke()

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
        updateBeamLayers(for: nil)
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        current = convert(event.locationInWindow, from: nil)
        if let start, let current, let region = ScreenRecordingRegionGeometry.selection(from: start, to: current, size: bounds.size) {
            updateBeamLayers(for: CGRect(x: region.x, y: region.y, width: region.width, height: region.height))
        } else {
            updateBeamLayers(for: nil)
        }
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
