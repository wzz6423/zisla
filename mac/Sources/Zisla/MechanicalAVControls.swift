import AppKit
import SwiftUI
import ZislaCore

/// Skeuomorphic lathe-machined rotary knob for continuous device levels (volume, brightness).
struct MechanicalRotaryKnob: NSViewRepresentable {
    let value: Double
    let isEnabled: Bool
    var isMuted: Bool = false
    let accentColor: NSColor
    let accessibilityLabelText: String
    let onChange: (Double) -> Void

    func makeNSView(context: Context) -> MechanicalRotaryKnobView {
        MechanicalRotaryKnobView()
    }

    func updateNSView(_ view: MechanicalRotaryKnobView, context: Context) {
        view.value = value
        view.isEnabled = isEnabled
        view.isMuted = isMuted
        view.accentColor = accentColor
        view.onChange = onChange
        view.setAccessibilityLabel(accessibilityLabelText)
    }
}

final class MechanicalRotaryKnobView: NSView {
    static let startAngleDegrees: CGFloat = 135
    static let sweepAngleDegrees: CGFloat = 270
    static let dragSensitivity: CGFloat = 140

    var value: Double = 0.5 {
        didSet {
            let clamped = Self.clamped(value)
            if value != clamped {
                value = clamped
                return
            }
            if abs(oldValue - clamped) > 0.0001 {
                needsDisplay = true
            }
        }
    }

    var isEnabled = true {
        didSet {
            if !isEnabled { dragOrigin = nil }
            setAccessibilityEnabled(isEnabled)
            if oldValue != isEnabled { needsDisplay = true }
        }
    }

    var isMuted = false {
        didSet {
            if oldValue != isMuted { needsDisplay = true }
        }
    }

    var accentColor: NSColor = .controlAccentColor {
        didSet {
            if oldValue != accentColor { needsDisplay = true }
        }
    }

    var onChange: (Double) -> Void = { _ in }
    private var dragOrigin: (point: CGPoint, value: Double)?

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { isEnabled }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setAccessibilityElement(true)
        setAccessibilityRole(.slider)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    static func clamped(_ value: Double) -> Double {
        guard value.isFinite else { return 0 }
        return min(max(value, 0), 1)
    }

    static func snapped(_ value: Double) -> Double {
        (clamped(value) * 100).rounded() / 100
    }

    static func indicatorAngleRadians(for value: Double) -> CGFloat {
        let degrees = startAngleDegrees + CGFloat(clamped(value)) * sweepAngleDegrees
        return degrees * .pi / 180
    }

    static func adjustedValue(_ startValue: Double, deltaX: CGFloat, deltaY: CGFloat) -> Double {
        // In flipped coordinates, dragging up (negative deltaY) or right (positive deltaX) raises the value.
        let delta = Double((deltaX - deltaY) / dragSensitivity)
        return snapped(startValue + delta)
    }

    override func mouseDown(with event: NSEvent) {
        guard isEnabled else { return }
        window?.makeFirstResponder(self)
        dragOrigin = (convert(event.locationInWindow, from: nil), value)
    }

    override func mouseDragged(with event: NSEvent) {
        guard isEnabled, let dragOrigin else { return }
        let current = convert(event.locationInWindow, from: nil)
        let next = Self.adjustedValue(
            dragOrigin.value,
            deltaX: current.x - dragOrigin.point.x,
            deltaY: current.y - dragOrigin.point.y
        )
        apply(next)
    }

    override func mouseUp(with event: NSEvent) {
        dragOrigin = nil
    }

    override func scrollWheel(with event: NSEvent) {
        guard isEnabled else { return }
        let raw = abs(event.scrollingDeltaY) >= abs(event.scrollingDeltaX)
            ? event.scrollingDeltaY : event.scrollingDeltaX
        let step = event.hasPreciseScrollingDeltas ? Double(raw) / 180 : Double(raw) * 0.04
        apply(Self.snapped(value + step))
    }

    override func keyDown(with event: NSEvent) {
        guard isEnabled else { return }
        switch event.keyCode {
        case 123, 125:
            apply(Self.snapped(value - 0.02))
        case 124, 126:
            apply(Self.snapped(value + 0.02))
        default:
            super.keyDown(with: event)
        }
    }

    override func accessibilityValue() -> Any? {
        value.formatted(.percent.precision(.fractionLength(0)))
    }

    override func accessibilityPerformIncrement() -> Bool {
        guard isEnabled else { return false }
        apply(Self.snapped(value + 0.05))
        return true
    }

    override func accessibilityPerformDecrement() -> Bool {
        guard isEnabled else { return false }
        apply(Self.snapped(value - 0.05))
        return true
    }

    private func apply(_ next: Double) {
        guard abs(next - value) > 0.0001 else { return }
        value = next
        onChange(next)
    }

    override func draw(_ dirtyRect: NSRect) {
        let side = min(bounds.width, bounds.height)
        guard side > 8 else { return }
        let center = CGPoint(x: bounds.midX, y: bounds.midY)
        let activeColor: NSColor = (isEnabled && !isMuted)
            ? accentColor
            : NSColor(white: 0.55, alpha: 0.65)
        let currentDegrees = Self.startAngleDegrees + CGFloat(value) * Self.sweepAngleDegrees
        let currentRadians = currentDegrees * .pi / 180

        // 1. Perimeter calibration ticks (21 marks across the 270-degree sweep).
        let tickCount = 21
        let tickOuter = side * 0.49
        for index in 0..<tickCount {
            let fraction = Double(index) / Double(tickCount - 1)
            let angle = (Self.startAngleDegrees + CGFloat(fraction) * Self.sweepAngleDegrees) * .pi / 180
            let isMajor = index == 0 || index == 10 || index == 20
            let tickInner = tickOuter - (isMajor ? side * 0.065 : side * 0.042)
            let lit = fraction <= value + 0.005 && value > 0.001
            let color: NSColor = lit
                ? activeColor.withAlphaComponent(isMajor ? 0.95 : 0.78)
                : NSColor.white.withAlphaComponent(isMajor ? 0.24 : 0.13)
            color.setStroke()
            let tick = NSBezierPath()
            tick.move(to: CGPoint(x: center.x + cos(angle) * tickInner, y: center.y + sin(angle) * tickInner))
            tick.line(to: CGPoint(x: center.x + cos(angle) * tickOuter, y: center.y + sin(angle) * tickOuter))
            tick.lineWidth = isMajor ? 1.15 : 0.75
            tick.lineCapStyle = .round
            tick.stroke()
        }

        // 2. Recessed arc channel + glowing progress arc.
        let arcRadius = side * 0.395
        let groove = NSBezierPath()
        groove.appendArc(
            withCenter: center,
            radius: arcRadius,
            startAngle: Self.startAngleDegrees,
            endAngle: Self.startAngleDegrees + Self.sweepAngleDegrees,
            clockwise: false
        )
        NSColor.black.withAlphaComponent(0.36).setStroke()
        groove.lineWidth = max(1.8, side * 0.045)
        groove.lineCapStyle = .round
        groove.stroke()

        if value > 0.005 {
            let progress = NSBezierPath()
            progress.appendArc(
                withCenter: center,
                radius: arcRadius,
                startAngle: Self.startAngleDegrees,
                endAngle: currentDegrees,
                clockwise: false
            )
            progress.lineCapStyle = .round
            if isEnabled && !isMuted {
                activeColor.withAlphaComponent(0.28).setStroke()
                progress.lineWidth = max(4.2, side * 0.105)
                progress.stroke()
            }
            activeColor.withAlphaComponent(isEnabled ? 0.95 : 0.45).setStroke()
            progress.lineWidth = max(1.9, side * 0.045)
            progress.stroke()
        }

        // 3. Machined cylindrical knob body with drop shadow & rotating knurled rim.
        let knobRadius = side * 0.325
        let knobRect = CGRect(
            x: center.x - knobRadius,
            y: center.y - knobRadius,
            width: knobRadius * 2,
            height: knobRadius * 2
        )

        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.50)
        shadow.shadowOffset = NSSize(width: 0, height: -2.0)
        shadow.shadowBlurRadius = 3.5
        shadow.set()
        NSColor(white: 0.14, alpha: 1).setFill()
        NSBezierPath(ovalIn: knobRect).fill()
        NSGraphicsContext.restoreGraphicsState()

        // Outer beveled aluminum rim.
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(ovalIn: knobRect).addClip()
        NSGradient(colorsAndLocations:
            (NSColor(white: 0.56, alpha: 1), 0),
            (NSColor(white: 0.28, alpha: 1), 0.52),
            (NSColor(white: 0.16, alpha: 1), 1)
        )?.draw(in: knobRect, angle: 90)
        NSGraphicsContext.restoreGraphicsState()

        // Rotating knurled edge notches along the bevel so rotation is visibly tactile.
        let knurlCount = 24
        for notch in 0..<knurlCount {
            let angle = currentRadians + CGFloat(notch) * (2 * .pi / CGFloat(knurlCount))
            let r1 = knobRadius - 1.7
            let r2 = knobRadius - 0.3
            let ridge = NSBezierPath()
            ridge.move(to: CGPoint(x: center.x + cos(angle) * r1, y: center.y + sin(angle) * r1))
            ridge.line(to: CGPoint(x: center.x + cos(angle) * r2, y: center.y + sin(angle) * r2))
            NSColor.white.withAlphaComponent(notch.isMultiple(of: 2) ? 0.20 : 0.06).setStroke()
            ridge.lineWidth = 0.75
            ridge.stroke()
        }

        // Inner turned aluminum cap face with spiral lathe grooves.
        let capRadius = knobRadius - 2.0
        let capRect = CGRect(
            x: center.x - capRadius,
            y: center.y - capRadius,
            width: capRadius * 2,
            height: capRadius * 2
        )
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(ovalIn: capRect).addClip()
        NSGradient(colorsAndLocations:
            (NSColor(white: 0.36, alpha: 1), 0),
            (NSColor(white: 0.24, alpha: 1), 0.55),
            (NSColor(white: 0.17, alpha: 1), 1)
        )?.draw(in: capRect, angle: 90)

        // Subtle radial metallic sheen near the top-left.
        NSGradient(starting: NSColor.white.withAlphaComponent(0.16), ending: .clear)?
            .draw(fromCenter: CGPoint(x: center.x - capRadius * 0.28, y: center.y - capRadius * 0.30),
                  radius: 0.5,
                  toCenter: center,
                  radius: capRadius * 1.15,
                  options: [])

        // Concentric lathe-turned grooves ("spiral" machined metal texture).
        let grooveRings = 5
        for ring in 1...grooveRings {
            let r = capRadius * CGFloat(ring) / CGFloat(grooveRings + 1)
            let ringRect = CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2)
            let path = NSBezierPath(ovalIn: ringRect)
            NSColor.white.withAlphaComponent(ring.isMultiple(of: 2) ? 0.075 : 0.035).setStroke()
            path.lineWidth = 0.45
            path.stroke()
        }
        NSGraphicsContext.restoreGraphicsState()

        // Crisp inner cap highlight rim.
        NSColor.white.withAlphaComponent(0.22).setStroke()
        let rim = NSBezierPath(ovalIn: capRect.insetBy(dx: 0.35, dy: 0.35))
        rim.lineWidth = 0.6
        rim.stroke()

        // 4. Rotating position indicator notch + luminous tip.
        let notchStart = capRadius * 0.34
        let notchEnd = capRadius * 0.84
        let startPt = CGPoint(x: center.x + cos(currentRadians) * notchStart,
                              y: center.y + sin(currentRadians) * notchStart)
        let endPt = CGPoint(x: center.x + cos(currentRadians) * notchEnd,
                            y: center.y + sin(currentRadians) * notchEnd)

        let notchShadow = NSBezierPath()
        notchShadow.move(to: CGPoint(x: startPt.x, y: startPt.y + 0.6))
        notchShadow.line(to: CGPoint(x: endPt.x, y: endPt.y + 0.6))
        NSColor.black.withAlphaComponent(0.45).setStroke()
        notchShadow.lineWidth = 2.0
        notchShadow.lineCapStyle = .round
        notchShadow.stroke()

        let notch = NSBezierPath()
        notch.move(to: startPt)
        notch.line(to: endPt)
        let indicatorColor: NSColor = (isEnabled && !isMuted)
            ? activeColor.blended(withFraction: 0.45, of: .white) ?? .white
            : NSColor(white: 0.72, alpha: 0.8)
        indicatorColor.setStroke()
        notch.lineWidth = 1.65
        notch.lineCapStyle = .round
        notch.stroke()
    }
}

/// Recessed milled hardware fader slider with machined aluminum cap and engraved scale ticks.
struct MechanicalFaderSlider: View {
    let title: String
    let value: Double
    let isEnabled: Bool
    var isMuted: Bool = false
    let accentColor: Color
    let onChange: (Double) -> Void

    @State private var isHovering = false
    @State private var isDragging = false

    private var clampedValue: Double {
        MechanicalRotaryKnobView.clamped(value)
    }

    private var activeAccent: Color {
        (isEnabled && !isMuted) ? accentColor : Color.secondary.opacity(0.55)
    }

    var body: some View {
        GeometryReader { proxy in
            let width = max(1, proxy.size.width)
            let thumbWidth: CGFloat = 14
            let thumbHeight: CGFloat = 15
            let travel = max(1, width - thumbWidth)
            let thumbCenterX = thumbWidth / 2 + CGFloat(clampedValue) * travel

            ZStack(alignment: .leading) {
                // Engraved micro scale ticks below the slot.
                Canvas { context, size in
                    let tickCount = 17
                    let yTop = size.height / 2 + 5.5
                    for index in 0..<tickCount {
                        let fraction = CGFloat(index) / CGFloat(tickCount - 1)
                        let x = thumbWidth / 2 + fraction * travel
                        let isMajor = index == 0 || index == 8 || index == 16
                        let h: CGFloat = isMajor ? 3.5 : 2.2
                        let rect = CGRect(x: x - 0.35, y: yTop, width: 0.7, height: h)
                        context.fill(
                            Path(rect),
                            with: .color(.white.opacity(isMajor ? 0.24 : 0.12))
                        )
                    }
                }
                .allowsHitTesting(false)

                // Milled dark channel slot.
                Capsule()
                    .fill(Color.black.opacity(0.42))
                    .overlay {
                        Capsule()
                            .strokeBorder(
                                LinearGradient(
                                    colors: [.black.opacity(0.48), .white.opacity(0.14)],
                                    startPoint: .top,
                                    endPoint: .bottom
                                ),
                                lineWidth: 0.6
                            )
                    }
                    .frame(height: 5)

                // Illuminated progress fill inside the slot.
                if clampedValue > 0.004 {
                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [activeAccent.opacity(0.78), activeAccent],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: max(5, thumbCenterX), height: 4)
                        .shadow(
                            color: (isEnabled && !isMuted) ? accentColor.opacity(0.42) : .clear,
                            radius: 3.5,
                            y: 0
                        )
                }

                // Machined metallic fader cap with three tactile grip ridges.
                RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(white: isDragging ? 0.94 : (isHovering ? 0.88 : 0.82)),
                                Color(white: isDragging ? 0.66 : 0.54),
                                Color(white: isDragging ? 0.78 : 0.66),
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .overlay {
                        RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                            .strokeBorder(
                                LinearGradient(
                                    colors: [.white.opacity(0.55), .black.opacity(0.32)],
                                    startPoint: .top,
                                    endPoint: .bottom
                                ),
                                lineWidth: 0.6
                            )
                    }
                    .overlay {
                        HStack(spacing: 2) {
                            ForEach(0..<3, id: \.self) { _ in
                                Capsule()
                                    .fill(Color.black.opacity(0.35))
                                    .frame(width: 0.9, height: 7)
                            }
                        }
                    }
                    .frame(width: thumbWidth, height: thumbHeight)
                    .shadow(color: .black.opacity(0.45), radius: 2, y: 1.2)
                    .position(x: thumbCenterX, y: proxy.size.height / 2)
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { gesture in
                        guard isEnabled else { return }
                        isDragging = true
                        let raw = Double((gesture.location.x - thumbWidth / 2) / travel)
                        let next = MechanicalRotaryKnobView.snapped(raw)
                        if abs(next - clampedValue) > 0.0001 {
                            onChange(next)
                        }
                    }
                    .onEnded { _ in
                        isDragging = false
                    }
            )
            .onHover { hovering in
                isHovering = hovering && isEnabled
            }
        }
        .frame(height: 22)
        .opacity(isEnabled ? 1 : 0.45)
        .accessibilityRepresentation {
            Slider(
                value: Binding(
                    get: { clampedValue },
                    set: { onChange(MechanicalRotaryKnobView.snapped($0)) }
                ),
                in: 0...1,
                step: 0.01
            )
            .accessibilityLabel(title)
            .accessibilityValue(clampedValue.formatted(.percent.precision(.fractionLength(0))))
            .disabled(!isEnabled)
        }
    }
}

/// Tactile hardware mute push-button with subtle backlit status LED and press physics.
struct MechanicalMuteButton: View {
    let isMuted: Bool
    let mutedSymbol: String
    let unmutedSymbol: String
    let isEnabled: Bool
    var size: CGSize = CGSize(width: 30, height: 24)
    let helpText: String
    let accessibilityLabelText: String
    let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            MechanicalMuteButtonBody(
                isMuted: isMuted,
                mutedSymbol: mutedSymbol,
                unmutedSymbol: unmutedSymbol,
                isEnabled: isEnabled,
                size: size,
                reduceMotion: reduceMotion
            )
        }
        .buttonStyle(IslandPlainButtonStyle())
        .disabled(!isEnabled)
        .help(helpText)
        .accessibilityLabel(accessibilityLabelText)
        .animation(reduceMotion ? nil : ZislaMotion.selection, value: isMuted)
    }
}

private struct MechanicalMuteButtonBody: View {
    let isMuted: Bool
    let mutedSymbol: String
    let unmutedSymbol: String
    let isEnabled: Bool
    let size: CGSize
    let reduceMotion: Bool
    @Environment(\.islandControlPressed) private var isPressed
    @State private var pointerLocation: CGPoint?

    private var pressed: Bool { isPressed && isEnabled }
    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 7, style: .continuous) }

    var body: some View {
        ZStack {
            IslandButtonSurface(shape: shape, fill: Color.fillControl)

            if isMuted && isEnabled {
                shape.fill(
                    LinearGradient(
                        colors: [
                            Color.zislaWarning.opacity(0.24),
                            Color.zislaWarning.opacity(0.12),
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                shape.strokeBorder(
                    LinearGradient(
                        colors: [
                            Color.zislaWarning.opacity(0.55),
                            Color.zislaWarning.opacity(0.20),
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 0.85
                )
            } else if let pointerLocation, isEnabled {
                GeometryReader { proxy in
                    let focus = LuminousGlowGeometry.focusPoint(
                        pointer: pointerLocation,
                        size: proxy.size,
                        restingNormalized: CGPoint(x: 0.5, y: 0.5)
                    )
                    Circle()
                        .fill(Color.white.opacity(0.16))
                        .frame(width: max(proxy.size.width, proxy.size.height) * 0.9,
                               height: max(proxy.size.width, proxy.size.height) * 0.9)
                        .position(x: focus.x, y: focus.y)
                        .blur(radius: 6)
                }
                .allowsHitTesting(false)
            }

            Image(systemName: isMuted ? mutedSymbol : unmutedSymbol)
                .font(.system(size: size.height >= 28 ? 12.5 : 11, weight: .semibold))
                .foregroundStyle(isMuted ? Color(red: 1.0, green: 0.84, blue: 0.48) : .primary)
                .shadow(color: isMuted ? .black.opacity(0.35) : .clear, radius: 1, y: 0.5)

            // Recessed hardware latch LED in top-right corner.
            Circle()
                .fill(isMuted && isEnabled ? Color.zislaWarning : Color.black.opacity(0.45))
                .overlay {
                    Circle().strokeBorder(.white.opacity(isMuted ? 0.45 : 0.12), lineWidth: 0.45)
                }
                .shadow(color: isMuted && isEnabled ? Color.zislaWarning.opacity(0.85) : .clear, radius: 2.5)
                .frame(width: 4, height: 4)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                .padding(3.5)
        }
        .frame(width: size.width, height: size.height)
        .clipShape(shape)
        .scaleEffect(pressed && !reduceMotion ? 0.95 : 1)
        .offset(y: pressed ? 0.7 : 0)
        .contentShape(shape)
        .opacity(isEnabled ? 1 : 0.45)
        .onContinuousHover(coordinateSpace: .local) { phase in
            switch phase {
            case let .active(location):
                pointerLocation = location
            case .ended:
                pointerLocation = nil
            }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: pointerLocation)
    }
}

/// Studio-style segmented LED VU meter rendered inside the microphone row in skeuomorphic mode.
struct MechanicalMicrophoneMeterBar: View {
    let rootMeanSquare: Float
    let isMuted: Bool

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(Color.black.opacity(0.28))
                .overlay {
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .strokeBorder(
                            LinearGradient(
                                colors: [.black.opacity(0.45), .white.opacity(0.12)],
                                startPoint: .top,
                                endPoint: .bottom
                            ),
                            lineWidth: 0.6
                        )
                }

            Canvas { context, size in
                let horizontalInset: CGFloat = 5
                let usableWidth = max(1, size.width - horizontalInset * 2)
                let barWidth: CGFloat = 4
                let gap: CGFloat = 3
                let pitch = barWidth + gap
                let segmentCount = max(1, Int(floor((usableWidth + gap) / pitch)))
                let totalBarsWidth = CGFloat(segmentCount) * barWidth + CGFloat(max(0, segmentCount - 1)) * gap
                let originX = ((size.width - totalBarsWidth) / 2).rounded()
                let barHeight: CGFloat = 11
                let originY = ((size.height - barHeight) / 2).rounded()
                let activeCount = isMuted
                    ? 0
                    : MicrophoneLevelMeterView.activeSegmentCount(for: rootMeanSquare, segmentCount: segmentCount)

                for index in 0..<segmentCount {
                    let ratio = Double(index) / Double(max(1, segmentCount - 1))
                    let ledColor: Color = ratio >= 0.85
                        ? Color.zislaError
                        : (ratio >= 0.65 ? Color.zislaWarning : Color.zislaSuccess)
                    let lit = index < activeCount
                    let x = originX + CGFloat(index) * pitch
                    let rect = CGRect(x: x, y: originY, width: barWidth, height: barHeight)
                    let pill = Path(roundedRect: rect, cornerRadius: 1.5)
                    if lit {
                        context.drawLayer { layer in
                            layer.addFilter(.shadow(color: ledColor.opacity(0.55), radius: 2.2, x: 0, y: 0))
                            layer.fill(pill, with: .color(ledColor))
                        }
                    } else {
                        context.fill(pill, with: .color(Color.white.opacity(isMuted ? 0.06 : 0.11)))
                    }
                }
            }
        }
        .frame(height: 22)
    }
}

/// Skeuomorphic microphone mute control rendered as a 3.5mm audio jack & plug that physically
/// unplugs (revealing the gold TRS tip and relaxing the cable) when muted.
struct MechanicalMicPlugButton: View {
    let isMuted: Bool
    let isEnabled: Bool
    let helpText: String
    let accessibilityLabelText: String
    let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            MechanicalMicPlugGraphic(
                unplugProgress: isMuted ? 1 : 0,
                isEnabled: isEnabled,
                isHovering: isHovering
            )
            .frame(width: 66, height: 24)
            .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
        .buttonStyle(IslandPlainButtonStyle())
        .disabled(!isEnabled)
        .help(helpText)
        .accessibilityLabel(accessibilityLabelText)
        .onHover { hovering in
            isHovering = hovering && isEnabled
        }
        .animation(
            reduceMotion ? nil : .spring(response: 0.34, dampingFraction: 0.72),
            value: isMuted
        )
    }
}

struct MechanicalMicPlugGraphic: View, @MainActor Animatable {
    var unplugProgress: CGFloat
    let isEnabled: Bool
    let isHovering: Bool

    var animatableData: CGFloat {
        get { unplugProgress }
        set { unplugProgress = newValue }
    }

    var body: some View {
        let clamped = min(max(unplugProgress, 0), 1)
        let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)
        ZStack {
            shape
                .fill(Color.black.opacity(isHovering ? 0.34 : 0.24))
                .overlay {
                    shape.strokeBorder(
                        LinearGradient(
                            colors: [.black.opacity(0.42), .white.opacity(isHovering ? 0.18 : 0.10)],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.6
                    )
                }

            Canvas { context, size in
                let midY = size.height / 2
                let slide = clamped * 12.0
                let socketRightX: CGFloat = 19.5
                let plugBodyX = socketRightX + 1.0 + slide
                let plugBodyWidth: CGFloat = 17.5
                let plugBodyHeight: CGFloat = 10.5
                let strainEndX = plugBodyX + plugBodyWidth + 4.5

                // 1. Flexible cable exiting right edge of strain relief; dips slightly when unplugged.
                var cable = Path()
                let cableStart = CGPoint(x: strainEndX - 0.5, y: midY)
                let cableEnd = CGPoint(x: size.width - 2.5, y: midY + clamped * 4.5)
                cable.move(to: cableStart)
                cable.addCurve(
                    to: cableEnd,
                    control1: CGPoint(x: cableStart.x + 6, y: midY),
                    control2: CGPoint(x: cableEnd.x - 5, y: midY + clamped * 5.0)
                )
                context.stroke(
                    cable,
                    with: .color(Color(white: 0.34)),
                    style: StrokeStyle(lineWidth: 3.0, lineCap: .round)
                )
                context.stroke(
                    cable,
                    with: .color(.white.opacity(0.26)),
                    style: StrokeStyle(lineWidth: 0.85, lineCap: .round)
                )

                // 2. Gold TRS connector pin (hidden inside socket when plugged, revealed as it pulls out).
                if slide > 0.4 {
                    let pinWidth = min(slide + 1.0, 11.5)
                    let pinX = plugBodyX - pinWidth
                    let pinRect = CGRect(x: pinX, y: midY - 2.1, width: pinWidth, height: 4.2)
                    let pinPath = Path(roundedRect: pinRect, cornerRadius: 1.6)
                    context.fill(
                        pinPath,
                        with: .linearGradient(
                            Gradient(colors: [
                                Color(red: 1.0, green: 0.90, blue: 0.56),
                                Color(red: 0.86, green: 0.64, blue: 0.20),
                                Color(red: 0.66, green: 0.46, blue: 0.12),
                            ]),
                            startPoint: CGPoint(x: pinRect.midX, y: pinRect.minY),
                            endPoint: CGPoint(x: pinRect.midX, y: pinRect.maxY)
                        )
                    )
                    // Two dark TRS insulator rings along the gold shaft.
                    for offset in [3.2, 6.2] where pinWidth > offset + 1.2 {
                        let ring = CGRect(x: pinX + offset, y: midY - 2.1, width: 1.1, height: 4.2)
                        context.fill(Path(ring), with: .color(.black.opacity(0.75)))
                    }
                }

                // 3. Machined aluminum jack socket housing on the left.
                let socketRect = CGRect(x: 3.5, y: midY - 6.5, width: 15.0, height: 13.0)
                let socketPath = Path(roundedRect: socketRect, cornerRadius: 3.0)
                context.fill(
                    socketPath,
                    with: .linearGradient(
                        Gradient(colors: [Color(white: 0.46), Color(white: 0.28), Color(white: 0.20)]),
                        startPoint: CGPoint(x: socketRect.midX, y: socketRect.minY),
                        endPoint: CGPoint(x: socketRect.midX, y: socketRect.maxY)
                    )
                )
                context.stroke(socketPath, with: .color(.white.opacity(0.24)), lineWidth: 0.6)

                // Metallic hex/flange collar on socket mouth.
                let collarRect = CGRect(x: 17.5, y: midY - 4.8, width: 2.6, height: 9.6)
                context.fill(
                    Path(roundedRect: collarRect, cornerRadius: 1.0),
                    with: .linearGradient(
                        Gradient(colors: [Color(white: 0.72), Color(white: 0.36)]),
                        startPoint: CGPoint(x: collarRect.midX, y: collarRect.minY),
                        endPoint: CGPoint(x: collarRect.midX, y: collarRect.maxY)
                    )
                )

                // Status LED on the socket housing: emerald green when live/plugged, coral red when unplugged.
                let isLive = clamped < 0.35
                let ledColor: Color = isEnabled
                    ? (isLive ? Color.zislaSuccess : Color.zislaError)
                    : Color.secondary.opacity(0.4)
                let ledRect = CGRect(x: 8.5, y: midY - 2.2, width: 4.4, height: 4.4)
                context.drawLayer { layer in
                    if isEnabled {
                        layer.addFilter(.shadow(color: ledColor.opacity(0.85), radius: 2.6, x: 0, y: 0))
                    }
                    layer.fill(Path(ellipseIn: ledRect), with: .color(ledColor))
                }
                context.stroke(Path(ellipseIn: ledRect), with: .color(.white.opacity(0.45)), lineWidth: 0.4)

                // 4. Sliding audio plug barrel + tapered strain relief + knurled grip grooves.
                let strainRect = CGRect(x: plugBodyX + plugBodyWidth - 0.5, y: midY - 3.0, width: 5.0, height: 6.0)
                context.fill(
                    Path(roundedRect: strainRect, cornerRadius: 1.8),
                    with: .linearGradient(
                        Gradient(colors: [Color(white: 0.34), Color(white: 0.16)]),
                        startPoint: CGPoint(x: strainRect.midX, y: strainRect.minY),
                        endPoint: CGPoint(x: strainRect.midX, y: strainRect.maxY)
                    )
                )

                let bodyRect = CGRect(
                    x: plugBodyX,
                    y: midY - plugBodyHeight / 2,
                    width: plugBodyWidth,
                    height: plugBodyHeight
                )
                let bodyPath = Path(roundedRect: bodyRect, cornerRadius: 2.6)
                context.fill(
                    bodyPath,
                    with: .linearGradient(
                        Gradient(colors: [
                            Color(white: isHovering ? 0.64 : 0.56),
                            Color(white: 0.30),
                            Color(white: 0.22),
                        ]),
                        startPoint: CGPoint(x: bodyRect.midX, y: bodyRect.minY),
                        endPoint: CGPoint(x: bodyRect.midX, y: bodyRect.maxY)
                    )
                )
                context.stroke(bodyPath, with: .color(.white.opacity(0.28)), lineWidth: 0.6)

                // Three knurled grip ridges on the plug barrel.
                for idx in 0..<3 {
                    let gx = plugBodyX + 5.0 + CGFloat(idx) * 3.2
                    let groove = CGRect(x: gx, y: bodyRect.minY + 2.0, width: 1.0, height: bodyRect.height - 4.0)
                    context.fill(Path(groove), with: .color(.black.opacity(0.45)))
                    let ridge = CGRect(x: gx + 1.0, y: bodyRect.minY + 2.0, width: 0.7, height: bodyRect.height - 4.0)
                    context.fill(Path(ridge), with: .color(.white.opacity(0.22)))
                }
            }
        }
        .opacity(isEnabled ? 1 : 0.45)
    }
}
