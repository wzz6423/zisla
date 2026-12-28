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
    case ethernetPlug
    case penOnEnvelope
    case envelopeStack
    case penOnPaper
    case reportChart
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

    /// Returns normalized unplug gap (0 = plugged in, 1 = pulled out) for an RJ45 Ethernet plug.
    static func ethernetPlugGap(phase: Double) -> Double {
        let t = phase - floor(phase)
        return 0.5 - 0.5 * cos(t * .pi * 2)
    }

    /// Returns the active line index (0 or 1) and horizontal stroke progress (0...1) for pen writing.
    static func penWriteProgress(phase: Double) -> (lineIndex: Int, progress: Double) {
        let t = phase - floor(phase)
        if t < 0.5 {
            return (0, t * 2)
        }
        return (1, (t - 0.5) * 2)
    }

    /// Returns drop offset (0 = seated, 1 = raised above stack) and opacity for stacked envelope `index` (0...2).
    static func stackedEnvelopeDrop(index: Int, phase: Double) -> (drop: Double, opacity: Double) {
        let t = phase - floor(phase)
        let start = Double(index) * 0.22
        let duration = 0.28
        if t <= start {
            return (1, 0)
        }
        if t >= start + duration {
            return (0, 1)
        }
        let local = (t - start) / duration
        let eased = 1 - pow(1 - local, 3)
        return (1 - eased, min(1, local * 2.2))
    }

    /// Returns normalized animated bar height (0.18...1.0) for a report chart bar or sound wave bar.
    static func soundWaveBarHeight(index: Int, phase: Double) -> Double {
        let wave = 0.5 + 0.5 * sin(phase * .pi * 2 * 1.4 + Double(index) * 1.15)
        let secondary = 0.5 + 0.5 * cos(phase * .pi * 2 * 0.8 - Double(index) * 0.72)
        return 0.22 + (wave * 0.65 + secondary * 0.35) * 0.78
    }

    /// Returns normalized report chart bar height (0.25...1.0) with staggered rising wave.
    static func reportBarHeight(index: Int, phase: Double) -> Double {
        let bases = [0.38, 0.66, 0.52, 0.88]
        let base = bases[index % bases.count]
        guard phase > 0.001 else { return base }
        let lift = 0.14 * sin(phase * .pi * 2 - Double(index) * 0.8)
        return min(0.96, max(0.24, base + lift))
    }
    /// Returns a strictly one-shot normalized phase in `(0, 1)` during a single playback window,
    /// returning `0` before start or once one full cycle has elapsed so animations never loop endlessly.
    static func oneShotPhase(elapsed: TimeInterval, duration: TimeInterval) -> Double {
        guard duration > 0, elapsed > 0, elapsed < duration else { return 0 }
        return elapsed / duration
    }
}

/// Semantic micro-motion families for universal living SF Symbol icons in skeuomorphic mode.
enum SkeuomorphicSymbolBehavior: Equatable {
    case spin360
    case gearTurn
    case wiggleTilt
    case liftBounce
    case quarterTurnPop
    case heartbeatPulse
    case nudgeWrite
    case nudgeHorizontal
    case springPop

    static func behavior(for symbol: String) -> Self {
        switch symbol {
        case "arrow.clockwise", "arrow.triangle.2.circlepath", "arrow.3.trianglepath", "arrow.uturn.backward":
            .spin360
        case "gearshape", "gearshape.fill":
            .gearTurn
        case "bell", "bell.fill", "bell.badge.fill", "bell.slash.fill",
             "lock", "lock.shield", "line.3.horizontal.decrease.circle", "line.3.horizontal.decrease",
             "pawprint.fill", "wrench.and.screwdriver", "wrench.and.screwdriver.fill",
             "hammer", "puzzlepiece.extension", "hand.tap", "hand.draw.fill",
             "pin", "pin.fill", "pin.slash", "link", "paperclip", "trash", "trash.fill":
            .wiggleTilt
        case "square.and.arrow.up", "arrow.up.circle", "arrow.down", "arrow.down.circle",
             "arrow.down.circle.fill", "arrow.down.square.fill", "square.and.arrow.down",
             "tray.and.arrow.down", "tray.full", "tray.full.fill",
             "doc.on.clipboard", "doc.on.doc", "clipboard", "clipboard.fill",
             "folder", "folder.fill", "folder.badge.plus", "paperplane", "paperplane.fill",
             "photo", "photo.stack.fill", "video", "video.fill", "film.fill", "shippingbox.fill":
            .liftBounce
        case "plus", "plus.circle", "square.grid.2x2", "sun.max.fill":
            .quarterTurnPop
        case "heart", "heart.fill", "waveform", "waveform.circle.fill", "waveform.path.ecg",
             "speaker.wave.2", "speaker.wave.2.fill", "mic.fill", "record.circle",
             "cpu", "network", "globe", "gauge.with.dots.needle.67percent",
             "chart.bar.fill", "chart.bar.xaxis", "chart.xyaxis.line", "power", "power.circle.fill":
            .heartbeatPulse
        case "square.and.pencil", "note.text", "doc.text", "doc.text.fill", "doc.text.image",
             "doc.richtext", "doc.viewfinder", "text.alignleft", "envelope", "envelope.fill",
             "calendar", "calendar.badge.clock", "keyboard", "keyboard.badge.ellipsis",
             "terminal", "terminal.fill", "character.bubble":
            .nudgeWrite
        case "backward.fill", "forward.fill", "arrowshape.turn.up.left", "arrow.triangle.branch",
             "arrow.left.arrow.right.square", "chevron.left", "chevron.right",
             "slider.horizontal.3", "switch.2":
            .nudgeHorizontal
        default:
            .springPop
        }
    }

    var duration: TimeInterval {
        switch self {
        case .spin360: 0.56
        case .gearTurn: 0.52
        case .wiggleTilt: 0.54
        case .liftBounce: 0.46
        case .quarterTurnPop: 0.44
        case .heartbeatPulse: 0.58
        case .nudgeWrite: 0.54
        case .nudgeHorizontal: 0.44
        case .springPop: 0.40
        }
    }

    /// Pure one-shot transform snapshot (degrees, offsetX, offsetY, scale) across a single cycle `0...1`.
    func transform(at phase: Double) -> (degrees: Double, offsetX: CGFloat, offsetY: CGFloat, scale: CGFloat) {
        guard phase > 0.0001, phase < 0.9999 else { return (0, 0, 0, 1) }
        let t = phase
        let eased = 0.5 - 0.5 * cos(t * .pi)
        let bell = sin(t * .pi)
        switch self {
        case .spin360:
            return (eased * 360, 0, 0, 1 + bell * 0.06)
        case .gearTurn:
            return (eased * 90, 0, 0, 1 + bell * 0.05)
        case .wiggleTilt:
            return (sin(t * .pi * 3) * 14 * bell, 0, -bell * 0.8, 1 + bell * 0.06)
        case .liftBounce:
            return (sin(t * .pi * 2) * 3.5, 0, -bell * 2.2, 1 + bell * 0.08)
        case .quarterTurnPop:
            return (eased * 90, 0, 0, 1 + bell * 0.12)
        case .heartbeatPulse:
            let beat = t < 0.5
                ? sin(t * .pi * 2) * 0.16
                : sin((t - 0.5) * .pi * 2) * 0.10
            return (0, 0, 0, 1 + max(0, beat))
        case .nudgeWrite:
            let dx = sin(t * .pi * 4) * 1.4 * bell
            let dy = -abs(sin(t * .pi * 2)) * 0.9 * bell
            return (-9 * bell, dx, dy, 1 + bell * 0.05)
        case .nudgeHorizontal:
            return (0, sin(t * .pi * 2) * 2.2, 0, 1 + bell * 0.05)
        case .springPop:
            return (bell * 7, 0, -bell * 1.0, 1 + bell * 0.12)
        }
    }
}

private struct SkeuomorphicControlHoveredKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var skeuomorphicControlHovered: Bool {
        get { self[SkeuomorphicControlHoveredKey.self] }
        set { self[SkeuomorphicControlHoveredKey.self] = newValue }
    }
}

private struct SkeuomorphicHoverGroupModifier: ViewModifier {
    @State private var isHovered = false

    func body(content: Content) -> some View {
        content
            .environment(\.skeuomorphicControlHovered, isHovered)
            .onHover { hovering in
                isHovered = hovering
            }
    }
}

private struct SkeuomorphicSymbolMotionModifier: ViewModifier {
    let symbol: String
    let externalHovered: Bool
    let burstToken: Int

    @Environment(\.islandControlStyle) private var controlStyle
    @Environment(\.skeuomorphicControlHovered) private var groupHovered
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var isEnabled
    @State private var isPlayingOnce = false
    @State private var animationOrigin: Date = .now
    @State private var playGeneration = 0

    private var isHovered: Bool { externalHovered || groupHovered }

    private var isAnimating: Bool {
        controlStyle == .skeuomorphic && !reduceMotion && isEnabled && isPlayingOnce
    }

    func body(content: Content) -> some View {
        let behavior = SkeuomorphicSymbolBehavior.behavior(for: symbol)
        Group {
            if isAnimating {
                TimelineView(.animation(minimumInterval: 1.0 / 30)) { context in
                    let elapsed = context.date.timeIntervalSince(animationOrigin)
                    let phase = MechanicalMicroAnimationMath.oneShotPhase(elapsed: elapsed, duration: behavior.duration)
                    let tf = behavior.transform(at: phase)
                    content
                        .rotationEffect(.degrees(tf.degrees))
                        .offset(x: tf.offsetX, y: tf.offsetY)
                        .scaleEffect(tf.scale)
                }
            } else {
                content
            }
        }
        .onChange(of: isHovered) { wasHovered, hovered in
            if hovered && !wasHovered {
                triggerOnce(duration: behavior.duration)
            }
        }
        .onChange(of: burstToken) { _, _ in
            triggerOnce(duration: behavior.duration)
        }
    }

    private func triggerOnce(duration: TimeInterval) {
        guard controlStyle == .skeuomorphic, !reduceMotion, isEnabled else { return }
        playGeneration += 1
        let generation = playGeneration
        animationOrigin = .now
        isPlayingOnce = true
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(duration + 0.04))
            if playGeneration == generation {
                isPlayingOnce = false
            }
        }
    }
}

extension View {
    func skeuomorphicHoverGroup() -> some View {
        modifier(SkeuomorphicHoverGroupModifier())
    }

    func skeuomorphicSymbolMotion(_ symbol: String, isHovered: Bool = false, burstToken: Int = 0) -> some View {
        modifier(SkeuomorphicSymbolMotionModifier(symbol: symbol, externalHovered: isHovered, burstToken: burstToken))
    }
}

/// Renders a miniature skeuomorphic animated icon that plays ONE clean cycle on hover enter,
/// activation, or click, then settles calmly back to rest with zero idle frames.
struct MechanicalActionIcon: View {
    let kind: MechanicalActionIconKind
    let accentColor: Color
    let isHovered: Bool
    let isActive: Bool
    let burstToken: Int
    var size: CGFloat = 16
    var usesPureWhiteIdleStyle = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isPlayingOnce = false
    @State private var animationOrigin: Date = .now
    @State private var playGeneration = 0

    private var isAnimatingNow: Bool {
        !reduceMotion && isPlayingOnce
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !isAnimatingNow)) { context in
            let elapsed = isAnimatingNow ? context.date.timeIntervalSince(animationOrigin) : 0
            let phase = isAnimatingNow
                ? MechanicalMicroAnimationMath.oneShotPhase(elapsed: elapsed, duration: cycleDuration)
                : 0
            iconCanvas(phase: phase, highlighted: isHovered || isActive || isPlayingOnce, usesPureWhiteIdleStyle: usesPureWhiteIdleStyle)
        }
        .frame(width: size, height: size)
        .onChange(of: isHovered) { wasHovered, hovered in
            if hovered && !wasHovered { triggerOnce() }
        }
        .onChange(of: isActive) { wasActive, active in
            if active && !wasActive { triggerOnce() }
        }
        .onChange(of: burstToken) { _, _ in
            triggerOnce()
        }
        .accessibilityHidden(true)
    }

    private func triggerOnce() {
        guard !reduceMotion else { return }
        playGeneration += 1
        let generation = playGeneration
        animationOrigin = .now
        isPlayingOnce = true
        let duration = cycleDuration
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(duration + 0.04))
            if playGeneration == generation {
                isPlayingOnce = false
            }
        }
    }

    private var cycleDuration: Double {
        switch kind {
        case .broomSweep: 0.72
        case .trashDump: 0.90
        case .screenWipe: 0.95
        case .keyboardSweep: 0.85
        case .teleprompterScroll: 1.25
        case .mirrorReflect: 1.05
        case .ethernetPlug: 1.05
        case .penOnEnvelope: 1.15
        case .envelopeStack: 1.20
        case .penOnPaper: 1.15
        case .reportChart: 1.05
        }
    }

    @ViewBuilder
    private func iconCanvas(phase: Double, highlighted: Bool, usesPureWhiteIdleStyle: Bool) -> some View {
        switch kind {
        case .broomSweep:
            BroomSweepCanvas(phase: phase, accentColor: accentColor, highlighted: highlighted, usesPureWhiteIdleStyle: usesPureWhiteIdleStyle)
        case .trashDump:
            TrashDumpCanvas(phase: phase, accentColor: accentColor, highlighted: highlighted, usesPureWhiteIdleStyle: usesPureWhiteIdleStyle)
        case .screenWipe:
            ScreenWipeCanvas(phase: phase, accentColor: accentColor, highlighted: highlighted, usesPureWhiteIdleStyle: usesPureWhiteIdleStyle)
        case .keyboardSweep:
            KeyboardSweepCanvas(phase: phase, accentColor: accentColor, highlighted: highlighted, usesPureWhiteIdleStyle: usesPureWhiteIdleStyle)
        case .teleprompterScroll:
            TeleprompterScrollCanvas(phase: phase, accentColor: accentColor, highlighted: highlighted)
        case .mirrorReflect:
            MirrorReflectCanvas(phase: phase, accentColor: accentColor, highlighted: highlighted)
        case .ethernetPlug:
            EthernetPlugCanvas(phase: phase, accentColor: accentColor, highlighted: highlighted)
        case .penOnEnvelope:
            PenOnEnvelopeCanvas(phase: phase, accentColor: accentColor, highlighted: highlighted)
        case .envelopeStack:
            EnvelopeStackCanvas(phase: phase, accentColor: accentColor, highlighted: highlighted)
        case .penOnPaper:
            PenOnPaperCanvas(phase: phase, accentColor: accentColor, highlighted: highlighted)
        case .reportChart:
            ReportChartCanvas(phase: phase, accentColor: accentColor, highlighted: highlighted)
        }
    }
}

private struct BroomSweepCanvas: View {
    let phase: Double
    let accentColor: Color
    let highlighted: Bool
    let usesPureWhiteIdleStyle: Bool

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
                        Gradient(colors: highlighted
                            ? [
                                Color(red: 0.88, green: 0.70, blue: 0.44),
                                Color(red: 0.66, green: 0.46, blue: 0.24),
                            ]
                            : (usesPureWhiteIdleStyle ? [.white, .white] : [Color.white.opacity(0.92), Color.white.opacity(0.76)])),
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
                            : (usesPureWhiteIdleStyle ? [.white, .white] : [Color.white.opacity(0.94), Color.white.opacity(0.74)])),
                        startPoint: CGPoint(x: s * 0.44, y: s * 0.55),
                        endPoint: CGPoint(x: s * 0.28, y: s * 0.88)
                    )
                )

                // Metallic binding band.
                var band = Path()
                band.move(to: CGPoint(x: s * 0.35, y: s * 0.54))
                band.addLine(to: CGPoint(x: s * 0.53, y: s * 0.61))
                layer.stroke(
                    band,
                    with: .color(highlighted ? .white.opacity(0.75) : (usesPureWhiteIdleStyle ? .white : .black.opacity(0.32))),
                    style: StrokeStyle(lineWidth: s * 0.08, lineCap: .round)
                )
            }
        }
    }
}

private struct TrashDumpCanvas: View {
    let phase: Double
    let accentColor: Color
    let highlighted: Bool
    let usesPureWhiteIdleStyle: Bool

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
                if highlighted || !usesPureWhiteIdleStyle {
                    layer.fill(
                        bodyPath,
                        with: .linearGradient(
                            Gradient(colors: highlighted
                                ? [Color(white: 0.84), Color(white: 0.52)]
                                : [Color.white.opacity(0.90), Color.white.opacity(0.74)]),
                            startPoint: CGPoint(x: s * 0.26, y: s * 0.36),
                            endPoint: CGPoint(x: s * 0.74, y: s * 0.88)
                        )
                    )
                }
                layer.stroke(bodyPath, with: .color(usesPureWhiteIdleStyle && !highlighted ? .white : .white.opacity(0.32)), lineWidth: 0.65)

                // Vertical ribs.
                for rx in [0.41, 0.50, 0.59] {
                    var rib = Path()
                    rib.move(to: CGPoint(x: s * rx, y: s * 0.45))
                    rib.addLine(to: CGPoint(x: s * rx, y: s * 0.80))
                    layer.stroke(rib, with: .color(usesPureWhiteIdleStyle && !highlighted ? .white : .black.opacity(0.34)), style: StrokeStyle(lineWidth: 0.9, lineCap: .round))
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
                        with: .color(highlighted ? accentColor : (usesPureWhiteIdleStyle ? .white : Color.white.opacity(0.94)))
                    )
                    let handleRect = CGRect(x: s * 0.40, y: s * 0.14, width: s * 0.20, height: s * 0.10)
                    lidLayer.stroke(
                        Path(roundedRect: handleRect, cornerRadius: s * 0.04),
                        with: .color(highlighted ? accentColor : (usesPureWhiteIdleStyle ? .white : Color.white.opacity(0.94))),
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
    let usesPureWhiteIdleStyle: Bool

    var body: some View {
        Canvas { context, size in
            let s = min(size.width, size.height)
            let p = MechanicalMicroAnimationMath.screenWipeProgress(phase: phase)
            let frameRect = CGRect(x: s * 0.10, y: s * 0.18, width: s * 0.80, height: s * 0.64)
            let framePath = Path(roundedRect: frameRect, cornerRadius: s * 0.12)

            if highlighted || !usesPureWhiteIdleStyle {
                context.fill(framePath, with: .color(Color.black.opacity(0.35)))
            }
            context.stroke(
                framePath,
                with: .color(highlighted ? accentColor : (usesPureWhiteIdleStyle ? .white : Color.white.opacity(0.90))),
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
                if highlighted {
                    clipLayer.fill(sheen, with: .color(accentColor.opacity(phase > 0.001 ? 0.45 : 0.24)))
                } else if !usesPureWhiteIdleStyle {
                    clipLayer.fill(sheen, with: .color(Color.white.opacity(0.18)))
                }
                // Mini wiper blade bar gliding left-to-right.
                var blade = Path()
                blade.move(to: CGPoint(x: wipeX, y: frameRect.minY + 1.5))
                blade.addLine(to: CGPoint(x: wipeX - s * 0.12, y: frameRect.maxY - 1.5))
                clipLayer.stroke(
                    blade,
                    with: .color(highlighted || usesPureWhiteIdleStyle ? .white : Color.white.opacity(0.88)),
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
    let usesPureWhiteIdleStyle: Bool

    var body: some View {
        Canvas { context, size in
            let s = min(size.width, size.height)
            let deck = CGRect(x: s * 0.08, y: s * 0.22, width: s * 0.84, height: s * 0.56)
            let deckPath = Path(roundedRect: deck, cornerRadius: s * 0.12)
            if highlighted || !usesPureWhiteIdleStyle {
                context.fill(deckPath, with: .color(Color.black.opacity(0.32)))
            }
            context.stroke(
                deckPath,
                with: .color(highlighted ? accentColor : (usesPureWhiteIdleStyle ? .white : Color.primary.opacity(0.82))),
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
                    with: .color(highlighted ? accentColor.opacity(0.9) : (usesPureWhiteIdleStyle ? .white : Color.white.opacity(0.75)))
                )
            }
            // Spacebar along the bottom row.
            let spaceBounce = phase > 0.001 ? CGFloat(MechanicalMicroAnimationMath.keyBounce(index: 2, phase: phase)) * s * 0.05 : 0
            let spaceRect = CGRect(x: s * 0.26, y: s * 0.57 - spaceBounce, width: s * 0.48, height: s * 0.11)
            context.fill(
                Path(roundedRect: spaceRect, cornerRadius: 1.0),
                with: .color(highlighted || usesPureWhiteIdleStyle ? .white : Color.white.opacity(0.65))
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
                    Gradient(colors: highlighted
                        ? [Color(white: 0.40), Color(white: 0.16)]
                        : [Color.white.opacity(0.24), Color.white.opacity(0.10)]),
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
                with: .color(highlighted ? accentColor : Color.white.opacity(0.88)),
                lineWidth: 1.25
            )
            // Subtle inner camera iris ring.
            let pulse: CGFloat = phase > 0.001 ? CGFloat(sin(phase * .pi * 2)) * 0.04 * s : 0
            let iris = ring.insetBy(dx: s * 0.21 - pulse, dy: s * 0.21 - pulse)
            context.stroke(
                Path(ellipseIn: iris),
                with: .color(highlighted ? accentColor.opacity(0.85) : Color.white.opacity(0.55)),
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
    @Environment(\.isEnabled) private var isEnabled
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
                        isHovered: isHovered && isEnabled,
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
            .background { ControlGlassBackground(isCapsule: true) }
            .clipShape(Capsule())
        }
        .buttonStyle(IslandPlainButtonStyle())
        .onHover { hovering in
            isHovered = hovering
        }
        .help(help)
    }
}

private struct EthernetPlugCanvas: View {
    let phase: Double
    let accentColor: Color
    let highlighted: Bool

    var body: some View {
        Canvas { context, size in
            let s = min(size.width, size.height)
            let gap = phase > 0.001 ? CGFloat(MechanicalMicroAnimationMath.ethernetPlugGap(phase: phase)) : 0
            let slide = gap * s * 0.22
            let midY = s * 0.52

            // Left RJ45 wall/router socket housing.
            let socket = CGRect(x: s * 0.04, y: midY - s * 0.28, width: s * 0.30, height: s * 0.56)
            let socketPath = Path(roundedRect: socket, cornerRadius: s * 0.08)
            context.fill(socketPath, with: .color(highlighted ? Color(white: 0.34) : Color.white.opacity(0.34)))
            context.stroke(socketPath, with: .color(.white.opacity(highlighted ? 0.32 : 0.78)), lineWidth: 0.7)

            // Link status LED on top-left of port: emerald when plugged, amber when unplugged.
            let ledColor: Color = highlighted
                ? (gap < 0.25 ? Color.zislaSuccess : Color.zislaWarning)
                : Color.white.opacity(0.92)
            let led = CGRect(x: socket.minX + s * 0.07, y: socket.minY + s * 0.09, width: s * 0.13, height: s * 0.13)
            context.fill(Path(ellipseIn: led), with: .color(ledColor))

            // Sliding RJ45 plug + latch tab + gold contact pins + cyan cable.
            let plugX = s * 0.36 + slide
            if gap > 0.08 {
                for pin in 0..<3 {
                    let py = midY - s * 0.10 + CGFloat(pin) * s * 0.09
                    let pinRect = CGRect(x: plugX - s * 0.10, y: py, width: s * 0.11, height: s * 0.05)
                    context.fill(
                        Path(pinRect),
                        with: .color(highlighted ? Color(red: 0.98, green: 0.82, blue: 0.34) : Color.white.opacity(0.90))
                    )
                }
            }

            // Network cable exiting plug right side.
            var cable = Path()
            cable.move(to: CGPoint(x: plugX + s * 0.26, y: midY))
            cable.addLine(to: CGPoint(x: s * 0.96, y: midY + gap * s * 0.08))
            context.stroke(
                cable,
                with: .color(highlighted ? accentColor : Color.white.opacity(0.86)),
                style: StrokeStyle(lineWidth: s * 0.14, lineCap: .round)
            )

            // Translucent RJ45 plug body & top latch clip.
            let plugRect = CGRect(x: plugX, y: midY - s * 0.18, width: s * 0.28, height: s * 0.36)
            context.fill(
                Path(roundedRect: plugRect, cornerRadius: s * 0.06),
                with: .color(highlighted ? Color(white: 0.88) : Color.white.opacity(0.90))
            )
            var clip = Path()
            clip.move(to: CGPoint(x: plugX + s * 0.05, y: plugRect.minY))
            clip.addLine(to: CGPoint(x: plugX + s * 0.24, y: plugRect.minY - s * 0.10))
            context.stroke(clip, with: .color(.white.opacity(0.85)), style: StrokeStyle(lineWidth: 0.95, lineCap: .round))
        }
    }
}

private struct PenOnEnvelopeCanvas: View {
    let phase: Double
    let accentColor: Color
    let highlighted: Bool

    var body: some View {
        Canvas { context, size in
            let s = min(size.width, size.height)
            let env = CGRect(x: s * 0.08, y: s * 0.24, width: s * 0.78, height: s * 0.58)
            let envPath = Path(roundedRect: env, cornerRadius: s * 0.09)
            context.fill(envPath, with: .color(Color(white: highlighted ? 0.90 : 0.78)))
            context.stroke(envPath, with: .color(.white.opacity(0.35)), lineWidth: 0.6)

            // Envelope flap crease.
            var flap = Path()
            flap.move(to: CGPoint(x: env.minX + s * 0.04, y: env.minY + s * 0.04))
            flap.addLine(to: CGPoint(x: env.midX, y: env.minY + s * 0.24))
            flap.addLine(to: CGPoint(x: env.maxX - s * 0.04, y: env.minY + s * 0.04))
            context.stroke(flap, with: .color(.black.opacity(0.28)), style: StrokeStyle(lineWidth: 0.8, lineCap: .round, lineJoin: .round))

            // Tiny stamp on top-right.
            let stamp = CGRect(x: env.maxX - s * 0.18, y: env.minY + s * 0.08, width: s * 0.11, height: s * 0.12)
            context.fill(
                Path(roundedRect: stamp, cornerRadius: 0.6),
                with: .color(highlighted ? Color.zislaError.opacity(0.85) : Color.black.opacity(0.28))
            )

            // Live writing lines across the envelope front.
            let write = phase > 0.001 ? MechanicalMicroAnimationMath.penWriteProgress(phase: phase) : (lineIndex: 0, progress: 0.65)
            let line1End = write.lineIndex > 0 ? 1.0 : write.progress
            let line2End = write.lineIndex > 0 ? write.progress : 0.0
            let lineStartX = env.minX + s * 0.12
            let lineWidth = env.width * 0.56
            let line1Y = env.minY + s * 0.34
            let line2Y = env.minY + s * 0.46

            if line1End > 0.02 {
                var stroke1 = Path()
                stroke1.move(to: CGPoint(x: lineStartX, y: line1Y))
                stroke1.addLine(to: CGPoint(x: lineStartX + lineWidth * CGFloat(line1End), y: line1Y))
                context.stroke(stroke1, with: .color(Color(white: 0.22)), style: StrokeStyle(lineWidth: 1.0, lineCap: .round))
            }
            if line2End > 0.02 {
                var stroke2 = Path()
                stroke2.move(to: CGPoint(x: lineStartX, y: line2Y))
                stroke2.addLine(to: CGPoint(x: lineStartX + lineWidth * 0.8 * CGFloat(line2End), y: line2Y))
                context.stroke(stroke2, with: .color(Color(white: 0.22)), style: StrokeStyle(lineWidth: 1.0, lineCap: .round))
            }

            // Angled fountain pen gliding over the active ink tip.
            let tipX = lineStartX + lineWidth * CGFloat(write.lineIndex == 0 ? line1End : line2End * 0.8)
            let tipY = write.lineIndex == 0 ? line1Y : line2Y
            var pen = Path()
            pen.move(to: CGPoint(x: tipX, y: tipY))
            pen.addLine(to: CGPoint(x: tipX + s * 0.30, y: tipY - s * 0.34))
            if !highlighted {
                context.stroke(pen, with: .color(Color.black.opacity(0.42)), style: StrokeStyle(lineWidth: s * 0.21, lineCap: .round))
            }
            context.stroke(
                pen,
                with: .color(highlighted ? accentColor : Color.white),
                style: StrokeStyle(lineWidth: s * 0.13, lineCap: .round)
            )
            // Gold nib tip.
            let nib = CGRect(x: tipX - s * 0.04, y: tipY - s * 0.04, width: s * 0.08, height: s * 0.08)
            context.fill(
                Path(ellipseIn: nib),
                with: .color(highlighted ? Color(red: 0.98, green: 0.82, blue: 0.34) : Color(white: 0.22))
            )
        }
    }
}

private struct EnvelopeStackCanvas: View {
    let phase: Double
    let accentColor: Color
    let highlighted: Bool

    var body: some View {
        Canvas { context, size in
            let s = min(size.width, size.height)
            for idx in 0..<3 {
                let motion = phase > 0.001
                    ? MechanicalMicroAnimationMath.stackedEnvelopeDrop(index: idx, phase: phase)
                    : (drop: 0.0, opacity: 1.0)
                guard motion.opacity > 0.01 else { continue }
                let baseY = s * (0.52 - CGFloat(idx) * 0.14) - CGFloat(motion.drop) * s * 0.28
                let baseX = s * (0.14 + CGFloat(idx) * 0.05)
                let rect = CGRect(x: baseX, y: baseY, width: s * 0.64, height: s * 0.34)
                let card = Path(roundedRect: rect, cornerRadius: s * 0.06)
                let shade = highlighted ? (0.64 + Double(idx) * 0.12) : (0.74 + Double(idx) * 0.10)
                context.fill(card, with: .color(Color(white: shade).opacity(motion.opacity)))
                context.stroke(card, with: .color(.black.opacity(0.35 * motion.opacity)), lineWidth: 0.65)
                var flap = Path()
                flap.move(to: CGPoint(x: rect.minX + s * 0.04, y: rect.minY + s * 0.04))
                flap.addLine(to: CGPoint(x: rect.midX, y: rect.minY + s * 0.16))
                flap.addLine(to: CGPoint(x: rect.maxX - s * 0.04, y: rect.minY + s * 0.04))
                context.stroke(
                    flap,
                    with: .color(.black.opacity(0.32 * motion.opacity)),
                    style: StrokeStyle(lineWidth: 0.7, lineCap: .round, lineJoin: .round)
                )
            }

            // Crisp emerald read-check badge once stack settles (or at rest).
            let showCheck = phase <= 0.001 || (phase - floor(phase)) > 0.68
            if showCheck {
                var check = Path()
                check.move(to: CGPoint(x: s * 0.68, y: s * 0.22))
                check.addLine(to: CGPoint(x: s * 0.76, y: s * 0.30))
                check.addLine(to: CGPoint(x: s * 0.90, y: s * 0.12))
                context.stroke(
                    check,
                    with: .color(highlighted ? accentColor : Color.white.opacity(0.95)),
                    style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round)
                )
            }
        }
    }
}

private struct PenOnPaperCanvas: View {
    let phase: Double
    let accentColor: Color
    let highlighted: Bool

    var body: some View {
        Canvas { context, size in
            let s = min(size.width, size.height)
            let sheet = CGRect(x: s * 0.12, y: s * 0.10, width: s * 0.62, height: s * 0.80)
            let sheetPath = Path(roundedRect: sheet, cornerRadius: s * 0.08)
            context.fill(sheetPath, with: .color(Color(white: highlighted ? 0.92 : 0.82)))
            context.stroke(sheetPath, with: .color(.white.opacity(0.35)), lineWidth: 0.6)

            // Faint ruled guide lines on the paper.
            let lineStartX = sheet.minX + s * 0.10
            let lineEndX = sheet.maxX - s * 0.10
            let lineYs = [sheet.minY + s * 0.26, sheet.minY + s * 0.44, sheet.minY + s * 0.62]
            for ly in lineYs {
                var guide = Path()
                guide.move(to: CGPoint(x: lineStartX, y: ly))
                guide.addLine(to: CGPoint(x: lineEndX, y: ly))
                context.stroke(guide, with: .color(.black.opacity(0.14)), lineWidth: 0.65)
            }

            // Active written ink strokes appearing behind the pen nib.
            let write = phase > 0.001 ? MechanicalMicroAnimationMath.penWriteProgress(phase: phase) : (lineIndex: 1, progress: 0.55)
            let w1 = write.lineIndex > 0 ? 1.0 : write.progress
            let w2 = write.lineIndex > 0 ? write.progress : 0.0
            let span = lineEndX - lineStartX
            if w1 > 0.02 {
                var ink1 = Path()
                ink1.move(to: CGPoint(x: lineStartX, y: lineYs[0]))
                ink1.addLine(to: CGPoint(x: lineStartX + span * CGFloat(w1), y: lineYs[0]))
                context.stroke(ink1, with: .color(Color(white: 0.18)), style: StrokeStyle(lineWidth: 1.1, lineCap: .round))
            }
            if w2 > 0.02 {
                var ink2 = Path()
                ink2.move(to: CGPoint(x: lineStartX, y: lineYs[1]))
                ink2.addLine(to: CGPoint(x: lineStartX + span * 0.85 * CGFloat(w2), y: lineYs[1]))
                context.stroke(ink2, with: .color(Color(white: 0.18)), style: StrokeStyle(lineWidth: 1.1, lineCap: .round))
            }

            // Tilted amber/gold pen gliding across the paper.
            let tipX = lineStartX + span * CGFloat(write.lineIndex == 0 ? w1 : w2 * 0.85)
            let tipY = write.lineIndex == 0 ? lineYs[0] : lineYs[1]
            var pen = Path()
            pen.move(to: CGPoint(x: tipX, y: tipY))
            pen.addLine(to: CGPoint(x: tipX + s * 0.30, y: tipY - s * 0.30))
            if !highlighted {
                context.stroke(pen, with: .color(Color.black.opacity(0.42)), style: StrokeStyle(lineWidth: s * 0.21, lineCap: .round))
            }
            context.stroke(
                pen,
                with: .color(highlighted ? accentColor : Color.white),
                style: StrokeStyle(lineWidth: s * 0.13, lineCap: .round)
            )
            let nib = CGRect(x: tipX - s * 0.04, y: tipY - s * 0.04, width: s * 0.08, height: s * 0.08)
            context.fill(Path(ellipseIn: nib), with: .color(Color(white: 0.18)))
        }
    }
}

/// Compact circular toolbar icon button matching `IconButton(size: .compact)` in Flat mode,
/// and substituting a miniature skeuomorphic animated icon in Skeuomorphic mode.
struct MechanicalCircularActionButton: View {
    let flatSymbol: String
    let iconAnimation: MechanicalActionIconKind
    let accentColor: Color
    let help: String
    var isDisabled = false
    let action: () -> Void

    @Environment(\.islandControlStyle) private var controlStyle
    @State private var isHovered = false
    @State private var burstToken = 0

    var body: some View {
        if controlStyle == .skeuomorphic {
            Button {
                burstToken += 1
                action()
            } label: {
                MechanicalActionIcon(
                    kind: iconAnimation,
                    accentColor: accentColor,
                    isHovered: isHovered && !isDisabled,
                    isActive: false,
                    burstToken: burstToken,
                    size: 15
                )
                .frame(width: 24, height: 24)
                .background { ControlGlassBackground(isCapsule: true) }
                .clipShape(Circle())
                .contentShape(Circle())
            }
            .buttonStyle(PressableStyle())
            .disabled(isDisabled)
            .help(help)
            .accessibilityLabel(help)
            .onHover { hovering in
                isHovered = hovering
            }
        } else {
            IconButton(symbol: flatSymbol, help: help, size: .compact, action: action)
                .disabled(isDisabled)
                .accessibilityLabel(help)
        }
    }
}

private struct ReportChartCanvas: View {
    let phase: Double
    let accentColor: Color
    let highlighted: Bool

    var body: some View {
        Canvas { context, size in
            let s = min(size.width, size.height)
            let sheet = CGRect(x: s * 0.08, y: s * 0.08, width: s * 0.84, height: s * 0.84)
            let sheetPath = Path(roundedRect: sheet, cornerRadius: s * 0.14)
            context.fill(sheetPath, with: .color(Color.black.opacity(0.28)))
            context.stroke(
                sheetPath,
                with: .color(highlighted ? accentColor.opacity(0.85) : Color.white.opacity(0.45)),
                lineWidth: 0.9
            )

            // Four rising miniature colored report bars.
            let barColors: [Color] = [.zislaInfo, Color.zislaSuccess, Color.zislaWarning, accentColor]
            let monoOpacities: [Double] = [0.58, 0.70, 0.82, 0.94]
            let barW = s * 0.11
            let gap = s * 0.055
            let baselineY = sheet.maxY - s * 0.14
            let maxBarH = sheet.height * 0.56
            var trendPoints: [CGPoint] = []

            for i in 0..<4 {
                let ratio = MechanicalMicroAnimationMath.reportBarHeight(index: i, phase: phase)
                let h = maxBarH * CGFloat(ratio)
                let x = sheet.minX + s * 0.11 + CGFloat(i) * (barW + gap)
                let rect = CGRect(x: x, y: baselineY - h, width: barW, height: h)
                context.fill(
                    Path(roundedRect: rect, cornerRadius: 1.0),
                    with: .color(highlighted ? barColors[i].opacity(0.95) : Color.white.opacity(monoOpacities[i]))
                )
                trendPoints.append(CGPoint(x: rect.midX, y: rect.minY - s * 0.05))
            }

            // Crisp polyline trend curve floating above the report bars.
            if trendPoints.count >= 2 {
                var line = Path()
                line.move(to: trendPoints[0])
                for pt in trendPoints.dropFirst() {
                    line.addLine(to: pt)
                }
                context.stroke(
                    line,
                    with: .color(.white.opacity(highlighted ? 0.95 : 0.72)),
                    style: StrokeStyle(lineWidth: 1.0, lineCap: .round, lineJoin: .round)
                )
                if let tip = trendPoints.last {
                    let dot = CGRect(x: tip.x - 1.3, y: tip.y - 1.3, width: 2.6, height: 2.6)
                    context.fill(Path(ellipseIn: dot), with: .color(.white))
                }
            }
        }
    }
}

/// Live animated soundwave equalizer for Background Sound in skeuomorphic mode:
/// dances continuously while playing audio, plays one crisp soundwave ripple on hover enter
/// when stopped, and stays quietly slashed at rest.
struct MechanicalSoundWaveIcon: View {
    let isPlaying: Bool
    let isHovered: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var animationOrigin: Date = .now
    @State private var isPlayingHoverOnce = false
    @State private var hoverGeneration = 0

    private static let hoverRippleDuration: TimeInterval = 0.85

    private var isDancing: Bool {
        !reduceMotion && (isPlaying || isPlayingHoverOnce)
    }

    private func waveState(at date: Date) -> (active: Bool, phase: Double) {
        let elapsed = isDancing ? date.timeIntervalSince(animationOrigin) : 0
        if !reduceMotion && isPlaying {
            return (true, max(0, elapsed))
        }
        if !reduceMotion && isPlayingHoverOnce {
            let p = MechanicalMicroAnimationMath.oneShotPhase(elapsed: elapsed, duration: Self.hoverRippleDuration)
            return (p > 0, p)
        }
        return (false, 0)
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !isDancing)) { context in
            let state = waveState(at: context.date)
            Canvas { context, size in
                let s = min(size.width, size.height)
                let barCount = 5
                let barW: CGFloat = 1.8
                let gap: CGFloat = 1.6
                let totalW = CGFloat(barCount) * barW + CGFloat(barCount - 1) * gap
                let startX = (size.width - totalW) / 2
                let maxH = s * 0.74
                let staticHeights: [Double] = [0.34, 0.70, 0.92, 0.56, 0.30]
                let barColor: Color = isPlaying
                    ? Color.accentColor
                    : (isHovered ? Color.zislaSuccess : Color.primary.opacity(0.82))

                for i in 0..<barCount {
                    let ratio = state.active
                        ? MechanicalMicroAnimationMath.soundWaveBarHeight(index: i, phase: state.phase)
                        : staticHeights[i]
                    let h = max(2.2, maxH * CGFloat(ratio))
                    let x = startX + CGFloat(i) * (barW + gap)
                    let rect = CGRect(x: x, y: (size.height - h) / 2, width: barW, height: h)
                    context.fill(Path(roundedRect: rect, cornerRadius: 0.9), with: .color(barColor))
                }

                // Show mute slash only when stopped and NOT hovered so hovering wakes the wave cleanly.
                if !isPlaying && !isHovered {
                    var slash = Path()
                    slash.move(to: CGPoint(x: size.width * 0.20, y: size.height * 0.20))
                    slash.addLine(to: CGPoint(x: size.width * 0.80, y: size.height * 0.80))
                    context.stroke(
                        slash,
                        with: .color(Color.primary.opacity(0.90)),
                        style: StrokeStyle(lineWidth: 1.35, lineCap: .round)
                    )
                }
            }
        }
        .frame(width: 24, height: 24)
        .onChange(of: isHovered) { wasHovered, hovered in
            if hovered && !wasHovered && !isPlaying && !reduceMotion {
                hoverGeneration += 1
                let generation = hoverGeneration
                animationOrigin = .now
                isPlayingHoverOnce = true
                Task { @MainActor in
                    try? await Task.sleep(for: .seconds(Self.hoverRippleDuration + 0.04))
                    if hoverGeneration == generation {
                        isPlayingHoverOnce = false
                    }
                }
            }
        }
        .onChange(of: isPlaying) { _, playing in
            if playing {
                animationOrigin = .now
                isPlayingHoverOnce = false
            }
        }
        .accessibilityHidden(true)
    }
}
