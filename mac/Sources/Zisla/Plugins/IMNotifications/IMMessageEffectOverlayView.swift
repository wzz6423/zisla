import SwiftUI
import ZislaKit

/// Non-interactive overlay rendering macOS iMessage-inspired screen effects with deterministic seeded motion.
struct IMMessageEffectOverlayView: View {
    let effect: IMMessageEffect
    let text: String
    let startDate: Date

    static let duration: TimeInterval = 2.6

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if reduceMotion {
            EmptyView()
        } else {
            TimelineView(.animation(minimumInterval: 1.0 / 60.0)) { context in
                let elapsed = max(0, context.date.timeIntervalSince(startDate))
                let progress = min(max(elapsed / Self.duration, 0), 1)
                Canvas { graphics, size in
                    draw(effect: effect, in: &graphics, size: size, progress: progress)
                }
                .opacity(progress > 0.84 ? max(0, (1 - progress) / 0.16) : 1)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

    private func draw(effect: IMMessageEffect, in context: inout GraphicsContext, size: CGSize, progress: Double) {
        guard size.width > 1, size.height > 1 else { return }
        switch effect {
        case .fireworks:
            drawFireworks(in: &context, size: size, progress: progress)
        case .confetti:
            drawConfetti(in: &context, size: size, progress: progress)
        case .balloons:
            drawBalloons(in: &context, size: size, progress: progress)
        case .love:
            drawHearts(in: &context, size: size, progress: progress)
        case .lasers:
            drawLasers(in: &context, size: size, progress: progress)
        case .celebration:
            drawCelebration(in: &context, size: size, progress: progress)
        case .shootingStar:
            drawShootingStar(in: &context, size: size, progress: progress)
        case .echo:
            drawEcho(in: &context, size: size, progress: progress)
        case .spotlight:
            drawSpotlight(in: &context, size: size, progress: progress)
        case .slam, .loud, .gentle, .invisibleInk:
            break
        }
    }

    private func drawFireworks(in context: inout GraphicsContext, size: CGSize, progress: Double) {
        let bursts: [(x: Double, y: Double, start: Double, hue: Color)] = [
            (0.24, 0.34, 0.00, Color(red: 1.0, green: 0.36, blue: 0.48)),
            (0.74, 0.28, 0.14, Color(red: 0.35, green: 0.78, blue: 1.0)),
            (0.50, 0.42, 0.26, Color(red: 1.0, green: 0.80, blue: 0.24)),
            (0.36, 0.60, 0.40, Color(red: 0.72, green: 0.48, blue: 1.0)),
        ]
        for (burstIndex, burst) in bursts.enumerated() {
            let local = (progress - burst.start) / 0.56
            guard local > 0, local < 1 else { continue }
            let eased = 1 - pow(1 - local, 3)
            let alpha = max(0, 1 - pow(local, 1.8))
            let center = CGPoint(x: size.width * burst.x, y: size.height * burst.y)
            let maxRadius = min(size.width, size.height) * (0.28 + 0.06 * Double(burstIndex % 2))
            for spoke in 0..<24 {
                let seed = Self.seededUnit(burstIndex * 97 + spoke * 13)
                let angle = (Double(spoke) / 24.0) * .pi * 2 + (seed - 0.5) * 0.16
                let radius = maxRadius * eased * (0.65 + seed * 0.45)
                let tailRadius = max(0, radius - 14 * (1 - local * 0.6))
                let gravity = local * local * 22
                let p0 = CGPoint(x: center.x + cos(angle) * tailRadius, y: center.y + sin(angle) * tailRadius + gravity * 0.7)
                let p1 = CGPoint(x: center.x + cos(angle) * radius, y: center.y + sin(angle) * radius + gravity)
                var path = Path()
                path.move(to: p0)
                path.addLine(to: p1)
                context.stroke(path, with: .color(burst.hue.opacity(alpha * 0.9)), lineWidth: 2.2)
                let dotRect = CGRect(x: p1.x - 1.8, y: p1.y - 1.8, width: 3.6, height: 3.6)
                context.fill(Path(ellipseIn: dotRect), with: .color(.white.opacity(alpha * 0.9)))
            }
        }
    }

    private func drawConfetti(in context: inout GraphicsContext, size: CGSize, progress: Double) {
        let colors: [Color] = [.red, .orange, .yellow, .green, .cyan, .blue, .pink, .purple]
        for i in 0..<56 {
            let s1 = Self.seededUnit(i * 31 + 7)
            let s2 = Self.seededUnit(i * 47 + 19)
            let s3 = Self.seededUnit(i * 59 + 3)
            let delay = s1 * 0.25
            let local = max(0, min(1, (progress - delay) / 0.85))
            guard local > 0 else { continue }
            let x = size.width * (s2 + sin(local * 7 + s3 * 6.28) * 0.045)
            let y = -16 + (size.height + 36) * local * (0.78 + s3 * 0.35)
            let w = 6 + s1 * 4
            let h = 3.5 + s2 * 3.5
            let angle = Angle(radians: local * (4 + s3 * 5) + s1 * 3.14)
            let alpha = local < 0.85 ? 0.92 : max(0, (1 - local) / 0.15)
            context.drawLayer { layer in
                layer.translateBy(x: x, y: y)
                layer.rotate(by: angle)
                let rect = CGRect(x: -w / 2, y: -h / 2, width: w, height: h)
                layer.fill(Path(roundedRect: rect, cornerRadius: 1), with: .color(colors[i % colors.count].opacity(alpha)))
            }
        }
    }

    private func drawBalloons(in context: inout GraphicsContext, size: CGSize, progress: Double) {
        let colors: [Color] = [
            Color(red: 1.0, green: 0.35, blue: 0.42),
            Color(red: 0.22, green: 0.65, blue: 1.0),
            Color(red: 1.0, green: 0.78, blue: 0.20),
            Color(red: 0.34, green: 0.84, blue: 0.56),
            Color(red: 0.76, green: 0.46, blue: 1.0),
        ]
        for i in 0..<14 {
            let sx = Self.seededUnit(i * 41 + 5)
            let speed = 0.78 + Self.seededUnit(i * 53 + 11) * 0.42
            let radiusX = 14 + Self.seededUnit(i * 19 + 2) * 8
            let radiusY = radiusX * 1.24
            let x = size.width * (0.08 + sx * 0.84) + sin(progress * 5 + Double(i)) * 12
            let y = size.height + radiusY + 12 - (size.height + radiusY * 3.4) * progress * speed
            let rect = CGRect(x: x - radiusX, y: y - radiusY, width: radiusX * 2, height: radiusY * 2)
            let tint = colors[i % colors.count]
            var string = Path()
            string.move(to: CGPoint(x: x, y: y + radiusY))
            string.addCurve(
                to: CGPoint(x: x + sin(progress * 6 + Double(i)) * 5, y: y + radiusY + 26),
                control1: CGPoint(x: x - 4, y: y + radiusY + 10),
                control2: CGPoint(x: x + 4, y: y + radiusY + 18)
            )
            context.stroke(string, with: .color(.white.opacity(0.45)), lineWidth: 1)
            context.fill(Path(ellipseIn: rect), with: .color(tint.opacity(0.76)))
            let gloss = CGRect(x: x - radiusX * 0.45, y: y - radiusY * 0.5, width: radiusX * 0.35, height: radiusY * 0.55)
            context.fill(Path(ellipseIn: gloss), with: .color(.white.opacity(0.32)))
        }
    }

    private func drawHearts(in context: inout GraphicsContext, size: CGSize, progress: Double) {
        for i in 0..<18 {
            let s1 = Self.seededUnit(i * 37 + 11)
            let s2 = Self.seededUnit(i * 29 + 17)
            let delay = s1 * 0.25
            let local = max(0, min(1, (progress - delay) / 0.8))
            guard local > 0 else { continue }
            let x = size.width * (0.12 + s2 * 0.76) + sin(local * 5 + Double(i)) * 10
            let y = size.height * (0.95 - local * (0.95 + s1 * 0.25))
            let scale = 10 + s1 * 12
            let alpha = local < 0.72 ? 0.85 : max(0, (1 - local) / 0.28)
            let heart = Self.heartPath(center: CGPoint(x: x, y: y), size: scale)
            let color = i % 3 == 0 ? Color(red: 1.0, green: 0.40, blue: 0.56) : Color(red: 0.98, green: 0.24, blue: 0.38)
            context.fill(heart, with: .color(color.opacity(alpha)))
        }
    }

    private func drawLasers(in context: inout GraphicsContext, size: CGSize, progress: Double) {
        let beams: [Color] = [.cyan, Color(red: 1.0, green: 0.22, blue: 0.72), .blue, .purple]
        for i in 0..<7 {
            let sweep = sin(progress * .pi * 3 + Double(i) * 0.9)
            let originX = i % 2 == 0 ? 0 : size.width
            let originY = size.height * (0.12 + Double(i) * 0.12)
            let endX = i % 2 == 0 ? size.width : 0
            let endY = size.height * (0.5 + sweep * 0.45)
            var path = Path()
            path.move(to: CGPoint(x: originX, y: originY))
            path.addLine(to: CGPoint(x: endX, y: endY))
            let color = beams[i % beams.count]
            context.stroke(path, with: .color(color.opacity(0.28)), lineWidth: 10)
            context.stroke(path, with: .color(color.opacity(0.75)), lineWidth: 2.5)
        }
    }

    private func drawCelebration(in context: inout GraphicsContext, size: CGSize, progress: Double) {
        for i in 0..<42 {
            let s1 = Self.seededUnit(i * 43 + 9)
            let s2 = Self.seededUnit(i * 61 + 3)
            let x = size.width * s1 + sin(progress * 8 + Double(i)) * 8
            let y = -10 + (size.height + 28) * min(1, progress * (0.85 + s2 * 0.45))
            let pulse = 0.55 + 0.45 * sin(progress * 18 + Double(i) * 1.7)
            let r = (2 + s2 * 3.5) * pulse
            let color = i % 2 == 0 ? Color(red: 1.0, green: 0.86, blue: 0.36) : Color.white
            context.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)), with: .color(color.opacity(0.88)))
        }
    }

    private func drawShootingStar(in context: inout GraphicsContext, size: CGSize, progress: Double) {
        let headX = -40 + (size.width + 120) * progress
        let headY = size.height * 0.16 + size.height * 0.62 * progress
        let tailX = headX - 110
        let tailY = headY - 62
        var path = Path()
        path.move(to: CGPoint(x: tailX, y: tailY))
        path.addLine(to: CGPoint(x: headX, y: headY))
        let gradient = Gradient(colors: [.clear, Color.cyan.opacity(0.45), .white])
        context.stroke(
            path,
            with: .linearGradient(gradient, startPoint: CGPoint(x: tailX, y: tailY), endPoint: CGPoint(x: headX, y: headY)),
            lineWidth: 4
        )
        let star = CGRect(x: headX - 6, y: headY - 6, width: 12, height: 12)
        context.fill(Path(ellipseIn: star), with: .color(.white.opacity(0.95)))
        for i in 0..<18 {
            let t = Self.seededUnit(i * 23 + 5)
            let sx = tailX + (headX - tailX) * t
            let sy = tailY + (headY - tailY) * t + (Self.seededUnit(i * 17) - 0.5) * 18
            let sr = 1.2 + Self.seededUnit(i * 13) * 2.2
            context.fill(
                Path(ellipseIn: CGRect(x: sx - sr, y: sy - sr, width: sr * 2, height: sr * 2)),
                with: .color(Color(red: 1.0, green: 0.94, blue: 0.62).opacity(0.75 * t))
            )
        }
    }

    private func drawEcho(in context: inout GraphicsContext, size: CGSize, progress: Double) {
        let snippet = String(text.prefix(12))
        let resolved = context.resolve(Text(verbatim: snippet).font(.system(size: 13, weight: .semibold)).foregroundColor(.white))
        for i in 0..<7 {
            let s1 = Self.seededUnit(i * 37 + 13)
            let s2 = Self.seededUnit(i * 53 + 29)
            let local = max(0, min(1, (progress - Double(i) * 0.06) / 0.72))
            guard local > 0 else { continue }
            let x = size.width * (0.16 + s1 * 0.68)
            let y = size.height * (0.18 + s2 * 0.64)
            let alpha = sin(local * .pi) * 0.62
            context.drawLayer { layer in
                layer.opacity = alpha
                let pill = CGRect(x: x - 48, y: y - 14, width: 96, height: 28)
                layer.fill(Path(roundedRect: pill, cornerRadius: 14), with: .color(Color(red: 0.04, green: 0.52, blue: 1.0).opacity(0.55)))
                layer.draw(resolved, at: CGPoint(x: x, y: y), anchor: .center)
            }
        }
    }

    private func drawSpotlight(in context: inout GraphicsContext, size: CGSize, progress: Double) {
        let alpha = sin(progress * .pi)
        context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.black.opacity(0.42 * alpha)))
        let spotX = size.width * (0.28 + 0.44 * progress)
        let spotY = size.height * 0.58
        let r = min(size.width, size.height) * 0.42
        let gradient = Gradient(colors: [.white.opacity(0.32 * alpha), .clear])
        context.fill(
            Path(ellipseIn: CGRect(x: spotX - r, y: spotY - r, width: r * 2, height: r * 2)),
            with: .radialGradient(gradient, center: CGPoint(x: spotX, y: spotY), startRadius: 4, endRadius: r)
        )
    }

    private static func heartPath(center: CGPoint, size: Double) -> Path {
        var path = Path()
        let s = size * 0.5
        path.move(to: CGPoint(x: center.x, y: center.y + s * 0.85))
        path.addCurve(
            to: CGPoint(x: center.x - s, y: center.y - s * 0.15),
            control1: CGPoint(x: center.x - s * 0.8, y: center.y + s * 0.35),
            control2: CGPoint(x: center.x - s, y: center.y + s * 0.05)
        )
        path.addArc(
            center: CGPoint(x: center.x - s * 0.5, y: center.y - s * 0.25),
            radius: s * 0.5,
            startAngle: .degrees(180),
            endAngle: .degrees(0),
            clockwise: false
        )
        path.addArc(
            center: CGPoint(x: center.x + s * 0.5, y: center.y - s * 0.25),
            radius: s * 0.5,
            startAngle: .degrees(180),
            endAngle: .degrees(0),
            clockwise: false
        )
        path.addCurve(
            to: CGPoint(x: center.x, y: center.y + s * 0.85),
            control1: CGPoint(x: center.x + s, y: center.y + s * 0.05),
            control2: CGPoint(x: center.x + s * 0.8, y: center.y + s * 0.35)
        )
        path.closeSubpath()
        return path
    }

    private static func seededUnit(_ seed: Int) -> Double {
        let x = sin(Double(seed) * 12.9898 + 78.233) * 43758.5453
        return x - floor(x)
    }
}
