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

    var body: some View {
        ZStack {
            FirstLaunchOnboardingBackdrop()
            FirstLaunchOnboardingAtmosphereLayer(page: page)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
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
        let shaftAngleDegrees: Double
        let skyOpacity: Double
        let glowOpacity: Double
        let shaftOpacity: Double
        let horizonOpacity: Double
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
                shaftAngleDegrees: shaftAngleDegrees + (other.shaftAngleDegrees - shaftAngleDegrees) * clamped,
                skyOpacity: skyOpacity + (other.skyOpacity - skyOpacity) * clamped,
                glowOpacity: glowOpacity + (other.glowOpacity - glowOpacity) * clamped,
                shaftOpacity: shaftOpacity + (other.shaftOpacity - shaftOpacity) * clamped,
                horizonOpacity: horizonOpacity + (other.horizonOpacity - horizonOpacity) * clamped,
                starlightOpacity: starlightOpacity + (other.starlightOpacity - starlightOpacity) * clamped
            )
        }
    }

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

        return Palette(
            skyTop: base.skyTop,
            skyMiddle: base.skyMiddle,
            skyBottom: base.skyBottom,
            primaryGlow: base.primaryGlow,
            secondaryGlow: base.secondaryGlow,
            tertiaryGlow: base.tertiaryGlow,
            shaftColor: base.shaftColor,
            horizonTint: base.horizonTint,
            shaftAngleDegrees: base.shaftAngleDegrees,
            skyOpacity: skyOpacity,
            glowOpacity: base.glowOpacity * decorativeScale,
            shaftOpacity: base.shaftOpacity * decorativeScale,
            horizonOpacity: base.horizonOpacity * decorativeScale,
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
                shaftAngleDegrees: 22,
                skyOpacity: 0.84,
                glowOpacity: 0.48,
                shaftOpacity: 0.24,
                horizonOpacity: 0.30,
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
                shaftAngleDegrees: 32,
                skyOpacity: 0.85,
                glowOpacity: 0.50,
                shaftOpacity: 0.28,
                horizonOpacity: 0.28,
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
                shaftAngleDegrees: 16,
                skyOpacity: 0.86,
                glowOpacity: 0.46,
                shaftOpacity: 0.20,
                horizonOpacity: 0.26,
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
                shaftAngleDegrees: -18,
                skyOpacity: 0.86,
                glowOpacity: 0.44,
                shaftOpacity: 0.22,
                horizonOpacity: 0.26,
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
                shaftAngleDegrees: 22,
                skyOpacity: 0.84,
                glowOpacity: 0.36,
                shaftOpacity: 0.14,
                horizonOpacity: 0.30,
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
                shaftAngleDegrees: 32,
                skyOpacity: 0.85,
                glowOpacity: 0.36,
                shaftOpacity: 0.15,
                horizonOpacity: 0.30,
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
                shaftAngleDegrees: 16,
                skyOpacity: 0.86,
                glowOpacity: 0.36,
                shaftOpacity: 0.13,
                horizonOpacity: 0.28,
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
                shaftAngleDegrees: -18,
                skyOpacity: 0.88,
                glowOpacity: 0.40,
                shaftOpacity: 0.14,
                horizonOpacity: 0.32,
                starlightOpacity: 0.65
            )
        }
    }
}

struct FirstLaunchOnboardingAtmosphereLayer: View {
    let page: FirstLaunchOnboardingSession.Page
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast
    @State private var animatedStageProgress: Double

    init(page: FirstLaunchOnboardingSession.Page) {
        self.page = page
        _animatedStageProgress = State(initialValue: Double(FirstLaunchOnboardingAtmosphere.Stage(page: page).rawValue))
    }

    var body: some View {
        let targetProgress = Double(FirstLaunchOnboardingAtmosphere.Stage(page: page).rawValue)
        FirstLaunchOnboardingAtmosphereCanvas(
            stageProgress: animatedStageProgress,
            colorScheme: colorScheme,
            reduceMotion: reduceMotion,
            reduceTransparency: reduceTransparency,
            increasedContrast: contrast == .increased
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

private struct FirstLaunchOnboardingAtmosphereCanvas: View, Animatable {
    var stageProgress: Double
    let colorScheme: ColorScheme
    let reduceMotion: Bool
    let reduceTransparency: Bool
    let increasedContrast: Bool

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
            canvas(palette: palette, time: 0)
        } else {
            TimelineView(.animation(minimumInterval: 1 / 30)) { context in
                canvas(palette: palette, time: context.date.timeIntervalSinceReferenceDate)
            }
        }
    }

    private func canvas(palette: FirstLaunchOnboardingAtmosphere.Palette, time: TimeInterval) -> some View {
        Canvas(opaque: reduceTransparency, colorMode: .linear, rendersAsynchronously: true) { context, size in
            guard size.width > 0, size.height > 0 else { return }
            let rect = CGRect(origin: .zero, size: size)
            let phase = reduceMotion ? 0 : time * 0.22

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
                    0.24 + sin(phase * 0.85) * 0.045,
                    0.34 + cos(phase * 0.65) * 0.04,
                    max(size.width * 0.44, minDim * 0.58),
                    palette.primaryGlow,
                    1.0
                ),
                (
                    0.76 + cos(phase * 0.72 + 1.1) * 0.045,
                    0.26 + sin(phase * 0.58 + 0.6) * 0.035,
                    max(size.width * 0.40, minDim * 0.52),
                    palette.secondaryGlow,
                    0.85
                ),
                (
                    0.52 + sin(phase * 0.52 + 2.3) * 0.05,
                    0.74 + cos(phase * 0.60 + 1.8) * 0.03,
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
                    let offsetX = (index == 0 ? -0.18 : 0.16) * size.width + drift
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
                    let sway = sin(phase * (0.75 + Double(layerIndex) * 0.25) + Double(layerIndex) * 1.6) * size.width * 0.03
                    let center = CGPoint(
                        x: size.width * (layerIndex == 0 ? 0.34 : 0.72) + sway,
                        y: size.height * 1.06
                    )
                    let radius = max(size.width * 0.52, size.height * 0.42)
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
}
