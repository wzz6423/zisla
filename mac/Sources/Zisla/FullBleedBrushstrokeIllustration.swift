import SwiftUI

enum FullBleedBrushstrokeTheme: CaseIterable, Equatable, Sendable {
    case updateRelease
    case updateInstalled

    func palette(for colorScheme: ColorScheme, increasedContrast: Bool = false) -> FullBleedBrushstrokePalette {
        let base: FullBleedBrushstrokePalette
        switch (self, colorScheme) {
        case (.updateRelease, .dark):
            base = FullBleedBrushstrokePalette(
                baseTop: .init(r: 0.05, g: 0.25, b: 0.14),
                baseMid: .init(r: 0.12, g: 0.42, b: 0.19),
                baseWarm: .init(r: 0.44, g: 0.64, b: 0.22),
                deepStroke: .init(r: 0.04, g: 0.22, b: 0.13),
                midStroke: .init(r: 0.15, g: 0.49, b: 0.22),
                highlightStroke: .init(r: 0.40, g: 0.70, b: 0.26),
                sunlitTip: .init(r: 0.78, g: 0.85, b: 0.34),
                scrimOpacity: 0.20
            )
        case (.updateRelease, _):
            base = FullBleedBrushstrokePalette(
                baseTop: .init(r: 0.07, g: 0.36, b: 0.18),
                baseMid: .init(r: 0.18, g: 0.56, b: 0.24),
                baseWarm: .init(r: 0.66, g: 0.82, b: 0.28),
                deepStroke: .init(r: 0.06, g: 0.32, b: 0.16),
                midStroke: .init(r: 0.20, g: 0.60, b: 0.24),
                highlightStroke: .init(r: 0.48, g: 0.78, b: 0.28),
                sunlitTip: .init(r: 0.90, g: 0.92, b: 0.42),
                scrimOpacity: 0.16
            )
        case (.updateInstalled, .dark):
            base = FullBleedBrushstrokePalette(
                baseTop: .init(r: 0.09, g: 0.22, b: 0.18),
                baseMid: .init(r: 0.16, g: 0.35, b: 0.26),
                baseWarm: .init(r: 0.34, g: 0.50, b: 0.34),
                deepStroke: .init(r: 0.07, g: 0.18, b: 0.15),
                midStroke: .init(r: 0.19, g: 0.40, b: 0.29),
                highlightStroke: .init(r: 0.36, g: 0.58, b: 0.38),
                sunlitTip: .init(r: 0.62, g: 0.74, b: 0.48),
                scrimOpacity: 0.20
            )
        case (.updateInstalled, _):
            base = FullBleedBrushstrokePalette(
                baseTop: .init(r: 0.14, g: 0.36, b: 0.28),
                baseMid: .init(r: 0.25, g: 0.52, b: 0.37),
                baseWarm: .init(r: 0.54, g: 0.72, b: 0.44),
                deepStroke: .init(r: 0.11, g: 0.30, b: 0.23),
                midStroke: .init(r: 0.26, g: 0.54, b: 0.37),
                highlightStroke: .init(r: 0.48, g: 0.70, b: 0.44),
                sunlitTip: .init(r: 0.78, g: 0.86, b: 0.54),
                scrimOpacity: 0.16
            )
        }
        guard increasedContrast else { return base }
        return FullBleedBrushstrokePalette(
            baseTop: base.baseTop,
            baseMid: base.baseMid,
            baseWarm: base.baseWarm,
            deepStroke: base.deepStroke,
            midStroke: base.midStroke,
            highlightStroke: base.highlightStroke,
            sunlitTip: base.sunlitTip,
            scrimOpacity: max(base.scrimOpacity, 0.34)
        )
    }
}

struct FullBleedBrushstrokePalette: Equatable, Sendable {
    struct RGB: Equatable, Sendable {
        let r: Double
        let g: Double
        let b: Double

        func color(opacity: Double = 1) -> Color {
            Color(red: r, green: g, blue: b, opacity: opacity)
        }
    }

    let baseTop: RGB
    let baseMid: RGB
    let baseWarm: RGB
    let deepStroke: RGB
    let midStroke: RGB
    let highlightStroke: RGB
    let sunlitTip: RGB
    let scrimOpacity: Double
}

struct FullBleedBrushstrokeStrokeSpec: Equatable, Sendable {
    enum Layer: Int, Equatable, Sendable {
        case canopy
        case body
        case highlight
        case fringe
    }

    enum Tone: Equatable, Sendable {
        case deep
        case mid
        case highlight
        case sunlit
    }

    let layer: Layer
    let tone: Tone
    let anchorX: Double
    let anchorY: Double
    let angle: Double
    let length: Double
    let width: Double
    let opacity: Double
    let flexWeight: Double
    let swayAmplitude: Double
    let swaySpeed: Double
    let phase: Double

    static func strokeSpecs(for theme: FullBleedBrushstrokeTheme) -> [FullBleedBrushstrokeStrokeSpec] {
        let seedOffset: UInt64 = theme == .updateRelease ? 0x5A17_9C21 : 0x3D49_E8B5
        var state = seedOffset
        func nextUnit() -> Double {
            // Deterministic splitmix-style generator for consistent organic pastel texture.
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            z ^= z >> 31
            return Double(z & 0xFFFF_FFFF) / Double(UInt32.max)
        }

        // Irregular organic lower contour mirroring the reference oil-pastel meadow fringe.
        func fringeContour(at x: Double) -> Double {
            let centerDip = exp(-pow((x - 0.56) / 0.14, 2)) * 0.12
            let leftSweep = exp(-pow((x - 0.16) / 0.18, 2)) * 0.05
            let rightSweep = exp(-pow((x - 0.88) / 0.16, 2)) * 0.04
            let ripple = sin(x * 19.0 + (theme == .updateRelease ? 0.4 : 1.7)) * 0.028
            return min(0.89, 0.72 + centerDip + leftSweep + rightSweep + ripple)
        }

        var specs: [FullBleedBrushstrokeStrokeSpec] = []
        specs.reserveCapacity(260)

        // 1. Dense top-bleed canopy strokes anchor corners and upper sky in deep pine/emerald.
        for index in 0..<54 {
            let u = (Double(index) + (nextUnit() - 0.5) * 0.7) / 53.0
            let x = -0.05 + u * 1.10
            let y = -0.06 + nextUnit() * 0.44
            let slope = -0.58 + (nextUnit() - 0.5) * 0.46 + (x - 0.5) * 0.18
            specs.append(FullBleedBrushstrokeStrokeSpec(
                layer: .canopy,
                tone: nextUnit() < 0.62 ? .deep : .mid,
                anchorX: x,
                anchorY: y,
                angle: slope,
                length: 0.24 + nextUnit() * 0.18,
                width: 0.085 + nextUnit() * 0.055,
                opacity: 0.72 + nextUnit() * 0.24,
                flexWeight: 0.45,
                swayAmplitude: 0.015,
                swaySpeed: 0.65 + nextUnit() * 0.35,
                phase: nextUnit() * .pi * 2
            ))
        }

        // 2. Layered cross-hatched body bristles form the rich Monet grass texture.
        for index in 0..<92 {
            let u = (Double(index) + (nextUnit() - 0.5) * 0.8) / 91.0
            let x = -0.03 + u * 1.06
            let limitY = fringeContour(at: min(max(x, 0), 1)) - 0.07
            let y = 0.04 + nextUnit() * max(0.32, limitY - 0.04)
            let edgeSun = abs(x - 0.5) * 0.85 + y * 0.65
            let tone: Tone = if edgeSun > 0.82 && nextUnit() < 0.55 {
                .highlight
            } else if y < 0.26 && nextUnit() < 0.52 {
                .deep
            } else {
                .mid
            }
            let slope = -0.52 + (nextUnit() - 0.5) * 0.56 + (x > 0.5 ? -0.10 : 0.10)
            specs.append(FullBleedBrushstrokeStrokeSpec(
                layer: .body,
                tone: tone,
                anchorX: x,
                anchorY: y,
                angle: slope,
                length: 0.15 + nextUnit() * 0.14,
                width: 0.038 + nextUnit() * 0.030,
                opacity: 0.58 + nextUnit() * 0.30,
                flexWeight: 0.80,
                swayAmplitude: 0.025,
                swaySpeed: 0.82 + nextUnit() * 0.45,
                phase: nextUnit() * .pi * 2
            ))
        }

        // 3. Sunlit yellow-green highlights sweep across lower sides and mid meadow.
        for index in 0..<56 {
            let sideBias = index.isMultiple(of: 3) ? nextUnit() : (index.isMultiple(of: 2) ? nextUnit() * 0.34 : 0.66 + nextUnit() * 0.34)
            let x = -0.02 + sideBias * 1.04
            let limitY = fringeContour(at: min(max(x, 0), 1))
            let y = max(0.24, limitY - 0.34 + nextUnit() * 0.30)
            let tone: Tone = (y > limitY - 0.16 || sideBias < 0.26 || sideBias > 0.78) ? .sunlit : .highlight
            let slope = -0.44 + (nextUnit() - 0.5) * 0.62
            specs.append(FullBleedBrushstrokeStrokeSpec(
                layer: .highlight,
                tone: tone,
                anchorX: x,
                anchorY: y,
                angle: slope,
                length: 0.12 + nextUnit() * 0.11,
                width: 0.024 + nextUnit() * 0.022,
                opacity: 0.52 + nextUnit() * 0.34,
                flexWeight: 1.05,
                swayAmplitude: 0.036,
                swaySpeed: 0.96 + nextUnit() * 0.50,
                phase: nextUnit() * .pi * 2
            ))
        }

        // 4. Jagged dry-brush tufts along the irregular lower contour dissolve naturally into the card.
        for index in 0..<58 {
            let u = (Double(index) + (nextUnit() - 0.5) * 0.65) / 57.0
            let x = -0.02 + u * 1.04
            let contourY = fringeContour(at: min(max(x, 0), 1))
            let y = contourY - 0.05 + (nextUnit() - 0.5) * 0.08
            let isSideCorner = x < 0.28 || x > 0.74
            let tone: Tone = isSideCorner ? .sunlit : (nextUnit() < 0.52 ? .highlight : .mid)
            let slope = -0.48 + (nextUnit() - 0.5) * 0.68
            specs.append(FullBleedBrushstrokeStrokeSpec(
                layer: .fringe,
                tone: tone,
                anchorX: x,
                anchorY: y,
                angle: slope,
                length: 0.10 + nextUnit() * 0.09,
                width: 0.018 + nextUnit() * 0.018,
                opacity: 0.64 + nextUnit() * 0.30,
                flexWeight: 1.25,
                swayAmplitude: 0.044,
                swaySpeed: 1.05 + nextUnit() * 0.52,
                phase: nextUnit() * .pi * 2
            ))
        }
        return specs
    }
}

enum FullBleedBrushstrokeInteraction {
    struct Snapshot: Equatable, Sendable {
        let pointer: CGPoint?
        let velocity: CGVector

        static let empty = Snapshot(pointer: nil, velocity: .zero)
    }

    struct BristleState: Equatable, Sendable {
        var offsetX: Double = 0
        var offsetY: Double = 0
        var angleOffset: Double = 0
        var vx: Double = 0
        var vy: Double = 0
        var vAngle: Double = 0

        var isAtRest: Bool {
            abs(offsetX) < 0.02 && abs(offsetY) < 0.02 && abs(angleOffset) < 0.002
                && abs(vx) < 0.05 && abs(vy) < 0.05 && abs(vAngle) < 0.01
        }
    }

    struct SpringField: Equatable, Sendable {
        var bristles: [BristleState]

        init(count: Int) {
            bristles = Array(repeating: BristleState(), count: count)
        }

        mutating func reset() {
            for idx in bristles.indices {
                bristles[idx] = BristleState()
            }
        }

        mutating func step(
            dt rawDT: TimeInterval,
            size: CGSize,
            specs: [FullBleedBrushstrokeStrokeSpec],
            snapshot: Snapshot,
            reduceMotion: Bool
        ) {
            if bristles.count != specs.count {
                bristles = Array(repeating: BristleState(), count: specs.count)
            }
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
                    dx: min(max(snapshot.velocity.dx, -4.5), 4.5) * size.width,
                    dy: min(max(snapshot.velocity.dy, -4.5), 4.5) * size.height
                )
            } else {
                pointerPx = nil
                velPx = .zero
            }

            let brushRadius = min(max(min(size.width, size.height) * 0.48, 38), 64)
            for idx in specs.indices {
                let spec = specs[idx]
                let cx = spec.anchorX * size.width + bristles[idx].offsetX
                let cy = spec.anchorY * size.height + bristles[idx].offsetY
                let stiffness = 68.0 + spec.flexWeight * 22.0
                let damping = 2.0 * 0.58 * sqrt(stiffness)

                var ax = -stiffness * bristles[idx].offsetX - damping * bristles[idx].vx
                var ay = -stiffness * bristles[idx].offsetY - damping * bristles[idx].vy
                var aAngle = -stiffness * 1.1 * bristles[idx].angleOffset - damping * bristles[idx].vAngle

                if let p = pointerPx {
                    let dx = cx - p.x
                    let dy = cy - p.y
                    let dist = hypot(dx, dy)
                    if dist < brushRadius {
                        let ratio = 1.0 - dist / brushRadius
                        let falloff = ratio * ratio * spec.flexWeight
                        let partX = dx / hypot(dx, 14.0)
                        let partY = dy / hypot(dy, 14.0)
                        // Part painted grass bristles smoothly along the cursor sweep without any spotlight halo.
                        ax += (velPx.dx * 0.58 + partX * 260.0) * falloff
                        ay += (velPx.dy * 0.52 + partY * 185.0) * falloff
                        let swirlTorque = (velPx.dx * 0.0042 - partX * 2.2) * falloff
                        aAngle += swirlTorque * 4.5
                    }
                }

                bristles[idx].vx = min(max(bristles[idx].vx + ax * dt, -340), 340)
                bristles[idx].vy = min(max(bristles[idx].vy + ay * dt, -280), 280)
                bristles[idx].vAngle = min(max(bristles[idx].vAngle + aAngle * dt, -14), 14)
                bristles[idx].offsetX = min(max(bristles[idx].offsetX + bristles[idx].vx * dt, -18), 18)
                bristles[idx].offsetY = min(max(bristles[idx].offsetY + bristles[idx].vy * dt, -14), 14)
                bristles[idx].angleOffset = min(max(bristles[idx].angleOffset + bristles[idx].vAngle * dt, -0.68), 0.68)

                if bristles[idx].isAtRest && pointerPx == nil {
                    bristles[idx] = BristleState()
                }
            }
        }
    }
}

@MainActor
final class FullBleedBrushstrokePointer {
    private var pointer: CGPoint?
    private var velocity: CGVector = .zero
    private var lastSampleTimestamp: TimeInterval?
    private var lastStepTimestamp: TimeInterval?
    private var field: FullBleedBrushstrokeInteraction.SpringField

    init(strokeCount: Int) {
        self.field = FullBleedBrushstrokeInteraction.SpringField(count: strokeCount)
    }

    func record(normalizedPoint: CGPoint, at timestamp: TimeInterval) {
        guard normalizedPoint.x.isFinite, normalizedPoint.y.isFinite, timestamp.isFinite else { return }
        let clamped = CGPoint(x: min(max(normalizedPoint.x, 0), 1), y: min(max(normalizedPoint.y, 0), 1))
        if let prev = pointer, let lastSampleTimestamp, timestamp > lastSampleTimestamp {
            let dt = max(timestamp - lastSampleTimestamp, 1.0 / 240.0)
            let rawVX = (clamped.x - prev.x) / dt
            let rawVY = (clamped.y - prev.y) / dt
            velocity = CGVector(
                dx: velocity.dx * 0.40 + min(max(rawVX, -5.0), 5.0) * 0.60,
                dy: velocity.dy * 0.40 + min(max(rawVY, -5.0), 5.0) * 0.60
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
        field.reset()
    }

    func advance(
        at timestamp: TimeInterval,
        size: CGSize,
        specs: [FullBleedBrushstrokeStrokeSpec],
        reduceMotion: Bool
    ) -> FullBleedBrushstrokeInteraction.SpringField {
        let activeVelocity: CGVector
        if let lastSampleTimestamp, timestamp - lastSampleTimestamp > 0.10 {
            activeVelocity = .zero
        } else {
            activeVelocity = velocity
        }
        let snapshot = FullBleedBrushstrokeInteraction.Snapshot(pointer: pointer, velocity: activeVelocity)
        let dt = lastStepTimestamp.map { max(0, timestamp - $0) } ?? (1.0 / 60.0)
        lastStepTimestamp = timestamp
        field.step(dt: dt, size: size, specs: specs, snapshot: snapshot, reduceMotion: reduceMotion)
        return field
    }
}

struct FullBleedBrushstrokeCanvas: View {
    let theme: FullBleedBrushstrokeTheme
    let elapsed: TimeInterval
    var revealProgress: CGFloat = 1
    var hoverPoint: CGPoint? = nil
    var hoverVelocity: CGVector = .zero
    var pointer: FullBleedBrushstrokePointer? = nil
    let colorScheme: ColorScheme
    var reduceMotion = false
    var increasedContrast = false

    private static let cachedSpecs: [FullBleedBrushstrokeTheme: [FullBleedBrushstrokeStrokeSpec]] = [
        .updateRelease: FullBleedBrushstrokeStrokeSpec.strokeSpecs(for: .updateRelease),
        .updateInstalled: FullBleedBrushstrokeStrokeSpec.strokeSpecs(for: .updateInstalled),
    ]

    // Unit tapered dry-brush bristle path reused across all strokes without per-frame allocations.
    private static let unitBristlePath: Path = {
        var p = Path()
        p.move(to: CGPoint(x: -0.5, y: 0))
        p.addQuadCurve(to: CGPoint(x: 0.5, y: 0), control: CGPoint(x: -0.05, y: -0.52))
        p.addQuadCurve(to: CGPoint(x: -0.5, y: 0), control: CGPoint(x: 0.08, y: 0.48))
        p.closeSubpath()
        return p
    }()

    // Chalky dry-brush pastel grain specks echoing oil-pastel paper tooth.
    private static let grainSpecks: [(x: Double, y: Double, r: Double, alpha: Double)] = (0..<42).map { idx in
        let a = Double((idx * 37 + 11) % 97) / 97.0
        let b = Double((idx * 53 + 23) % 89) / 89.0
        return (
            x: 0.03 + a * 0.94,
            y: 0.04 + b * 0.62,
            r: 0.65 + Double(idx % 3) * 0.40,
            alpha: 0.14 + Double(idx % 4) * 0.06
        )
    }

    var body: some View {
        let palette = theme.palette(for: colorScheme, increasedContrast: increasedContrast)
        let specs = Self.cachedSpecs[theme] ?? FullBleedBrushstrokeStrokeSpec.strokeSpecs(for: theme)
        let safeElapsed = elapsed.isFinite ? elapsed : 0
        let safeReveal = revealProgress.isFinite ? min(max(Double(revealProgress), 0), 1) : 1
        let time = reduceMotion ? 0 : safeElapsed

        Canvas(opaque: false) { context, size in
            guard size.width.isFinite, size.height.isFinite, size.width > 0, size.height > 0 else { return }

            let field: FullBleedBrushstrokeInteraction.SpringField
            if let pointer {
                field = pointer.advance(at: time, size: size, specs: specs, reduceMotion: reduceMotion)
            } else if !reduceMotion, let hoverPoint, hoverPoint.x.isFinite, hoverPoint.y.isFinite {
                let clamped = CGPoint(x: min(max(hoverPoint.x, 0), 1), y: min(max(hoverPoint.y, 0), 1))
                let snap = FullBleedBrushstrokeInteraction.Snapshot(pointer: clamped, velocity: hoverVelocity)
                var simulated = FullBleedBrushstrokeInteraction.SpringField(count: specs.count)
                for _ in 0..<8 {
                    simulated.step(dt: 1.0 / 60.0, size: size, specs: specs, snapshot: snap, reduceMotion: false)
                }
                field = simulated
            } else {
                field = FullBleedBrushstrokeInteraction.SpringField(count: specs.count)
            }

            let yScale = 0.26 + 0.74 * safeReveal
            let baseDim = max(size.height, size.width * 0.24)

            // Upper-edge underpainting seals top corners seamlessly without any smooth lower blob edge.
            let topCapHeight = size.height * 0.50 * yScale
            context.fill(
                Path(CGRect(x: 0, y: 0, width: size.width, height: topCapHeight)),
                with: .linearGradient(
                    Gradient(stops: [
                        .init(color: palette.baseTop.color(opacity: 0.96), location: 0.0),
                        .init(color: palette.baseMid.color(opacity: 0.88), location: 0.62),
                        .init(color: palette.baseMid.color(opacity: 0.0), location: 1.0),
                    ]),
                    startPoint: CGPoint(x: size.width * 0.5, y: 0),
                    endPoint: CGPoint(x: size.width * 0.5, y: max(1, topCapHeight))
                )
            )

            for index in specs.indices {
                let spec = specs[index]
                let bristle = field.bristles[index]
                let breeze = sin(time * spec.swaySpeed + spec.phase) * spec.swayAmplitude
                let cx = spec.anchorX * size.width + bristle.offsetX
                let cy = spec.anchorY * size.height * yScale + bristle.offsetY
                let length = spec.length * baseDim * 1.35
                let width = max(2.0, spec.width * baseDim * 1.15)
                let rotation = spec.angle + breeze + bristle.angleOffset

                let rgb: FullBleedBrushstrokePalette.RGB = switch spec.tone {
                case .deep: palette.deepStroke
                case .mid: palette.midStroke
                case .highlight: palette.highlightStroke
                case .sunlit: palette.sunlitTip
                }

                var strokeContext = context
                strokeContext.translateBy(x: cx, y: cy)
                strokeContext.rotate(by: .radians(rotation))
                let path = Self.unitBristlePath.applying(CGAffineTransform(scaleX: length, y: width))
                strokeContext.fill(path, with: .color(rgb.color(opacity: spec.opacity)))
            }

            // Fine pastel chalk flecks add authentic dry-brush paper tooth across the upper canopy.
            for speck in Self.grainSpecks {
                let r = speck.r
                let sx = speck.x * size.width
                let sy = speck.y * size.height * yScale
                context.fill(
                    Path(ellipseIn: CGRect(x: sx - r, y: sy - r, width: r * 2, height: r * 2)),
                    with: .color(Color.white.opacity(speck.alpha * (colorScheme == .dark ? 0.65 : 1.0)))
                )
            }

            // Soft contrast scrim keeps overlaid version titles readable in both appearances.
            let scrimRect = CGRect(x: 0, y: 0, width: size.width, height: size.height * 0.68)
            context.fill(
                Path(scrimRect),
                with: .linearGradient(
                    Gradient(stops: [
                        .init(color: Color.black.opacity(palette.scrimOpacity * 0.9), location: 0),
                        .init(color: Color.black.opacity(palette.scrimOpacity * 0.75), location: 0.45),
                        .init(color: .clear, location: 1),
                    ]),
                    startPoint: CGPoint(x: size.width * 0.5, y: 0),
                    endPoint: CGPoint(x: size.width * 0.5, y: size.height * 0.68)
                )
            )
        }
        .accessibilityHidden(true)
    }
}

struct FullBleedBrushstrokeHeader: View {
    let theme: FullBleedBrushstrokeTheme
    var hoverInteractive = true
    var revealsOnAppear = false

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast
    @State private var startedAt = Date()
    @State private var revealProgress: CGFloat
    @State private var pointer: FullBleedBrushstrokePointer

    init(
        theme: FullBleedBrushstrokeTheme,
        hoverInteractive: Bool = true,
        revealsOnAppear: Bool = false
    ) {
        self.theme = theme
        self.hoverInteractive = hoverInteractive
        self.revealsOnAppear = revealsOnAppear
        _revealProgress = State(initialValue: revealsOnAppear ? 0 : 1)
        _pointer = State(initialValue: FullBleedBrushstrokePointer(
            strokeCount: FullBleedBrushstrokeStrokeSpec.strokeSpecs(for: theme).count
        ))
    }

    var body: some View {
        GeometryReader { proxy in
            Group {
                if reduceMotion {
                    FullBleedBrushstrokeCanvas(
                        theme: theme,
                        elapsed: 0,
                        revealProgress: 1,
                        colorScheme: colorScheme,
                        reduceMotion: true,
                        increasedContrast: contrast == .increased
                    )
                } else {
                    TimelineView(.animation(minimumInterval: 1.0 / 60.0)) { context in
                        FullBleedBrushstrokeCanvas(
                            theme: theme,
                            elapsed: context.date.timeIntervalSince(startedAt),
                            revealProgress: revealProgress,
                            pointer: pointer,
                            colorScheme: colorScheme,
                            reduceMotion: false,
                            increasedContrast: contrast == .increased
                        )
                    }
                }
            }
            .onContinuousHover(coordinateSpace: .local) { phase in
                guard hoverInteractive, !reduceMotion else {
                    pointer.reset()
                    return
                }
                let now = Date().timeIntervalSince(startedAt)
                switch phase {
                case .active(let location):
                    let width = max(proxy.size.width, 1)
                    let height = max(proxy.size.height, 1)
                    pointer.record(
                        normalizedPoint: CGPoint(x: location.x / width, y: location.y / height),
                        at: now
                    )
                case .ended:
                    pointer.clear()
                }
            }
        }
        .onAppear {
            guard revealsOnAppear else { return }
            if reduceMotion {
                revealProgress = 1
            } else {
                startedAt = Date()
                withAnimation(.smooth(duration: 0.72)) {
                    revealProgress = 1
                }
            }
        }
        .onChange(of: reduceMotion) { _, reducesMotion in
            if reducesMotion {
                revealProgress = 1
                pointer.reset()
            }
        }
        .allowsHitTesting(hoverInteractive && !reduceMotion)
        .accessibilityHidden(true)
    }
}
