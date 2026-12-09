import AppKit
import SwiftUI
import ZislaCore

struct MechanicalTimerDial: NSViewRepresentable {
    let duration: TimeInterval
    let isEditable: Bool
    let onChange: (TimeInterval) -> Void
    @Environment(\.locale) private var locale

    func makeNSView(context: Context) -> MechanicalTimerDialView {
        MechanicalTimerDialView()
    }

    func updateNSView(_ view: MechanicalTimerDialView, context: Context) {
        view.duration = duration
        view.isEditable = isEditable
        view.onChange = onChange
        view.setAccessibilityLabel(AppLocalization.string("拖动或滚动刻度转轮设置时长", locale: locale))
    }
}

final class MechanicalTimerDialView: NSView {
    static let pointsPerMinute: CGFloat = 40
    var duration: TimeInterval = 1500 {
        didSet { needsDisplay = true }
    }
    var isEditable = true {
        didSet {
            if !isEditable { dragOrigin = nil }
            setAccessibilityEnabled(isEditable)
        }
    }
    var onChange: (TimeInterval) -> Void = { _ in }
    private var dragOrigin: (point: CGFloat, duration: TimeInterval)?

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { isEditable }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setAccessibilityElement(true)
        setAccessibilityRole(.slider)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    static func shiftedDuration(_ duration: TimeInterval, translation: CGFloat) -> TimeInterval {
        max(1, min(TimeInterval(ToolboxModuleView.maximumDurationSeconds),
                   (duration - Double(translation / pointsPerMinute) * 60).rounded()))
    }

    override func mouseDown(with event: NSEvent) {
        guard isEditable else { return }
        window?.makeFirstResponder(self)
        dragOrigin = (convert(event.locationInWindow, from: nil).x, duration)
    }

    override func mouseDragged(with event: NSEvent) {
        guard isEditable, let dragOrigin else { return }
        change(Self.shiftedDuration(dragOrigin.duration,
                                    translation: convert(event.locationInWindow, from: nil).x - dragOrigin.point))
    }

    override func mouseUp(with event: NSEvent) {
        dragOrigin = nil
    }

    override func scrollWheel(with event: NSEvent) {
        guard isEditable else { return }
        let delta = abs(event.scrollingDeltaX) > abs(event.scrollingDeltaY)
            ? -event.scrollingDeltaX : event.scrollingDeltaY
        change(Self.shiftedDuration(duration, translation: -delta * (event.hasPreciseScrollingDeltas ? 1 : 40)))
    }

    override func keyDown(with event: NSEvent) {
        guard isEditable else { return }
        switch event.keyCode {
        case 123, 125: _ = accessibilityPerformDecrement()
        case 124, 126: _ = accessibilityPerformIncrement()
        default: super.keyDown(with: event)
        }
    }

    override func accessibilityValue() -> Any? {
        duration
    }

    override func accessibilityPerformIncrement() -> Bool {
        guard isEditable else { return false }
        change(Self.shiftedDuration(duration, translation: -Self.pointsPerMinute))
        return true
    }

    override func accessibilityPerformDecrement() -> Bool {
        guard isEditable else { return false }
        change(Self.shiftedDuration(duration, translation: Self.pointsPerMinute))
        return true
    }

    private func change(_ value: TimeInterval) {
        duration = value
        onChange(value)
    }

    override func draw(_ dirtyRect: NSRect) {
        let bezel = NSBezierPath(roundedRect: bounds, xRadius: 7, yRadius: 7)
        NSColor(white: 0.03, alpha: 1).setFill()
        bezel.fill()
        NSColor.white.withAlphaComponent(0.08).setStroke()
        let bezelStroke = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 6.5, yRadius: 6.5)
        bezelStroke.lineWidth = 0.75
        bezelStroke.stroke()

        let drum = bounds.insetBy(dx: 3, dy: 4)
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(roundedRect: drum, xRadius: 4, yRadius: 4).addClip()
        NSGradient(colorsAndLocations:
            (NSColor(white: 0.28, alpha: 1), 0),
            (NSColor(white: 0.84, alpha: 1), 0.24),
            (NSColor(white: 0.90, alpha: 1), 0.44),
            (NSColor(white: 0.62, alpha: 1), 0.76),
            (NSColor(white: 0.22, alpha: 1), 1))?.draw(in: drum, angle: 90)
        // Fine horizontal brushed-metal lines across the cylinder surface.
        NSColor.white.withAlphaComponent(0.06).setFill()
        var brushY = drum.minY + 1
        while brushY < drum.maxY - 4 {
            NSRect(x: drum.minX, y: brushY, width: drum.width, height: 0.5).fill()
            brushY += 2
        }
        let centerMinute = duration / 60
        let halfSpan = Double(bounds.width / Self.pointsPerMinute / 2) + 1
        let firstTick = floor((centerMinute - halfSpan) * 10)
        let tickCount = Int(ceil(halfSpan * 20)) + 1
        for index in 0..<tickCount {
            let tick = firstTick + Double(index)
            if tick < 0 { continue }
            let position = bounds.midX + CGFloat(tick / 10 - centerMinute) * Self.pointsPerMinute
            let major = tick.truncatingRemainder(dividingBy: 10) == 0
            let mid = tick.truncatingRemainder(dividingBy: 5) == 0
            let tickHeight: CGFloat = major ? 10.5 : mid ? 7.5 : 4.5
            NSColor(white: 0.08, alpha: major ? 0.85 : 0.65).setStroke()
            let stroke = NSBezierPath()
            stroke.move(to: CGPoint(x: position, y: drum.maxY - 4.5))
            stroke.line(to: CGPoint(x: position, y: drum.maxY - 4.5 - tickHeight))
            stroke.lineWidth = major ? 1.1 : 0.65
            stroke.stroke()
            if major {
                let label = String(format: "%.0f", tick / 10) as NSString
                let attributes: [NSAttributedString.Key: Any] = [
                    .font: NSFont.monospacedDigitSystemFont(ofSize: 9, weight: .semibold),
                    .foregroundColor: NSColor(white: 0.08, alpha: 0.92),
                ]
                let size = label.size(withAttributes: attributes)
                label.draw(at: CGPoint(x: position - size.width / 2, y: drum.minY + 2.5), withAttributes: attributes)
            }
        }
        // Knurled bottom rim rotates with the dial so fine motion reads as a physical metal roller.
        let knurlSpacing: CGFloat = 3
        let knurlShift = (CGFloat(centerMinute) * Self.pointsPerMinute).truncatingRemainder(dividingBy: knurlSpacing)
        var knurlX = drum.minX - knurlShift
        while knurlX <= drum.maxX {
            NSColor.black.withAlphaComponent(0.32).setFill()
            NSRect(x: knurlX, y: drum.maxY - 3, width: 1.2, height: 3).fill()
            NSColor.white.withAlphaComponent(0.28).setFill()
            NSRect(x: knurlX + 1.2, y: drum.maxY - 3, width: 0.9, height: 3).fill()
            knurlX += knurlSpacing
        }
        // Recessed top lip shadow sells the cut-out bezel depth without muddying the numbers.
        NSGradient(colorsAndLocations:
            (NSColor.black.withAlphaComponent(0.28), 0),
            (NSColor.clear, 0.16),
            (NSColor.clear, 0.86),
            (NSColor.black.withAlphaComponent(0.28), 1))?.draw(in: drum, angle: 90)
        // Cylindrical left/right edge vignette.
        NSGradient(colorsAndLocations:
            (NSColor.black.withAlphaComponent(0.76), 0),
            (NSColor.clear, 0.28),
            (NSColor.clear, 0.72),
            (NSColor.black.withAlphaComponent(0.76), 1))?.draw(in: drum, angle: 0)
        NSGraphicsContext.restoreGraphicsState()

        NSColor.black.withAlphaComponent(0.32).setFill()
        NSRect(x: bounds.midX + 0.4, y: 3, width: 1.0, height: bounds.height - 6).fill()
        NSColor(calibratedRed: 0.94, green: 0.75, blue: 0.28, alpha: 1).setFill()
        NSRect(x: bounds.midX - 0.55, y: 3, width: 1.1, height: bounds.height - 6).fill()
        let pointer = NSBezierPath()
        pointer.move(to: CGPoint(x: bounds.midX - 3.2, y: 1))
        pointer.line(to: CGPoint(x: bounds.midX + 3.2, y: 1))
        pointer.line(to: CGPoint(x: bounds.midX, y: 6.2))
        pointer.close()
        pointer.fill()
    }
}
