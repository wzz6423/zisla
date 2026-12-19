import SwiftUI
import ZislaCore

struct UpdateProgressCapsule: View {
    enum Phase: Equatable {
        case idle
        case working(Double?)
        case completed

        enum Stage: Equatable {
            case idle
            case working
            case completed
        }

        var stage: Stage {
            switch self {
            case .idle: .idle
            case .working: .working
            case .completed: .completed
            }
        }

        var progress: Double? {
            guard case let .working(value?) = self, value.isFinite else { return nil }
            return min(max(0, value), 1)
        }
    }

    let title: String
    let symbol: String
    let phase: Phase
    var compact = false
    var rippleID: String? = nil
    var action: (() -> Void)? = nil
    var cancel: (() -> Void)? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.layoutDirection) private var layoutDirection
    @State private var hasPresented = false
    @State private var activeRipple: Ripple?

    private var height: CGFloat { compact ? 22 : 28 }
    private var showsCancel: Bool { cancel != nil && phase.stage == .working }
    private var dark: Bool { colorScheme == .dark }
    private var buttonBlue: Color { Color(red: 0.02, green: 0.36, blue: 0.84) }
    private var glowing: Bool { dark && (activeRipple != nil || phase.stage == .completed) }
    private var titleColor: Color {
        if glowing { return .white.opacity(0.93) }
        return dark ? Color(red: 0.48, green: 0.74, blue: 1) : buttonBlue
    }
    private var presentation: Presentation {
        Presentation(stage: phase.stage, rippleID: rippleID, title: title)
    }

    var body: some View {
        let outline = Outline(connection: showsCancel ? 1 : 0, layoutDirection: layoutDirection)
        HStack(spacing: 0) {
            Button { action?() } label: { label }
                .buttonStyle(PressableStyle(hoverScale: 1.02, pressedScale: 0.96))
                .disabled(action == nil || phase.stage == .working || activeRipple != nil)
            if showsCancel, let cancel {
                Button(action: cancel) {
                    Image(systemName: "xmark")
                        .font(.system(size: compact ? 9 : 11, weight: .bold))
                        .foregroundStyle(Color.primary)
                        .frame(width: height, height: height)
                        .contentShape(Circle())
                }
                .buttonStyle(PressableStyle(hoverScale: 1.04, pressedScale: 0.92))
                .accessibilityLabel(Text(verbatim: AppLocalization.text("取消")))
                .help(AppLocalization.text("取消"))
                .transition(reduceMotion ? .identity : .scale(scale: 0.6, anchor: .leading).combined(with: .opacity))
            }
        }
        .frame(height: height)
        .background {
            outline
                .fill(
                    LinearGradient(
                        colors: dark ? [Color(white: 0.22), Color(white: 0.14)] : [.white, Color(white: 0.96)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .overlay { progressFill }
        }
        .clipShape(outline)
        .overlay {
            if let ripple = activeRipple, !reduceMotion {
                Sweep(
                    dark: dark,
                    layoutDirection: layoutDirection,
                    outline: outline,
                    refractedLabel: label.padding(.trailing, showsCancel ? height : 0)
                ) {
                    guard activeRipple?.id == ripple.id else { return }
                    withAnimation(ZislaMotion.settingsPageSwitch) { activeRipple = nil }
                }
                .id(ripple.id)
                .clipShape(outline)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
        }
        .overlay {
            if presentation.showsPersistentAura {
                CompletedPerimeterAura(dark: dark, reduceMotion: reduceMotion, outline: outline)
                    .clipShape(outline)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .overlay {
            outline
                .stroke(
                    LinearGradient(
                        colors: dark ? [.white.opacity(0.20), .white.opacity(0.07)] : [.white, .black.opacity(0.13)],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 0.65
                )
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .animation(reduceMotion ? nil : ZislaMotion.selection, value: showsCancel)
        .animation(reduceMotion ? nil : ZislaMotion.settingsPageSwitch, value: phase.stage)
        .onChange(of: presentation, initial: true) { previous, current in
            let startsRipple = current.startsRipple(after: previous, initial: !hasPresented)
            hasPresented = true
            if startsRipple && !reduceMotion {
                activeRipple = Ripple(title: title)
            } else if current.rippleID != previous.rippleID || current.stage != previous.stage {
                activeRipple = nil
            }
        }
        .onChange(of: reduceMotion) { _, reducesMotion in
            if reducesMotion { activeRipple = nil }
        }
        .onDisappear { activeRipple = nil }
    }

    private var label: some View {
        let iconSize: CGFloat = compact ? 13 : 16
        let indeterminate = phase.stage == .working && phase.progress == nil
        return HStack(spacing: compact ? 4 : 6) {
            ZStack {
                if activeRipple != nil || phase.stage == .completed {
                    SweepCheckmark(animated: activeRipple != nil)
                } else {
                    Image(systemName: indeterminate ? "ellipsis" : symbol)
                        .font(.system(size: compact ? 7 : 9, weight: .bold))
                        .symbolEffect(.variableColor.iterative, isActive: !reduceMotion && indeterminate)
                }
            }
            .foregroundStyle(Color.white)
            .frame(width: iconSize, height: iconSize)
            .background(glowing ? Color.white.opacity(0.13) : buttonBlue, in: Circle())
            .accessibilityHidden(true)
            Text(verbatim: activeRipple?.title ?? title)
                .lineLimit(1)
                .contentTransition(reduceMotion ? .identity : .interpolate)
            if let progress = phase.progress {
                percentage(progress)
                    .monospacedDigit()
                    .fixedSize(horizontal: true, vertical: false)
                    .contentTransition(.identity)
            }
        }
        .font(.system(size: compact ? 10 : 12, weight: .semibold))
        .foregroundStyle(titleColor)
        .padding(.horizontal, compact ? 7 : 10)
        .frame(height: height)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: activeRipple?.title ?? title))
        .accessibilityValue(phase.progress.map(percentage) ?? Text(verbatim: ""))
    }

    private var progressFill: some View {
        GeometryReader { proxy in
            let trackWidth = max(0, proxy.size.width - (showsCancel ? height : 0))
            let fraction = phase.progress ?? 0
            let fillWidth = trackWidth * CGFloat(fraction)
            LinearGradient(
                stops: [
                    .init(color: Color.zislaInfo.opacity(dark ? 0.42 : 0.48), location: 0),
                    .init(color: Color.blue.opacity(dark ? 0.25 : 0.20), location: 0.68),
                    .init(color: .clear, location: 1),
                ],
                startPoint: layoutDirection == .leftToRight ? UnitPoint(x: 0, y: 0.5) : UnitPoint(x: 1, y: 0.5),
                endPoint: layoutDirection == .leftToRight ? UnitPoint(x: 1, y: 0.5) : UnitPoint(x: 0, y: 0.5)
            )
            .frame(width: fillWidth)
            .position(
                x: layoutDirection == .leftToRight ? fillWidth / 2 : proxy.size.width - fillWidth / 2,
                y: proxy.size.height / 2
            )
        }
        .animation(reduceMotion ? nil : .linear(duration: 0.1), value: phase.progress)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func percentage(_ progress: Double) -> Text {
        Text(progress, format: .percent.precision(.fractionLength(0)))
    }

    struct Presentation: Equatable {
        let stage: Phase.Stage
        let rippleID: String?
        let title: String

        var showsPersistentAura: Bool {
            stage == .completed
        }

        func startsRipple(after previous: Self, initial: Bool = false) -> Bool {
            if previous.stage == .working && stage == .completed { return true }
            guard stage == .completed, let rippleID else { return false }
            return initial || rippleID != previous.rippleID
        }
    }

    private struct Ripple {
        let id = UUID()
        let title: String
    }

    private struct SweepCheckmark: View {
        let animated: Bool
        @State private var drawn = false

        var body: some View {
            CompletionCheckmark()
                .trim(from: 0, to: !animated || drawn ? 1 : 0)
                .stroke(style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
                .onAppear { withAnimation(.easeOut(duration: 0.32)) { drawn = true } }
        }
    }

    struct Outline: Shape {
        var connection: CGFloat
        var layoutDirection: LayoutDirection = .leftToRight

        var animatableData: CGFloat {
            get { connection }
            set { connection = newValue }
        }

        func path(in rect: CGRect) -> Path {
            guard connection > 0, rect.height > 0, rect.width >= rect.height * 2 else {
                return Capsule(style: .circular).path(in: rect)
            }

            let radius = rect.height / 2
            let leftCenter = rect.minX + radius
            let rightCenter = rect.maxX - radius
            let waist = rightCenter - radius
            let shoulder = waist - radius * 0.8
            let depth = min(connection, 1) * radius * 0.38
            let top = rect.minY
            let bottom = rect.maxY
            let topWaist = CGPoint(x: waist, y: top + depth)
            let bottomWaist = CGPoint(x: waist, y: bottom - depth)

            let path = Path { path in
                path.move(to: CGPoint(x: leftCenter, y: top))
                path.addLine(to: CGPoint(x: shoulder, y: top))
                path.addCurve(to: topWaist, control1: CGPoint(x: waist - radius * 0.38, y: top),
                              control2: CGPoint(x: waist - radius * 0.26, y: topWaist.y))
                path.addCurve(to: CGPoint(x: rightCenter, y: top),
                              control1: CGPoint(x: waist + radius * 0.26, y: topWaist.y),
                              control2: CGPoint(x: rightCenter - radius * 0.48, y: top))
                path.addArc(center: CGPoint(x: rightCenter, y: rect.midY), radius: radius,
                            startAngle: .degrees(-90), endAngle: .degrees(90), clockwise: false)
                path.addCurve(to: bottomWaist, control1: CGPoint(x: rightCenter - radius * 0.48, y: bottom),
                              control2: CGPoint(x: waist + radius * 0.26, y: bottomWaist.y))
                path.addCurve(to: CGPoint(x: shoulder, y: bottom),
                              control1: CGPoint(x: waist - radius * 0.26, y: bottomWaist.y),
                              control2: CGPoint(x: waist - radius * 0.38, y: bottom))
                path.addLine(to: CGPoint(x: leftCenter, y: bottom))
                path.addArc(center: CGPoint(x: leftCenter, y: rect.midY), radius: radius,
                            startAngle: .degrees(90), endAngle: .degrees(270), clockwise: false)
                path.closeSubpath()
            }
            if layoutDirection == .rightToLeft {
                return path.applying(CGAffineTransform(translationX: rect.minX + rect.maxX, y: 0).scaledBy(x: -1, y: 1))
            }
            return path
        }
    }

    private struct Sweep<Label: View>: View {
        let dark: Bool
        let layoutDirection: LayoutDirection
        let outline: Outline
        let refractedLabel: Label
        let finished: () -> Void
        @State private var passed = false

        var body: some View {
            GeometryReader { proxy in
                let height = proxy.size.height
                let width = max(height * 1.4, proxy.size.width * 0.68)
                let direction: CGFloat = layoutDirection == .leftToRight ? 1 : -1
                let travel = proxy.size.width / 2 + width
                let x = proxy.size.width / 2 + direction * travel * (passed ? 1 : -1)
                ZStack {
                    outline.stroke(
                        LinearGradient(
                            colors: [
                                Color.zislaInfo.opacity(dark ? 0.95 : 0.78),
                                Color.blue.opacity(dark ? 0.85 : 0.64),
                                Color.white.opacity(dark ? 0.72 : 0.82),
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 3.4
                    )
                    .blur(radius: 2.0)
                    .mask {
                        EllipticalGradient(colors: [.white, .white.opacity(0.6), .clear], endRadiusFraction: 0.58)
                            .frame(width: width * 2.6, height: height * 3.0)
                            .position(x: x - direction * width * 0.35, y: height * 0.5)
                    }

                    ZStack {
                        Rectangle().fill(Color(white: dark ? 0.16 : 0.98).opacity(0.9))
                        refractedLabel
                            .offset(x: direction * 1.6)
                            .blur(radius: 3.0)
                    }
                    .mask {
                        EllipticalGradient(colors: [.white.opacity(0.95), .white.opacity(0.4), .clear])
                            .frame(width: width * 0.76, height: height * 2.5)
                            .position(x: x + direction * width * 0.14, y: height / 2)
                    }

                    ZStack {
                        EllipticalGradient(
                            colors: [
                                Color.blue.opacity(dark ? 0.64 : 0.46),
                                Color.zislaInfo.opacity(dark ? 0.44 : 0.34),
                                .clear,
                            ],
                            endRadiusFraction: 0.56
                        )
                        .frame(width: width * 1.12, height: height * 2.4)

                        EllipticalGradient(
                            colors: [
                                Color.white.opacity(dark ? 0.72 : 0.80),
                                Color.zislaInfo.opacity(dark ? 0.48 : 0.40),
                                .clear,
                            ],
                            endRadiusFraction: 0.52
                        )
                        .frame(width: width * 0.54, height: height * 2.2)
                        .rotationEffect(.degrees(Double(direction) * -16))
                        .offset(x: direction * width * 0.18)
                    }
                    .position(x: x, y: height / 2)
                }
            }
            .onAppear {
                withAnimation(.easeInOut(duration: 0.96)) { passed = true } completion: { finished() }
            }
        }
    }

    private struct CompletedPerimeterAura: View {
        let dark: Bool
        let reduceMotion: Bool
        let outline: Outline

        var body: some View {
            TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: reduceMotion)) { context in
                let t = reduceMotion ? 0 : context.date.timeIntervalSinceReferenceDate
                let angle = Angle.degrees((t.truncatingRemainder(dividingBy: 4.8) / 4.8) * 360)
                let breathe = reduceMotion ? 0.85 : 0.70 + 0.24 * (0.5 + 0.5 * sin(t * 1.9))
                let ringGradient = AngularGradient(
                    stops: [
                        .init(color: Color.zislaInfo.opacity(dark ? 0.85 : 0.72), location: 0.00),
                        .init(color: Color.blue.opacity(dark ? 0.42 : 0.34), location: 0.24),
                        .init(color: Color.white.opacity(dark ? 0.68 : 0.82), location: 0.46),
                        .init(color: Color.zislaInfo.opacity(dark ? 0.78 : 0.64), location: 0.62),
                        .init(color: Color.blue.opacity(dark ? 0.36 : 0.28), location: 0.82),
                        .init(color: Color.zislaInfo.opacity(dark ? 0.85 : 0.72), location: 1.00),
                    ],
                    center: .center,
                    angle: angle
                )
                ZStack {
                    outline
                        .stroke(ringGradient, lineWidth: 5.0)
                        .blur(radius: 3.2)
                        .opacity(breathe * (dark ? 0.78 : 0.62))
                    outline
                        .stroke(ringGradient, lineWidth: 1.8)
                        .opacity(breathe)
                }
            }
        }
    }
}
