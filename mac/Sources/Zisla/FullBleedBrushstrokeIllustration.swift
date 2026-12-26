import SwiftUI
import ZislaKit

enum FullBleedBrushstrokeTheme: CaseIterable, Equatable, Sendable {
    case updateRelease
    case updateInstalled

    var shaderVariant: Float {
        switch self {
        case .updateRelease: 0
        case .updateInstalled: 1
        }
    }
}

enum FullBleedBrushstrokeInteraction {
    static let maxImpulses = 16
    static let floatsPerImpulse = 5

    /// A decaying localized brush-wake impulse laid along the cursor path over the oil-pastel banner.
    struct WakeImpulse: Equatable, Sendable {
        var x: Double
        var y: Double
        var vx: Double
        var vy: Double
        var energy: Double
    }

    struct WakeField: Equatable, Sendable {
        private(set) var impulses: [WakeImpulse] = []

        mutating func reset() {
            impulses.removeAll(keepingCapacity: true)
        }

        mutating func emit(normalizedPoint: CGPoint, velocity: CGVector, reduceMotion: Bool) {
            guard !reduceMotion,
                  normalizedPoint.x.isFinite, normalizedPoint.y.isFinite else {
                return
            }
            let x = min(max(Double(normalizedPoint.x), 0), 1)
            let y = min(max(Double(normalizedPoint.y), 0), 1)
            let rawVX = velocity.dx.isFinite ? min(max(Double(velocity.dx), -4.5), 4.5) : 0
            let rawVY = velocity.dy.isFinite ? min(max(Double(velocity.dy), -4.5), 4.5) : 0
            let speed = hypot(rawVX, rawVY)
            let dirX: Double
            let dirY: Double
            if speed > 0.08 {
                dirX = rawVX / max(speed, 0.75)
                dirY = rawVY / max(speed, 0.75)
            } else {
                // Gentle diagonal brush grain when resting or wiggling over a letter.
                dirX = 0.42
                dirY = -0.38
            }
            let energy = min(1.0, 0.76 + min(speed, 2.0) * 0.14)

            if let last = impulses.last, hypot(last.x - x, last.y - y) < 0.016 {
                impulses[impulses.count - 1] = WakeImpulse(
                    x: x,
                    y: y,
                    vx: last.vx * 0.35 + dirX * 0.65,
                    vy: last.vy * 0.35 + dirY * 0.65,
                    energy: max(last.energy, energy)
                )
                return
            }

            impulses.append(WakeImpulse(x: x, y: y, vx: dirX, vy: dirY, energy: energy))
            if impulses.count > FullBleedBrushstrokeInteraction.maxImpulses {
                impulses.removeFirst(impulses.count - FullBleedBrushstrokeInteraction.maxImpulses)
            }
        }

        mutating func step(dt rawDT: TimeInterval, reduceMotion: Bool) {
            guard !reduceMotion else {
                reset()
                return
            }
            let dt = min(max(rawDT.isFinite ? rawDT : 0, 0), 1.0 / 20.0)
            guard dt > 0, !impulses.isEmpty else { return }

            let energyDecay = exp(-dt * 2.55)
            let velDecay = exp(-dt * 4.50)
            var kept: [WakeImpulse] = []
            kept.reserveCapacity(impulses.count)

            for var item in impulses {
                item.x = min(max(item.x + item.vx * dt * 0.028, 0), 1)
                item.y = min(max(item.y + item.vy * dt * 0.028, 0), 1)
                item.vx *= velDecay
                item.vy *= velDecay
                item.energy *= energyDecay
                if item.energy >= 0.012 {
                    kept.append(item)
                }
            }
            impulses = kept
        }

        func packedUniforms(for size: CGSize) -> [Float] {
            guard !impulses.isEmpty,
                  size.width.isFinite, size.height.isFinite,
                  size.width > 0, size.height > 0 else {
                return [0, 0, 0, 0, 0]
            }
            var buffer: [Float] = []
            buffer.reserveCapacity(impulses.count * FullBleedBrushstrokeInteraction.floatsPerImpulse)
            let w = Double(size.width)
            let h = Double(size.height)
            for item in impulses {
                buffer.append(Float(item.x * w))
                buffer.append(Float(item.y * h))
                buffer.append(Float(item.vx))
                buffer.append(Float(item.vy))
                buffer.append(Float(item.energy))
            }
            return buffer
        }

        static func syntheticTrail(
            hoverPoint: CGPoint,
            hoverVelocity: CGVector
        ) -> WakeField {
            var field = WakeField()
            guard hoverPoint.x.isFinite, hoverPoint.y.isFinite else { return field }
            let vx = hoverVelocity.dx.isFinite ? min(max(Double(hoverVelocity.dx), -3.0), 3.0) : 0
            let vy = hoverVelocity.dy.isFinite ? min(max(Double(hoverVelocity.dy), -3.0), 3.0) : 0
            let speed = hypot(vx, vy)
            let stepX = speed > 0.05 ? (vx / speed) * 0.045 : 0.040
            let stepY = speed > 0.05 ? (vy / speed) * 0.045 : -0.022
            let offsets: [(scale: Double, energy: Double)] = [(-1.8, 0.52), (-0.9, 0.78), (0.0, 0.96)]
            for sample in offsets {
                let pt = CGPoint(
                    x: min(max(Double(hoverPoint.x) + stepX * sample.scale, 0), 1),
                    y: min(max(Double(hoverPoint.y) + stepY * sample.scale, 0), 1)
                )
                field.impulses.append(WakeImpulse(
                    x: Double(pt.x),
                    y: Double(pt.y),
                    vx: speed > 0.05 ? vx / max(speed, 0.75) : 0.72,
                    vy: speed > 0.05 ? vy / max(speed, 0.75) : -0.35,
                    energy: sample.energy
                ))
            }
            return field
        }
    }
}

@MainActor
final class FullBleedBrushstrokePointer {
    private var lastPoint: CGPoint?
    private var velocity: CGVector = .zero
    private var lastSampleTimestamp: TimeInterval?
    private var lastStepTimestamp: TimeInterval?
    private var wakeField = FullBleedBrushstrokeInteraction.WakeField()

    func record(normalizedPoint: CGPoint, at timestamp: TimeInterval) {
        guard normalizedPoint.x.isFinite, normalizedPoint.y.isFinite, timestamp.isFinite else { return }
        let clamped = CGPoint(x: min(max(normalizedPoint.x, 0), 1), y: min(max(normalizedPoint.y, 0), 1))
        if let prev = lastPoint, let lastSampleTimestamp, timestamp > lastSampleTimestamp {
            let dt = max(timestamp - lastSampleTimestamp, 1.0 / 240.0)
            let rawVX = (clamped.x - prev.x) / dt
            let rawVY = (clamped.y - prev.y) / dt
            velocity = CGVector(
                dx: velocity.dx * 0.35 + min(max(rawVX, -4.5), 4.5) * 0.65,
                dy: velocity.dy * 0.35 + min(max(rawVY, -4.5), 4.5) * 0.65
            )
        } else {
            velocity = .zero
        }
        lastPoint = clamped
        lastSampleTimestamp = timestamp
        wakeField.emit(normalizedPoint: clamped, velocity: velocity, reduceMotion: false)
    }

    func clear() {
        lastPoint = nil
        velocity = .zero
        lastSampleTimestamp = nil
    }

    func reset() {
        clear()
        lastStepTimestamp = nil
        wakeField.reset()
    }

    func advanceUniforms(
        at timestamp: TimeInterval,
        size: CGSize,
        reduceMotion: Bool
    ) -> [Float] {
        let dt = lastStepTimestamp.map { max(0, timestamp - $0) } ?? (1.0 / 60.0)
        lastStepTimestamp = timestamp
        wakeField.step(dt: dt, reduceMotion: reduceMotion)
        return wakeField.packedUniforms(for: size)
    }
}

struct FullBleedBrushstrokeCanvas: View {
    let theme: FullBleedBrushstrokeTheme
    let elapsed: TimeInterval
    var title: String = ""
    var revealProgress: CGFloat = 1
    var hoverPoint: CGPoint? = nil
    var hoverVelocity: CGVector = .zero
    var pointer: FullBleedBrushstrokePointer? = nil
    let colorScheme: ColorScheme
    var reduceMotion = false
    var increasedContrast = false
    var shaderLibrary: ShaderLibrary? = FullBleedBrushstrokeShader.library

    var body: some View {
        let safeElapsed = elapsed.isFinite ? max(0, elapsed) : 0
        let safeReveal = revealProgress.isFinite ? min(max(Double(revealProgress), 0), 1) : 1
        let time = Float(reduceMotion ? 0 : safeElapsed)

        GeometryReader { proxy in
            let size = proxy.size
            if size.width.isFinite, size.height.isFinite, size.width > 1, size.height > 1 {
                if let library = shaderLibrary {
                    let wakeUniforms = resolvedWakeUniforms(at: TimeInterval(time), size: size)
                    shaderBackdrop(size: size)
                        .layerEffect(
                            library.fullBleedBrushstroke(
                                .float2(Float(size.width), Float(size.height)),
                                .float(time),
                                .float(Float(safeReveal)),
                                .float(colorScheme == .dark ? 1 : 0),
                                .float(theme.shaderVariant),
                                .float(increasedContrast ? 1 : 0),
                                .floatArray(wakeUniforms)
                            ),
                            maxSampleOffset: CGSize(width: 44, height: 44)
                        )
                } else {
                    fallbackCanvas(size: size, reveal: safeReveal)
                }
            }
        }
        .accessibilityHidden(true)
    }

    private func resolvedWakeUniforms(at time: TimeInterval, size: CGSize) -> [Float] {
        guard !reduceMotion else { return [0, 0, 0, 0, 0] }
        if let pointer {
            return pointer.advanceUniforms(at: time, size: size, reduceMotion: false)
        }
        if let hoverPoint, hoverPoint.x.isFinite, hoverPoint.y.isFinite {
            return FullBleedBrushstrokeInteraction.WakeField
                .syntheticTrail(hoverPoint: hoverPoint, hoverVelocity: hoverVelocity)
                .packedUniforms(for: size)
        }
        return [0, 0, 0, 0, 0]
    }

    private func shaderBackdrop(size: CGSize) -> some View {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let fontSize = min(max(size.height * 0.31, 22), 44)
        return ZStack {
            // Solid black full-size backing ensures SwiftUI allocates the full banner layer texture
            // while the Metal shader reads the crisp white glyph mask from the red channel.
            Color.black
            if !trimmed.isEmpty {
                Text(trimmed)
                    .font(.system(size: fontSize, weight: .black, design: .rounded))
                    .tracking(-0.7)
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.42)
                    .padding(.horizontal, max(24, size.width * 0.10))
                    .offset(y: -size.height * 0.085)
            }
        }
        .frame(width: size.width, height: size.height)
    }

    private func fallbackCanvas(size: CGSize, reveal: Double) -> some View {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let fontSize = min(max(size.height * 0.30, 20), 42)
        let topColor = theme == .updateRelease
            ? Color(red: 0.07, green: 0.37, blue: 0.18)
            : Color(red: 0.10, green: 0.36, blue: 0.25)
        let midColor = theme == .updateRelease
            ? Color(red: 0.16, green: 0.53, blue: 0.25)
            : Color(red: 0.20, green: 0.52, blue: 0.33)
        return ZStack {
            LinearGradient(
                stops: [
                    .init(color: topColor, location: 0),
                    .init(color: midColor, location: 0.62),
                    .init(color: .clear, location: min(1, 0.28 + 0.72 * reveal)),
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            if !trimmed.isEmpty {
                Text(trimmed)
                    .font(.system(size: fontSize, weight: .black, design: .rounded))
                    .foregroundStyle(Color(red: 0.97, green: 0.99, blue: 0.94))
                    .lineLimit(1)
                    .minimumScaleFactor(0.42)
                    .padding(.horizontal, max(24, size.width * 0.10))
                    .offset(y: -size.height * 0.085)
            }
        }
        .frame(width: size.width, height: size.height)
    }
}

struct FullBleedBrushstrokeHeader: View {
    let theme: FullBleedBrushstrokeTheme
    var title: String = ""
    var hoverInteractive = true
    var revealsOnAppear = false

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast
    @State private var startedAt = Date()
    @State private var pointer = FullBleedBrushstrokePointer()

    static func revealProgress(elapsed: TimeInterval, revealsOnAppear: Bool, reduceMotion: Bool) -> CGFloat {
        guard revealsOnAppear, !reduceMotion else { return 1 }
        let safeElapsed = elapsed.isFinite ? max(0, elapsed) : 0
        let t = min(max(safeElapsed / 0.72, 0), 1)
        let inv = 1 - t
        return CGFloat(1 - inv * inv * inv)
    }

    var body: some View {
        GeometryReader { proxy in
            Group {
                if reduceMotion {
                    FullBleedBrushstrokeCanvas(
                        theme: theme,
                        elapsed: 0,
                        title: title,
                        revealProgress: 1,
                        colorScheme: colorScheme,
                        reduceMotion: true,
                        increasedContrast: contrast == .increased
                    )
                } else {
                    TimelineView(.animation(minimumInterval: 1.0 / 60.0)) { context in
                        let elapsed = max(0, context.date.timeIntervalSince(startedAt))
                        FullBleedBrushstrokeCanvas(
                            theme: theme,
                            elapsed: elapsed,
                            title: title,
                            revealProgress: Self.revealProgress(
                                elapsed: elapsed,
                                revealsOnAppear: revealsOnAppear,
                                reduceMotion: false
                            ),
                            pointer: pointer,
                            colorScheme: colorScheme,
                            reduceMotion: false,
                            increasedContrast: contrast == .increased
                        )
                    }
                }
            }
            .contentShape(Rectangle())
            .onContinuousHover(coordinateSpace: .local) { phase in
                guard hoverInteractive, !reduceMotion else {
                    pointer.reset()
                    return
                }
                let now = max(0, Date().timeIntervalSince(startedAt))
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
            startedAt = Date()
        }
        .onChange(of: reduceMotion) { _, reducesMotion in
            if reducesMotion {
                pointer.reset()
            }
        }
        .allowsHitTesting(hoverInteractive && !reduceMotion)
        .accessibilityHidden(true)
    }
}
