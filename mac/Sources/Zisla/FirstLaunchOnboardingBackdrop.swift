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
    struct Impulse: Equatable, Sendable {
        let point: CGPoint
        let velocity: CGVector
        let timestamp: TimeInterval
    }

    struct Snapshot: Equatable, Sendable {
        let pointer: CGPoint?
        let velocity: CGVector
        let impulses: [Impulse]

        static let empty = Snapshot(pointer: nil, velocity: .zero, impulses: [])
    }

    struct PlantResponse: Equatable, Sendable {
        let offsetX: Double
        let offsetY: Double
        let rotation: Double
        let bloomScale: Double
        let glowIntensity: Double

        static let zero = PlantResponse(offsetX: 0, offsetY: 0, rotation: 0, bloomScale: 1, glowIntensity: 0)
    }

    struct BrushedPetal: Equatable, Sendable {
        let position: CGPoint
        let angle: Double
        let length: Double
        let opacity: Double
        let usesSecondaryColor: Bool
    }

    static let impulseLifetime: TimeInterval = 1.35
    static let maxImpulses = 18
    static let brushedPetalLifetime: TimeInterval = 1.1
    static let brushedPetalSpeedThreshold: Double = 0.16
    static let maxBrushedPetals = 28

    static func flowerResponse(
        anchor: CGPoint,
        tip: CGPoint,
        size: CGSize,
        snapshot: Snapshot,
        time: TimeInterval,
        reduceMotion: Bool
    ) -> PlantResponse {
        guard !reduceMotion, size.width.isFinite, size.height.isFinite, size.width > 0, size.height > 0 else {
            return .zero
        }
        let radius = max(170.0, min(size.width, size.height) * 0.24)
        var dx = 0.0
        var dy = 0.0
        var rotation = 0.0
        var bloomBoost = 0.0
        var glow = 0.0

        let velX = clamp(snapshot.velocity.dx, min: -3.5, max: 3.5) * size.width
        let velY = clamp(snapshot.velocity.dy, min: -3.5, max: 3.5) * size.height

        if let pointer = snapshot.pointer, pointer.x.isFinite, pointer.y.isFinite {
            let px = pointer.x * size.width
            let py = pointer.y * size.height
            let midX = (anchor.x + tip.x) * 0.5
            let midY = (anchor.y + tip.y) * 0.5
            let tipDist = hypot(tip.x - px, tip.y - py)
            let midDist = hypot(midX - px, midY - py)
            let dist = min(tipDist, midDist * 1.12)
            if dist < radius {
                let ratio = 1 - dist / radius
                let falloff = ratio * ratio
                let awayScale = smoothstep(tipDist / 32)
                let awayX = tipDist > 0.001 ? ((tip.x - px) / tipDist) * awayScale : 0
                let awayY = tipDist > 0.001 ? ((tip.y - py) / tipDist) * awayScale : 0
                dx += awayX * falloff * 22 + velX * falloff * 0.022
                dy += awayY * falloff * 9 + velY * falloff * 0.010
                rotation += awayX * falloff * 0.22 + velX * falloff * 0.00028
                bloomBoost = max(bloomBoost, falloff * 0.18)
                glow = max(glow, falloff)
            }
        }

        let waveRadius = radius * 1.15
        for impulse in snapshot.impulses {
            let age = time - impulse.timestamp
            guard age >= 0, age < impulseLifetime else { continue }
            let ix = impulse.point.x * size.width
            let iy = impulse.point.y * size.height
            let dist = hypot(tip.x - ix, tip.y - iy)
            guard dist < waveRadius else { continue }
            let ratio = 1 - dist / waveRadius
            let falloff = ratio * ratio
            let wave = exp(-3.1 * age) * cos(8.8 * age)
            let kickX = clamp(impulse.velocity.dx * 16 + (tip.x - ix) * 0.14, min: -34, max: 34)
            let kickY = clamp(impulse.velocity.dy * 7 + (tip.y - iy) * 0.07, min: -14, max: 14)
            dx += kickX * falloff * wave
            dy += kickY * falloff * wave
            rotation += (kickX / 120) * falloff * wave
            let residual = exp(-2.8 * age) * falloff
            bloomBoost = max(bloomBoost, residual * 0.12)
            glow = max(glow, residual * 0.55)
        }

        return PlantResponse(
            offsetX: clamp(dx, min: -46, max: 46),
            offsetY: clamp(dy, min: -20, max: 20),
            rotation: clamp(rotation, min: -0.38, max: 0.38),
            bloomScale: clamp(1 + bloomBoost, min: 1.0, max: 1.22),
            glowIntensity: clamp(glow, min: 0.0, max: 1.0)
        )
    }

    static func bladeResponse(
        base: CGPoint,
        tip: CGPoint,
        size: CGSize,
        snapshot: Snapshot,
        time: TimeInterval,
        reduceMotion: Bool
    ) -> PlantResponse {
        guard !reduceMotion, size.width.isFinite, size.height.isFinite, size.width > 0, size.height > 0 else {
            return .zero
        }
        let radius = max(145.0, min(size.width, size.height) * 0.20)
        var dx = 0.0
        var dy = 0.0
        var glow = 0.0
        let velX = clamp(snapshot.velocity.dx, min: -3.5, max: 3.5) * size.width

        if let pointer = snapshot.pointer, pointer.x.isFinite, pointer.y.isFinite {
            let px = pointer.x * size.width
            let py = pointer.y * size.height
            let dist = hypot(tip.x - px, tip.y - py)
            if dist < radius {
                let ratio = 1 - dist / radius
                let falloff = ratio * ratio
                let awayX = dist > 0.001 ? ((tip.x - px) / dist) * smoothstep(dist / 26) : 0
                dx += awayX * falloff * 24 + velX * falloff * 0.018
                dy += falloff * 5
                glow = max(glow, falloff * 0.85)
            }
        }

        let waveRadius = radius * 1.1
        for impulse in snapshot.impulses {
            let age = time - impulse.timestamp
            guard age >= 0, age < impulseLifetime else { continue }
            let ix = impulse.point.x * size.width
            let iy = impulse.point.y * size.height
            let dist = hypot(tip.x - ix, tip.y - iy)
            guard dist < waveRadius else { continue }
            let ratio = 1 - dist / waveRadius
            let falloff = ratio * ratio
            let wave = exp(-3.6 * age) * cos(10.5 * age)
            let kickX = clamp(impulse.velocity.dx * 18 + (tip.x - ix) * 0.16, min: -36, max: 36)
            dx += kickX * falloff * wave
            dy += abs(kickX) * 0.08 * falloff * max(0, wave)
            glow = max(glow, exp(-3.2 * age) * falloff * 0.45)
        }

        return PlantResponse(
            offsetX: clamp(dx, min: -42, max: 42),
            offsetY: clamp(dy, min: -16, max: 16),
            rotation: clamp(dx / 140, min: -0.32, max: 0.32),
            bloomScale: 1,
            glowIntensity: clamp(glow, min: 0, max: 1)
        )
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
        let radius = max(140.0, min(size.width, size.height) * 0.20)
        let px = pointer.x * size.width
        let py = pointer.y * size.height
        let dx = position.x - px
        let dy = position.y - py
        let dist = hypot(dx, dy)
        guard dist < radius, dist > 0.001 else { return .zero }
        let ratio = 1 - dist / radius
        let falloff = ratio * ratio
        let vx = clamp(snapshot.velocity.dx, min: -3, max: 3)
        let vy = clamp(snapshot.velocity.dy, min: -3, max: 3)
        let swirlX = -dy / dist * 10
        let swirlY = dx / dist * 10
        return CGSize(
            width: clamp((dx / dist) * 26 * falloff + vx * 24 * falloff + swirlX * falloff * sin(time * 2), min: -48, max: 48),
            height: clamp((dy / dist) * 18 * falloff + vy * 18 * falloff + swirlY * falloff * cos(time * 2), min: -36, max: 36)
        )
    }

    static func brushedPetals(
        flowers: [FirstLaunchOnboardingAtmosphere.FlowerSpec],
        size: CGSize,
        snapshot: Snapshot,
        time: TimeInterval,
        reduceMotion: Bool
    ) -> [BrushedPetal] {
        guard !reduceMotion, size.width > 0, size.height > 0 else { return [] }
        let scale = min(max(min(size.width, size.height) / 900, 0.72), 1.35)
        let radius = max(170.0, min(size.width, size.height) * 0.24) * 0.72
        var result: [BrushedPetal] = []

        for (impulseIndex, impulse) in snapshot.impulses.reversed().enumerated() {
            let age = time - impulse.timestamp
            guard age >= 0.02, age < brushedPetalLifetime else { continue }
            let speed = hypot(impulse.velocity.dx, impulse.velocity.dy)
            guard speed >= brushedPetalSpeedThreshold else { continue }
            let ix = impulse.point.x * size.width
            let iy = impulse.point.y * size.height

            for (flowerIndex, spec) in flowers.enumerated() {
                let tipX = size.width * (spec.anchorX + spec.lean)
                let tipY = size.height * (1.0 - spec.stemHeight)
                let dist = hypot(tipX - ix, tipY - iy)
                guard dist < radius else { continue }

                let progress = age / brushedPetalLifetime
                let emitCount = speed > 0.75 ? 2 : 1
                for slot in 0..<emitCount {
                    let seed = Double((impulseIndex * 7 + flowerIndex * 13 + slot * 5) % 19) / 19.0
                    let side = slot == 0 ? 1.0 : -1.0
                    let launchX = clamp(impulse.velocity.dx, min: -2.2, max: 2.2) * size.width * 0.14
                    let launchY = clamp(impulse.velocity.dy, min: -1.8, max: 1.8) * size.height * 0.08
                    let driftX = launchX * (1 - pow(1 - progress, 2)) + sin(age * 4.2 + seed * 6.28) * 14 * side
                    let driftY = launchY * progress - (26 + seed * 28) * progress + progress * progress * 16
                    let fadeIn = smoothstep(progress / 0.10)
                    let fadeOut = 1 - smoothstep((progress - 0.55) / 0.45)
                    let opacity = fadeIn * fadeOut * 0.88
                    guard opacity > 0.01 else { continue }
                    result.append(BrushedPetal(
                        position: CGPoint(x: tipX + driftX, y: tipY + driftY),
                        angle: seed * .pi * 2 + age * 2.8 * side,
                        length: (8.5 + seed * 5.0) * scale,
                        opacity: opacity,
                        usesSecondaryColor: (flowerIndex + slot).isMultiple(of: 2) ? !spec.usesSecondaryPetal : spec.usesSecondaryPetal
                    ))
                    if result.count >= maxBrushedPetals { return result }
                }
            }
        }
        return result
    }

    static func lightParallax(snapshot: Snapshot, reduceMotion: Bool) -> CGSize {
        guard !reduceMotion, let pointer = snapshot.pointer, pointer.x.isFinite, pointer.y.isFinite else {
            return .zero
        }
        return CGSize(
            width: clamp((Double(pointer.x) - 0.5) * 0.056, min: -0.028, max: 0.028),
            height: clamp((Double(pointer.y) - 0.5) * 0.044, min: -0.022, max: 0.022)
        )
    }

    private static func clamp(_ value: Double, min lower: Double, max upper: Double) -> Double {
        Swift.min(Swift.max(value, lower), upper)
    }

    private static func smoothstep(_ raw: Double) -> Double {
        let t = clamp(raw, min: 0, max: 1)
        return t * t * (3 - 2 * t)
    }
}

@MainActor
final class FirstLaunchOnboardingGardenPointer {
    // Plain mutable state avoids triggering SwiftUI body invalidations on high-frequency pointer moves.
    private var pointer: CGPoint?
    private var velocity: CGVector = .zero
    private var lastTimestamp: TimeInterval?
    private var impulses: [FirstLaunchOnboardingGardenInteraction.Impulse] = []

    func record(normalizedPoint: CGPoint, at timestamp: TimeInterval) {
        guard normalizedPoint.x.isFinite, normalizedPoint.y.isFinite, timestamp.isFinite else { return }
        let clamped = CGPoint(
            x: min(max(normalizedPoint.x, 0), 1),
            y: min(max(normalizedPoint.y, 0), 1)
        )
        if let previous = pointer, let lastTimestamp, timestamp > lastTimestamp {
            let dt = max(timestamp - lastTimestamp, 1.0 / 240.0)
            let rawVX = (clamped.x - previous.x) / dt
            let rawVY = (clamped.y - previous.y) / dt
            velocity = CGVector(
                dx: velocity.dx * 0.45 + min(max(rawVX, -4.5), 4.5) * 0.55,
                dy: velocity.dy * 0.45 + min(max(rawVY, -4.5), 4.5) * 0.55
            )
            let moved = hypot(clamped.x - previous.x, clamped.y - previous.y)
            let sinceLastImpulse = impulses.last.map { timestamp - $0.timestamp } ?? .infinity
            if moved >= 0.014 || sinceLastImpulse >= 0.045 {
                impulses.append(.init(point: clamped, velocity: velocity, timestamp: timestamp))
                if impulses.count > FirstLaunchOnboardingGardenInteraction.maxImpulses {
                    impulses.removeFirst(impulses.count - FirstLaunchOnboardingGardenInteraction.maxImpulses)
                }
            }
        } else {
            velocity = .zero
        }
        pointer = clamped
        lastTimestamp = timestamp
        prune(at: timestamp)
    }

    func clear() {
        pointer = nil
        velocity = .zero
        lastTimestamp = nil
    }

    func reset() {
        clear()
        impulses.removeAll()
    }

    func snapshot(at timestamp: TimeInterval) -> FirstLaunchOnboardingGardenInteraction.Snapshot {
        prune(at: timestamp)
        let activeVelocity: CGVector
        if let lastTimestamp, timestamp - lastTimestamp > 0.16 {
            activeVelocity = .zero
        } else {
            activeVelocity = velocity
        }
        return FirstLaunchOnboardingGardenInteraction.Snapshot(
            pointer: pointer,
            velocity: activeVelocity,
            impulses: impulses
        )
    }

    private func prune(at timestamp: TimeInterval) {
        let lifetime = FirstLaunchOnboardingGardenInteraction.impulseLifetime
        impulses.removeAll { impulse in
            let age = timestamp - impulse.timestamp
            return age < 0 || age >= lifetime
        }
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
        guard monitoringEnabled, window != nil else { return }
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
        if reduceMotion {
            canvas(palette: palette, time: 0, snapshot: .empty)
        } else if let staticTime {
            canvas(palette: palette, time: staticTime, snapshot: staticSnapshot ?? .empty)
        } else {
            TimelineView(.animation(minimumInterval: 1 / 60)) { context in
                let now = context.date.timeIntervalSinceReferenceDate
                let snapshot = staticSnapshot ?? pointer?.snapshot(at: now) ?? .empty
                canvas(palette: palette, time: now, snapshot: snapshot)
            }
        }
    }

    private func canvas(
        palette: FirstLaunchOnboardingAtmosphere.Palette,
        time: TimeInterval,
        snapshot: FirstLaunchOnboardingGardenInteraction.Snapshot
    ) -> some View {
        Canvas(opaque: reduceTransparency, colorMode: .linear, rendersAsynchronously: true) { context, size in
            guard size.width > 0, size.height > 0 else { return }
            let rect = CGRect(origin: .zero, size: size)
            let phase = reduceMotion ? 0 : time * 0.22
            let parallax = FirstLaunchOnboardingGardenInteraction.lightParallax(snapshot: snapshot, reduceMotion: reduceMotion)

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
                (
                    0.24 + sin(phase * 0.85) * 0.045 + parallax.width,
                    0.34 + cos(phase * 0.65) * 0.04 + parallax.height,
                    max(size.width * 0.44, minDim * 0.58),
                    palette.primaryGlow,
                    1.0
                ),
                (
                    0.76 + cos(phase * 0.72 + 1.1) * 0.045 - parallax.width * 0.75,
                    0.26 + sin(phase * 0.58 + 0.6) * 0.035 + parallax.height * 0.65,
                    max(size.width * 0.40, minDim * 0.52),
                    palette.secondaryGlow,
                    0.85
                ),
                (
                    0.52 + sin(phase * 0.52 + 2.3) * 0.05 + parallax.width * 0.5,
                    0.74 + cos(phase * 0.60 + 1.8) * 0.03 + parallax.height * 0.4,
                    max(size.width * 0.46, minDim * 0.54),
                    palette.tertiaryGlow,
                    0.72
                ),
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
                    let drift = sin(phase * (0.48 + Double(index) * 0.16) + Double(index) * 2.1) * size.width * 0.035
                    let offsetX = (index == 0 ? -0.18 : 0.16) * size.width + drift + parallax.width * size.width * 0.9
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

            if !reduceMotion, let hoverPoint = snapshot.pointer, hoverPoint.x.isFinite, hoverPoint.y.isFinite {
                let haloCenter = CGPoint(x: hoverPoint.x * size.width, y: hoverPoint.y * size.height)
                let haloRadius = max(140, minDim * 0.26)
                let haloAlpha = (colorScheme == .dark ? 0.14 : 0.18) * (increasedContrast ? 0.35 : 1.0)
                let haloRect = CGRect(
                    x: haloCenter.x - haloRadius,
                    y: haloCenter.y - haloRadius,
                    width: haloRadius * 2,
                    height: haloRadius * 2
                )
                context.fill(
                    Path(ellipseIn: haloRect),
                    with: .radialGradient(
                        Gradient(stops: [
                            .init(color: palette.shaftColor.color(opacity: haloAlpha), location: 0.0),
                            .init(color: palette.petalPrimary.color(opacity: haloAlpha * 0.42), location: 0.48),
                            .init(color: .clear, location: 1.0),
                        ]),
                        center: haloCenter,
                        startRadius: 0,
                        endRadius: haloRadius
                    )
                )
            }

            if palette.horizonOpacity > 0.005 {
                for layerIndex in 0..<2 {
                    let sway = sin(phase * (0.75 + Double(layerIndex) * 0.25) + Double(layerIndex) * 1.6) * size.width * 0.03
                    let center = CGPoint(
                        x: size.width * (layerIndex == 0 ? 0.34 : 0.72) + sway,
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

            if palette.botanicalOpacity > 0.01 {
                drawBotanicalGarden(
                    in: &context,
                    size: size,
                    palette: palette,
                    time: reduceMotion ? 0 : time,
                    snapshot: reduceMotion ? .empty : snapshot
                )
            }

            if palette.starlightOpacity > 0.01 {
                for star in Self.starSeeds {
                    let pulse = reduceMotion ? 0.85 : (0.55 + 0.45 * sin(time * star.speed + star.phase))
                    let alpha = palette.starlightOpacity * pulse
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

    private func drawBotanicalGarden(
        in context: inout GraphicsContext,
        size: CGSize,
        palette: FirstLaunchOnboardingAtmosphere.Palette,
        time: TimeInterval,
        snapshot: FirstLaunchOnboardingGardenInteraction.Snapshot
    ) {
        let scale = min(max(min(size.width, size.height) / 900, 0.72), 1.35)

        drawFoliageBed(in: &context, size: size, scale: scale, palette: palette, time: time, snapshot: snapshot)

        for spec in FirstLaunchOnboardingAtmosphere.flowerSpecs {
            let alpha = palette.botanicalOpacity * spec.depthOpacity
            let swayOffset = sin(time * spec.swaySpeed + spec.phase) * size.width * spec.swayAmplitude
            let base = CGPoint(x: size.width * spec.anchorX, y: size.height + 16)
            let restingTip = CGPoint(
                x: base.x + size.width * spec.lean + swayOffset,
                y: size.height * (1.0 - spec.stemHeight)
            )
            let response = FirstLaunchOnboardingGardenInteraction.flowerResponse(
                anchor: base,
                tip: restingTip,
                size: size,
                snapshot: snapshot,
                time: time,
                reduceMotion: reduceMotion
            )
            let tip = CGPoint(x: restingTip.x + response.offsetX, y: restingTip.y + response.offsetY)
            let archLift = spec.kind == .bellflower ? 0.64 : 0.48
            let curvePull: Double = spec.kind == .bellflower ? (spec.lean >= 0 ? -38 : 38) : (spec.lean >= 0 ? -16 : 16)
            let control = CGPoint(
                x: (base.x + tip.x) * 0.5 + swayOffset * 0.35 + curvePull * scale + response.offsetX * 0.25,
                y: base.y - (base.y - tip.y) * archLift
            )

            var stem = Path()
            stem.move(to: base)
            stem.addQuadCurve(to: tip, control: control)
            context.stroke(
                stem,
                with: .linearGradient(
                    Gradient(colors: [
                        palette.stemColor.color(opacity: alpha * 0.95),
                        palette.leafHighlight.color(opacity: min(1, alpha * (0.85 + response.glowIntensity * 0.2))),
                    ]),
                    startPoint: base,
                    endPoint: tip
                ),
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

            let bloomRadius = spec.bloomRadius * scale * response.bloomScale
            if response.glowIntensity > 0.02 {
                let auraRadius = bloomRadius * (2.15 + response.glowIntensity * 0.5)
                let auraAlpha = response.glowIntensity * (increasedContrast ? 0.14 : (colorScheme == .dark ? 0.34 : 0.28)) * spec.depthOpacity
                let auraRect = CGRect(
                    x: tip.x - auraRadius,
                    y: tip.y - auraRadius,
                    width: auraRadius * 2,
                    height: auraRadius * 2
                )
                context.fill(
                    Path(ellipseIn: auraRect),
                    with: .radialGradient(
                        Gradient(stops: [
                            .init(color: palette.flowerCenter.color(opacity: auraAlpha * 0.9), location: 0.0),
                            .init(color: palette.petalPrimary.color(opacity: auraAlpha * 0.55), location: 0.42),
                            .init(color: .clear, location: 1.0),
                        ]),
                        center: tip,
                        startRadius: 0,
                        endRadius: auraRadius
                    )
                )
            }

            let swayRotation = sin(time * spec.swaySpeed * 0.9 + spec.phase) * 0.08 + response.rotation
            let bloomAlpha = min(1, alpha + response.glowIntensity * 0.12)
            switch spec.kind {
            case .cosmos:
                drawCosmosBloom(
                    in: &context,
                    center: tip,
                    radius: bloomRadius,
                    petalCount: spec.petalCount,
                    rotation: spec.phase + swayRotation,
                    usesSecondaryPetal: spec.usesSecondaryPetal,
                    palette: palette,
                    alpha: bloomAlpha
                )
            case .hydrangea:
                drawHydrangeaCluster(
                    in: &context,
                    center: tip,
                    radius: bloomRadius,
                    floretCount: spec.petalCount,
                    rotation: spec.phase + swayRotation * 0.6,
                    usesSecondaryPetal: spec.usesSecondaryPetal,
                    palette: palette,
                    alpha: bloomAlpha
                )
            case .bellflower:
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
                    alpha: bloomAlpha
                )
            case .daisy:
                drawDaisyBloom(
                    in: &context,
                    center: tip,
                    radius: bloomRadius,
                    petalCount: spec.petalCount,
                    rotation: spec.phase + swayRotation,
                    usesSecondaryPetal: spec.usesSecondaryPetal,
                    palette: palette,
                    alpha: bloomAlpha
                )
            case .tulip:
                drawTulipBloom(
                    in: &context,
                    center: tip,
                    radius: bloomRadius,
                    tilt: (spec.lean * 2.4) + swayRotation,
                    usesSecondaryPetal: spec.usesSecondaryPetal,
                    palette: palette,
                    alpha: bloomAlpha
                )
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
            petalContext.fill(
                path,
                with: .linearGradient(
                    Gradient(colors: [
                        petalColor.color(opacity: alpha),
                        petalColor.color(opacity: alpha * 0.65),
                    ]),
                    startPoint: CGPoint(x: 0, y: 0),
                    endPoint: CGPoint(x: 0, y: -petalLen)
                )
            )
            petalContext.stroke(
                path,
                with: .color(palette.petalStroke.color(opacity: alpha * 0.45)),
                lineWidth: 0.75
            )
        }

        for brushed in FirstLaunchOnboardingGardenInteraction.brushedPetals(
            flowers: FirstLaunchOnboardingAtmosphere.flowerSpecs,
            size: size,
            snapshot: snapshot,
            time: time,
            reduceMotion: reduceMotion
        ) {
            let petalColor = brushed.usesSecondaryColor ? palette.petalSecondary : palette.petalPrimary
            let alpha = palette.botanicalOpacity * brushed.opacity
            var petalContext = context
            petalContext.translateBy(x: brushed.position.x, y: brushed.position.y)
            petalContext.rotate(by: .radians(brushed.angle))
            let path = petalPath(length: brushed.length, width: brushed.length * 0.58)
            petalContext.fill(
                path,
                with: .linearGradient(
                    Gradient(colors: [
                        petalColor.color(opacity: alpha),
                        palette.flowerCenter.color(opacity: alpha * 0.42),
                    ]),
                    startPoint: .zero,
                    endPoint: CGPoint(x: 0, y: -brushed.length)
                )
            )
            petalContext.stroke(
                path,
                with: .color(palette.petalStroke.color(opacity: alpha * 0.55)),
                lineWidth: 0.7
            )
            let speckRadius = brushed.length * 0.14
            petalContext.fill(
                Path(ellipseIn: CGRect(x: -speckRadius * 2, y: -brushed.length * 0.5, width: speckRadius * 2, height: speckRadius * 2)),
                with: .color(palette.flowerCenter.color(opacity: alpha * 0.72))
            )
        }
    }

    private func drawFoliageBed(
        in context: inout GraphicsContext,
        size: CGSize,
        scale: Double,
        palette: FirstLaunchOnboardingAtmosphere.Palette,
        time: TimeInterval,
        snapshot: FirstLaunchOnboardingGardenInteraction.Snapshot
    ) {
        for blade in FirstLaunchOnboardingAtmosphere.foliageBlades {
            let alpha = palette.botanicalOpacity * blade.depthOpacity * 0.85
            let sway = sin(time * blade.swaySpeed + blade.phase) * size.width * blade.swayAmplitude
            let base = CGPoint(x: size.width * blade.anchorX, y: size.height + 14)
            let restingTip = CGPoint(
                x: base.x + size.width * blade.lean + sway,
                y: size.height * (1.0 - blade.height)
            )
            let response = FirstLaunchOnboardingGardenInteraction.bladeResponse(
                base: base,
                tip: restingTip,
                size: size,
                snapshot: snapshot,
                time: time,
                reduceMotion: reduceMotion
            )
            let tip = CGPoint(x: restingTip.x + response.offsetX, y: restingTip.y + response.offsetY)
            let midY = base.y - (base.y - tip.y) * 0.52
            let halfW = blade.width * scale * 0.5
            var path = Path()
            path.move(to: CGPoint(x: base.x - halfW, y: base.y))
            path.addQuadCurve(
                to: tip,
                control: CGPoint(x: (base.x + tip.x) * 0.5 - halfW * 1.15 + response.offsetX * 0.25, y: midY)
            )
            path.addQuadCurve(
                to: CGPoint(x: base.x + halfW, y: base.y),
                control: CGPoint(x: (base.x + tip.x) * 0.5 + halfW * 0.85 + response.offsetX * 0.25, y: midY)
            )
            path.closeSubpath()
            context.fill(
                path,
                with: .linearGradient(
                    Gradient(colors: [
                        palette.stemColor.color(opacity: alpha),
                        palette.leafHighlight.color(opacity: min(1, alpha * (0.82 + response.glowIntensity * 0.25))),
                    ]),
                    startPoint: base,
                    endPoint: tip
                )
            )
            if response.glowIntensity > 0.02 {
                context.stroke(
                    path,
                    with: .color(palette.leafHighlight.color(opacity: response.glowIntensity * 0.45)),
                    lineWidth: 0.9
                )
            }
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
            leafContext.fill(
                path,
                with: .linearGradient(
                    Gradient(colors: [
                        palette.stemColor.color(opacity: alpha * 0.88),
                        palette.leafHighlight.color(opacity: alpha * 0.78),
                    ]),
                    startPoint: .zero,
                    endPoint: CGPoint(x: 0, y: -leaf.length)
                )
            )
            leafContext.stroke(
                path,
                with: .color(palette.leafHighlight.color(opacity: alpha * 0.55)),
                lineWidth: 0.8
            )
        }
    }

    private func drawCosmosBloom(
        in context: inout GraphicsContext,
        center: CGPoint,
        radius: Double,
        petalCount: Int,
        rotation: Double,
        usesSecondaryPetal: Bool,
        palette: FirstLaunchOnboardingAtmosphere.Palette,
        alpha: Double
    ) {
        let outerBase = usesSecondaryPetal ? palette.petalSecondary : palette.petalPrimary
        let outerTip = usesSecondaryPetal ? palette.petalPrimary : palette.petalSecondary
        let step = (Double.pi * 2) / Double(max(petalCount, 3))

        // Crisp outer petals
        for index in 0..<petalCount {
            let angle = rotation + Double(index) * step
            var petalContext = context
            petalContext.translateBy(x: center.x, y: center.y)
            petalContext.rotate(by: .radians(angle))
            let path = petalPath(length: radius, width: radius * 0.58)
            petalContext.fill(
                path,
                with: .linearGradient(
                    Gradient(colors: [
                        outerTip.color(opacity: alpha * 0.92),
                        outerBase.color(opacity: alpha * 0.96),
                    ]),
                    startPoint: CGPoint(x: 0, y: -radius * 0.12),
                    endPoint: CGPoint(x: 0, y: -radius)
                )
            )
            petalContext.stroke(
                path,
                with: .color(palette.petalStroke.color(opacity: alpha * 0.52)),
                lineWidth: 0.85
            )
        }

        // Offset inner petals for crisp botanical layering
        let innerRadius = radius * 0.56
        for index in 0..<petalCount {
            let angle = rotation + (Double(index) + 0.5) * step
            var petalContext = context
            petalContext.translateBy(x: center.x, y: center.y)
            petalContext.rotate(by: .radians(angle))
            let path = petalPath(length: innerRadius, width: innerRadius * 0.52)
            petalContext.fill(
                path,
                with: .color(outerBase.color(opacity: alpha * 0.86))
            )
            petalContext.stroke(
                path,
                with: .color(palette.petalStroke.color(opacity: alpha * 0.38)),
                lineWidth: 0.65
            )
        }

        // Crisp center disk and stamens
        let coreRadius = radius * 0.24
        let coreRect = CGRect(
            x: center.x - coreRadius,
            y: center.y - coreRadius,
            width: coreRadius * 2,
            height: coreRadius * 2
        )
        context.fill(
            Path(ellipseIn: coreRect),
            with: .radialGradient(
                Gradient(colors: [
                    palette.flowerCenter.color(opacity: alpha),
                    palette.flowerCenter.color(opacity: alpha * 0.72),
                ]),
                center: center,
                startRadius: 0,
                endRadius: coreRadius
            )
        )
        context.stroke(
            Path(ellipseIn: coreRect),
            with: .color(palette.petalStroke.color(opacity: alpha * 0.45)),
            lineWidth: 0.7
        )
    }

    private func drawHydrangeaCluster(
        in context: inout GraphicsContext,
        center: CGPoint,
        radius: Double,
        floretCount: Int,
        rotation: Double,
        usesSecondaryPetal: Bool,
        palette: FirstLaunchOnboardingAtmosphere.Palette,
        alpha: Double
    ) {
        let outerRing = max(floretCount, 6)
        let floretSize = radius * 0.42
        let ringRadius = radius * 0.52
        let primary = usesSecondaryPetal ? palette.petalSecondary : palette.petalPrimary
        let secondary = usesSecondaryPetal ? palette.petalPrimary : palette.petalSecondary

        for index in 0..<outerRing {
            let angle = rotation + (Double(index) / Double(outerRing)) * Double.pi * 2
            let offset = CGPoint(
                x: center.x + cos(angle) * ringRadius,
                y: center.y + sin(angle) * ringRadius * 0.88
            )
            drawHydrangeaFloret(
                in: &context,
                center: offset,
                radius: floretSize,
                rotation: angle + 0.35,
                fill: index.isMultiple(of: 2) ? primary : secondary,
                palette: palette,
                alpha: alpha * 0.90
            )
        }

        let innerOffsets: [(dx: Double, dy: Double, angle: Double)] = [
            (-0.20, -0.14, 0.2),
            (0.20, -0.10, 0.8),
            (0.0, 0.16, 1.3),
            (0.0, -0.02, 0.5),
        ]
        for (idx, item) in innerOffsets.enumerated() {
            let point = CGPoint(x: center.x + item.dx * radius, y: center.y + item.dy * radius)
            drawHydrangeaFloret(
                in: &context,
                center: point,
                radius: floretSize * 0.92,
                rotation: rotation + item.angle,
                fill: idx.isMultiple(of: 2) ? secondary : primary,
                palette: palette,
                alpha: alpha * 0.96
            )
        }
    }

    private func drawHydrangeaFloret(
        in context: inout GraphicsContext,
        center: CGPoint,
        radius: Double,
        rotation: Double,
        fill: FirstLaunchOnboardingAtmosphere.RGBColor,
        palette: FirstLaunchOnboardingAtmosphere.Palette,
        alpha: Double
    ) {
        for petalIndex in 0..<4 {
            let angle = rotation + Double(petalIndex) * (Double.pi / 2)
            var floretContext = context
            floretContext.translateBy(x: center.x, y: center.y)
            floretContext.rotate(by: .radians(angle))
            let path = petalPath(length: radius, width: radius * 0.82)
            floretContext.fill(path, with: .color(fill.color(opacity: alpha)))
            floretContext.stroke(
                path,
                with: .color(palette.petalStroke.color(opacity: alpha * 0.42)),
                lineWidth: 0.65
            )
        }
        let dotRadius = radius * 0.20
        let dotRect = CGRect(
            x: center.x - dotRadius,
            y: center.y - dotRadius,
            width: dotRadius * 2,
            height: dotRadius * 2
        )
        context.fill(Path(ellipseIn: dotRect), with: .color(palette.flowerCenter.color(opacity: alpha)))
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
        let secondary = usesSecondaryPetal ? palette.petalPrimary : palette.petalSecondary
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
            bellContext.fill(
                bell,
                with: .linearGradient(
                    Gradient(colors: [
                        secondary.color(opacity: alpha * 0.95),
                        primary.color(opacity: alpha * 0.92),
                    ]),
                    startPoint: .zero,
                    endPoint: CGPoint(x: 0, y: size)
                )
            )
            bellContext.stroke(
                bell,
                with: .color(palette.petalStroke.color(opacity: alpha * 0.50)),
                lineWidth: 0.75
            )
            let stamenRect = CGRect(x: -size * 0.10, y: size * 0.86, width: size * 0.20, height: size * 0.20)
            bellContext.fill(Path(ellipseIn: stamenRect), with: .color(palette.flowerCenter.color(opacity: alpha * 0.92)))
        }
    }

    private func drawDaisyBloom(
        in context: inout GraphicsContext,
        center: CGPoint,
        radius: Double,
        petalCount: Int,
        rotation: Double,
        usesSecondaryPetal: Bool,
        palette: FirstLaunchOnboardingAtmosphere.Palette,
        alpha: Double
    ) {
        let count = max(petalCount, 8)
        let step = (Double.pi * 2) / Double(count)
        let petalColor = usesSecondaryPetal ? palette.petalSecondary : palette.petalPrimary

        for index in 0..<count {
            let angle = rotation + Double(index) * step
            var petalContext = context
            petalContext.translateBy(x: center.x, y: center.y)
            petalContext.rotate(by: .radians(angle))
            let path = petalPath(length: radius, width: radius * 0.28)
            petalContext.fill(
                path,
                with: .linearGradient(
                    Gradient(colors: [
                        petalColor.color(opacity: alpha * 0.95),
                        palette.petalPrimary.color(opacity: alpha * 0.92),
                    ]),
                    startPoint: .zero,
                    endPoint: CGPoint(x: 0, y: -radius)
                )
            )
            petalContext.stroke(
                path,
                with: .color(palette.petalStroke.color(opacity: alpha * 0.42)),
                lineWidth: 0.65
            )
        }

        let diskRadius = radius * 0.30
        let diskRect = CGRect(
            x: center.x - diskRadius,
            y: center.y - diskRadius,
            width: diskRadius * 2,
            height: diskRadius * 2
        )
        context.fill(
            Path(ellipseIn: diskRect),
            with: .radialGradient(
                Gradient(colors: [
                    palette.flowerCenter.color(opacity: alpha),
                    palette.flowerCenter.color(opacity: alpha * 0.78),
                ]),
                center: center,
                startRadius: 0,
                endRadius: diskRadius
            )
        )
    }

    private func drawTulipBloom(
        in context: inout GraphicsContext,
        center: CGPoint,
        radius: Double,
        tilt: Double,
        usesSecondaryPetal: Bool,
        palette: FirstLaunchOnboardingAtmosphere.Palette,
        alpha: Double
    ) {
        let primary = usesSecondaryPetal ? palette.petalSecondary : palette.petalPrimary
        let secondary = usesSecondaryPetal ? palette.petalPrimary : palette.petalSecondary
        let cupHeight = radius * 1.28
        let cupWidth = radius * 0.86

        var tulipContext = context
        tulipContext.translateBy(x: center.x, y: center.y)
        tulipContext.rotate(by: .radians(tilt))

        // Center upright petal
        let centerPetal = petalPath(length: cupHeight, width: cupWidth * 0.92)
        tulipContext.fill(
            centerPetal,
            with: .linearGradient(
                Gradient(colors: [
                    secondary.color(opacity: alpha * 0.92),
                    primary.color(opacity: alpha * 0.96),
                ]),
                startPoint: .zero,
                endPoint: CGPoint(x: 0, y: -cupHeight)
            )
        )
        tulipContext.stroke(
            centerPetal,
            with: .color(palette.petalStroke.color(opacity: alpha * 0.45)),
            lineWidth: 0.75
        )

        // Left and right cupped petals
        for side: Double in [-1, 1] {
            var sideContext = tulipContext
            sideContext.rotate(by: .degrees(side * 22))
            let sidePetal = petalPath(length: cupHeight * 0.92, width: cupWidth * 0.74)
            sideContext.fill(
                sidePetal,
                with: .linearGradient(
                    Gradient(colors: [
                        primary.color(opacity: alpha * 0.96),
                        secondary.color(opacity: alpha * 0.88),
                    ]),
                    startPoint: .zero,
                    endPoint: CGPoint(x: 0, y: -cupHeight * 0.92)
                )
            )
            sideContext.stroke(
                sidePetal,
                with: .color(palette.petalStroke.color(opacity: alpha * 0.52)),
                lineWidth: 0.8
            )
        }
    }

    private func bellPath(length: Double, width: Double) -> Path {
        var path = Path()
        path.move(to: .zero)
        path.addCurve(
            to: CGPoint(x: -width * 0.56, y: length * 0.90),
            control1: CGPoint(x: -width * 0.46, y: length * 0.14),
            control2: CGPoint(x: -width * 0.42, y: length * 0.68)
        )
        path.addQuadCurve(
            to: CGPoint(x: 0, y: length),
            control: CGPoint(x: -width * 0.24, y: length * 0.82)
        )
        path.addQuadCurve(
            to: CGPoint(x: width * 0.56, y: length * 0.90),
            control: CGPoint(x: width * 0.24, y: length * 0.82)
        )
        path.addCurve(
            to: .zero,
            control1: CGPoint(x: width * 0.42, y: length * 0.68),
            control2: CGPoint(x: width * 0.46, y: length * 0.14)
        )
        path.closeSubpath()
        return path
    }

    private func petalPath(length: Double, width: Double) -> Path {
        var path = Path()
        path.move(to: .zero)
        path.addCurve(
            to: CGPoint(x: 0, y: -length),
            control1: CGPoint(x: -width * 0.72, y: -length * 0.30),
            control2: CGPoint(x: -width * 0.52, y: -length * 0.94)
        )
        path.addCurve(
            to: .zero,
            control1: CGPoint(x: width * 0.52, y: -length * 0.94),
            control2: CGPoint(x: width * 0.72, y: -length * 0.30)
        )
        path.closeSubpath()
        return path
    }

    private func leafPath(length: Double, width: Double) -> Path {
        var path = Path()
        path.move(to: .zero)
        path.addQuadCurve(
            to: CGPoint(x: 0, y: -length),
            control: CGPoint(x: -width, y: -length * 0.46)
        )
        path.addQuadCurve(
            to: .zero,
            control: CGPoint(x: width, y: -length * 0.46)
        )
        path.closeSubpath()
        return path
    }
}
