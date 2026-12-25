import SwiftUI

enum FullBleedBrushstrokeTheme: CaseIterable, Equatable, Sendable {
    case welcomeMeadow
    case updateRelease
    case updateInstalled

    func palette(for colorScheme: ColorScheme, increasedContrast: Bool = false) -> FullBleedBrushstrokePalette {
        let base: FullBleedBrushstrokePalette
        switch (self, colorScheme) {
        case (.welcomeMeadow, .dark):
            base = FullBleedBrushstrokePalette(
                baseTop: .init(r: 0.08, g: 0.25, b: 0.14),
                baseMid: .init(r: 0.16, g: 0.42, b: 0.18),
                baseWarm: .init(r: 0.34, g: 0.56, b: 0.22),
                deepStroke: .init(r: 0.05, g: 0.19, b: 0.11),
                midStroke: .init(r: 0.19, g: 0.48, b: 0.19),
                highlightStroke: .init(r: 0.48, g: 0.68, b: 0.26),
                sunlitTip: .init(r: 0.72, g: 0.80, b: 0.38),
                scrimOpacity: 0.18
            )
        case (.welcomeMeadow, _):
            base = FullBleedBrushstrokePalette(
                baseTop: .init(r: 0.13, g: 0.39, b: 0.20),
                baseMid: .init(r: 0.28, g: 0.58, b: 0.22),
                baseWarm: .init(r: 0.62, g: 0.78, b: 0.28),
                deepStroke: .init(r: 0.08, g: 0.30, b: 0.16),
                midStroke: .init(r: 0.30, g: 0.63, b: 0.22),
                highlightStroke: .init(r: 0.68, g: 0.84, b: 0.32),
                sunlitTip: .init(r: 0.90, g: 0.94, b: 0.52),
                scrimOpacity: 0.14
            )
        case (.updateRelease, .dark):
            base = FullBleedBrushstrokePalette(
                baseTop: .init(r: 0.06, g: 0.26, b: 0.26),
                baseMid: .init(r: 0.11, g: 0.42, b: 0.34),
                baseWarm: .init(r: 0.28, g: 0.58, b: 0.38),
                deepStroke: .init(r: 0.04, g: 0.20, b: 0.22),
                midStroke: .init(r: 0.12, g: 0.48, b: 0.38),
                highlightStroke: .init(r: 0.38, g: 0.70, b: 0.46),
                sunlitTip: .init(r: 0.62, g: 0.84, b: 0.56),
                scrimOpacity: 0.20
            )
        case (.updateRelease, _):
            base = FullBleedBrushstrokePalette(
                baseTop: .init(r: 0.08, g: 0.41, b: 0.37),
                baseMid: .init(r: 0.18, g: 0.59, b: 0.44),
                baseWarm: .init(r: 0.50, g: 0.78, b: 0.46),
                deepStroke: .init(r: 0.05, g: 0.31, b: 0.30),
                midStroke: .init(r: 0.16, g: 0.60, b: 0.47),
                highlightStroke: .init(r: 0.48, g: 0.79, b: 0.50),
                sunlitTip: .init(r: 0.78, g: 0.92, b: 0.62),
                scrimOpacity: 0.16
            )
        case (.updateInstalled, .dark):
            base = FullBleedBrushstrokePalette(
                baseTop: .init(r: 0.11, g: 0.23, b: 0.20),
                baseMid: .init(r: 0.18, g: 0.34, b: 0.28),
                baseWarm: .init(r: 0.28, g: 0.44, b: 0.36),
                deepStroke: .init(r: 0.08, g: 0.18, b: 0.16),
                midStroke: .init(r: 0.20, g: 0.38, b: 0.31),
                highlightStroke: .init(r: 0.34, g: 0.52, b: 0.42),
                sunlitTip: .init(r: 0.52, g: 0.68, b: 0.54),
                scrimOpacity: 0.20
            )
        case (.updateInstalled, _):
            base = FullBleedBrushstrokePalette(
                baseTop: .init(r: 0.18, g: 0.38, b: 0.32),
                baseMid: .init(r: 0.30, g: 0.52, b: 0.43),
                baseWarm: .init(r: 0.48, g: 0.66, b: 0.54),
                deepStroke: .init(r: 0.13, g: 0.29, b: 0.25),
                midStroke: .init(r: 0.29, g: 0.52, b: 0.43),
                highlightStroke: .init(r: 0.48, g: 0.68, b: 0.56),
                sunlitTip: .init(r: 0.68, g: 0.82, b: 0.68),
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
    let startX: Double
    let startY: Double
    let endX: Double
    let endY: Double
    let thickness: Double
    let curveOffset: Double
    let opacity: Double
    let swayAmplitude: Double
    let swaySpeed: Double
    let phase: Double

    static func strokeSpecs(for theme: FullBleedBrushstrokeTheme) -> [FullBleedBrushstrokeStrokeSpec] {
        let seedOffset: Double
        switch theme {
        case .welcomeMeadow: seedOffset = 0.0
        case .updateRelease: seedOffset = 1.7
        case .updateInstalled: seedOffset = 3.1
        }
        var specs: [FullBleedBrushstrokeStrokeSpec] = []
        // Broad diagonal canopy strokes anchor the top-bleed wash with zero hard edge margins.
        for index in 0..<8 {
            let t = Double(index) / 7.0
            let drift = sin(Double(index) * 1.9 + seedOffset) * 0.04
            specs.append(FullBleedBrushstrokeStrokeSpec(
                layer: .canopy,
                tone: index.isMultiple(of: 3) ? .mid : .deep,
                startX: -0.10 + t * 1.06 + drift,
                startY: 0.44 + sin(Double(index) * 1.3 + seedOffset) * 0.14,
                endX: 0.08 + t * 1.08 - drift,
                endY: -0.12,
                thickness: 0.24 + abs(cos(Double(index) * 1.4 + seedOffset)) * 0.11,
                curveOffset: sin(Double(index) * 2.1 + seedOffset) * 0.06,
                opacity: 0.48 + Double(index % 3) * 0.10,
                swayAmplitude: 0.012,
                swaySpeed: 0.72 + Double(index % 4) * 0.11,
                phase: Double(index) * 0.8 + seedOffset
            ))
        }
        // Mid-body layered dry-brush strokes create directional oil-pastel texture.
        for index in 0..<10 {
            let t = Double(index) / 9.0
            let skew = sin(Double(index) * 2.3 + seedOffset) * 0.05
            specs.append(FullBleedBrushstrokeStrokeSpec(
                layer: .body,
                tone: index.isMultiple(of: 2) ? .mid : (index % 3 == 0 ? .deep : .highlight),
                startX: -0.08 + t * 1.04 + skew,
                startY: 0.62 + sin(Double(index) * 1.7 + seedOffset) * 0.12,
                endX: 0.14 + t * 0.98 - skew,
                endY: -0.04 + abs(cos(Double(index) * 1.5 + seedOffset)) * 0.16,
                thickness: 0.14 + abs(sin(Double(index) * 1.8 + seedOffset)) * 0.09,
                curveOffset: cos(Double(index) * 1.6 + seedOffset) * 0.05,
                opacity: 0.36 + Double(index % 4) * 0.08,
                swayAmplitude: 0.018,
                swaySpeed: 0.86 + Double(index % 5) * 0.12,
                phase: Double(index) * 0.65 + seedOffset * 1.2
            ))
        }
        // Sunlit highlight strokes add warm yellow-green light across the painted face.
        for index in 0..<8 {
            let t = Double(index) / 7.0
            specs.append(FullBleedBrushstrokeStrokeSpec(
                layer: .highlight,
                tone: index.isMultiple(of: 2) ? .sunlit : .highlight,
                startX: -0.02 + t * 0.94,
                startY: 0.66 + sin(Double(index) * 2.4 + seedOffset) * 0.09,
                endX: 0.18 + t * 0.88,
                endY: 0.10 + abs(sin(Double(index) * 1.9 + seedOffset)) * 0.24,
                thickness: 0.075 + abs(cos(Double(index) * 2.2 + seedOffset)) * 0.06,
                curveOffset: sin(Double(index) * 1.4 + seedOffset) * 0.045,
                opacity: 0.26 + Double(index % 3) * 0.09,
                swayAmplitude: 0.024,
                swaySpeed: 1.05 + Double(index % 4) * 0.14,
                phase: Double(index) * 0.95 + seedOffset * 0.7
            ))
        }
        // Feathered lower brush tips dissolve organically into the card surface below.
        for index in 0..<12 {
            let t = Double(index) / 11.0
            let tipDepth = 0.76 + (sin(Double(index) * 2.1 + seedOffset) * 0.5 + 0.5) * 0.20
            specs.append(FullBleedBrushstrokeStrokeSpec(
                layer: .fringe,
                tone: index.isMultiple(of: 3) ? .sunlit : (index.isMultiple(of: 2) ? .highlight : .mid),
                startX: -0.04 + t * 1.04,
                startY: 0.52 + sin(Double(index) * 1.5 + seedOffset) * 0.08,
                endX: 0.08 + t * 0.98,
                endY: tipDepth,
                thickness: 0.055 + abs(sin(Double(index) * 2.6 + seedOffset)) * 0.05,
                curveOffset: cos(Double(index) * 1.9 + seedOffset) * 0.035,
                opacity: 0.52 + Double(index % 3) * 0.10,
                swayAmplitude: 0.028,
                swaySpeed: 1.12 + Double(index % 4) * 0.16,
                phase: Double(index) * 0.55 + seedOffset
            ))
        }
        return specs
    }
}

struct FullBleedBrushstrokeCanvas: View {
    let theme: FullBleedBrushstrokeTheme
    let elapsed: TimeInterval
    var revealProgress: CGFloat = 1
    var hoverPoint: CGPoint? = nil
    let colorScheme: ColorScheme
    var reduceMotion = false
    var increasedContrast = false

    var body: some View {
        let palette = theme.palette(for: colorScheme, increasedContrast: increasedContrast)
        let specs = FullBleedBrushstrokeStrokeSpec.strokeSpecs(for: theme)
        let safeElapsed = elapsed.isFinite ? elapsed : 0
        let safeReveal = revealProgress.isFinite ? min(max(Double(revealProgress), 0), 1) : 1
        let time = reduceMotion ? 0 : safeElapsed
        let normalizedHover: CGPoint? = reduceMotion ? nil : hoverPoint.flatMap { point in
            guard point.x.isFinite, point.y.isFinite else { return nil }
            return CGPoint(x: min(max(point.x, 0), 1), y: min(max(point.y, 0), 1))
        }

        Canvas(opaque: false, rendersAsynchronously: false) { context, size in
            guard size.width.isFinite, size.height.isFinite, size.width > 0, size.height > 0 else { return }

            let washHeight = size.height * (0.20 + 0.66 * safeReveal)
            drawBaseWash(in: &context, size: size, washHeight: washHeight, palette: palette, time: time)

            for spec in specs {
                drawStroke(
                    spec,
                    in: &context,
                    size: size,
                    palette: palette,
                    reveal: safeReveal,
                    time: time,
                    hover: normalizedHover
                )
            }

            if let hover = normalizedHover {
                let glowCenter = CGPoint(x: hover.x * size.width, y: hover.y * size.height)
                let radius = max(size.width, size.height) * 0.42
                let rect = CGRect(x: glowCenter.x - radius, y: glowCenter.y - radius, width: radius * 2, height: radius * 2)
                context.fill(
                    Path(ellipseIn: rect),
                    with: .radialGradient(
                        Gradient(stops: [
                            .init(color: palette.sunlitTip.color(opacity: colorScheme == .dark ? 0.22 : 0.28), location: 0),
                            .init(color: palette.highlightStroke.color(opacity: 0.08), location: 0.55),
                            .init(color: .clear, location: 1),
                        ]),
                        center: glowCenter,
                        startRadius: 0,
                        endRadius: radius
                    )
                )
            }

            // Soft vignette scrim improves legibility for luminous overlaid titles.
            let scrimRect = CGRect(x: 0, y: 0, width: size.width, height: size.height * 0.80)
            context.fill(
                Path(scrimRect),
                with: .linearGradient(
                    Gradient(stops: [
                        .init(color: Color.black.opacity(palette.scrimOpacity * 0.9), location: 0),
                        .init(color: Color.black.opacity(palette.scrimOpacity), location: 0.45),
                        .init(color: .clear, location: 1),
                    ]),
                    startPoint: CGPoint(x: size.width * 0.5, y: 0),
                    endPoint: CGPoint(x: size.width * 0.5, y: size.height * 0.80)
                )
            )
        }
        .accessibilityHidden(true)
    }

    private func drawBaseWash(
        in context: inout GraphicsContext,
        size: CGSize,
        washHeight: Double,
        palette: FullBleedBrushstrokePalette,
        time: TimeInterval
    ) {
        let waveA = sin(time * 0.65) * size.height * 0.025
        let waveB = cos(time * 0.52 + 1.1) * size.height * 0.03
        var bodyPath = Path()
        bodyPath.move(to: .zero)
        bodyPath.addLine(to: CGPoint(x: size.width, y: 0))
        bodyPath.addLine(to: CGPoint(x: size.width, y: washHeight * 0.88 + waveB))
        bodyPath.addCurve(
            to: CGPoint(x: size.width * 0.52, y: washHeight * 0.97 + waveA),
            control1: CGPoint(x: size.width * 0.84, y: washHeight * 1.06 - waveA),
            control2: CGPoint(x: size.width * 0.68, y: washHeight * 0.82 + waveB)
        )
        bodyPath.addCurve(
            to: CGPoint(x: 0, y: washHeight * 0.86 - waveA),
            control1: CGPoint(x: size.width * 0.34, y: washHeight * 1.09 + waveB),
            control2: CGPoint(x: size.width * 0.16, y: washHeight * 0.78 + waveA)
        )
        bodyPath.closeSubpath()

        context.fill(
            bodyPath,
            with: .linearGradient(
                Gradient(stops: [
                    .init(color: palette.baseTop.color(opacity: 0.98), location: 0.0),
                    .init(color: palette.baseMid.color(opacity: 0.96), location: 0.52),
                    .init(color: palette.baseWarm.color(opacity: 0.90), location: 0.84),
                    .init(color: palette.baseWarm.color(opacity: 0.0), location: 1.0),
                ]),
                startPoint: CGPoint(x: size.width * 0.25, y: 0),
                endPoint: CGPoint(x: size.width * 0.65, y: max(1, washHeight * 1.08))
            )
        )
    }

    private func drawStroke(
        _ spec: FullBleedBrushstrokeStrokeSpec,
        in context: inout GraphicsContext,
        size: CGSize,
        palette: FullBleedBrushstrokePalette,
        reveal: Double,
        time: TimeInterval,
        hover: CGPoint?
    ) {
        let parallaxDepth: Double = switch spec.layer {
        case .canopy: 2.0
        case .body: 4.5
        case .highlight: 7.5
        case .fringe: 6.0
        }
        let parallaxX = hover.map { (Double($0.x) - 0.5) * parallaxDepth * 2 } ?? 0
        let parallaxY = hover.map { (Double($0.y) - 0.5) * parallaxDepth } ?? 0

        let sway = sin(time * spec.swaySpeed + spec.phase) * spec.swayAmplitude
        let yScale = 0.28 + 0.72 * reveal
        let start = CGPoint(
            x: (spec.startX + sway) * size.width + parallaxX,
            y: spec.startY * size.height * yScale + parallaxY
        )
        let end = CGPoint(
            x: (spec.endX - sway * 0.6) * size.width + parallaxX * 1.15,
            y: spec.endY * size.height * yScale + parallaxY
        )
        let dx = end.x - start.x
        let dy = end.y - start.y
        let length = hypot(dx, dy)
        guard length > 0.5 else { return }

        let nx = -dy / length
        let ny = dx / length
        let halfWidth = max(2, spec.thickness * min(size.width, size.height) * 0.5)
        let arch = spec.curveOffset * min(size.width, size.height)
        let mid = CGPoint(x: (start.x + end.x) * 0.5 + nx * arch, y: (start.y + end.y) * 0.5 + ny * arch)

        // Tapered dry-brush polygon with a soft belly and feathered endpoints.
        var brush = Path()
        brush.move(to: start)
        brush.addQuadCurve(
            to: end,
            control: CGPoint(x: mid.x + nx * halfWidth, y: mid.y + ny * halfWidth)
        )
        brush.addQuadCurve(
            to: start,
            control: CGPoint(x: mid.x - nx * halfWidth * 0.78, y: mid.y - ny * halfWidth * 0.78)
        )
        brush.closeSubpath()

        let rgb: FullBleedBrushstrokePalette.RGB = switch spec.tone {
        case .deep: palette.deepStroke
        case .mid: palette.midStroke
        case .highlight: palette.highlightStroke
        case .sunlit: palette.sunlitTip
        }
        let endAlpha = spec.layer == .fringe ? 0.0 : spec.opacity * 0.35
        context.fill(
            brush,
            with: .linearGradient(
                Gradient(stops: [
                    .init(color: rgb.color(opacity: spec.layer == .fringe ? spec.opacity * 0.85 : spec.opacity), location: 0.0),
                    .init(color: rgb.color(opacity: spec.opacity * 0.78), location: 0.62),
                    .init(color: rgb.color(opacity: endAlpha), location: 1.0),
                ]),
                startPoint: start,
                endPoint: end
            )
        )

        // Fine bristle line inside each stroke preserves the hand-brushed pastel grain.
        var bristle = Path()
        let bristleOffset = halfWidth * 0.24
        bristle.move(to: CGPoint(x: start.x + nx * bristleOffset, y: start.y + ny * bristleOffset))
        bristle.addQuadCurve(
            to: CGPoint(x: end.x + nx * bristleOffset * 0.4, y: end.y + ny * bristleOffset * 0.4),
            control: CGPoint(x: mid.x + nx * bristleOffset * 1.1, y: mid.y + ny * bristleOffset * 1.1)
        )
        context.stroke(
            bristle,
            with: .linearGradient(
                Gradient(colors: [
                    palette.sunlitTip.color(opacity: spec.layer == .fringe ? 0.28 : 0.16),
                    palette.sunlitTip.color(opacity: 0),
                ]),
                startPoint: start,
                endPoint: end
            ),
            style: StrokeStyle(lineWidth: max(0.8, halfWidth * 0.16), lineCap: .round)
        )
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
    @State private var hoverPoint: CGPoint?

    init(
        theme: FullBleedBrushstrokeTheme,
        hoverInteractive: Bool = true,
        revealsOnAppear: Bool = false
    ) {
        self.theme = theme
        self.hoverInteractive = hoverInteractive
        self.revealsOnAppear = revealsOnAppear
        _revealProgress = State(initialValue: revealsOnAppear ? 0 : 1)
    }

    var body: some View {
        GeometryReader { proxy in
            Group {
                if reduceMotion {
                    FullBleedBrushstrokeCanvas(
                        theme: theme,
                        elapsed: 0,
                        revealProgress: 1,
                        hoverPoint: nil,
                        colorScheme: colorScheme,
                        reduceMotion: true,
                        increasedContrast: contrast == .increased
                    )
                } else {
                    TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { context in
                        FullBleedBrushstrokeCanvas(
                            theme: theme,
                            elapsed: context.date.timeIntervalSince(startedAt),
                            revealProgress: revealProgress,
                            hoverPoint: hoverPoint,
                            colorScheme: colorScheme,
                            reduceMotion: false,
                            increasedContrast: contrast == .increased
                        )
                    }
                }
            }
            .onContinuousHover(coordinateSpace: .local) { phase in
                guard hoverInteractive, !reduceMotion else {
                    if hoverPoint != nil { hoverPoint = nil }
                    return
                }
                switch phase {
                case .active(let location):
                    let width = max(proxy.size.width, 1)
                    let height = max(proxy.size.height, 1)
                    hoverPoint = CGPoint(
                        x: min(max(location.x / width, 0), 1),
                        y: min(max(location.y / height, 0), 1)
                    )
                case .ended:
                    withAnimation(.smooth(duration: 0.45)) {
                        hoverPoint = nil
                    }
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
                hoverPoint = nil
            }
        }
        .allowsHitTesting(hoverInteractive && !reduceMotion)
        .accessibilityHidden(true)
    }
}
