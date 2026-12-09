import SwiftUI
import ZislaCore

/// Playful miniature skeuomorphic icon animations for toolbox and system monitor actions.
enum MechanicalActionIconKind: Equatable {
    case broomSweep
    case trashDump
    case screenWipe
    case keyboardSweep
    case teleprompterScroll
    case mirrorReflect
}

/// Pure normalized motion helpers for miniature skeuomorphic action icons.
enum MechanicalMicroAnimationMath {
    /// Returns a smooth cyclic sweep angle in degrees for the broom handle.
    static func broomSweepDegrees(phase: Double) -> Double {
        sin(phase * .pi * 2) * 24
    }

    /// Returns normalized lid opening (0...1) and bin tilt angle (degrees) for trash dumping.
    static func trashDumpMotion(phase: Double) -> (lidOpen: Double, tiltDegrees: Double, speckProgress: Double) {
        let clamped = phase - floor(phase)
        // Rise smoothly, hold open while tilting and dropping specks, then settle back.
        let envelope = sin(min(1, max(0, clamped)) * .pi)
        return (
            lidOpen: min(1, envelope * 1.25),
            tiltDegrees: -envelope * 26,
            speckProgress: clamped
        )
    }

    /// Returns normalized wiper glide progress (0...1) across the miniature screen bezel.
    static func screenWipeProgress(phase: Double) -> Double {
        let t = phase - floor(phase)
        return 0.5 - 0.5 * cos(t * .pi * 2)
    }

    /// Returns a 0...1 bounce offset for a specific miniature keycap index.
    static func keyBounce(index: Int, phase: Double) -> Double {
        let wave = sin(phase * .pi * 2 - Double(index) * 0.85)
        return max(0, wave)
    }
}

/// Renders a miniature skeuomorphic animated icon that stays calm at rest (zero idle frames)
/// and animates smoothly while hovered, active, or briefly triggered by a click burst.
struct MechanicalActionIcon: View {
    let kind: MechanicalActionIconKind
    let accentColor: Color
    let isHovered: Bool
    let isActive: Bool
    let burstToken: Int
    var size: CGFloat = 16

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var burstDeadline: Date = .distantPast
    @State private var animationOrigin: Date = .now

    private var isAnimatingNow: Bool {
        !reduceMotion && (isHovered || isActive || burstDeadline > .now)
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !isAnimatingNow)) { context in
            let active = !reduceMotion && (isHovered || isActive || context.date < burstDeadline)
            let elapsed = active ? max(0, context.date.timeIntervalSince(animationOrigin)) : 0
            let phase = active ? elapsed / cycleDuration : 0
            iconCanvas(phase: phase, highlighted: isHovered || isActive || context.date < burstDeadline)
        }
        .frame(width: size, height: size)
        .onChange(of: isHovered) { _, hovered in
            if hovered { animationOrigin = .now }
        }
        .onChange(of: isActive) { _, active in
            if active { animationOrigin = .now }
        }
        .onChange(of: burstToken) { _, _ in
            guard !reduceMotion else { return }
            animationOrigin = .now
            burstDeadline = .now.addingTimeInterval(0.95)
        }
        .accessibilityHidden(true)
    }

    private var cycleDuration: Double {
        switch kind {
        case .broomSweep: 0.72
        case .trashDump: 0.90
        case .screenWipe: 0.95
        case .keyboardSweep: 0.85
        case .teleprompterScroll: 1.25
        case .mirrorReflect: 1.05
        }
    }

    @ViewBuilder
    private func iconCanvas(phase: Double, highlighted: Bool) -> some View {
        switch kind {
        case .broomSweep:
            BroomSweepCanvas(phase: phase, accentColor: accentColor, highlighted: highlighted)
        case .trashDump:
            TrashDumpCanvas(phase: phase, accentColor: accentColor, highlighted: highlighted)
        case .screenWipe:
            ScreenWipeCanvas(phase: phase, accentColor: accentColor, highlighted: highlighted)
        case .keyboardSweep:
            KeyboardSweepCanvas(phase: phase, accentColor: accentColor, highlighted: highlighted)
        case .teleprompterScroll:
            TeleprompterScrollCanvas(phase: phase, accentColor: accentColor, highlighted: highlighted)
        case .mirrorReflect:
            MirrorReflectCanvas(phase: phase, accentColor: accentColor, highlighted: highlighted)
        }
    }
}

private struct BroomSweepCanvas: View {
    let phase: Double
    let accentColor: Color
    let highlighted: Bool

    var body: some View {
        Canvas { context, size in
            let s = min(size.width, size.height)
            let angle = MechanicalMicroAnimationMath.broomSweepDegrees(phase: phase)
            let pivot = CGPoint(x: s * 0.62, y: s * 0.14)

            // Swept dust sparkles flying off the bristles during motion.
            if phase > 0.001 {
                let sweepDir: CGFloat = cos(phase * .pi * 2) >= 0 ? -1 : 1
                for i in 0..<3 {
                    let localT = (phase * 1.6 + Double(i) * 0.31).truncatingRemainder(dividingBy: 1.0)
                    let dx = sweepDir * CGFloat(localT) * s * 0.36
                    let dy = -CGFloat(sin(localT * .pi)) * s * 0.20
                    let dotX = s * 0.38 + dx + CGFloat(i - 1) * 1.6
                    let dotY = s * 0.84 + dy
                    let r: CGFloat = (1.3 - CGFloat(localT) * 0.6)
                    let alpha = (1.0 - localT) * 0.9
                    context.fill(
                        Path(ellipseIn: CGRect(x: dotX - r, y: dotY - r, width: r * 2, height: r * 2)),
                        with: .color(accentColor.opacity(alpha))
                    )
                }
            }

            context.drawLayer { layer in
                layer.translateBy(x: pivot.x, y: pivot.y)
                layer.rotate(by: .degrees(angle))
                layer.translateBy(x: -pivot.x, y: -pivot.y)

                // Wooden handle.
                var handle = Path()
                handle.move(to: CGPoint(x: s * 0.68, y: s * 0.10))
                handle.addLine(to: CGPoint(x: s * 0.44, y: s * 0.56))
                layer.stroke(
                    handle,
                    with: .linearGradient(
                        Gradient(colors: [
                            Color(red: 0.88, green: 0.70, blue: 0.44),
                            Color(red: 0.66, green: 0.46, blue: 0.24),
                        ]),
                        startPoint: CGPoint(x: s * 0.68, y: s * 0.10),
                        endPoint: CGPoint(x: s * 0.44, y: s * 0.56)
                    ),
                    style: StrokeStyle(lineWidth: s * 0.12, lineCap: .round)
                )

                // Flared straw broom head.
                var bristles = Path()
                bristles.move(to: CGPoint(x: s * 0.36, y: s * 0.53))
                bristles.addLine(to: CGPoint(x: s * 0.52, y: s * 0.60))
                bristles.addLine(to: CGPoint(x: s * 0.46, y: s * 0.90))
                bristles.addLine(to: CGPoint(x: s * 0.18, y: s * 0.80))
                bristles.closeSubpath()
                layer.fill(
                    bristles,
                    with: .linearGradient(
                        Gradient(colors: highlighted
                            ? [Color(red: 1.0, green: 0.86, blue: 0.44), accentColor.opacity(0.9)]
                            : [Color(red: 0.92, green: 0.78, blue: 0.44), Color(red: 0.74, green: 0.56, blue: 0.24)]),
                        startPoint: CGPoint(x: s * 0.44, y: s * 0.55),
                        endPoint: CGPoint(x: s * 0.28, y: s * 0.88)
                    )
                )

                // Metallic binding band.
                var band = Path()
                band.move(to: CGPoint(x: s * 0.35, y: s * 0.54))
                band.addLine(to: CGPoint(x: s * 0.53, y: s * 0.61))
                layer.stroke(band, with: .color(.white.opacity(0.75)), style: StrokeStyle(lineWidth: s * 0.08, lineCap: .round))
            }
        }
    }
}

private struct TrashDumpCanvas: View {
    let phase: Double
    let accentColor: Color
    let highlighted: Bool

    var body: some View {
        Canvas { context, size in
            let s = min(size.width, size.height)
            let motion = MechanicalMicroAnimationMath.trashDumpMotion(phase: phase)
            let binCenter = CGPoint(x: s * 0.50, y: s * 0.62)

            // Falling trash specks when the bin tilts open.
            if phase > 0.001 && motion.lidOpen > 0.15 {
                for i in 0..<3 {
                    let drop = (motion.speckProgress * 1.45 + Double(i) * 0.18).truncatingRemainder(dividingBy: 1.0)
                    let px = s * (0.22 - CGFloat(drop) * 0.12) + CGFloat(i) * 1.5
                    let py = s * (0.36 + CGFloat(drop) * 0.52)
                    let r: CGFloat = 1.15
                    context.fill(
                        Path(roundedRect: CGRect(x: px - r, y: py - r, width: r * 2, height: r * 2), cornerRadius: 0.6),
                        with: .color(accentColor.opacity((1.0 - drop) * motion.lidOpen))
                    )
                }
            }

            context.drawLayer { layer in
                layer.translateBy(x: binCenter.x, y: binCenter.y)
                layer.rotate(by: .degrees(motion.tiltDegrees))
                layer.translateBy(x: -binCenter.x, y: -binCenter.y)

                // Tapered ribbed aluminum trash can body.
                var bodyPath = Path()
                bodyPath.move(to: CGPoint(x: s * 0.26, y: s * 0.36))
                bodyPath.addLine(to: CGPoint(x: s * 0.74, y: s * 0.36))
                bodyPath.addLine(to: CGPoint(x: s * 0.68, y: s * 0.88))
                bodyPath.addLine(to: CGPoint(x: s * 0.32, y: s * 0.88))
                bodyPath.closeSubpath()
                layer.fill(
                    bodyPath,
                    with: .linearGradient(
                        Gradient(colors: highlighted
                            ? [Color(white: 0.84), Color(white: 0.52)]
                            : [Color(white: 0.74), Color(white: 0.44)]),
                        startPoint: CGPoint(x: s * 0.26, y: s * 0.36),
                        endPoint: CGPoint(x: s * 0.74, y: s * 0.88)
                    )
                )
                layer.stroke(bodyPath, with: .color(.white.opacity(0.32)), lineWidth: 0.65)

                // Vertical ribs.
                for rx in [0.41, 0.50, 0.59] {
                    var rib = Path()
                    rib.move(to: CGPoint(x: s * rx, y: s * 0.45))
                    rib.addLine(to: CGPoint(x: s * rx, y: s * 0.80))
                    layer.stroke(rib, with: .color(.black.opacity(0.34)), style: StrokeStyle(lineWidth: 0.9, lineCap: .round))
                }

                // Hinged lid opening from top-right hinge.
                let hinge = CGPoint(x: s * 0.76, y: s * 0.31)
                layer.drawLayer { lidLayer in
                    lidLayer.translateBy(x: hinge.x, y: hinge.y)
                    lidLayer.rotate(by: .degrees(motion.lidOpen * 42))
                    lidLayer.translateBy(x: -hinge.x, y: -hinge.y)

                    let lidRect = CGRect(x: s * 0.20, y: s * 0.24, width: s * 0.60, height: s * 0.10)
                    lidLayer.fill(
                        Path(roundedRect: lidRect, cornerRadius: s * 0.04),
                        with: .color(highlighted ? accentColor : Color(white: 0.86))
                    )
                    let handleRect = CGRect(x: s * 0.40, y: s * 0.14, width: s * 0.20, height: s * 0.10)
                    lidLayer.stroke(
                        Path(roundedRect: handleRect, cornerRadius: s * 0.04),
                        with: .color(highlighted ? accentColor : Color(white: 0.86)),
                        lineWidth: 1.1
                    )
                }
            }
        }
    }
}

private struct ScreenWipeCanvas: View {
    let phase: Double
    let accentColor: Color
    let highlighted: Bool

    var body: some View {
        Canvas { context, size in
            let s = min(size.width, size.height)
            let p = MechanicalMicroAnimationMath.screenWipeProgress(phase: phase)
            let frameRect = CGRect(x: s * 0.10, y: s * 0.18, width: s * 0.80, height: s * 0.64)
            let framePath = Path(roundedRect: frameRect, cornerRadius: s * 0.12)

            context.fill(framePath, with: .color(Color.black.opacity(0.35)))
            context.stroke(
                framePath,
                with: .color(highlighted ? accentColor : Color.primary.opacity(0.85)),
                lineWidth: 1.25
            )

            // Diagonal glass shine wiped across the screen.
            context.drawLayer { clipLayer in
                clipLayer.clip(to: framePath)
                let wipeFraction: CGFloat = phase > 0.001 ? CGFloat(p) : 0.28
                let wipeX = frameRect.minX + wipeFraction * frameRect.width
                var sheen = Path()
                sheen.move(to: CGPoint(x: wipeX - s * 0.22, y: frameRect.maxY))
                sheen.addLine(to: CGPoint(x: wipeX - s * 0.04, y: frameRect.minY))
                sheen.addLine(to: CGPoint(x: wipeX + s * 0.04, y: frameRect.minY))
                sheen.addLine(to: CGPoint(x: wipeX - s * 0.14, y: frameRect.maxY))
                sheen.closeSubpath()
                clipLayer.fill(sheen, with: .color(accentColor.opacity(phase > 0.001 ? 0.45 : 0.24)))
                // Mini wiper blade bar gliding left-to-right.
                var blade = Path()
                blade.move(to: CGPoint(x: wipeX, y: frameRect.minY + 1.5))
                blade.addLine(to: CGPoint(x: wipeX - s * 0.12, y: frameRect.maxY - 1.5))
                clipLayer.stroke(
                    blade,
                    with: .color(highlighted ? .white : accentColor.opacity(0.85)),
                    style: StrokeStyle(lineWidth: 1.5, lineCap: .round)
                )
            }
        }
    }
}

private struct KeyboardSweepCanvas: View {
    let phase: Double
    let accentColor: Color
    let highlighted: Bool

    var body: some View {
        Canvas { context, size in
            let s = min(size.width, size.height)
            let deck = CGRect(x: s * 0.08, y: s * 0.22, width: s * 0.84, height: s * 0.56)
            let deckPath = Path(roundedRect: deck, cornerRadius: s * 0.12)
            context.fill(deckPath, with: .color(Color.black.opacity(0.32)))
            context.stroke(
                deckPath,
                with: .color(highlighted ? accentColor : Color.primary.opacity(0.82)),
                lineWidth: 1.15
            )

            // 4 tactile top-row keycaps bouncing sequentially in a wave when active/hovered.
            let keyW = s * 0.13
            let keyH = s * 0.14
            for i in 0..<4 {
                let bounce = phase > 0.001 ? CGFloat(MechanicalMicroAnimationMath.keyBounce(index: i, phase: phase)) * s * 0.09 : 0
                let kx = s * 0.18 + CGFloat(i) * (keyW + s * 0.04)
                let ky = s * 0.34 - bounce
                let keyRect = CGRect(x: kx, y: ky, width: keyW, height: keyH)
                context.fill(
                    Path(roundedRect: keyRect, cornerRadius: 1.0),
                    with: .color(highlighted ? accentColor.opacity(0.9) : Color.white.opacity(0.75))
                )
            }
            // Spacebar along the bottom row.
            let spaceBounce = phase > 0.001 ? CGFloat(MechanicalMicroAnimationMath.keyBounce(index: 2, phase: phase)) * s * 0.05 : 0
            let spaceRect = CGRect(x: s * 0.26, y: s * 0.57 - spaceBounce, width: s * 0.48, height: s * 0.11)
            context.fill(
                Path(roundedRect: spaceRect, cornerRadius: 1.0),
                with: .color(highlighted ? .white.opacity(0.92) : Color.white.opacity(0.65))
            )
        }
    }
}

private struct TeleprompterScrollCanvas: View {
    let phase: Double
    let accentColor: Color
    let highlighted: Bool

    var body: some View {
        Canvas { context, size in
            let s = min(size.width, size.height)
            let frame = CGRect(x: s * 0.12, y: s * 0.14, width: s * 0.76, height: s * 0.72)
            let framePath = Path(roundedRect: frame, cornerRadius: s * 0.12)
            context.stroke(
                framePath,
                with: .color(highlighted ? accentColor : Color.primary.opacity(0.82)),
                lineWidth: 1.15
            )
            context.drawLayer { clipLayer in
                clipLayer.clip(to: Path(roundedRect: frame.insetBy(dx: 1.5, dy: 1.5), cornerRadius: s * 0.08))
                let scrollOffset = phase > 0.001 ? CGFloat(phase - floor(phase)) * s * 0.24 : 0
                let widths: [CGFloat] = [0.46, 0.36, 0.42, 0.32]
                for idx in 0..<4 {
                    let y = s * (0.30 + CGFloat(idx) * 0.18) - scrollOffset
                    var line = Path()
                    line.move(to: CGPoint(x: s * 0.25, y: y))
                    line.addLine(to: CGPoint(x: s * (0.25 + widths[idx]), y: y))
                    clipLayer.stroke(
                        line,
                        with: .color(idx == 0 && highlighted ? accentColor : Color.white.opacity(0.85)),
                        style: StrokeStyle(lineWidth: 1.3, lineCap: .round)
                    )
                }
            }
        }
    }
}

private struct MirrorReflectCanvas: View {
    let phase: Double
    let accentColor: Color
    let highlighted: Bool

    var body: some View {
        Canvas { context, size in
            let s = min(size.width, size.height)
            let ring = CGRect(x: s * 0.12, y: s * 0.12, width: s * 0.76, height: s * 0.76)
            let circle = Path(ellipseIn: ring)
            context.fill(
                circle,
                with: .linearGradient(
                    Gradient(colors: [Color(white: 0.40), Color(white: 0.16)]),
                    startPoint: CGPoint(x: ring.minX, y: ring.minY),
                    endPoint: CGPoint(x: ring.maxX, y: ring.maxY)
                )
            )
            context.drawLayer { clipLayer in
                clipLayer.clip(to: circle)
                let sweep = phase > 0.001 ? CGFloat(phase - floor(phase)) * s * 1.4 - s * 0.35 : s * 0.22
                var glint = Path()
                glint.move(to: CGPoint(x: sweep, y: ring.maxY))
                glint.addLine(to: CGPoint(x: sweep + s * 0.28, y: ring.minY))
                glint.addLine(to: CGPoint(x: sweep + s * 0.44, y: ring.minY))
                glint.addLine(to: CGPoint(x: sweep + s * 0.16, y: ring.maxY))
                glint.closeSubpath()
                clipLayer.fill(glint, with: .color(.white.opacity(highlighted ? 0.55 : 0.28)))
            }
            context.stroke(
                circle,
                with: .color(highlighted ? accentColor : Color.white.opacity(0.75)),
                lineWidth: 1.25
            )
            // Subtle inner camera iris ring.
            let pulse: CGFloat = phase > 0.001 ? CGFloat(sin(phase * .pi * 2)) * 0.04 * s : 0
            let iris = ring.insetBy(dx: s * 0.21 - pulse, dy: s * 0.21 - pulse)
            context.stroke(
                Path(ellipseIn: iris),
                with: .color(accentColor.opacity(highlighted ? 0.85 : 0.45)),
                lineWidth: 0.85
            )
        }
    }
}

/// Compact capsule action button for System Monitor cards (Memory Release, Disk Clean)
/// that stays flat in Flat mode and gains a playful miniature skeuomorphic icon animation
/// (broom sweeping / trash dumping) on hover and click in Skeuomorphic mode.
struct SystemMonitorMiniActionButton: View {
    let title: String
    let help: String
    let iconAnimation: MechanicalActionIconKind?
    let accentColor: Color
    let action: () -> Void

    @Environment(\.islandControlStyle) private var controlStyle
    @State private var isHovered = false
    @State private var burstToken = 0

    var body: some View {
        Button {
            burstToken += 1
            action()
        } label: {
            HStack(spacing: 4) {
                if controlStyle == .skeuomorphic, let iconAnimation {
                    MechanicalActionIcon(
                        kind: iconAnimation,
                        accentColor: accentColor,
                        isHovered: isHovered,
                        isActive: false,
                        burstToken: burstToken,
                        size: 13
                    )
                }
                Text(title)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.primary)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Color.fillControl, in: Capsule())
            .clipShape(Capsule())
        }
        .buttonStyle(IslandPlainButtonStyle())
        .onHover { hovering in
            isHovered = hovering
        }
        .help(help)
    }
}
