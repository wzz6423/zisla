import AppKit
import QuartzCore
import SwiftUI
import ZislaKit

/// Authentic macOS Messages speech-bubble contour with an optional curved bottom tail.
struct IMessageBubbleShape: InsettableShape {
    let isFromMe: Bool
    let hasTail: Bool
    var cornerRadius: CGFloat = 17
    var tailWidth: CGFloat = 4.5
    var tailDrop: CGFloat = 2.5
    var insetAmount: CGFloat = 0

    func inset(by amount: CGFloat) -> IMessageBubbleShape {
        var copy = self
        copy.insetAmount += amount
        return copy
    }

    func path(in rect: CGRect) -> Path {
        let insetRect = rect.insetBy(dx: insetAmount, dy: insetAmount)
        guard insetRect.width > 1, insetRect.height > 1 else {
            return Path()
        }
        let maxRadius = min(cornerRadius, min(insetRect.width, insetRect.height) * 0.5)
        guard hasTail else {
            return Path(roundedRect: insetRect, cornerRadius: maxRadius, style: .continuous)
        }
        let tail = min(tailWidth, insetRect.width * 0.22)
        let drop = min(tailDrop, insetRect.height * 0.14)
        let bodyRect = CGRect(
            x: insetRect.minX + (isFromMe ? 0 : tail),
            y: insetRect.minY,
            width: max(1, insetRect.width - tail),
            height: max(1, insetRect.height - drop)
        )
        let r = min(cornerRadius, min(bodyRect.width, bodyRect.height) * 0.5)
        let left = bodyRect.minX
        let right = bodyRect.maxX
        let top = bodyRect.minY
        let bottom = bodyRect.maxY
        let tipY = bottom + drop

        var path = Path()
        if isFromMe {
            path.move(to: CGPoint(x: left + r, y: top))
            path.addLine(to: CGPoint(x: right - r, y: top))
            path.addArc(
                center: CGPoint(x: right - r, y: top + r),
                radius: r,
                startAngle: .radians(-.pi / 2),
                endAngle: .radians(0),
                clockwise: false
            )
            path.addLine(to: CGPoint(x: right, y: max(top + r, bottom - min(r, 11))))
            // Outer droplet sweep extending downward past bottom.
            path.addCurve(
                to: CGPoint(x: right + tail, y: tipY),
                control1: CGPoint(x: right, y: bottom - 1.5),
                control2: CGPoint(x: right + tail * 0.35, y: tipY - 0.3)
            )
            // Keep underside control points at or below bottom so the join stays flat with no upward notch.
            let joinX = max(left + r, right - 7.5)
            path.addCurve(
                to: CGPoint(x: joinX, y: bottom),
                control1: CGPoint(x: right + 0.4, y: tipY),
                control2: CGPoint(x: max(left + r, right - 4.0), y: bottom)
            )
            path.addLine(to: CGPoint(x: left + r, y: bottom))
            path.addArc(
                center: CGPoint(x: left + r, y: bottom - r),
                radius: r,
                startAngle: .radians(.pi / 2),
                endAngle: .radians(.pi),
                clockwise: false
            )
            path.addLine(to: CGPoint(x: left, y: top + r))
            path.addArc(
                center: CGPoint(x: left + r, y: top + r),
                radius: r,
                startAngle: .radians(.pi),
                endAngle: .radians(-.pi / 2),
                clockwise: false
            )
        } else {
            path.move(to: CGPoint(x: right - r, y: top))
            path.addLine(to: CGPoint(x: left + r, y: top))
            path.addArc(
                center: CGPoint(x: left + r, y: top + r),
                radius: r,
                startAngle: .radians(-.pi / 2),
                endAngle: .radians(.pi),
                clockwise: true
            )
            path.addLine(to: CGPoint(x: left, y: max(top + r, bottom - min(r, 11))))
            // Outer droplet sweep extending downward past bottom.
            path.addCurve(
                to: CGPoint(x: left - tail, y: tipY),
                control1: CGPoint(x: left, y: bottom - 1.5),
                control2: CGPoint(x: left - tail * 0.35, y: tipY - 0.3)
            )
            // Keep underside control points at or below bottom so the join stays flat with no upward notch.
            let joinX = min(right - r, left + 7.5)
            path.addCurve(
                to: CGPoint(x: joinX, y: bottom),
                control1: CGPoint(x: left - 0.4, y: tipY),
                control2: CGPoint(x: min(right - r, left + 4.0), y: bottom)
            )
            path.addLine(to: CGPoint(x: right - r, y: bottom))
            path.addArc(
                center: CGPoint(x: right - r, y: bottom - r),
                radius: r,
                startAngle: .radians(.pi / 2),
                endAngle: .radians(0),
                clockwise: true
            )
            path.addLine(to: CGPoint(x: right, y: top + r))
            path.addArc(
                center: CGPoint(x: right - r, y: top + r),
                radius: r,
                startAngle: .radians(0),
                endAngle: .radians(-.pi / 2),
                clockwise: true
            )
        }
        path.closeSubpath()
        return path
    }
}

/// GPU-accelerated sparkling particle cover replicating iMessage Invisible Ink.
struct IMInvisibleInkOverlayView: NSViewRepresentable {
    var isHidden: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeNSView(context: Context) -> IMInvisibleInkHostView {
        IMInvisibleInkHostView()
    }

    func updateNSView(_ nsView: IMInvisibleInkHostView, context: Context) {
        nsView.configure(isActive: !isHidden && !reduceMotion)
    }

    static func dismantleNSView(_ nsView: IMInvisibleInkHostView, coordinator: ()) {
        nsView.tearDown()
    }
}

@MainActor
final class IMInvisibleInkHostView: NSView {
    private let emitter = CAEmitterLayer()
    private var configured = false

    override var isFlipped: Bool { true }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.masksToBounds = true
        setupEmitter()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        wantsLayer = true
        layer?.masksToBounds = true
        setupEmitter()
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        emitter.frame = bounds
        emitter.emitterPosition = CGPoint(x: bounds.midX, y: bounds.midY)
        emitter.emitterSize = CGSize(width: max(1, bounds.width), height: max(1, bounds.height))
        CATransaction.commit()
    }

    func configure(isActive: Bool) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        emitter.birthRate = isActive ? 1.0 : 0.0
        emitter.opacity = isActive ? 1.0 : 0.0
        CATransaction.commit()
    }

    func tearDown() {
        emitter.birthRate = 0
        emitter.removeAllAnimations()
        emitter.removeFromSuperlayer()
    }

    private func setupEmitter() {
        guard !configured else { return }
        configured = true
        emitter.emitterShape = .rectangle
        emitter.emitterMode = .volume
        emitter.renderMode = .unordered
        let speck = IMSpriteFactory.glowOrb(diameter: 10)
        let bright = CAEmitterCell()
        bright.contents = speck
        bright.birthRate = 120
        bright.lifetime = 0.9
        bright.lifetimeRange = 0.45
        bright.velocity = 14
        bright.velocityRange = 12
        bright.emissionRange = .pi * 2
        bright.scale = 0.24
        bright.scaleRange = 0.14
        bright.alphaSpeed = -1.0
        bright.color = NSColor(white: 0.96, alpha: 0.85).cgColor

        let soft = CAEmitterCell()
        soft.contents = speck
        soft.birthRate = 90
        soft.lifetime = 1.15
        soft.lifetimeRange = 0.5
        soft.velocity = 8
        soft.velocityRange = 8
        soft.emissionRange = .pi * 2
        soft.scale = 0.34
        soft.scaleRange = 0.18
        soft.alphaSpeed = -0.8
        soft.color = NSColor(white: 0.78, alpha: 0.58).cgColor

        emitter.emitterCells = [bright, soft]
        layer?.addSublayer(emitter)
    }
}

/// Non-interactive GPU Core Animation overlay replicating macOS iMessage screen effects at native display refresh rate.
struct IMMessageEffectOverlayView: View {
    let effect: IMMessageEffect
    let text: String
    let isFromMe: Bool
    let token: UUID

    static let duration: TimeInterval = 3.2

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if reduceMotion {
            EmptyView()
        } else {
            IMCoreAnimationEffectHostView(
                effect: effect,
                text: text,
                isFromMe: isFromMe,
                token: token
            )
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}

struct IMCoreAnimationEffectHostView: NSViewRepresentable {
    let effect: IMMessageEffect
    let text: String
    let isFromMe: Bool
    let token: UUID

    func makeNSView(context: Context) -> IMCoreAnimationEffectView {
        IMCoreAnimationEffectView()
    }

    func updateNSView(_ nsView: IMCoreAnimationEffectView, context: Context) {
        nsView.play(effect: effect, text: text, isFromMe: isFromMe, token: token)
    }

    static func dismantleNSView(_ nsView: IMCoreAnimationEffectView, coordinator: ()) {
        nsView.tearDown()
    }
}

@MainActor
final class IMCoreAnimationEffectView: NSView {
    private var activeToken: UUID?
    private var activeEffect: IMMessageEffect?
    private var activeText = ""
    private var activeIsFromMe = false
    private let effectContainer = CALayer()

    override var isFlipped: Bool { true }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.masksToBounds = true
        layer?.addSublayer(effectContainer)
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        wantsLayer = true
        layer?.masksToBounds = true
        layer?.addSublayer(effectContainer)
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        effectContainer.frame = bounds
        CATransaction.commit()
        if let activeEffect, effectContainer.sublayers?.isEmpty != false, bounds.width > 10, bounds.height > 10 {
            rebuild(effect: activeEffect, text: activeText, isFromMe: activeIsFromMe)
        }
    }

    func play(effect: IMMessageEffect, text: String, isFromMe: Bool, token: UUID) {
        guard activeToken != token else { return }
        activeToken = token
        activeEffect = effect
        activeText = text
        activeIsFromMe = isFromMe
        if bounds.width > 10, bounds.height > 10 {
            rebuild(effect: effect, text: text, isFromMe: isFromMe)
        }
    }

    func tearDown() {
        activeToken = nil
        activeEffect = nil
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for sublayer in effectContainer.sublayers ?? [] {
            sublayer.removeAllAnimations()
            if let emitter = sublayer as? CAEmitterLayer {
                emitter.birthRate = 0
            }
            sublayer.removeFromSuperlayer()
        }
        CATransaction.commit()
    }

    private func rebuild(effect: IMMessageEffect, text: String, isFromMe: Bool) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for sublayer in effectContainer.sublayers ?? [] {
            sublayer.removeAllAnimations()
            if let emitter = sublayer as? CAEmitterLayer {
                emitter.birthRate = 0
            }
            sublayer.removeFromSuperlayer()
        }
        effectContainer.frame = bounds
        effectContainer.masksToBounds = true
        let size = bounds.size
        let duration = IMMessageEffectOverlayView.duration

        switch effect {
        case .fireworks:
            buildFireworks(size: size, duration: duration)
        case .confetti:
            buildConfetti(size: size, duration: duration)
        case .balloons:
            buildBalloons(size: size, duration: duration)
        case .love:
            buildLove(size: size, duration: duration)
        case .lasers:
            buildLasers(size: size, duration: duration)
        case .celebration:
            buildCelebration(size: size, duration: duration)
        case .shootingStar:
            buildShootingStar(size: size, duration: duration)
        case .echo:
            buildEcho(text: text, isFromMe: isFromMe, size: size, duration: duration)
        case .spotlight:
            buildSpotlight(size: size, duration: duration)
        case .slam, .loud, .gentle, .invisibleInk:
            break
        }
        CATransaction.commit()
    }

    private func addBackdropScrim(peakOpacity: Float, duration: CFTimeInterval) {
        let scrim = CALayer()
        scrim.frame = CGRect(origin: .zero, size: bounds.size)
        scrim.backgroundColor = NSColor.black.cgColor
        scrim.opacity = 0
        let anim = CAKeyframeAnimation(keyPath: "opacity")
        anim.values = [0, peakOpacity, peakOpacity, 0]
        anim.keyTimes = [0, 0.14, 0.78, 1.0]
        anim.duration = duration
        anim.fillMode = .forwards
        anim.isRemovedOnCompletion = false
        scrim.add(anim, forKey: "scrimFade")
        effectContainer.addSublayer(scrim)
    }

    private func scheduleEmitterBurst(
        _ emitter: CAEmitterLayer,
        startDelay: CFTimeInterval,
        activeDuration: CFTimeInterval,
        totalDuration: CFTimeInterval
    ) {
        // Keep model birthRate at 0 so the emitter stops cleanly instead of double-offsetting beginTime.
        emitter.birthRate = 0
        let anim = CAKeyframeAnimation(keyPath: "birthRate")
        anim.duration = totalDuration
        anim.calculationMode = .discrete
        if startDelay <= 0.001 {
            let stopTime = min(0.98, activeDuration / totalDuration)
            anim.keyTimes = [0, NSNumber(value: stopTime), 1]
            anim.values = [1, 0, 0]
        } else {
            let startTime = min(0.90, startDelay / totalDuration)
            let stopTime = min(0.98, max(startTime + 0.01, (startDelay + activeDuration) / totalDuration))
            anim.keyTimes = [0, NSNumber(value: startTime), NSNumber(value: stopTime), 1]
            anim.values = [0, 1, 0, 0]
        }
        anim.fillMode = .forwards
        anim.isRemovedOnCompletion = false
        emitter.add(anim, forKey: "birthRate")
    }

    private func buildFireworks(size: CGSize, duration: CFTimeInterval) {
        addBackdropScrim(peakOpacity: 0.48, duration: duration)
        let orb = IMSpriteFactory.glowOrb(diameter: 24)
        let bursts: [(x: CGFloat, y: CGFloat, delay: CFTimeInterval, color: NSColor)] = [
            (0.24, 0.34, 0.05, NSColor(red: 1.0, green: 0.30, blue: 0.44, alpha: 1)),
            (0.76, 0.28, 0.36, NSColor(red: 0.28, green: 0.78, blue: 1.0, alpha: 1)),
            (0.50, 0.36, 0.68, NSColor(red: 1.0, green: 0.80, blue: 0.22, alpha: 1)),
            (0.32, 0.56, 1.02, NSColor(red: 0.72, green: 0.44, blue: 1.0, alpha: 1)),
            (0.70, 0.52, 1.32, NSColor(red: 0.32, green: 0.94, blue: 0.62, alpha: 1)),
        ]
        for burst in bursts {
            let emitter = CAEmitterLayer()
            emitter.emitterPosition = CGPoint(x: size.width * burst.x, y: size.height * burst.y)
            emitter.emitterShape = .point
            emitter.renderMode = .additive

            let spark = CAEmitterCell()
            spark.contents = orb
            spark.birthRate = 200
            spark.lifetime = 1.25
            spark.lifetimeRange = 0.35
            spark.velocity = 135
            spark.velocityRange = 65
            spark.emissionRange = .pi * 2
            spark.yAcceleration = 95
            spark.scale = 0.32
            spark.scaleRange = 0.16
            spark.scaleSpeed = -0.22
            spark.alphaSpeed = -0.78
            spark.color = burst.color.cgColor

            let core = CAEmitterCell()
            core.contents = orb
            core.birthRate = 80
            core.lifetime = 0.85
            core.velocity = 82
            core.velocityRange = 40
            core.emissionRange = .pi * 2
            core.yAcceleration = 60
            core.scale = 0.20
            core.scaleSpeed = -0.18
            core.alphaSpeed = -1.05
            core.color = NSColor.white.cgColor

            emitter.emitterCells = [spark, core]
            effectContainer.addSublayer(emitter)
            scheduleEmitterBurst(emitter, startDelay: burst.delay, activeDuration: 0.12, totalDuration: duration)
        }
    }

    private func buildConfetti(size: CGSize, duration: CFTimeInterval) {
        let emitter = CAEmitterLayer()
        emitter.emitterPosition = CGPoint(x: size.width * 0.5, y: -12)
        emitter.emitterSize = CGSize(width: size.width * 1.1, height: 4)
        emitter.emitterShape = .line

        let colors: [NSColor] = [
            NSColor(red: 1.0, green: 0.26, blue: 0.36, alpha: 1),
            NSColor(red: 0.16, green: 0.62, blue: 1.0, alpha: 1),
            NSColor(red: 1.0, green: 0.82, blue: 0.18, alpha: 1),
            NSColor(red: 0.26, green: 0.88, blue: 0.52, alpha: 1),
            NSColor(red: 0.78, green: 0.42, blue: 1.0, alpha: 1),
            NSColor(red: 1.0, green: 0.56, blue: 0.16, alpha: 1),
        ]
        let piece = IMSpriteFactory.confettiRect()
        emitter.emitterCells = colors.map { color in
            let cell = CAEmitterCell()
            cell.contents = piece
            cell.birthRate = 22
            cell.lifetime = 3.0
            cell.lifetimeRange = 0.6
            cell.velocity = 95
            cell.velocityRange = 65
            cell.emissionLongitude = .pi * 0.5
            cell.emissionRange = .pi * 0.36
            cell.yAcceleration = 130
            cell.xAcceleration = 12
            cell.spin = 4.2
            cell.spinRange = 5.5
            cell.scale = 0.58
            cell.scaleRange = 0.28
            cell.alphaSpeed = -0.25
            cell.color = color.cgColor
            return cell
        }
        effectContainer.addSublayer(emitter)
        scheduleEmitterBurst(emitter, startDelay: 0, activeDuration: duration * 0.45, totalDuration: duration)
    }

    private func buildBalloons(size: CGSize, duration: CFTimeInterval) {
        let palette: [NSColor] = [
            NSColor(red: 1.0, green: 0.29, blue: 0.38, alpha: 1),
            NSColor(red: 0.14, green: 0.60, blue: 1.0, alpha: 1),
            NSColor(red: 1.0, green: 0.76, blue: 0.14, alpha: 1),
            NSColor(red: 0.26, green: 0.84, blue: 0.54, alpha: 1),
            NSColor(red: 0.74, green: 0.42, blue: 1.0, alpha: 1),
        ]
        for index in 0..<14 {
            let color = palette[index % palette.count]
            let image = IMSpriteFactory.balloon(color: color)
            let layer = CALayer()
            let scale = 0.72 + CGFloat(Self.seededUnit(index * 17 + 3)) * 0.48
            let w: CGFloat = 54 * scale
            let h: CGFloat = 96 * scale
            layer.bounds = CGRect(x: 0, y: 0, width: w, height: h)
            layer.contents = image
            let startX = size.width * (0.06 + CGFloat(Self.seededUnit(index * 41 + 5)) * 0.88)
            layer.position = CGPoint(x: startX, y: size.height + h * 0.7)
            let sway = CGFloat(Self.seededUnit(index * 29 + 7) - 0.5) * 44
            let path = CGMutablePath()
            path.move(to: CGPoint(x: startX, y: size.height + h * 0.7))
            path.addCurve(
                to: CGPoint(x: startX + sway, y: -h * 0.85),
                control1: CGPoint(x: startX - sway * 0.8, y: size.height * 0.62),
                control2: CGPoint(x: startX + sway * 1.1, y: size.height * 0.25)
            )
            let move = CAKeyframeAnimation(keyPath: "position")
            move.path = path
            move.duration = duration * (0.82 + Self.seededUnit(index * 53) * 0.26)
            move.beginTime = CACurrentMediaTime() + Self.seededUnit(index * 19) * 0.36
            move.timingFunction = CAMediaTimingFunction(name: .easeOut)
            move.fillMode = .both
            move.isRemovedOnCompletion = false
            layer.add(move, forKey: "rise")

            let tilt = CAKeyframeAnimation(keyPath: "transform.rotation.z")
            tilt.values = [-0.09, 0.08, -0.06, 0.04]
            tilt.duration = move.duration
            tilt.beginTime = move.beginTime
            tilt.fillMode = .both
            tilt.isRemovedOnCompletion = false
            layer.add(tilt, forKey: "tilt")
            effectContainer.addSublayer(layer)
        }
    }

    private func buildLove(size: CGSize, duration: CFTimeInterval) {
        let heartLayer = CALayer()
        let baseSize = min(size.width, size.height) * 0.62
        heartLayer.bounds = CGRect(x: 0, y: 0, width: baseSize, height: baseSize)
        heartLayer.contents = IMSpriteFactory.heartBalloon()
        heartLayer.position = CGPoint(x: size.width * 0.5, y: size.height * 0.58)
        heartLayer.opacity = 0

        let scale = CASpringAnimation(keyPath: "transform.scale")
        scale.fromValue = 0.20
        scale.toValue = 1.05
        scale.damping = 10.5
        scale.stiffness = 140
        scale.mass = 0.9
        scale.duration = 0.95
        scale.fillMode = .forwards
        scale.isRemovedOnCompletion = false
        heartLayer.add(scale, forKey: "inflate")

        let rise = CAKeyframeAnimation(keyPath: "position.y")
        rise.values = [size.height * 0.68, size.height * 0.54, size.height * 0.48, -baseSize * 0.7]
        rise.keyTimes = [0, 0.25, 0.62, 1.0]
        rise.duration = duration
        rise.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        rise.fillMode = .forwards
        rise.isRemovedOnCompletion = false
        heartLayer.add(rise, forKey: "floatUp")

        let fade = CAKeyframeAnimation(keyPath: "opacity")
        fade.values = [0, 0.98, 0.96, 0]
        fade.keyTimes = [0, 0.14, 0.78, 1.0]
        fade.duration = duration
        fade.fillMode = .forwards
        fade.isRemovedOnCompletion = false
        heartLayer.add(fade, forKey: "fadeHeart")
        effectContainer.addSublayer(heartLayer)
    }

    private func buildLasers(size: CGSize, duration: CFTimeInterval) {
        addBackdropScrim(peakOpacity: 0.56, duration: duration)
        let hues: [NSColor] = [
            NSColor.cyan,
            NSColor(red: 1.0, green: 0.20, blue: 0.76, alpha: 1),
            NSColor(red: 0.22, green: 0.54, blue: 1.0, alpha: 1),
            NSColor(red: 0.72, green: 0.30, blue: 1.0, alpha: 1),
            NSColor(red: 0.24, green: 0.96, blue: 0.84, alpha: 1),
            NSColor(red: 1.0, green: 0.36, blue: 0.64, alpha: 1),
        ]
        for (index, color) in hues.enumerated() {
            let beam = CAGradientLayer()
            let anchorX = size.width * (index % 2 == 0 ? 0.12 : 0.88)
            beam.bounds = CGRect(x: 0, y: 0, width: 38, height: max(size.width, size.height) * 1.45)
            beam.anchorPoint = CGPoint(x: 0.5, y: 0)
            beam.position = CGPoint(x: anchorX, y: -24)
            beam.colors = [
                color.withAlphaComponent(0.78).cgColor,
                color.withAlphaComponent(0.28).cgColor,
                NSColor.clear.cgColor,
            ]
            beam.locations = [0, 0.55, 1]
            beam.compositingFilter = "screenBlendMode"

            let swing = CAKeyframeAnimation(keyPath: "transform.rotation.z")
            let base: CGFloat = index % 2 == 0 ? -0.55 : 0.55
            let delta: CGFloat = (index % 2 == 0 ? 1 : -1) * (0.42 + CGFloat(index % 3) * 0.18)
            swing.values = [base, base + delta, base - delta * 0.4, base + delta * 0.8, base]
            swing.duration = duration
            swing.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            beam.add(swing, forKey: "laserSweep")

            let fade = CAKeyframeAnimation(keyPath: "opacity")
            fade.values = [0, 0.95, 0.88, 0]
            fade.keyTimes = [0, 0.12, 0.82, 1.0]
            fade.duration = duration
            fade.fillMode = .forwards
            fade.isRemovedOnCompletion = false
            beam.add(fade, forKey: "laserFade")
            effectContainer.addSublayer(beam)
        }
    }

    private func buildCelebration(size: CGSize, duration: CFTimeInterval) {
        let star = IMSpriteFactory.starFlare(diameter: 22)
        let origins: [(x: CGFloat, angle: CGFloat)] = [
            (0.08, .pi * 0.28),
            (0.92, .pi * 0.72),
        ]
        for origin in origins {
            let emitter = CAEmitterLayer()
            emitter.emitterPosition = CGPoint(x: size.width * origin.x, y: 12)
            emitter.emitterShape = .point
            emitter.renderMode = .additive

            let gold = CAEmitterCell()
            gold.contents = star
            gold.birthRate = 85
            gold.lifetime = 2.1
            gold.lifetimeRange = 0.5
            gold.velocity = 175
            gold.velocityRange = 90
            gold.emissionLongitude = origin.angle
            gold.emissionRange = 0.42
            gold.yAcceleration = 135
            gold.spin = 3.0
            gold.spinRange = 4.0
            gold.scale = 0.48
            gold.scaleRange = 0.28
            gold.alphaSpeed = -0.46
            gold.color = NSColor(red: 1.0, green: 0.84, blue: 0.30, alpha: 1).cgColor

            let white = CAEmitterCell()
            white.contents = star
            white.birthRate = 50
            white.lifetime = 1.6
            white.velocity = 140
            white.velocityRange = 65
            white.emissionLongitude = origin.angle
            white.emissionRange = 0.5
            white.yAcceleration = 115
            white.scale = 0.32
            white.scaleRange = 0.16
            white.alphaSpeed = -0.60
            white.color = NSColor.white.cgColor

            emitter.emitterCells = [gold, white]
            effectContainer.addSublayer(emitter)
            scheduleEmitterBurst(emitter, startDelay: 0, activeDuration: duration * 0.45, totalDuration: duration)
        }
    }

    private func buildShootingStar(size: CGSize, duration: CFTimeInterval) {
        addBackdropScrim(peakOpacity: 0.42, duration: duration)
        let path = CGMutablePath()
        let start = CGPoint(x: -40, y: size.height * 0.14)
        let end = CGPoint(x: size.width + 60, y: size.height * 0.72)
        path.move(to: start)
        path.addQuadCurve(to: end, control: CGPoint(x: size.width * 0.48, y: size.height * 0.24))

        let head = CALayer()
        head.bounds = CGRect(x: 0, y: 0, width: 32, height: 32)
        head.contents = IMSpriteFactory.starFlare(diameter: 64)
        head.position = start
        let flight = CAKeyframeAnimation(keyPath: "position")
        flight.path = path
        flight.duration = duration * 0.85
        flight.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        flight.fillMode = .forwards
        flight.isRemovedOnCompletion = false
        head.add(flight, forKey: "cometFlight")
        effectContainer.addSublayer(head)

        let trail = CAEmitterLayer()
        trail.renderMode = .additive
        trail.emitterPosition = start
        let trailMove = CAKeyframeAnimation(keyPath: "emitterPosition")
        trailMove.path = path
        trailMove.duration = flight.duration
        trailMove.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        trailMove.fillMode = .forwards
        trailMove.isRemovedOnCompletion = false
        trail.add(trailMove, forKey: "trailFlight")

        let dust = CAEmitterCell()
        dust.contents = IMSpriteFactory.glowOrb(diameter: 18)
        dust.birthRate = 180
        dust.lifetime = 0.75
        dust.lifetimeRange = 0.3
        dust.velocity = 22
        dust.velocityRange = 18
        dust.emissionRange = .pi * 2
        dust.scale = 0.36
        dust.scaleSpeed = -0.32
        dust.alphaSpeed = -1.25
        dust.color = NSColor(red: 1.0, green: 0.94, blue: 0.62, alpha: 1).cgColor
        trail.emitterCells = [dust]
        effectContainer.addSublayer(trail)
        scheduleEmitterBurst(trail, startDelay: 0, activeDuration: flight.duration * 0.88, totalDuration: duration)
    }

    private func buildEcho(text: String, isFromMe: Bool, size: CGSize, duration: CFTimeInterval) {
        guard let pillImage = IMSpriteFactory.bubblePill(text: text, isFromMe: isFromMe) else { return }
        let pillWidth = CGFloat(pillImage.width) / 2.0
        let pillHeight = CGFloat(pillImage.height) / 2.0
        for index in 0..<12 {
            let layer = CALayer()
            layer.contents = pillImage
            layer.contentsScale = 2.0
            let scale = 0.68 + CGFloat(Self.seededUnit(index * 19 + 3)) * 0.56
            layer.bounds = CGRect(x: 0, y: 0, width: pillWidth * scale, height: pillHeight * scale)
            let startX = size.width * (0.14 + CGFloat(Self.seededUnit(index * 31 + 1)) * 0.72)
            let startY = size.height * (0.14 + CGFloat(Self.seededUnit(index * 47 + 7)) * 0.72)
            layer.position = CGPoint(x: startX, y: startY)
            layer.opacity = 0

            let move = CAKeyframeAnimation(keyPath: "position")
            let driftX = CGFloat(Self.seededUnit(index * 23) - 0.5) * 65
            let driftY = CGFloat(Self.seededUnit(index * 37) - 0.5) * 45
            move.values = [
                CGPoint(x: startX - driftX * 0.4, y: startY - driftY * 0.4),
                CGPoint(x: startX + driftX, y: startY + driftY),
            ]
            move.duration = duration * 0.72
            move.beginTime = CACurrentMediaTime() + Double(index) * 0.08
            move.timingFunction = CAMediaTimingFunction(name: .easeOut)
            move.fillMode = .both
            move.isRemovedOnCompletion = false
            layer.add(move, forKey: "echoMove")

            let fade = CAKeyframeAnimation(keyPath: "opacity")
            fade.values = [0, 0.90, 0.72, 0]
            fade.keyTimes = [0, 0.18, 0.68, 1.0]
            fade.duration = move.duration
            fade.beginTime = move.beginTime
            fade.fillMode = .both
            fade.isRemovedOnCompletion = false
            layer.add(fade, forKey: "echoFade")
            effectContainer.addSublayer(layer)
        }
    }

    private func buildSpotlight(size: CGSize, duration: CFTimeInterval) {
        addBackdropScrim(peakOpacity: 0.48, duration: duration)
        let spot = CAGradientLayer()
        spot.type = .radial
        let radius = min(size.width, size.height) * 0.52
        spot.bounds = CGRect(x: 0, y: 0, width: radius * 2, height: radius * 2)
        spot.startPoint = CGPoint(x: 0.5, y: 0.5)
        spot.endPoint = CGPoint(x: 1.0, y: 1.0)
        spot.colors = [
            NSColor.white.withAlphaComponent(0.36).cgColor,
            NSColor.white.withAlphaComponent(0.10).cgColor,
            NSColor.clear.cgColor,
        ]
        spot.locations = [0, 0.55, 1]
        spot.position = CGPoint(x: size.width * 0.30, y: size.height * 0.54)
        let sweep = CAKeyframeAnimation(keyPath: "position.x")
        sweep.values = [size.width * 0.24, size.width * 0.76, size.width * 0.50]
        sweep.duration = duration
        sweep.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        spot.add(sweep, forKey: "spotSweep")
        effectContainer.addSublayer(spot)
    }

    private static func seededUnit(_ seed: Int) -> Double {
        let x = sin(Double(seed) * 12.9898 + 78.233) * 43758.5453
        return x - floor(x)
    }
}

/// Pre-rendered offscreen sprite images consumed directly by GPU CAEmitterLayer and CALayer animations.
@MainActor
private enum IMSpriteFactory {
    static func glowOrb(diameter: Int) -> CGImage? {
        let size = CGSize(width: diameter, height: diameter)
        guard let ctx = makeContext(size: size) else { return nil }
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let colors = [
            NSColor.white.cgColor,
            NSColor.white.withAlphaComponent(0.65).cgColor,
            NSColor.white.withAlphaComponent(0).cgColor,
        ] as CFArray
        guard let gradient = CGGradient(colorsSpace: colorSpace, colors: colors, locations: [0, 0.35, 1]) else {
            return nil
        }
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        ctx.drawRadialGradient(gradient, startCenter: center, startRadius: 0, endCenter: center, endRadius: size.width / 2, options: [])
        return ctx.makeImage()
    }

    static func confettiRect() -> CGImage? {
        let size = CGSize(width: 24, height: 14)
        guard let ctx = makeContext(size: size) else { return nil }
        let rect = CGRect(x: 2, y: 2, width: 20, height: 10)
        ctx.addPath(CGPath(roundedRect: rect, cornerWidth: 2, cornerHeight: 2, transform: nil))
        ctx.setFillColor(NSColor.white.cgColor)
        ctx.fillPath()
        return ctx.makeImage()
    }

    static func starFlare(diameter: Int) -> CGImage? {
        let size = CGSize(width: diameter, height: diameter)
        guard let ctx = makeContext(size: size) else { return nil }
        let cx = size.width / 2
        let cy = size.height / 2
        let outer = size.width * 0.48
        let inner = size.width * 0.12
        let path = CGMutablePath()
        for i in 0..<8 {
            let angle = CGFloat(i) * .pi / 4
            let r = i % 2 == 0 ? outer : inner
            let pt = CGPoint(x: cx + cos(angle) * r, y: cy + sin(angle) * r)
            if i == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
        }
        path.closeSubpath()
        ctx.setFillColor(NSColor.white.cgColor)
        ctx.addPath(path)
        ctx.fillPath()
        return ctx.makeImage()
    }

    static func balloon(color: NSColor) -> CGImage? {
        let size = CGSize(width: 108, height: 192)
        guard let ctx = makeContext(size: size) else { return nil }
        // Draw string below balloon body (CoreGraphics origin bottom-left).
        ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.55).cgColor)
        ctx.setLineWidth(2.2)
        ctx.move(to: CGPoint(x: 54, y: 66))
        ctx.addCurve(to: CGPoint(x: 58, y: 8), control1: CGPoint(x: 42, y: 46), control2: CGPoint(x: 68, y: 26))
        ctx.strokePath()

        let bodyRect = CGRect(x: 12, y: 72, width: 84, height: 108)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bright = color.blended(withFraction: 0.45, of: .white) ?? color
        let deep = color.blended(withFraction: 0.25, of: .black) ?? color
        ctx.saveGState()
        ctx.addEllipse(in: bodyRect)
        ctx.clip()
        if let gradient = CGGradient(
            colorsSpace: colorSpace,
            colors: [bright.cgColor, color.cgColor, deep.cgColor] as CFArray,
            locations: [0, 0.55, 1]
        ) {
            ctx.drawRadialGradient(
                gradient,
                startCenter: CGPoint(x: 38, y: 148),
                startRadius: 6,
                endCenter: CGPoint(x: 54, y: 122),
                endRadius: 64,
                options: [.drawsAfterEndLocation]
            )
        }
        ctx.setFillColor(NSColor.white.withAlphaComponent(0.38).cgColor)
        ctx.fillEllipse(in: CGRect(x: 26, y: 132, width: 18, height: 32))
        ctx.restoreGState()

        // Knot
        ctx.setFillColor(deep.cgColor)
        let knot = CGMutablePath()
        knot.move(to: CGPoint(x: 48, y: 72))
        knot.addLine(to: CGPoint(x: 60, y: 72))
        knot.addLine(to: CGPoint(x: 56, y: 63))
        knot.addLine(to: CGPoint(x: 52, y: 63))
        knot.closeSubpath()
        ctx.addPath(knot)
        ctx.fillPath()
        return ctx.makeImage()
    }

    static func heartBalloon() -> CGImage? {
        let size = CGSize(width: 240, height: 240)
        guard let ctx = makeContext(size: size) else { return nil }
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 120, y: 26))
        path.addCurve(to: CGPoint(x: 22, y: 134), control1: CGPoint(x: 62, y: 68), control2: CGPoint(x: 22, y: 98))
        path.addCurve(to: CGPoint(x: 120, y: 196), control1: CGPoint(x: 22, y: 190), control2: CGPoint(x: 88, y: 214))
        path.addCurve(to: CGPoint(x: 218, y: 134), control1: CGPoint(x: 152, y: 214), control2: CGPoint(x: 218, y: 190))
        path.addCurve(to: CGPoint(x: 120, y: 26), control1: CGPoint(x: 218, y: 98), control2: CGPoint(x: 178, y: 68))
        path.closeSubpath()

        let colorSpace = CGColorSpaceCreateDeviceRGB()
        ctx.saveGState()
        ctx.addPath(path)
        ctx.clip()
        if let gradient = CGGradient(
            colorsSpace: colorSpace,
            colors: [
                NSColor(red: 1.0, green: 0.42, blue: 0.56, alpha: 1).cgColor,
                NSColor(red: 0.96, green: 0.14, blue: 0.30, alpha: 1).cgColor,
                NSColor(red: 0.68, green: 0.04, blue: 0.16, alpha: 1).cgColor,
            ] as CFArray,
            locations: [0, 0.55, 1]
        ) {
            ctx.drawRadialGradient(
                gradient,
                startCenter: CGPoint(x: 86, y: 162),
                startRadius: 8,
                endCenter: CGPoint(x: 120, y: 118),
                endRadius: 124,
                options: [.drawsAfterEndLocation]
            )
        }
        ctx.setFillColor(NSColor.white.withAlphaComponent(0.32).cgColor)
        ctx.fillEllipse(in: CGRect(x: 48, y: 136, width: 34, height: 48))
        ctx.restoreGState()
        return ctx.makeImage()
    }

    static func bubblePill(text: String, isFromMe: Bool) -> CGImage? {
        let snippet = String(text.prefix(18)).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !snippet.isEmpty else { return nil }
        let font = NSFont.systemFont(ofSize: 12.5, weight: .regular)
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: NSColor.white,
        ]
        let ns = NSString(string: snippet)
        let measured = ns.size(withAttributes: attrs)
        let width = min(190, ceil(measured.width) + 22)
        let height = ceil(measured.height) + 12
        let imgSize = CGSize(width: width * 2, height: height * 2)
        guard let ctx = makeContext(size: imgSize) else { return nil }
        ctx.scaleBy(x: 2, y: 2)
        let rect = CGRect(x: 0, y: 0, width: width, height: height)
        let fill = isFromMe
            ? NSColor(red: 0.04, green: 0.52, blue: 1.0, alpha: 0.92)
            : NSColor(white: 0.30, alpha: 0.90)
        ctx.addPath(CGPath(roundedRect: rect, cornerWidth: height / 2, cornerHeight: height / 2, transform: nil))
        ctx.setFillColor(fill.cgColor)
        ctx.fillPath()
        let graphics = NSGraphicsContext(cgContext: ctx, flipped: false)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = graphics
        ns.draw(
            in: CGRect(x: 11, y: 6, width: width - 22, height: height - 12),
            withAttributes: attrs
        )
        NSGraphicsContext.restoreGraphicsState()
        return ctx.makeImage()
    }

    private static func makeContext(size: CGSize) -> CGContext? {
        let width = max(1, Int(ceil(size.width)))
        let height = max(1, Int(ceil(size.height)))
        return CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )
    }
}
