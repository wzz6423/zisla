import AppKit
import SwiftUI
import ZislaCore

struct FirstLaunchOnboardingBackdrop: NSViewRepresentable {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var colorScheme
    var material: NSVisualEffectView.Material = .hudWindow

    func makeNSView(context: Context) -> FirstLaunchOnboardingBackdropView {
        let view = FirstLaunchOnboardingBackdropView(frame: .zero)
        view.configure(material: material, colorScheme: colorScheme, reduceTransparency: reduceTransparency)
        return view
    }

    func updateNSView(_ nsView: FirstLaunchOnboardingBackdropView, context: Context) {
        nsView.configure(material: material, colorScheme: colorScheme, reduceTransparency: reduceTransparency)
    }
}

final class FirstLaunchOnboardingBackdropView: NSView {
    let effectView = NSVisualEffectView()
    private var reduceTransparency = false

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        effectView.frame = bounds
        effectView.autoresizingMask = [.width, .height]
        effectView.setAccessibilityElement(false)
        addSubview(effectView)
        setAccessibilityElement(false)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var isOpaque: Bool { reduceTransparency }
    override var acceptsFirstResponder: Bool { false }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func configure(
        material: NSVisualEffectView.Material,
        colorScheme: ColorScheme,
        reduceTransparency: Bool
    ) {
        self.reduceTransparency = reduceTransparency
        appearance = NSAppearance(named: colorScheme == .dark ? .darkAqua : .aqua)
        effectView.appearance = appearance
        effectView.material = material
        effectView.blendingMode = .behindWindow
        effectView.state = .active
        effectView.isHidden = reduceTransparency
        // Resolve the opaque fallback against the same appearance as SwiftUI's text.
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.backgroundColor = reduceTransparency ? NSColor.windowBackgroundColor.cgColor : nil
        }
    }
}

struct FirstLaunchOnboardingStageBackground: View {
    let page: FirstLaunchOnboardingSession.Page
    @State private var gardenPointer = FirstLaunchOnboardingGardenPointer()

    var body: some View {
        ZStack {
            FirstLaunchOnboardingBackdrop()
            FirstLaunchOnboardingAtmosphereLayer(page: page, pointer: gardenPointer)
            FirstLaunchOnboardingPointerMonitor(pointer: gardenPointer)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

enum FirstLaunchOnboardingGardenInteraction {
    struct Snapshot: Equatable, Sendable {
        let pointer: CGPoint?
        let velocity: CGVector

        static let empty = Snapshot(pointer: nil, velocity: .zero)
    }

    struct PlantSpringState: Equatable, Sendable {
        var offsetX: Double = 0
        var offsetY: Double = 0
        var vx: Double = 0
        var vy: Double = 0

        var isAtRest: Bool {
            abs(offsetX) < 0.02 && abs(offsetY) < 0.02 && abs(vx) < 0.05 && abs(vy) < 0.05
        }
    }

    struct PlantResponse: Equatable, Sendable {
        let offsetX: Double
        let offsetY: Double
        let rotation: Double

        static let zero = PlantResponse(offsetX: 0, offsetY: 0, rotation: 0)
    }

    struct SpringField: Equatable, Sendable {
        var flowers: [PlantSpringState]
        var blades: [PlantSpringState]

        init(
            flowerCount: Int = FirstLaunchOnboardingAtmosphere.flowerSpecs.count,
            bladeCount: Int = FirstLaunchOnboardingAtmosphere.foliageBlades.count
        ) {
            flowers = Array(repeating: PlantSpringState(), count: flowerCount)
            blades = Array(repeating: PlantSpringState(), count: bladeCount)
        }

        mutating func reset() {
            for idx in flowers.indices { flowers[idx] = PlantSpringState() }
            for idx in blades.indices { blades[idx] = PlantSpringState() }
        }

        mutating func step(
            dt rawDT: TimeInterval,
            size: CGSize,
            snapshot: Snapshot,
            reduceMotion: Bool
        ) {
            guard !reduceMotion, size.width.isFinite, size.height.isFinite, size.width > 0, size.height > 0 else {
                reset()
                return
            }
            let dt = min(max(rawDT.isFinite ? rawDT : 0, 0), 1.0 / 24.0)
            guard dt > 0 else { return }

            let pointerPx: CGPoint?
            let velPx: CGVector
            if let pointer = snapshot.pointer, pointer.x.isFinite, pointer.y.isFinite {
                pointerPx = CGPoint(x: pointer.x * size.width, y: pointer.y * size.height)
                velPx = CGVector(
                    dx: clamp(snapshot.velocity.dx, min: -2.8, max: 2.8) * size.width,
                    dy: clamp(snapshot.velocity.dy, min: -2.8, max: 2.8) * size.height
                )
            } else {
                pointerPx = nil
                velPx = .zero
            }

            let flowerRadius = clamp(min(size.width, size.height) * 0.16, min: 115, max: 175)
            let flowerSpecs = FirstLaunchOnboardingAtmosphere.flowerSpecs
            for idx in 0..<min(flowers.count, flowerSpecs.count) {
                let spec = flowerSpecs[idx]
                let baseX = size.width * spec.anchorX
                let tipX = baseX + size.width * spec.lean + flowers[idx].offsetX
                let tipY = size.height * (1.0 - spec.stemHeight) + flowers[idx].offsetY
                let midX = (baseX + tipX) * 0.5
                let midY = (size.height + tipY) * 0.5
                let stiffness = 40.0 + (1.0 - spec.stemHeight) * 22.0
                let damping = 2.0 * 0.44 * sqrt(stiffness)

                var ax = -stiffness * flowers[idx].offsetX - damping * flowers[idx].vx
                var ay = -stiffness * 1.35 * flowers[idx].offsetY - damping * 1.10 * flowers[idx].vy

                if let p = pointerPx {
                    let tipDist = hypot(tipX - p.x, tipY - p.y)
                    let midDist = hypot(midX - p.x, midY - p.y)
                    let dist = min(tipDist, midDist * 1.08)
                    if dist < flowerRadius {
                        let ratio = 1.0 - dist / flowerRadius
                        let falloff = ratio * ratio
                        // Brush-through viscous drag bends stems smoothly with the cursor sweep,
                        // paired with a singularity-free parting target scaled to spring stiffness.
                        let dxFromPointer = tipX - p.x
                        let dyFromPointer = tipY - p.y
                        let smoothPartX = dxFromPointer / hypot(dxFromPointer, 26.0)
                        let smoothPartY = dyFromPointer / hypot(dyFromPointer, 26.0)
                        ax += velPx.dx * 5.8 * falloff + stiffness * 20.0 * smoothPartX * falloff
                        ay += velPx.dy * 2.2 * falloff + stiffness * 7.5 * smoothPartY * falloff
                    }
                }

                flowers[idx].vx = clamp(flowers[idx].vx + ax * dt, min: -620, max: 620)
                flowers[idx].vy = clamp(flowers[idx].vy + ay * dt, min: -240, max: 240)
                flowers[idx].offsetX = clamp(flowers[idx].offsetX + flowers[idx].vx * dt, min: -38, max: 38)
                flowers[idx].offsetY = clamp(flowers[idx].offsetY + flowers[idx].vy * dt, min: -14, max: 14)
                if flowers[idx].isAtRest && pointerPx == nil {
                    flowers[idx] = PlantSpringState()
                }
            }

            let bladeRadius = clamp(min(size.width, size.height) * 0.14, min: 100, max: 150)
            let bladeSpecs = FirstLaunchOnboardingAtmosphere.foliageBlades
            for idx in 0..<min(blades.count, bladeSpecs.count) {
                let spec = bladeSpecs[idx]
                let baseX = size.width * spec.anchorX
                let tipX = baseX + size.width * spec.lean + blades[idx].offsetX
                let tipY = size.height * (1.0 - spec.height) + blades[idx].offsetY
                let stiffness = 48.0 + (1.0 - spec.height) * 26.0
                let damping = 2.0 * 0.46 * sqrt(stiffness)

                var ax = -stiffness * blades[idx].offsetX - damping * blades[idx].vx
                var ay = -stiffness * 1.45 * blades[idx].offsetY - damping * 1.15 * blades[idx].vy

                if let p = pointerPx {
                    let dist = hypot(tipX - p.x, tipY - p.y)
                    if dist < bladeRadius {
                        let ratio = 1.0 - dist / bladeRadius
                        let falloff = ratio * ratio
                        let dxFromPointer = tipX - p.x
                        let smoothPartX = dxFromPointer / hypot(dxFromPointer, 22.0)
                        ax += velPx.dx * 6.8 * falloff + stiffness * 22.0 * smoothPartX * falloff
                        ay += abs(velPx.dx) * 0.45 * falloff + stiffness * 4.5 * falloff
                    }
                }

                blades[idx].vx = clamp(blades[idx].vx + ax * dt, min: -680, max: 680)
                blades[idx].vy = clamp(blades[idx].vy + ay * dt, min: -180, max: 180)
                blades[idx].offsetX = clamp(blades[idx].offsetX + blades[idx].vx * dt, min: -42, max: 42)
                blades[idx].offsetY = clamp(blades[idx].offsetY + blades[idx].vy * dt, min: -12, max: 12)
                if blades[idx].isAtRest && pointerPx == nil {
                    blades[idx] = PlantSpringState()
                }
            }
        }

        func flowerResponse(at index: Int) -> PlantResponse {
            guard flowers.indices.contains(index) else { return .zero }
            let state = flowers[index]
            let ox = FirstLaunchOnboardingGardenInteraction.softLimit(state.offsetX, limit: 22)
            let oy = FirstLaunchOnboardingGardenInteraction.softLimit(state.offsetY, limit: 8)
            return PlantResponse(
                offsetX: ox,
                offsetY: oy,
                rotation: FirstLaunchOnboardingGardenInteraction.softLimit(ox / 95.0, limit: 0.22)
            )
        }

        func bladeResponse(at index: Int) -> PlantResponse {
            guard blades.indices.contains(index) else { return .zero }
            let state = blades[index]
            let ox = FirstLaunchOnboardingGardenInteraction.softLimit(state.offsetX, limit: 24)
            let oy = FirstLaunchOnboardingGardenInteraction.softLimit(state.offsetY, limit: 6)
            return PlantResponse(
                offsetX: ox,
                offsetY: oy,
                rotation: FirstLaunchOnboardingGardenInteraction.softLimit(ox / 92.0, limit: 0.24)
            )
        }
    }

    static func petalDriftOffset(
        position: CGPoint,
        size: CGSize,
        snapshot: Snapshot,
        time: TimeInterval,
        reduceMotion: Bool
    ) -> CGSize {
        guard !reduceMotion, size.width > 0, size.height > 0,
              let pointer = snapshot.pointer, pointer.x.isFinite, pointer.y.isFinite else {
            return .zero
        }
        let radius = clamp(min(size.width, size.height) * 0.12, min: 90, max: 130)
        let px = pointer.x * size.width
        let py = pointer.y * size.height
        let dx = position.x - px
        let dy = position.y - py
        let dist = hypot(dx, dy)
        guard dist < radius, dist > 0.001 else { return .zero }
        let ratio = 1 - dist / radius
        let falloff = ratio * ratio
        let vx = clamp(snapshot.velocity.dx, min: -2, max: 2)
        let vy = clamp(snapshot.velocity.dy, min: -2, max: 2)
        let swirlX = -dy / dist * 4
        let swirlY = dx / dist * 4
        return CGSize(
            width: softLimit((dx / dist) * 8 * falloff + vx * 8 * falloff + swirlX * falloff * sin(time * 1.6), limit: 14),
            height: softLimit((dy / dist) * 6 * falloff + vy * 6 * falloff + swirlY * falloff * cos(time * 1.6), limit: 10)
        )
    }

    static func softLimit(_ value: Double, limit: Double) -> Double {
        // Hyperbolic tangent keeps stacked forces smooth and bounded without abrupt clipping.
        return limit * tanh(value / limit)
    }

    private static func clamp(_ value: Double, min lower: Double, max upper: Double) -> Double {
        Swift.min(Swift.max(value, lower), upper)
    }
}

@MainActor
final class FirstLaunchOnboardingGardenPointer {
    // Plain mutable state avoids triggering SwiftUI body invalidations on high-frequency pointer moves.
    private var pointer: CGPoint?
    private var velocity: CGVector = .zero
    private var lastSampleTimestamp: TimeInterval?
    private var lastStepTimestamp: TimeInterval?
    private var springField = FirstLaunchOnboardingGardenInteraction.SpringField()

    func record(normalizedPoint: CGPoint, at timestamp: TimeInterval) {
        guard normalizedPoint.x.isFinite, normalizedPoint.y.isFinite, timestamp.isFinite else { return }
        let clamped = CGPoint(
            x: min(max(normalizedPoint.x, 0), 1),
            y: min(max(normalizedPoint.y, 0), 1)
        )
        if let previous = pointer, let lastSampleTimestamp, timestamp > lastSampleTimestamp {
            let dt = max(timestamp - lastSampleTimestamp, 1.0 / 240.0)
            let rawVX = (clamped.x - previous.x) / dt
            let rawVY = (clamped.y - previous.y) / dt
            velocity = CGVector(
                dx: velocity.dx * 0.42 + min(max(rawVX, -4.0), 4.0) * 0.58,
                dy: velocity.dy * 0.42 + min(max(rawVY, -4.0), 4.0) * 0.58
            )
        } else {
            velocity = .zero
        }
        pointer = clamped
        lastSampleTimestamp = timestamp
    }

    func clear() {
        pointer = nil
        velocity = .zero
        lastSampleTimestamp = nil
    }

    func reset() {
        clear()
        lastStepTimestamp = nil
        springField.reset()
    }

    func snapshot(at timestamp: TimeInterval) -> FirstLaunchOnboardingGardenInteraction.Snapshot {
        let activeVelocity: CGVector
        if let lastSampleTimestamp, timestamp - lastSampleTimestamp > 0.12 {
            activeVelocity = .zero
        } else {
            activeVelocity = velocity
        }
        return FirstLaunchOnboardingGardenInteraction.Snapshot(
            pointer: pointer,
            velocity: activeVelocity
        )
    }

    func advanceField(
        at timestamp: TimeInterval,
        size: CGSize,
        reduceMotion: Bool
    ) -> (snapshot: FirstLaunchOnboardingGardenInteraction.Snapshot, field: FirstLaunchOnboardingGardenInteraction.SpringField) {
        let snap = snapshot(at: timestamp)
        let dt: TimeInterval
        if let lastStepTimestamp {
            dt = max(0, timestamp - lastStepTimestamp)
        } else {
            dt = 1.0 / 60.0
        }
        lastStepTimestamp = timestamp
        springField.step(dt: dt, size: size, snapshot: snap, reduceMotion: reduceMotion)
        return (snap, springField)
    }
}

struct FirstLaunchOnboardingPointerMonitor: NSViewRepresentable {
    let pointer: FirstLaunchOnboardingGardenPointer
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeNSView(context: Context) -> FirstLaunchOnboardingPointerObserverView {
        let view = FirstLaunchOnboardingPointerObserverView(pointer: pointer)
        view.setMonitoringEnabled(!reduceMotion)
        return view
    }

    func updateNSView(_ nsView: FirstLaunchOnboardingPointerObserverView, context: Context) {
        nsView.setMonitoringEnabled(!reduceMotion)
    }

    static func dismantleNSView(_ nsView: FirstLaunchOnboardingPointerObserverView, coordinator: ()) {
        nsView.stopMonitoring()
    }
}

final class FirstLaunchOnboardingPointerObserverView: NSView {
    private let pointer: FirstLaunchOnboardingGardenPointer
    private var monitoringEnabled = true
    nonisolated(unsafe) private var monitor: Any?

    init(pointer: FirstLaunchOnboardingGardenPointer) {
        self.pointer = pointer
        super.init(frame: .zero)
        setAccessibilityElement(false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        if let monitor {
            NSEvent.removeMonitor(monitor)
        }
    }

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { false }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        if newWindow == nil {
            stopMonitoring()
            pointer.clear()
        }
        super.viewWillMove(toWindow: newWindow)
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        refreshMonitoring()
    }

    func setMonitoringEnabled(_ enabled: Bool) {
        monitoringEnabled = enabled
        if !enabled {
            pointer.reset()
        }
        refreshMonitoring()
    }

    func stopMonitoring() {
        if let monitor {
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
        }
    }

    private func refreshMonitoring() {
        stopMonitoring()
        guard monitoringEnabled, let window else { return }
        // Borderless onboarding windows do not deliver mouseMoved events unless explicitly enabled.
        window.acceptsMouseMovedEvents = true
        // Passive local monitoring lets the garden react even over ScrollView, buttons, and links.
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged, .mouseExited]) { [weak self] event in
            MainActor.assumeIsolated { self?.handle(event) }
            return event
        }
    }

    private func handle(_ event: NSEvent) {
        guard monitoringEnabled, let window, event.window === window else { return }
        guard event.type != .mouseExited else {
            pointer.clear()
            return
        }
        let local = convert(event.locationInWindow, from: nil)
        guard bounds.width > 0, bounds.height > 0, bounds.contains(local) else {
            pointer.clear()
            return
        }
        pointer.record(
            normalizedPoint: CGPoint(x: local.x / bounds.width, y: local.y / bounds.height),
            at: Date.timeIntervalSinceReferenceDate
        )
    }
}

enum FirstLaunchOnboardingAtmosphere {
    enum Stage: Int, CaseIterable, Equatable {
        case morning
        case goldenHour
        case dusk
        case night

        init(page: FirstLaunchOnboardingSession.Page) {
            switch page {
            case .greeting: self = .morning
            case .introduction: self = .goldenHour
            case .permissions: self = .dusk
            case .ready: self = .night
            }
        }
    }

    struct RGBColor: Equatable {
        var red: Double
        var green: Double
        var blue: Double

        var luminance: Double {
            0.2126 * red + 0.7152 * green + 0.0722 * blue
        }

        func color(opacity: Double = 1) -> Color {
            Color(red: red, green: green, blue: blue, opacity: opacity)
        }

        func interpolated(to other: RGBColor, t: Double) -> RGBColor {
            let clamped = min(max(t, 0), 1)
            return RGBColor(
                red: red + (other.red - red) * clamped,
                green: green + (other.green - green) * clamped,
                blue: blue + (other.blue - blue) * clamped
            )
        }
    }

    struct Palette: Equatable {
        let skyTop: RGBColor
        let skyMiddle: RGBColor
        let skyBottom: RGBColor
        let primaryGlow: RGBColor
        let secondaryGlow: RGBColor
        let tertiaryGlow: RGBColor
        let shaftColor: RGBColor
        let horizonTint: RGBColor
        let stemColor: RGBColor
        let leafHighlight: RGBColor
        let petalPrimary: RGBColor
        let petalSecondary: RGBColor
        let petalStroke: RGBColor
        let flowerCenter: RGBColor
        let shaftAngleDegrees: Double
        let skyOpacity: Double
        let glowOpacity: Double
        let shaftOpacity: Double
        let horizonOpacity: Double
        let botanicalOpacity: Double
        let starlightOpacity: Double

        func interpolated(to other: Palette, t: Double) -> Palette {
            let clamped = min(max(t, 0), 1)
            return Palette(
                skyTop: skyTop.interpolated(to: other.skyTop, t: clamped),
                skyMiddle: skyMiddle.interpolated(to: other.skyMiddle, t: clamped),
                skyBottom: skyBottom.interpolated(to: other.skyBottom, t: clamped),
                primaryGlow: primaryGlow.interpolated(to: other.primaryGlow, t: clamped),
                secondaryGlow: secondaryGlow.interpolated(to: other.secondaryGlow, t: clamped),
                tertiaryGlow: tertiaryGlow.interpolated(to: other.tertiaryGlow, t: clamped),
                shaftColor: shaftColor.interpolated(to: other.shaftColor, t: clamped),
                horizonTint: horizonTint.interpolated(to: other.horizonTint, t: clamped),
                stemColor: stemColor.interpolated(to: other.stemColor, t: clamped),
                leafHighlight: leafHighlight.interpolated(to: other.leafHighlight, t: clamped),
                petalPrimary: petalPrimary.interpolated(to: other.petalPrimary, t: clamped),
                petalSecondary: petalSecondary.interpolated(to: other.petalSecondary, t: clamped),
                petalStroke: petalStroke.interpolated(to: other.petalStroke, t: clamped),
                flowerCenter: flowerCenter.interpolated(to: other.flowerCenter, t: clamped),
                shaftAngleDegrees: shaftAngleDegrees + (other.shaftAngleDegrees - shaftAngleDegrees) * clamped,
                skyOpacity: skyOpacity + (other.skyOpacity - skyOpacity) * clamped,
                glowOpacity: glowOpacity + (other.glowOpacity - glowOpacity) * clamped,
                shaftOpacity: shaftOpacity + (other.shaftOpacity - shaftOpacity) * clamped,
                horizonOpacity: horizonOpacity + (other.horizonOpacity - horizonOpacity) * clamped,
                botanicalOpacity: botanicalOpacity + (other.botanicalOpacity - botanicalOpacity) * clamped,
                starlightOpacity: starlightOpacity + (other.starlightOpacity - starlightOpacity) * clamped
            )
        }
    }

    enum FlowerKind: CaseIterable, Equatable {
        case cosmos
        case hydrangea
        case bellflower
        case daisy
        case tulip
    }

    struct FlowerSpec: Equatable {
        let kind: FlowerKind
        let anchorX: Double
        let stemHeight: Double
        let lean: Double
        let bloomRadius: Double
        let petalCount: Int
        let usesSecondaryPetal: Bool
        let depthOpacity: Double
        let swayAmplitude: Double
        let swaySpeed: Double
        let phase: Double
    }

    struct FoliageBladeSpec: Equatable {
        let anchorX: Double
        let height: Double
        let lean: Double
        let width: Double
        let depthOpacity: Double
        let swayAmplitude: Double
        let swaySpeed: Double
        let phase: Double
    }

    struct DriftingPetalSpec: Equatable {
        let baseX: Double
        let baseY: Double
        let length: Double
        let driftRadiusX: Double
        let driftRadiusY: Double
        let speed: Double
        let phase: Double
        let usesSecondaryColor: Bool
    }

    // Framed across the lower garden and side edges with five distinct flower varieties echoing the reference garden.
    static let flowerSpecs: [FlowerSpec] = [
        // Tall arching outer sprays and hydrangeas framing the left and right edges
        FlowerSpec(kind: .bellflower, anchorX: 0.04, stemHeight: 0.44, lean: 0.068, bloomRadius: 24, petalCount: 5, usesSecondaryPetal: false, depthOpacity: 0.74, swayAmplitude: 0.016, swaySpeed: 0.78, phase: 0.4),
        FlowerSpec(kind: .hydrangea, anchorX: 0.11, stemHeight: 0.31, lean: 0.032, bloomRadius: 42, petalCount: 8, usesSecondaryPetal: true, depthOpacity: 0.76, swayAmplitude: 0.012, swaySpeed: 0.86, phase: 1.2),
        FlowerSpec(kind: .daisy, anchorX: 0.19, stemHeight: 0.26, lean: 0.026, bloomRadius: 24, petalCount: 10, usesSecondaryPetal: false, depthOpacity: 0.72, swayAmplitude: 0.013, swaySpeed: 0.96, phase: 2.1),
        FlowerSpec(kind: .hydrangea, anchorX: 0.89, stemHeight: 0.33, lean: -0.034, bloomRadius: 44, petalCount: 8, usesSecondaryPetal: false, depthOpacity: 0.78, swayAmplitude: 0.012, swaySpeed: 0.84, phase: 2.6),
        FlowerSpec(kind: .bellflower, anchorX: 0.96, stemHeight: 0.45, lean: -0.072, bloomRadius: 25, petalCount: 5, usesSecondaryPetal: true, depthOpacity: 0.75, swayAmplitude: 0.017, swaySpeed: 0.76, phase: 3.3),
        FlowerSpec(kind: .daisy, anchorX: 0.81, stemHeight: 0.28, lean: -0.028, bloomRadius: 25, petalCount: 11, usesSecondaryPetal: true, depthOpacity: 0.73, swayAmplitude: 0.013, swaySpeed: 0.92, phase: 4.1),

        // Midground lush garden blooms across corners and lower horizon
        FlowerSpec(kind: .cosmos, anchorX: 0.07, stemHeight: 0.28, lean: 0.036, bloomRadius: 36, petalCount: 6, usesSecondaryPetal: false, depthOpacity: 0.95, swayAmplitude: 0.017, swaySpeed: 0.92, phase: 0.9),
        FlowerSpec(kind: .tulip, anchorX: 0.15, stemHeight: 0.22, lean: 0.018, bloomRadius: 30, petalCount: 5, usesSecondaryPetal: true, depthOpacity: 0.92, swayAmplitude: 0.013, swaySpeed: 1.00, phase: 1.7),
        FlowerSpec(kind: .daisy, anchorX: 0.24, stemHeight: 0.17, lean: 0.020, bloomRadius: 24, petalCount: 10, usesSecondaryPetal: false, depthOpacity: 0.88, swayAmplitude: 0.012, swaySpeed: 1.08, phase: 2.9),
        FlowerSpec(kind: .hydrangea, anchorX: 0.34, stemHeight: 0.12, lean: 0.012, bloomRadius: 32, petalCount: 7, usesSecondaryPetal: true, depthOpacity: 0.82, swayAmplitude: 0.010, swaySpeed: 1.04, phase: 3.6),
        FlowerSpec(kind: .daisy, anchorX: 0.44, stemHeight: 0.10, lean: -0.010, bloomRadius: 21, petalCount: 9, usesSecondaryPetal: false, depthOpacity: 0.78, swayAmplitude: 0.009, swaySpeed: 1.14, phase: 4.7),
        FlowerSpec(kind: .tulip, anchorX: 0.56, stemHeight: 0.11, lean: 0.012, bloomRadius: 24, petalCount: 5, usesSecondaryPetal: true, depthOpacity: 0.80, swayAmplitude: 0.010, swaySpeed: 1.10, phase: 0.6),
        FlowerSpec(kind: .hydrangea, anchorX: 0.66, stemHeight: 0.13, lean: -0.014, bloomRadius: 34, petalCount: 7, usesSecondaryPetal: false, depthOpacity: 0.84, swayAmplitude: 0.010, swaySpeed: 1.02, phase: 1.9),
        FlowerSpec(kind: .daisy, anchorX: 0.75, stemHeight: 0.18, lean: -0.022, bloomRadius: 25, petalCount: 10, usesSecondaryPetal: true, depthOpacity: 0.89, swayAmplitude: 0.012, swaySpeed: 1.06, phase: 4.3),
        FlowerSpec(kind: .tulip, anchorX: 0.84, stemHeight: 0.23, lean: -0.020, bloomRadius: 32, petalCount: 5, usesSecondaryPetal: false, depthOpacity: 0.94, swayAmplitude: 0.014, swaySpeed: 0.96, phase: 1.4),
        FlowerSpec(kind: .cosmos, anchorX: 0.92, stemHeight: 0.29, lean: -0.038, bloomRadius: 38, petalCount: 7, usesSecondaryPetal: true, depthOpacity: 0.96, swayAmplitude: 0.018, swaySpeed: 0.86, phase: 2.8),

        // Foreground crisp blossoms anchoring the bottom garden bed
        FlowerSpec(kind: .tulip, anchorX: 0.02, stemHeight: 0.18, lean: 0.032, bloomRadius: 32, petalCount: 5, usesSecondaryPetal: true, depthOpacity: 1.00, swayAmplitude: 0.015, swaySpeed: 1.02, phase: 5.0),
        FlowerSpec(kind: .hydrangea, anchorX: 0.12, stemHeight: 0.14, lean: 0.015, bloomRadius: 38, petalCount: 8, usesSecondaryPetal: false, depthOpacity: 0.98, swayAmplitude: 0.011, swaySpeed: 0.95, phase: 3.1),
        FlowerSpec(kind: .cosmos, anchorX: 0.29, stemHeight: 0.11, lean: 0.014, bloomRadius: 24, petalCount: 6, usesSecondaryPetal: true, depthOpacity: 0.92, swayAmplitude: 0.011, swaySpeed: 1.12, phase: 0.8),
        FlowerSpec(kind: .cosmos, anchorX: 0.71, stemHeight: 0.12, lean: -0.016, bloomRadius: 25, petalCount: 6, usesSecondaryPetal: false, depthOpacity: 0.93, swayAmplitude: 0.011, swaySpeed: 1.09, phase: 2.2),
        FlowerSpec(kind: .hydrangea, anchorX: 0.88, stemHeight: 0.15, lean: -0.018, bloomRadius: 40, petalCount: 8, usesSecondaryPetal: true, depthOpacity: 0.98, swayAmplitude: 0.012, swaySpeed: 0.94, phase: 5.4),
        FlowerSpec(kind: .bellflower, anchorX: 0.98, stemHeight: 0.22, lean: -0.038, bloomRadius: 22, petalCount: 5, usesSecondaryPetal: false, depthOpacity: 0.98, swayAmplitude: 0.016, swaySpeed: 0.98, phase: 0.2),
    ]

    static let foliageBlades: [FoliageBladeSpec] = [
        FoliageBladeSpec(anchorX: 0.02, height: 0.22, lean: 0.035, width: 15, depthOpacity: 0.78, swayAmplitude: 0.014, swaySpeed: 0.90, phase: 0.3),
        FoliageBladeSpec(anchorX: 0.06, height: 0.19, lean: -0.020, width: 13, depthOpacity: 0.84, swayAmplitude: 0.013, swaySpeed: 1.02, phase: 1.1),
        FoliageBladeSpec(anchorX: 0.10, height: 0.24, lean: 0.026, width: 16, depthOpacity: 0.74, swayAmplitude: 0.015, swaySpeed: 0.85, phase: 2.0),
        FoliageBladeSpec(anchorX: 0.15, height: 0.17, lean: -0.018, width: 12, depthOpacity: 0.86, swayAmplitude: 0.011, swaySpeed: 1.08, phase: 2.8),
        FoliageBladeSpec(anchorX: 0.21, height: 0.16, lean: 0.022, width: 13, depthOpacity: 0.80, swayAmplitude: 0.012, swaySpeed: 0.98, phase: 3.6),
        FoliageBladeSpec(anchorX: 0.27, height: 0.13, lean: -0.015, width: 11, depthOpacity: 0.78, swayAmplitude: 0.010, swaySpeed: 1.12, phase: 4.2),
        FoliageBladeSpec(anchorX: 0.35, height: 0.11, lean: 0.014, width: 11, depthOpacity: 0.74, swayAmplitude: 0.009, swaySpeed: 1.16, phase: 0.7),
        FoliageBladeSpec(anchorX: 0.43, height: 0.10, lean: -0.012, width: 10, depthOpacity: 0.70, swayAmplitude: 0.008, swaySpeed: 1.20, phase: 1.9),
        FoliageBladeSpec(anchorX: 0.51, height: 0.10, lean: 0.012, width: 10, depthOpacity: 0.72, swayAmplitude: 0.009, swaySpeed: 1.18, phase: 2.9),
        FoliageBladeSpec(anchorX: 0.59, height: 0.11, lean: -0.014, width: 11, depthOpacity: 0.74, swayAmplitude: 0.009, swaySpeed: 1.14, phase: 3.8),
        FoliageBladeSpec(anchorX: 0.67, height: 0.13, lean: 0.016, width: 12, depthOpacity: 0.78, swayAmplitude: 0.010, swaySpeed: 1.10, phase: 4.9),
        FoliageBladeSpec(anchorX: 0.74, height: 0.16, lean: -0.022, width: 13, depthOpacity: 0.82, swayAmplitude: 0.012, swaySpeed: 1.00, phase: 0.5),
        FoliageBladeSpec(anchorX: 0.80, height: 0.19, lean: 0.020, width: 13, depthOpacity: 0.84, swayAmplitude: 0.013, swaySpeed: 0.96, phase: 1.6),
        FoliageBladeSpec(anchorX: 0.86, height: 0.23, lean: -0.026, width: 15, depthOpacity: 0.80, swayAmplitude: 0.014, swaySpeed: 0.88, phase: 2.5),
        FoliageBladeSpec(anchorX: 0.92, height: 0.21, lean: 0.018, width: 14, depthOpacity: 0.88, swayAmplitude: 0.014, swaySpeed: 0.94, phase: 3.4),
        FoliageBladeSpec(anchorX: 0.97, height: 0.25, lean: -0.034, width: 16, depthOpacity: 0.82, swayAmplitude: 0.016, swaySpeed: 0.84, phase: 4.6),
    ]

    static let driftingPetals: [DriftingPetalSpec] = [
        DriftingPetalSpec(baseX: 0.13, baseY: 0.64, length: 13, driftRadiusX: 0.026, driftRadiusY: 0.020, speed: 0.42, phase: 0.3, usesSecondaryColor: false),
        DriftingPetalSpec(baseX: 0.25, baseY: 0.78, length: 11, driftRadiusX: 0.022, driftRadiusY: 0.018, speed: 0.48, phase: 1.9, usesSecondaryColor: true),
        DriftingPetalSpec(baseX: 0.09, baseY: 0.46, length: 12, driftRadiusX: 0.024, driftRadiusY: 0.019, speed: 0.38, phase: 1.1, usesSecondaryColor: true),
        DriftingPetalSpec(baseX: 0.38, baseY: 0.84, length: 10, driftRadiusX: 0.028, driftRadiusY: 0.015, speed: 0.46, phase: 3.7, usesSecondaryColor: false),
        DriftingPetalSpec(baseX: 0.76, baseY: 0.74, length: 12, driftRadiusX: 0.025, driftRadiusY: 0.018, speed: 0.44, phase: 3.1, usesSecondaryColor: false),
        DriftingPetalSpec(baseX: 0.87, baseY: 0.60, length: 14, driftRadiusX: 0.028, driftRadiusY: 0.022, speed: 0.39, phase: 4.5, usesSecondaryColor: true),
        DriftingPetalSpec(baseX: 0.91, baseY: 0.44, length: 11, driftRadiusX: 0.022, driftRadiusY: 0.020, speed: 0.41, phase: 5.2, usesSecondaryColor: false),
        DriftingPetalSpec(baseX: 0.50, baseY: 0.86, length: 10, driftRadiusX: 0.030, driftRadiusY: 0.015, speed: 0.50, phase: 2.6, usesSecondaryColor: false),
    ]

    static func palette(
        for stage: Stage,
        colorScheme: ColorScheme,
        reduceTransparency: Bool = false,
        increasedContrast: Bool = false
    ) -> Palette {
        let base: Palette = switch colorScheme {
        case .dark:
            darkPalette(for: stage)
        case .light:
            lightPalette(for: stage)
        @unknown default:
            lightPalette(for: stage)
        }

        let skyOpacity = reduceTransparency ? 1.0 : (increasedContrast ? min(1.0, base.skyOpacity + 0.10) : base.skyOpacity)
        let decorativeScale = increasedContrast ? 0.35 : 1.0
        let botanicalScale = increasedContrast ? 0.50 : 1.0

        return Palette(
            skyTop: base.skyTop,
            skyMiddle: base.skyMiddle,
            skyBottom: base.skyBottom,
            primaryGlow: base.primaryGlow,
            secondaryGlow: base.secondaryGlow,
            tertiaryGlow: base.tertiaryGlow,
            shaftColor: base.shaftColor,
            horizonTint: base.horizonTint,
            stemColor: base.stemColor,
            leafHighlight: base.leafHighlight,
            petalPrimary: base.petalPrimary,
            petalSecondary: base.petalSecondary,
            petalStroke: base.petalStroke,
            flowerCenter: base.flowerCenter,
            shaftAngleDegrees: base.shaftAngleDegrees,
            skyOpacity: skyOpacity,
            glowOpacity: base.glowOpacity * decorativeScale,
            shaftOpacity: base.shaftOpacity * decorativeScale,
            horizonOpacity: base.horizonOpacity * decorativeScale,
            botanicalOpacity: base.botanicalOpacity * botanicalScale,
            starlightOpacity: base.starlightOpacity * decorativeScale
        )
    }

    static func palette(
        forProgress progress: Double,
        colorScheme: ColorScheme,
        reduceTransparency: Bool = false,
        increasedContrast: Bool = false
    ) -> Palette {
        let stages = Stage.allCases
        let clamped = min(max(progress, 0), Double(stages.count - 1))
        let lowerIndex = Int(floor(clamped))
        let upperIndex = min(lowerIndex + 1, stages.count - 1)
        let fraction = clamped - Double(lowerIndex)
        let lower = palette(
            for: stages[lowerIndex],
            colorScheme: colorScheme,
            reduceTransparency: reduceTransparency,
            increasedContrast: increasedContrast
        )
        if lowerIndex == upperIndex { return lower }
        let upper = palette(
            for: stages[upperIndex],
            colorScheme: colorScheme,
            reduceTransparency: reduceTransparency,
            increasedContrast: increasedContrast
        )
        return lower.interpolated(to: upper, t: fraction)
    }

    // Light palettes preserve the Morning → Golden Hour → Dusk → Night hues from the
    // atmospheric window reference while keeping high luminance for crisp dark text.
    private static func lightPalette(for stage: Stage) -> Palette {
        switch stage {
        case .morning:
            Palette(
                skyTop: RGBColor(red: 0.76, green: 0.85, blue: 0.94),
                skyMiddle: RGBColor(red: 0.88, green: 0.92, blue: 0.96),
                skyBottom: RGBColor(red: 0.83, green: 0.88, blue: 0.88),
                primaryGlow: RGBColor(red: 0.60, green: 0.76, blue: 0.93),
                secondaryGlow: RGBColor(red: 0.96, green: 0.98, blue: 1.00),
                tertiaryGlow: RGBColor(red: 0.67, green: 0.79, blue: 0.76),
                shaftColor: RGBColor(red: 1.00, green: 1.00, blue: 0.98),
                horizonTint: RGBColor(red: 0.61, green: 0.71, blue: 0.66),
                stemColor: RGBColor(red: 0.35, green: 0.51, blue: 0.43),
                leafHighlight: RGBColor(red: 0.53, green: 0.69, blue: 0.57),
                petalPrimary: RGBColor(red: 0.99, green: 0.99, blue: 1.00),
                petalSecondary: RGBColor(red: 0.84, green: 0.92, blue: 0.99),
                petalStroke: RGBColor(red: 0.58, green: 0.72, blue: 0.84),
                flowerCenter: RGBColor(red: 0.94, green: 0.79, blue: 0.42),
                shaftAngleDegrees: 22,
                skyOpacity: 0.84,
                glowOpacity: 0.28,
                shaftOpacity: 0.18,
                horizonOpacity: 0.14,
                botanicalOpacity: 0.90,
                starlightOpacity: 0
            )
        case .goldenHour:
            Palette(
                skyTop: RGBColor(red: 0.86, green: 0.82, blue: 0.76),
                skyMiddle: RGBColor(red: 0.93, green: 0.88, blue: 0.79),
                skyBottom: RGBColor(red: 0.83, green: 0.85, blue: 0.77),
                primaryGlow: RGBColor(red: 0.93, green: 0.81, blue: 0.56),
                secondaryGlow: RGBColor(red: 0.98, green: 0.92, blue: 0.79),
                tertiaryGlow: RGBColor(red: 0.68, green: 0.75, blue: 0.64),
                shaftColor: RGBColor(red: 1.00, green: 0.93, blue: 0.74),
                horizonTint: RGBColor(red: 0.52, green: 0.61, blue: 0.42),
                stemColor: RGBColor(red: 0.31, green: 0.44, blue: 0.24),
                leafHighlight: RGBColor(red: 0.49, green: 0.62, blue: 0.34),
                petalPrimary: RGBColor(red: 1.00, green: 0.95, blue: 0.84),
                petalSecondary: RGBColor(red: 0.97, green: 0.82, blue: 0.62),
                petalStroke: RGBColor(red: 0.76, green: 0.58, blue: 0.36),
                flowerCenter: RGBColor(red: 0.88, green: 0.58, blue: 0.24),
                shaftAngleDegrees: 32,
                skyOpacity: 0.85,
                glowOpacity: 0.30,
                shaftOpacity: 0.22,
                horizonOpacity: 0.14,
                botanicalOpacity: 0.92,
                starlightOpacity: 0
            )
        case .dusk:
            Palette(
                skyTop: RGBColor(red: 0.87, green: 0.80, blue: 0.85),
                skyMiddle: RGBColor(red: 0.91, green: 0.84, blue: 0.88),
                skyBottom: RGBColor(red: 0.81, green: 0.79, blue: 0.88),
                primaryGlow: RGBColor(red: 0.87, green: 0.70, blue: 0.76),
                secondaryGlow: RGBColor(red: 0.75, green: 0.70, blue: 0.86),
                tertiaryGlow: RGBColor(red: 0.94, green: 0.84, blue: 0.82),
                shaftColor: RGBColor(red: 0.99, green: 0.90, blue: 0.92),
                horizonTint: RGBColor(red: 0.62, green: 0.55, blue: 0.69),
                stemColor: RGBColor(red: 0.38, green: 0.36, blue: 0.46),
                leafHighlight: RGBColor(red: 0.55, green: 0.50, blue: 0.62),
                petalPrimary: RGBColor(red: 0.97, green: 0.85, blue: 0.89),
                petalSecondary: RGBColor(red: 0.84, green: 0.73, blue: 0.90),
                petalStroke: RGBColor(red: 0.64, green: 0.48, blue: 0.64),
                flowerCenter: RGBColor(red: 0.93, green: 0.72, blue: 0.56),
                shaftAngleDegrees: 16,
                skyOpacity: 0.86,
                glowOpacity: 0.26,
                shaftOpacity: 0.16,
                horizonOpacity: 0.14,
                botanicalOpacity: 0.88,
                starlightOpacity: 0
            )
        case .night:
            Palette(
                skyTop: RGBColor(red: 0.76, green: 0.79, blue: 0.89),
                skyMiddle: RGBColor(red: 0.83, green: 0.85, blue: 0.93),
                skyBottom: RGBColor(red: 0.75, green: 0.77, blue: 0.87),
                primaryGlow: RGBColor(red: 0.57, green: 0.62, blue: 0.82),
                secondaryGlow: RGBColor(red: 0.76, green: 0.78, blue: 0.92),
                tertiaryGlow: RGBColor(red: 0.66, green: 0.64, blue: 0.81),
                shaftColor: RGBColor(red: 0.93, green: 0.95, blue: 1.00),
                horizonTint: RGBColor(red: 0.49, green: 0.52, blue: 0.68),
                stemColor: RGBColor(red: 0.31, green: 0.35, blue: 0.50),
                leafHighlight: RGBColor(red: 0.46, green: 0.50, blue: 0.68),
                petalPrimary: RGBColor(red: 0.92, green: 0.93, blue: 1.00),
                petalSecondary: RGBColor(red: 0.74, green: 0.73, blue: 0.93),
                petalStroke: RGBColor(red: 0.48, green: 0.49, blue: 0.72),
                flowerCenter: RGBColor(red: 0.94, green: 0.86, blue: 0.62),
                shaftAngleDegrees: -18,
                skyOpacity: 0.86,
                glowOpacity: 0.26,
                shaftOpacity: 0.16,
                horizonOpacity: 0.14,
                botanicalOpacity: 0.90,
                starlightOpacity: 0.42
            )
        }
    }

    // Dark palettes keep deep, quiet luminance so light foreground typography stays sharp.
    private static func darkPalette(for stage: Stage) -> Palette {
        switch stage {
        case .morning:
            Palette(
                skyTop: RGBColor(red: 0.11, green: 0.17, blue: 0.24),
                skyMiddle: RGBColor(red: 0.14, green: 0.20, blue: 0.27),
                skyBottom: RGBColor(red: 0.12, green: 0.18, blue: 0.20),
                primaryGlow: RGBColor(red: 0.34, green: 0.56, blue: 0.76),
                secondaryGlow: RGBColor(red: 0.56, green: 0.72, blue: 0.86),
                tertiaryGlow: RGBColor(red: 0.30, green: 0.48, blue: 0.45),
                shaftColor: RGBColor(red: 0.76, green: 0.88, blue: 0.98),
                horizonTint: RGBColor(red: 0.26, green: 0.42, blue: 0.38),
                stemColor: RGBColor(red: 0.29, green: 0.49, blue: 0.43),
                leafHighlight: RGBColor(red: 0.45, green: 0.67, blue: 0.59),
                petalPrimary: RGBColor(red: 0.82, green: 0.91, blue: 0.98),
                petalSecondary: RGBColor(red: 0.62, green: 0.79, blue: 0.92),
                petalStroke: RGBColor(red: 0.92, green: 0.96, blue: 1.00),
                flowerCenter: RGBColor(red: 0.96, green: 0.83, blue: 0.48),
                shaftAngleDegrees: 22,
                skyOpacity: 0.84,
                glowOpacity: 0.22,
                shaftOpacity: 0.11,
                horizonOpacity: 0.14,
                botanicalOpacity: 0.86,
                starlightOpacity: 0
            )
        case .goldenHour:
            Palette(
                skyTop: RGBColor(red: 0.19, green: 0.16, blue: 0.13),
                skyMiddle: RGBColor(red: 0.22, green: 0.18, blue: 0.14),
                skyBottom: RGBColor(red: 0.15, green: 0.16, blue: 0.13),
                primaryGlow: RGBColor(red: 0.76, green: 0.59, blue: 0.34),
                secondaryGlow: RGBColor(red: 0.64, green: 0.52, blue: 0.38),
                tertiaryGlow: RGBColor(red: 0.34, green: 0.42, blue: 0.27),
                shaftColor: RGBColor(red: 0.94, green: 0.79, blue: 0.52),
                horizonTint: RGBColor(red: 0.30, green: 0.38, blue: 0.22),
                stemColor: RGBColor(red: 0.32, green: 0.46, blue: 0.24),
                leafHighlight: RGBColor(red: 0.52, green: 0.65, blue: 0.35),
                petalPrimary: RGBColor(red: 0.95, green: 0.84, blue: 0.62),
                petalSecondary: RGBColor(red: 0.88, green: 0.68, blue: 0.44),
                petalStroke: RGBColor(red: 1.00, green: 0.93, blue: 0.76),
                flowerCenter: RGBColor(red: 0.97, green: 0.71, blue: 0.30),
                shaftAngleDegrees: 32,
                skyOpacity: 0.85,
                glowOpacity: 0.24,
                shaftOpacity: 0.13,
                horizonOpacity: 0.14,
                botanicalOpacity: 0.88,
                starlightOpacity: 0
            )
        case .dusk:
            Palette(
                skyTop: RGBColor(red: 0.20, green: 0.14, blue: 0.19),
                skyMiddle: RGBColor(red: 0.19, green: 0.15, blue: 0.22),
                skyBottom: RGBColor(red: 0.14, green: 0.13, blue: 0.19),
                primaryGlow: RGBColor(red: 0.68, green: 0.42, blue: 0.52),
                secondaryGlow: RGBColor(red: 0.47, green: 0.39, blue: 0.64),
                tertiaryGlow: RGBColor(red: 0.58, green: 0.42, blue: 0.50),
                shaftColor: RGBColor(red: 0.88, green: 0.66, blue: 0.74),
                horizonTint: RGBColor(red: 0.38, green: 0.29, blue: 0.46),
                stemColor: RGBColor(red: 0.36, green: 0.33, blue: 0.46),
                leafHighlight: RGBColor(red: 0.54, green: 0.48, blue: 0.64),
                petalPrimary: RGBColor(red: 0.90, green: 0.70, blue: 0.78),
                petalSecondary: RGBColor(red: 0.72, green: 0.61, blue: 0.86),
                petalStroke: RGBColor(red: 0.98, green: 0.86, blue: 0.90),
                flowerCenter: RGBColor(red: 0.96, green: 0.77, blue: 0.58),
                shaftAngleDegrees: 16,
                skyOpacity: 0.86,
                glowOpacity: 0.22,
                shaftOpacity: 0.11,
                horizonOpacity: 0.14,
                botanicalOpacity: 0.85,
                starlightOpacity: 0
            )
        case .night:
            Palette(
                skyTop: RGBColor(red: 0.10, green: 0.11, blue: 0.16),
                skyMiddle: RGBColor(red: 0.13, green: 0.13, blue: 0.20),
                skyBottom: RGBColor(red: 0.08, green: 0.09, blue: 0.13),
                primaryGlow: RGBColor(red: 0.34, green: 0.35, blue: 0.55),
                secondaryGlow: RGBColor(red: 0.50, green: 0.50, blue: 0.62),
                tertiaryGlow: RGBColor(red: 0.26, green: 0.29, blue: 0.46),
                shaftColor: RGBColor(red: 0.78, green: 0.80, blue: 0.94),
                horizonTint: RGBColor(red: 0.18, green: 0.20, blue: 0.34),
                stemColor: RGBColor(red: 0.25, green: 0.30, blue: 0.46),
                leafHighlight: RGBColor(red: 0.40, green: 0.46, blue: 0.66),
                petalPrimary: RGBColor(red: 0.74, green: 0.76, blue: 0.96),
                petalSecondary: RGBColor(red: 0.58, green: 0.58, blue: 0.84),
                petalStroke: RGBColor(red: 0.90, green: 0.92, blue: 1.00),
                flowerCenter: RGBColor(red: 0.96, green: 0.89, blue: 0.64),
                shaftAngleDegrees: -18,
                skyOpacity: 0.88,
                glowOpacity: 0.24,
                shaftOpacity: 0.11,
                horizonOpacity: 0.14,
                botanicalOpacity: 0.88,
                starlightOpacity: 0.65
            )
        }
    }
}

struct FirstLaunchOnboardingAtmosphereLayer: View {
    let page: FirstLaunchOnboardingSession.Page
    var pointer: FirstLaunchOnboardingGardenPointer? = nil
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast
    @State private var animatedStageProgress: Double

    init(page: FirstLaunchOnboardingSession.Page, pointer: FirstLaunchOnboardingGardenPointer? = nil) {
        self.page = page
        self.pointer = pointer
        _animatedStageProgress = State(initialValue: Double(FirstLaunchOnboardingAtmosphere.Stage(page: page).rawValue))
    }

    var body: some View {
        let targetProgress = Double(FirstLaunchOnboardingAtmosphere.Stage(page: page).rawValue)
        FirstLaunchOnboardingAtmosphereCanvas(
            stageProgress: animatedStageProgress,
            colorScheme: colorScheme,
            reduceMotion: reduceMotion,
            reduceTransparency: reduceTransparency,
            increasedContrast: contrast == .increased,
            pointer: pointer
        )
        .onChange(of: targetProgress) { _, next in
            if reduceMotion {
                animatedStageProgress = next
            } else {
                withAnimation(.smooth(duration: 0.85)) {
                    animatedStageProgress = next
                }
            }
        }
    }
}

private enum FirstLaunchOnboardingBloomSpriteCache {
    struct Key: Hashable {
        let kind: FirstLaunchOnboardingAtmosphere.FlowerKind
        let petalCount: Int
        let usesSecondary: Bool
        let paletteSignature: Int
    }

    @MainActor
    private static var cache: [Key: CGImage] = [:]

    @MainActor
    static func sprite(
        kind: FirstLaunchOnboardingAtmosphere.FlowerKind,
        petalCount: Int,
        usesSecondary: Bool,
        palette: FirstLaunchOnboardingAtmosphere.Palette,
        unitPetalPath: CGPath
    ) -> CGImage? {
        let sig = paletteSignature(palette)
        let key = Key(kind: kind, petalCount: petalCount, usesSecondary: usesSecondary, paletteSignature: sig)
        if let existing = cache[key] {
            return existing
        }
        if cache.count >= 64 {
            cache.removeAll(keepingCapacity: true)
        }
        guard let rendered = renderSprite(
            kind: kind,
            petalCount: petalCount,
            usesSecondary: usesSecondary,
            palette: palette,
            unitPetalPath: unitPetalPath
        ) else { return nil }
        cache[key] = rendered
        return rendered
    }

    private static func paletteSignature(_ p: FirstLaunchOnboardingAtmosphere.Palette) -> Int {
        func q(_ c: FirstLaunchOnboardingAtmosphere.RGBColor) -> Int {
            (Int((c.red * 31).rounded()) << 10) | (Int((c.green * 31).rounded()) << 5) | Int((c.blue * 31).rounded())
        }
        var hasher = Hasher()
        hasher.combine(q(p.petalPrimary))
        hasher.combine(q(p.petalSecondary))
        hasher.combine(q(p.petalStroke))
        hasher.combine(q(p.flowerCenter))
        return hasher.finalize()
    }

    private static func cgColor(_ rgb: FirstLaunchOnboardingAtmosphere.RGBColor, alpha: Double) -> CGColor {
        CGColor(srgbRed: rgb.red, green: rgb.green, blue: rgb.blue, alpha: alpha)
    }

    private static func renderSprite(
        kind: FirstLaunchOnboardingAtmosphere.FlowerKind,
        petalCount: Int,
        usesSecondary: Bool,
        palette: FirstLaunchOnboardingAtmosphere.Palette,
        unitPetalPath: CGPath
    ) -> CGImage? {
        let px = 144
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: px,
            height: px,
            bitsPerComponent: 8,
            bytesPerRow: px * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }

        // Flip to SwiftUI top-left coordinates centered at (px/2, px/2) with logical radius 52.
        ctx.translateBy(x: Double(px) * 0.5, y: Double(px) * 0.5)
        ctx.scaleBy(x: 1, y: -1)
        let r = 50.0
        let primary = usesSecondary ? palette.petalSecondary : palette.petalPrimary
        let secondary = usesSecondary ? palette.petalPrimary : palette.petalSecondary

        func drawPetal(angle: Double, length: Double, width: Double, fill: CGColor, stroke: CGColor, lineWidth: Double) {
            ctx.saveGState()
            ctx.rotate(by: angle)
            ctx.scaleBy(x: width, y: length)
            ctx.addPath(unitPetalPath)
            ctx.setFillColor(fill)
            ctx.fillPath()
            ctx.restoreGState()

            ctx.saveGState()
            ctx.rotate(by: angle)
            var t = CGAffineTransform(scaleX: width, y: length)
            if let scaled = unitPetalPath.copy(using: &t) {
                ctx.addPath(scaled)
                ctx.setStrokeColor(stroke)
                ctx.setLineWidth(lineWidth)
                ctx.strokePath()
            }
            ctx.restoreGState()
        }

        switch kind {
        case .cosmos:
            let count = max(petalCount, 3)
            let step = (Double.pi * 2) / Double(count)
            for idx in 0..<count {
                drawPetal(
                    angle: Double(idx) * step,
                    length: r,
                    width: r * 0.58,
                    fill: cgColor(primary, alpha: 0.94),
                    stroke: cgColor(palette.petalStroke, alpha: 0.52),
                    lineWidth: 1.4
                )
            }
            for idx in 0..<count {
                drawPetal(
                    angle: (Double(idx) + 0.5) * step,
                    length: r * 0.56,
                    width: r * 0.52,
                    fill: cgColor(primary, alpha: 0.86),
                    stroke: cgColor(palette.petalStroke, alpha: 0.38),
                    lineWidth: 1.1
                )
            }
            let coreR = r * 0.24
            ctx.setFillColor(cgColor(palette.flowerCenter, alpha: 0.95))
            ctx.fillEllipse(in: CGRect(x: -coreR, y: -coreR, width: coreR * 2, height: coreR * 2))

        case .hydrangea:
            let outerRing = max(petalCount, 6)
            let floretSize = r * 0.42
            let ringRadius = r * 0.52
            func drawFloret(cx: Double, cy: Double, size: Double, rot: Double, fill: FirstLaunchOnboardingAtmosphere.RGBColor, alpha: Double) {
                ctx.saveGState()
                ctx.translateBy(x: cx, y: cy)
                for pIdx in 0..<4 {
                    drawPetal(
                        angle: rot + Double(pIdx) * (Double.pi / 2),
                        length: size,
                        width: size * 0.82,
                        fill: cgColor(fill, alpha: alpha),
                        stroke: cgColor(palette.petalStroke, alpha: alpha * 0.42),
                        lineWidth: 1.0
                    )
                }
                let dotR = size * 0.20
                ctx.setFillColor(cgColor(palette.flowerCenter, alpha: alpha))
                ctx.fillEllipse(in: CGRect(x: -dotR, y: -dotR, width: dotR * 2, height: dotR * 2))
                ctx.restoreGState()
            }
            for idx in 0..<outerRing {
                let angle = (Double(idx) / Double(outerRing)) * Double.pi * 2
                drawFloret(
                    cx: cos(angle) * ringRadius,
                    cy: sin(angle) * ringRadius * 0.88,
                    size: floretSize,
                    rot: angle + 0.35,
                    fill: idx.isMultiple(of: 2) ? primary : secondary,
                    alpha: 0.90
                )
            }
            let inner: [(Double, Double, Double)] = [(-0.20, -0.14, 0.2), (0.20, -0.10, 0.8), (0.0, 0.16, 1.3), (0.0, -0.02, 0.5)]
            for (idx, item) in inner.enumerated() {
                drawFloret(
                    cx: item.0 * r,
                    cy: item.1 * r,
                    size: floretSize * 0.92,
                    rot: item.2,
                    fill: idx.isMultiple(of: 2) ? secondary : primary,
                    alpha: 0.96
                )
            }

        case .daisy:
            let count = max(petalCount, 8)
            let step = (Double.pi * 2) / Double(count)
            for idx in 0..<count {
                drawPetal(
                    angle: Double(idx) * step,
                    length: r,
                    width: r * 0.28,
                    fill: cgColor(primary, alpha: 0.94),
                    stroke: cgColor(palette.petalStroke, alpha: 0.42),
                    lineWidth: 1.1
                )
            }
            let diskR = r * 0.30
            ctx.setFillColor(cgColor(palette.flowerCenter, alpha: 0.95))
            ctx.fillEllipse(in: CGRect(x: -diskR, y: -diskR, width: diskR * 2, height: diskR * 2))

        case .tulip:
            // Anchor tulip cup base near sprite center so rotation pivots from stem tip.
            let cupH = r * 1.12
            let cupW = r * 0.78
            ctx.translateBy(x: 0, y: cupH * 0.42)
            drawPetal(
                angle: 0,
                length: cupH,
                width: cupW * 0.92,
                fill: cgColor(primary, alpha: 0.95),
                stroke: cgColor(palette.petalStroke, alpha: 0.45),
                lineWidth: 1.2
            )
            for side: Double in [-1, 1] {
                drawPetal(
                    angle: side * 22.0 * .pi / 180.0,
                    length: cupH * 0.92,
                    width: cupW * 0.74,
                    fill: cgColor(secondary, alpha: 0.92),
                    stroke: cgColor(palette.petalStroke, alpha: 0.52),
                    lineWidth: 1.2
                )
            }

        case .bellflower:
            return nil
        }

        return ctx.makeImage()
    }
}

struct FirstLaunchOnboardingAtmosphereCanvas: View, Animatable {
    var stageProgress: Double
    let colorScheme: ColorScheme
    let reduceMotion: Bool
    let reduceTransparency: Bool
    let increasedContrast: Bool
    var pointer: FirstLaunchOnboardingGardenPointer? = nil
    var staticSnapshot: FirstLaunchOnboardingGardenInteraction.Snapshot? = nil
    var staticTime: TimeInterval? = nil

    nonisolated var animatableData: Double {
        get { stageProgress }
        set { stageProgress = newValue }
    }

    private static let starSeeds: [(x: Double, y: Double, radius: Double, speed: Double, phase: Double)] = [
        (0.14, 0.18, 1.4, 0.70, 0.2),
        (0.27, 0.12, 1.1, 0.55, 1.4),
        (0.41, 0.24, 1.6, 0.62, 2.7),
        (0.62, 0.15, 1.2, 0.80, 0.9),
        (0.76, 0.22, 1.5, 0.58, 3.5),
        (0.86, 0.14, 1.1, 0.74, 2.1),
        (0.19, 0.36, 1.0, 0.66, 4.2),
        (0.81, 0.38, 1.3, 0.52, 5.1),
    ]

    var body: some View {
        let palette = FirstLaunchOnboardingAtmosphere.palette(
            forProgress: stageProgress,
            colorScheme: colorScheme,
            reduceTransparency: reduceTransparency,
            increasedContrast: increasedContrast
        )
        ZStack {
            // Keep the full-screen atmospheric sky gradients in an independent cached GPU layer
            // so pointer interaction only redraws the lightweight botanical foreground.
            skyCanvas(palette: palette)
                .drawingGroup(opaque: reduceTransparency)

            if palette.botanicalOpacity > 0.01 {
                if reduceMotion {
                    gardenCanvas(
                        palette: palette,
                        time: 0,
                        snapshot: .empty,
                        staticField: FirstLaunchOnboardingGardenInteraction.SpringField()
                    )
                } else if let staticTime {
                    gardenCanvas(
                        palette: palette,
                        time: staticTime,
                        snapshot: staticSnapshot ?? .empty,
                        staticField: nil
                    )
                } else {
                    TimelineView(.animation(minimumInterval: 1 / 60)) { context in
                        let now = context.date.timeIntervalSinceReferenceDate
                        gardenCanvas(
                            palette: palette,
                            time: now,
                            snapshot: staticSnapshot,
                            staticField: nil
                        )
                    }
                }
            }
        }
    }

    private func skyCanvas(palette: FirstLaunchOnboardingAtmosphere.Palette) -> some View {
        Canvas(opaque: reduceTransparency) { context, size in
            guard size.width > 0, size.height > 0 else { return }
            let rect = CGRect(origin: .zero, size: size)

            context.fill(
                Path(rect),
                with: .linearGradient(
                    Gradient(stops: [
                        .init(color: palette.skyTop.color(opacity: palette.skyOpacity), location: 0.0),
                        .init(color: palette.skyMiddle.color(opacity: palette.skyOpacity * 0.96), location: 0.54),
                        .init(color: palette.skyBottom.color(opacity: palette.skyOpacity), location: 1.0),
                    ]),
                    startPoint: CGPoint(x: size.width * 0.42, y: 0),
                    endPoint: CGPoint(x: size.width * 0.58, y: size.height)
                )
            )

            let minDim = min(size.width, size.height)
            let orbs: [(cx: Double, cy: Double, radius: Double, color: FirstLaunchOnboardingAtmosphere.RGBColor, weight: Double)] = [
                (0.24, 0.34, max(size.width * 0.44, minDim * 0.58), palette.primaryGlow, 1.0),
                (0.76, 0.26, max(size.width * 0.40, minDim * 0.52), palette.secondaryGlow, 0.85),
                (0.52, 0.74, max(size.width * 0.46, minDim * 0.54), palette.tertiaryGlow, 0.72),
            ]

            for orb in orbs {
                let center = CGPoint(x: size.width * orb.cx, y: size.height * orb.cy)
                let alpha = palette.glowOpacity * orb.weight
                let circleRect = CGRect(
                    x: center.x - orb.radius,
                    y: center.y - orb.radius,
                    width: orb.radius * 2,
                    height: orb.radius * 2
                )
                context.fill(
                    Path(ellipseIn: circleRect),
                    with: .radialGradient(
                        Gradient(stops: [
                            .init(color: orb.color.color(opacity: alpha), location: 0.0),
                            .init(color: orb.color.color(opacity: alpha * 0.42), location: 0.45),
                            .init(color: orb.color.color(opacity: 0), location: 1.0),
                        ]),
                        center: center,
                        startRadius: 0,
                        endRadius: orb.radius
                    )
                )
            }

            if palette.shaftOpacity > 0.005 {
                let angle = Angle.degrees(palette.shaftAngleDegrees)
                let diagonal = hypot(size.width, size.height)
                for index in 0..<2 {
                    let offsetX = (index == 0 ? -0.18 : 0.16) * size.width
                    let beamWidth = size.width * (index == 0 ? 0.24 : 0.16)
                    let beamAlpha = palette.shaftOpacity * (index == 0 ? 1.0 : 0.65)
                    var beamContext = context
                    beamContext.translateBy(x: size.width * 0.5 + offsetX, y: size.height * 0.42)
                    beamContext.rotate(by: angle)
                    let beamRect = CGRect(
                        x: -beamWidth / 2,
                        y: -diagonal * 0.65,
                        width: beamWidth,
                        height: diagonal * 1.3
                    )
                    beamContext.fill(
                        Path(beamRect),
                        with: .linearGradient(
                            Gradient(stops: [
                                .init(color: palette.shaftColor.color(opacity: 0), location: 0.0),
                                .init(color: palette.shaftColor.color(opacity: beamAlpha), location: 0.5),
                                .init(color: palette.shaftColor.color(opacity: 0), location: 1.0),
                            ]),
                            startPoint: CGPoint(x: beamRect.minX, y: 0),
                            endPoint: CGPoint(x: beamRect.maxX, y: 0)
                        )
                    )
                }
            }

            if palette.horizonOpacity > 0.005 {
                for layerIndex in 0..<2 {
                    let center = CGPoint(
                        x: size.width * (layerIndex == 0 ? 0.34 : 0.72),
                        y: size.height * 1.06
                    )
                    let radius = max(size.width * 0.42, size.height * 0.30)
                    let alpha = palette.horizonOpacity * (layerIndex == 0 ? 1.0 : 0.82)
                    let veilRect = CGRect(
                        x: center.x - radius,
                        y: center.y - radius * 0.72,
                        width: radius * 2,
                        height: radius * 1.44
                    )
                    context.fill(
                        Path(ellipseIn: veilRect),
                        with: .radialGradient(
                            Gradient(stops: [
                                .init(color: palette.horizonTint.color(opacity: alpha), location: 0.0),
                                .init(color: palette.horizonTint.color(opacity: alpha * 0.35), location: 0.55),
                                .init(color: palette.horizonTint.color(opacity: 0), location: 1.0),
                            ]),
                            center: center,
                            startRadius: 0,
                            endRadius: radius
                        )
                    )
                }
            }

            if palette.starlightOpacity > 0.01 {
                for star in Self.starSeeds {
                    let alpha = palette.starlightOpacity * 0.85
                    let point = CGPoint(x: size.width * star.x, y: size.height * star.y)
                    let glowRadius = star.radius * 4.5
                    let glowRect = CGRect(
                        x: point.x - glowRadius,
                        y: point.y - glowRadius,
                        width: glowRadius * 2,
                        height: glowRadius * 2
                    )
                    context.fill(
                        Path(ellipseIn: glowRect),
                        with: .radialGradient(
                            Gradient(stops: [
                                .init(color: palette.shaftColor.color(opacity: alpha), location: 0.0),
                                .init(color: palette.shaftColor.color(opacity: 0), location: 1.0),
                            ]),
                            center: point,
                            startRadius: 0,
                            endRadius: glowRadius
                        )
                    )
                }
            }
        }
    }

    private func gardenCanvas(
        palette: FirstLaunchOnboardingAtmosphere.Palette,
        time: TimeInterval,
        snapshot explicitSnapshot: FirstLaunchOnboardingGardenInteraction.Snapshot?,
        staticField: FirstLaunchOnboardingGardenInteraction.SpringField?
    ) -> some View {
        Canvas(opaque: false) { context, size in
            guard size.width > 0, size.height > 0 else { return }

            let activeSnapshot: FirstLaunchOnboardingGardenInteraction.Snapshot
            let field: FirstLaunchOnboardingGardenInteraction.SpringField
            if let staticField {
                activeSnapshot = explicitSnapshot ?? .empty
                field = staticField
            } else if let explicitSnapshot {
                activeSnapshot = explicitSnapshot
                var simulated = FirstLaunchOnboardingGardenInteraction.SpringField()
                if explicitSnapshot.pointer != nil && !reduceMotion {
                    for _ in 0..<8 {
                        simulated.step(dt: 1.0 / 60.0, size: size, snapshot: explicitSnapshot, reduceMotion: false)
                    }
                }
                field = simulated
            } else if let pointer {
                let stepped = pointer.advanceField(at: time, size: size, reduceMotion: reduceMotion)
                activeSnapshot = stepped.snapshot
                field = stepped.field
            } else {
                activeSnapshot = .empty
                field = FirstLaunchOnboardingGardenInteraction.SpringField()
            }

            drawBotanicalGarden(
                in: &context,
                size: size,
                palette: palette,
                time: reduceMotion ? 0 : time,
                snapshot: reduceMotion ? .empty : activeSnapshot,
                field: field
            )
        }
    }

    private func drawBotanicalGarden(
        in context: inout GraphicsContext,
        size: CGSize,
        palette: FirstLaunchOnboardingAtmosphere.Palette,
        time: TimeInterval,
        snapshot: FirstLaunchOnboardingGardenInteraction.Snapshot,
        field: FirstLaunchOnboardingGardenInteraction.SpringField
    ) {
        let scale = min(max(min(size.width, size.height) / 900, 0.72), 1.35)

        drawFoliageBed(in: &context, size: size, scale: scale, palette: palette, time: time, field: field)

        for (index, spec) in FirstLaunchOnboardingAtmosphere.flowerSpecs.enumerated() {
            let alpha = palette.botanicalOpacity * spec.depthOpacity
            let swayOffset = sin(time * spec.swaySpeed + spec.phase) * size.width * spec.swayAmplitude
            let base = CGPoint(x: size.width * spec.anchorX, y: size.height + 16)
            let restingTip = CGPoint(
                x: base.x + size.width * spec.lean + swayOffset,
                y: size.height * (1.0 - spec.stemHeight)
            )
            let response = field.flowerResponse(at: index)
            let tip = CGPoint(x: restingTip.x + response.offsetX, y: restingTip.y + response.offsetY)
            let archLift = spec.kind == .bellflower ? 0.64 : 0.48
            let curvePull: Double = spec.kind == .bellflower ? (spec.lean >= 0 ? -38 : 38) : (spec.lean >= 0 ? -16 : 16)
            let control = CGPoint(
                x: (base.x + tip.x) * 0.5 + swayOffset * 0.35 + curvePull * scale + response.offsetX * 0.28,
                y: base.y - (base.y - tip.y) * archLift
            )

            var stem = Path()
            stem.move(to: base)
            stem.addQuadCurve(to: tip, control: control)
            context.stroke(
                stem,
                with: .color(palette.stemColor.color(opacity: alpha * 0.92)),
                style: StrokeStyle(lineWidth: 2.4 * scale * (0.7 + spec.depthOpacity * 0.35), lineCap: .round)
            )

            drawLeafPair(
                in: &context,
                base: base,
                control: control,
                tip: tip,
                scale: scale * (0.75 + spec.depthOpacity * 0.3),
                palette: palette,
                alpha: alpha
            )

            let bloomRadius = spec.bloomRadius * scale
            let swayRotation = sin(time * spec.swaySpeed * 0.9 + spec.phase) * 0.08 + response.rotation
            if spec.kind == .bellflower {
                drawBellflowerSpray(
                    in: &context,
                    base: base,
                    control: control,
                    tip: tip,
                    bellSize: bloomRadius,
                    leaningRight: spec.lean >= 0,
                    swayRotation: swayRotation,
                    usesSecondaryPetal: spec.usesSecondaryPetal,
                    palette: palette,
                    alpha: alpha
                )
            } else if let sprite = FirstLaunchOnboardingBloomSpriteCache.sprite(
                kind: spec.kind,
                petalCount: spec.petalCount,
                usesSecondary: spec.usesSecondaryPetal,
                palette: palette,
                unitPetalPath: Self.unitPetalPath.cgPath
            ) {
                let drawRadius = bloomRadius * (72.0 / 50.0)
                let rotation: Double = switch spec.kind {
                case .hydrangea: spec.phase + swayRotation * 0.6
                case .tulip: (spec.lean * 2.4) + swayRotation
                default: spec.phase + swayRotation
                }
                var bloomContext = context
                bloomContext.opacity = alpha
                bloomContext.translateBy(x: tip.x, y: tip.y)
                bloomContext.rotate(by: .radians(rotation))
                let target = CGRect(
                    x: -drawRadius,
                    y: spec.kind == .tulip ? -drawRadius * 1.32 : -drawRadius,
                    width: drawRadius * 2,
                    height: drawRadius * 2
                )
                bloomContext.draw(Image(decorative: sprite, scale: 2), in: target)
            }
        }

        for petal in FirstLaunchOnboardingAtmosphere.driftingPetals {
            let basePosition = CGPoint(
                x: size.width * (petal.baseX + sin(time * petal.speed + petal.phase) * petal.driftRadiusX),
                y: size.height * (petal.baseY + cos(time * petal.speed * 0.82 + petal.phase) * petal.driftRadiusY)
            )
            let drift = FirstLaunchOnboardingGardenInteraction.petalDriftOffset(
                position: basePosition,
                size: size,
                snapshot: snapshot,
                time: time,
                reduceMotion: reduceMotion
            )
            let px = basePosition.x + drift.width
            let py = basePosition.y + drift.height
            let angle = petal.phase + sin(time * petal.speed * 1.1 + petal.phase) * 0.45 + drift.width * 0.025
            let petalLen = petal.length * scale
            let petalColor = petal.usesSecondaryColor ? palette.petalSecondary : palette.petalPrimary
            let alpha = palette.botanicalOpacity * 0.78

            var petalContext = context
            petalContext.translateBy(x: px, y: py)
            petalContext.rotate(by: .radians(angle))
            let path = petalPath(length: petalLen, width: petalLen * 0.56)
            petalContext.fill(path, with: .color(petalColor.color(opacity: alpha * 0.88)))
        }
    }

    private func drawFoliageBed(
        in context: inout GraphicsContext,
        size: CGSize,
        scale: Double,
        palette: FirstLaunchOnboardingAtmosphere.Palette,
        time: TimeInterval,
        field: FirstLaunchOnboardingGardenInteraction.SpringField
    ) {
        for (index, blade) in FirstLaunchOnboardingAtmosphere.foliageBlades.enumerated() {
            let alpha = palette.botanicalOpacity * blade.depthOpacity * 0.85
            let sway = sin(time * blade.swaySpeed + blade.phase) * size.width * blade.swayAmplitude
            let base = CGPoint(x: size.width * blade.anchorX, y: size.height + 14)
            let restingTip = CGPoint(
                x: base.x + size.width * blade.lean + sway,
                y: size.height * (1.0 - blade.height)
            )
            let response = field.bladeResponse(at: index)
            let tip = CGPoint(x: restingTip.x + response.offsetX, y: restingTip.y + response.offsetY)
            let midY = base.y - (base.y - tip.y) * 0.52
            let halfW = blade.width * scale * 0.5
            var path = Path()
            path.move(to: CGPoint(x: base.x - halfW, y: base.y))
            path.addQuadCurve(
                to: tip,
                control: CGPoint(x: (base.x + tip.x) * 0.5 - halfW * 1.15 + response.offsetX * 0.28, y: midY)
            )
            path.addQuadCurve(
                to: CGPoint(x: base.x + halfW, y: base.y),
                control: CGPoint(x: (base.x + tip.x) * 0.5 + halfW * 0.85 + response.offsetX * 0.28, y: midY)
            )
            path.closeSubpath()
            let fill = index.isMultiple(of: 2) ? palette.stemColor : palette.leafHighlight
            context.fill(path, with: .color(fill.color(opacity: alpha * 0.88)))
        }
    }

    private func drawLeafPair(
        in context: inout GraphicsContext,
        base: CGPoint,
        control: CGPoint,
        tip: CGPoint,
        scale: Double,
        palette: FirstLaunchOnboardingAtmosphere.Palette,
        alpha: Double
    ) {
        let attachments: [(t: Double, side: Double, length: Double)] = [
            (0.36, -1, 40 * scale),
            (0.58, 1, 32 * scale),
        ]
        for leaf in attachments {
            let oneMinus = 1 - leaf.t
            let origin = CGPoint(
                x: oneMinus * oneMinus * base.x + 2 * oneMinus * leaf.t * control.x + leaf.t * leaf.t * tip.x,
                y: oneMinus * oneMinus * base.y + 2 * oneMinus * leaf.t * control.y + leaf.t * leaf.t * tip.y
            )
            var leafContext = context
            leafContext.translateBy(x: origin.x, y: origin.y)
            leafContext.rotate(by: .degrees(leaf.side * 46))
            let path = leafPath(length: leaf.length, width: leaf.length * 0.38)
            leafContext.fill(path, with: .color(palette.leafHighlight.color(opacity: alpha * 0.80)))
        }
    }

    private func drawBellflowerSpray(
        in context: inout GraphicsContext,
        base: CGPoint,
        control: CGPoint,
        tip: CGPoint,
        bellSize: Double,
        leaningRight: Bool,
        swayRotation: Double,
        usesSecondaryPetal: Bool,
        palette: FirstLaunchOnboardingAtmosphere.Palette,
        alpha: Double
    ) {
        let stops: [(t: Double, scale: Double)] = [
            (0.66, 1.05),
            (0.79, 0.92),
            (0.91, 0.78),
            (1.00, 0.62),
        ]
        let primary = usesSecondaryPetal ? palette.petalSecondary : palette.petalPrimary
        let hangTilt = (leaningRight ? 0.22 : -0.22) + swayRotation * 1.3

        for (idx, stop) in stops.enumerated() {
            let oneMinus = 1 - stop.t
            let anchor = CGPoint(
                x: oneMinus * oneMinus * base.x + 2 * oneMinus * stop.t * control.x + stop.t * stop.t * tip.x,
                y: oneMinus * oneMinus * base.y + 2 * oneMinus * stop.t * control.y + stop.t * stop.t * tip.y
            )
            let size = bellSize * stop.scale
            let pedicelEnd = CGPoint(
                x: anchor.x + (leaningRight ? 6 : -6) * stop.scale,
                y: anchor.y + 7 * stop.scale
            )
            var pedicel = Path()
            pedicel.move(to: anchor)
            pedicel.addQuadCurve(
                to: pedicelEnd,
                control: CGPoint(x: pedicelEnd.x, y: anchor.y)
            )
            context.stroke(
                pedicel,
                with: .color(palette.leafHighlight.color(opacity: alpha * 0.85)),
                lineWidth: 1.2
            )

            var bellContext = context
            bellContext.translateBy(x: pedicelEnd.x, y: pedicelEnd.y)
            bellContext.rotate(by: .radians(hangTilt + Double(idx) * 0.04))
            let bell = bellPath(length: size, width: size * 0.86)
            bellContext.fill(bell, with: .color(primary.color(opacity: alpha * 0.94)))
            bellContext.stroke(
                bell,
                with: .color(palette.petalStroke.color(opacity: alpha * 0.50)),
                lineWidth: 0.75
            )
            let stamenRect = CGRect(x: -size * 0.10, y: size * 0.86, width: size * 0.20, height: size * 0.20)
            bellContext.fill(Path(ellipseIn: stamenRect), with: .color(palette.flowerCenter.color(opacity: alpha * 0.92)))
        }
    }

    private static let unitBellPath: Path = {
        var path = Path()
        path.move(to: .zero)
        path.addCurve(
            to: CGPoint(x: -0.56, y: 0.90),
            control1: CGPoint(x: -0.46, y: 0.14),
            control2: CGPoint(x: -0.42, y: 0.68)
        )
        path.addQuadCurve(
            to: CGPoint(x: 0, y: 1),
            control: CGPoint(x: -0.24, y: 0.82)
        )
        path.addQuadCurve(
            to: CGPoint(x: 0.56, y: 0.90),
            control: CGPoint(x: 0.24, y: 0.82)
        )
        path.addCurve(
            to: .zero,
            control1: CGPoint(x: 0.42, y: 0.68),
            control2: CGPoint(x: 0.46, y: 0.14)
        )
        path.closeSubpath()
        return path
    }()

    private static let unitPetalPath: Path = {
        var path = Path()
        path.move(to: .zero)
        path.addCurve(
            to: CGPoint(x: 0, y: -1),
            control1: CGPoint(x: -0.72, y: -0.30),
            control2: CGPoint(x: -0.52, y: -0.94)
        )
        path.addCurve(
            to: .zero,
            control1: CGPoint(x: 0.52, y: -0.94),
            control2: CGPoint(x: 0.72, y: -0.30)
        )
        path.closeSubpath()
        return path
    }()

    private static let unitLeafPath: Path = {
        var path = Path()
        path.move(to: .zero)
        path.addQuadCurve(
            to: CGPoint(x: 0, y: -1),
            control: CGPoint(x: -1, y: -0.46)
        )
        path.addQuadCurve(
            to: .zero,
            control: CGPoint(x: 1, y: -0.46)
        )
        path.closeSubpath()
        return path
    }()

    private func bellPath(length: Double, width: Double) -> Path {
        Self.unitBellPath.applying(CGAffineTransform(scaleX: width, y: length))
    }

    private func petalPath(length: Double, width: Double) -> Path {
        Self.unitPetalPath.applying(CGAffineTransform(scaleX: width, y: length))
    }

    private func leafPath(length: Double, width: Double) -> Path {
        Self.unitLeafPath.applying(CGAffineTransform(scaleX: width, y: length))
    }
}
