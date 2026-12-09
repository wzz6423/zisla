import SwiftUI

/// Skeuomorphic luminous pill switch for Keep Display Awake: sun icon and ambient-lit label on the left,
/// diffused golden light cavity and physical sliding detent on the right.
struct MechanicalPowerSwitch: View {
    let title: String
    let isOn: Bool
    let isEnabled: Bool
    var height: CGFloat = 60
    let action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            MechanicalPowerSwitchBody(
                title: title,
                isOn: isOn,
                isEnabled: isEnabled,
                height: height,
                reduceMotion: reduceMotion
            )
        }
        .buttonStyle(IslandPlainButtonStyle())
        .disabled(!isEnabled)
        .animation(reduceMotion ? nil : ZislaMotion.selection, value: isOn)
        .accessibilityLabel(title)
        .accessibilityValue(isOn ? "1" : "0")
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityIdentifier("toolbox.keepDisplayAwake")
    }
}

private struct MechanicalPowerSwitchBody: View {
    let title: String
    let isOn: Bool
    let isEnabled: Bool
    let height: CGFloat
    let reduceMotion: Bool
    @Environment(\.islandControlPressed) private var isPressed

    private var pressed: Bool { isPressed && isEnabled }

    var body: some View {
        ZStack {
            Capsule()
                .fill(Color.black.opacity(isEnabled ? 0.52 : 0.30))
                .offset(y: pressed ? 1 : 2)
                .blur(radius: 1.2)
            Capsule()
                .fill(LinearGradient(
                    colors: [Color(white: 0.13), Color(white: 0.065)],
                    startPoint: .top,
                    endPoint: .bottom
                ))
            TimelineView(.animation(minimumInterval: 1.0 / 24, paused: !isOn || !isEnabled || reduceMotion)) { context in
                let phase = reduceMotion ? 0 : context.date.timeIntervalSinceReferenceDate
                goldenFlowBackdrop(phase: phase)
            }
            .accessibilityHidden(true)

            HStack(spacing: 7) {
                ZStack {
                    if isOn {
                        Circle()
                            .fill(Color(red: 0.98, green: 0.76, blue: 0.24).opacity(0.32))
                            .frame(width: 22, height: 22)
                            .blur(radius: 4)
                    }
                    Image(systemName: "sun.max.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(isOn ? Color(red: 1.0, green: 0.84, blue: 0.38) : .secondary)
                        .rotationEffect(.degrees(isOn && !reduceMotion ? 45 : 0))
                }
                .frame(width: 18, height: 18)

                Text(title)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(
                        isOn
                            ? AnyShapeStyle(LinearGradient(
                                colors: [Color(red: 1.0, green: 0.90, blue: 0.62), .white],
                                startPoint: .leading,
                                endPoint: .trailing
                            ))
                            : AnyShapeStyle(Color.secondary)
                    )
                    .fitsSingleLine()

                Spacer(minLength: 4)

                detentTrack
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 12)
        }
        .frame(maxWidth: .infinity)
        .frame(height: height)
        .clipShape(Capsule())
        .overlay {
            Capsule().strokeBorder(LinearGradient(
                stops: [
                    .init(
                        color: isOn
                            ? Color(red: 1.0, green: 0.86, blue: 0.45).opacity(pressed ? 0.14 : 0.26)
                            : .white.opacity(isEnabled && !pressed ? 0.12 : 0.04),
                        location: 0
                    ),
                    .init(color: .white.opacity(0.02), location: 0.5),
                    .init(color: .black.opacity(0.45), location: 1),
                ],
                startPoint: .top,
                endPoint: .bottom
            ), lineWidth: 1)
            if isOn && !pressed {
                Capsule()
                    .inset(by: 1.5)
                    .strokeBorder(LinearGradient(
                        colors: [.clear, Color(red: 1.0, green: 0.95, blue: 0.76).opacity(0.24)],
                        startPoint: .leading,
                        endPoint: .trailing
                    ), lineWidth: 0.9)
            }
        }
        .offset(y: pressed ? 0.8 : 0)
        .contentShape(Capsule())
    }

    /// Stepped right-edge golden diffuse glow modeled after layered blurred glass illumination.
    @ViewBuilder
    private func goldenFlowBackdrop(phase: TimeInterval) -> some View {
        let wave = reduceMotion ? 0.0 : sin(phase * 2.1)
        GeometryReader { proxy in
            let w = proxy.size.width
            let h = proxy.size.height
            ZStack {
                if isOn {
                    Ellipse()
                        .fill(Color(red: 0.72, green: 0.42, blue: 0.04).opacity(0.65))
                        .frame(width: w * 0.68, height: h * 1.4)
                        .offset(x: w * 0.26 + CGFloat(wave) * 5, y: 0)
                        .blur(radius: 14)
                    Ellipse()
                        .fill(Color(red: 0.96, green: 0.66, blue: 0.10).opacity(0.75))
                        .frame(width: w * 0.42, height: h * 1.05)
                        .offset(x: w * 0.34 - CGFloat(wave) * 6, y: 0)
                        .blur(radius: 8)
                    Ellipse()
                        .fill(Color(red: 1.0, green: 0.91, blue: 0.56).opacity(0.45))
                        .frame(width: w * 0.22, height: h * 0.65)
                        .offset(x: w * 0.40 + CGFloat(wave) * 4, y: -h * 0.08)
                        .blur(radius: 5)
                }
                Ellipse()
                    .fill(RadialGradient(
                        colors: [.white.opacity(isEnabled && !pressed ? 0.07 : 0.015), .clear],
                        center: .center,
                        startRadius: 0,
                        endRadius: w * 0.55
                    ))
                    .frame(width: w * 0.88, height: h * 0.72)
                    .offset(y: -h * 0.42)
                    .blur(radius: h * 0.14)
            }
            .frame(width: w, height: h)
        }
        .allowsHitTesting(false)
    }

    private var detentTrack: some View {
        ZStack {
            Capsule()
                .fill(Color.black.opacity(isOn ? 0.34 : 0.72))
            if isOn {
                Capsule()
                    .fill(LinearGradient(
                        colors: [
                            Color(red: 0.46, green: 0.26, blue: 0.03).opacity(0.75),
                            Color(red: 0.95, green: 0.69, blue: 0.16).opacity(0.88),
                        ],
                        startPoint: .leading,
                        endPoint: .trailing
                    ))
                    .padding(1.2)
            }
            Capsule()
                .strokeBorder(
                    LinearGradient(
                        colors: [
                            .black.opacity(isOn ? 0.35 : 0.75),
                            .white.opacity(isOn ? 0.26 : 0.09),
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 0.75
                )
            Circle()
                .fill(LinearGradient(
                    colors: isOn
                        ? [Color(red: 1.0, green: 0.97, blue: 0.88), Color(red: 0.90, green: 0.65, blue: 0.20)]
                        : [Color(white: 0.44), Color(white: 0.18)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ))
                .overlay {
                    Circle().strokeBorder(.white.opacity(isOn ? 0.45 : 0.14), lineWidth: 0.6)
                }
                .frame(width: 16, height: 16)
                .shadow(color: .black.opacity(0.55), radius: 2, y: 1)
                .offset(x: isOn ? 9 : -9)
        }
        .frame(width: 38, height: 22)
    }
}

/// Skeuomorphic carved recessed trough toggle inspired by physical dark-mode magnetic switches.
struct MechanicalRecessedToggle: View {
    let title: String
    let symbol: String
    let isOn: Bool
    let isDisabled: Bool
    var height: CGFloat = 60
    let action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            MechanicalRecessedToggleBody(
                title: title,
                symbol: symbol,
                isOn: isOn,
                isDisabled: isDisabled,
                height: height
            )
        }
        .buttonStyle(IslandPlainButtonStyle())
        .disabled(isDisabled)
        .animation(reduceMotion ? nil : ZislaMotion.selection, value: isOn)
    }
}

private struct MechanicalRecessedToggleBody: View {
    let title: String
    let symbol: String
    let isOn: Bool
    let isDisabled: Bool
    let height: CGFloat
    @Environment(\.islandControlPressed) private var isPressed

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 10, style: .continuous) }

    var body: some View {
        HStack(spacing: 7) {
            ZStack {
                if isOn && !isDisabled {
                    Circle()
                        .fill(Color.accentColor.opacity(0.35))
                        .frame(width: 22, height: 22)
                        .blur(radius: 4)
                }
                Image(systemName: symbol)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(
                        isDisabled
                            ? Color.secondary.opacity(0.45)
                            : (isOn ? Color.accentColor : Color.secondary)
                    )
            }
            .frame(width: 18, height: 18)
            Text(title)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(
                    isDisabled
                        ? Color.secondary.opacity(0.5)
                        : (isOn ? Color.primary : Color.secondary)
                )
                .fitsSingleLine()
            Spacer(minLength: 4)
            carvedTrough
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 11)
        .frame(maxWidth: .infinity)
        .frame(height: height)
        .background {
            IslandButtonSurface(
                shape: shape,
                fill: isOn ? Color.accentColor.opacity(0.16) : Color.fillControl
            )
        }
        .clipShape(shape)
        .contentShape(shape)
        .offset(y: isPressed && !isDisabled ? 0.6 : 0)
    }

    private var carvedTrough: some View {
        ZStack {
            Capsule()
                .fill(Color.black.opacity(0.80))
            if isOn {
                Capsule()
                    .fill(LinearGradient(
                        colors: [Color.accentColor.opacity(0.24), Color.accentColor.opacity(0.75)],
                        startPoint: .leading,
                        endPoint: .trailing
                    ))
                    .blur(radius: 2.5)
                    .clipShape(Capsule())
            }
            Capsule()
                .strokeBorder(
                    LinearGradient(
                        colors: [
                            .black.opacity(0.85),
                            isOn ? Color.accentColor.opacity(0.42) : .white.opacity(0.09),
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 0.9
                )
            if isOn {
                Circle()
                    .fill(Color.accentColor.opacity(0.55))
                    .frame(width: 18, height: 18)
                    .blur(radius: 3)
                    .offset(x: 8)
            }
            Circle()
                .fill(LinearGradient(
                    colors: isOn
                        ? [.white, Color.accentColor.opacity(0.85)]
                        : [Color(white: 0.42), Color(white: 0.16)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ))
                .overlay {
                    Circle().strokeBorder(.white.opacity(isOn ? 0.65 : 0.15), lineWidth: 0.6)
                }
                .frame(width: 14, height: 14)
                .shadow(color: .black.opacity(0.70), radius: 2, y: 1)
                .offset(x: isOn ? 8 : -8)
        }
        .frame(width: 36, height: 20)
    }
}

/// Hardware status LED dot with bright core and soft diffused halo for latched physical keys.
struct MechanicalStatusLED: View {
    let isActive: Bool
    let activeColor: Color

    var body: some View {
        ZStack {
            if isActive {
                Circle()
                    .fill(activeColor.opacity(0.45))
                    .frame(width: 12, height: 12)
                    .blur(radius: 3)
            }
            Circle()
                .fill(Color.black.opacity(0.65))
                .frame(width: 7, height: 7)
            Circle()
                .fill(isActive ? activeColor : Color(white: 0.24))
                .frame(width: 5, height: 5)
            if isActive {
                Circle()
                    .fill(Color.white.opacity(0.85))
                    .frame(width: 2.2, height: 2.2)
            }
        }
        .accessibilityHidden(true)
    }
}
